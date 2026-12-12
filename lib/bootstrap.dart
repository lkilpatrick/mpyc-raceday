import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/error_handler.dart';
import 'package:mpyc_raceday/core/offline_queue.dart';
import 'package:mpyc_raceday/features/auth/presentation/club_access.dart';
import 'package:mpyc_raceday/firebase_options.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared startup for every entrypoint (`main_mobile.dart`, `main_web.dart`
/// and the combined `main.dart`): error handling, backend initialisation,
/// then [runApp] inside a [ProviderScope].
Future<void> bootstrap(Widget app) async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorHandler.init();

  AppConfig.validate();
  if (AppConfig.clubSlug == 'mpyc') {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (_) {
      // Already initialized (e.g. by google-services.json on Android)
    }

    if (AppConfig.useSupabase && FirebaseAuth.instance.currentUser != null) {
      await FirebaseAuth.instance.signOut();
    }
  }
  // Supabase (Postgres) backend. Runs alongside Firebase while screens move
  // over; Firebase goes away in Phase 8 except for push (FCM).
  final recoveryCode = kIsWeb && Uri.base.queryParameters['recovery'] == '1'
      ? Uri.base.queryParameters['code']
      : null;
  if (AppConfig.supabaseUrl.isNotEmpty) {
    await Supabase.initialize(
      authOptions: FlutterAuthClientOptions(
        detectSessionInUri: recoveryCode == null,
      ),
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
  }

  if (AppConfig.useSupabase) {
    Supabase.instance.client.auth.onAuthStateChange.listen((change) {
      if (change.event == AuthChangeEvent.passwordRecovery) {
        recoveryUser.value = change.session?.user.id;
      } else if (change.event == AuthChangeEvent.signedOut) {
        recoveryUser.value = null;
      }
    }, onError: (Object _) {});
    // The SDK otherwise consumes the initial web callback before the listener
    // above exists. Only the verified recovery event opens the password form.
    if (recoveryCode != null) {
      try {
        await Supabase.instance.client.auth.exchangeCodeForSession(
          recoveryCode,
        );
      } on AuthException {
        recoveryError.value = true;
      }
    }
  }
  if (AppConfig.clubSlug == 'mpyc') {
    // Enable Firestore offline persistence
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );

    // Initialize offline write queue
    OfflineQueue.instance.init();
  }
  runApp(
    ProviderScope(child: AppConfig.useSupabase ? ClubAccess(child: app) : app),
  );
}
