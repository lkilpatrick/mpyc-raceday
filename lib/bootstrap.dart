import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/error_handler.dart';
import 'package:mpyc_raceday/core/offline_queue.dart';
import 'package:mpyc_raceday/firebase_options.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Shared startup for every entrypoint (`main_mobile.dart`, `main_web.dart`
/// and the combined `main.dart`): error handling, backend initialisation,
/// then [runApp] inside a [ProviderScope].
Future<void> bootstrap(Widget app) async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorHandler.init();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (_) {
    // Already initialized (e.g. by google-services.json on Android)
  }

  // Supabase (Postgres) backend. Runs alongside Firebase while screens move
  // over; Firebase goes away in Phase 8 except for push (FCM).
  if (AppConfig.supabaseUrl.isNotEmpty) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
    );
  }

  // Enable Firestore offline persistence
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  // Initialize offline write queue
  OfflineQueue.instance.init();

  runApp(ProviderScope(child: app));
}
