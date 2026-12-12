import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend_providers.dart' as backend;
import '../../../core/club_files.dart';
import '../../../core/current_user.dart';
import '../data/checklists_repository_domain.dart';
import '../data/models/checklist.dart';
import '../domain/checklists_repository.dart';

final checklistsRepositoryProvider = Provider<ChecklistsRepository>((ref) {
  final club = ref.watch(backend.currentClubProvider).value;
  if (club == null) throw StateError('Sign in to a club to see checklists');
  final storage = ref.watch(backend.fileStorageProvider);
  return DomainChecklistsRepository(
    clubId: club.id,
    repo: ref.watch(backend.checklistRepositoryProvider),
    upload: (folder, name, bytes) => uploadClubFileWith(
      storage,
      club.id,
      folder: folder,
      name: name,
      bytes: bytes,
    ),
  );
});

final checklistTemplatesProvider = StreamProvider<List<Checklist>>((ref) {
  return ref.watch(checklistsRepositoryProvider).watchTemplates();
});

final activeCompletionsProvider =
    StreamProvider<List<ChecklistCompletion>>((ref) {
  return ref.watch(checklistsRepositoryProvider).watchActiveCompletions();
});

final completionProvider =
    StreamProvider.family<ChecklistCompletion, String>((ref, completionId) {
  return ref.watch(checklistsRepositoryProvider).watchCompletion(completionId);
});

final completionHistoryProvider =
    StreamProvider<List<ChecklistCompletion>>((ref) {
  final userId = (currentUserId().isEmpty ? null : currentUserId());
  return ref.watch(checklistsRepositoryProvider).watchCompletionHistory(
        userId: userId,
      );
});

final allCompletionHistoryProvider =
    StreamProvider<List<ChecklistCompletion>>((ref) {
  return ref.watch(checklistsRepositoryProvider).watchCompletionHistory();
});
