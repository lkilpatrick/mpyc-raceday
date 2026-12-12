import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend_providers.dart' as backend;
import '../../../core/club_files.dart';
import '../../auth/data/auth_providers.dart';
import '../data/maintenance_repository_domain.dart';
import '../data/models/maintenance_request.dart';
import '../domain/maintenance_repository.dart';

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>((ref) {
  final club = ref.watch(backend.currentClubProvider).value;
  if (club == null) throw StateError('Sign in to a club to see maintenance');
  final storage = ref.watch(backend.fileStorageProvider);
  return DomainMaintenanceRepository(
    clubId: club.id,
    repo: ref.watch(backend.maintenanceRepositoryProvider),
    authorName: ref.watch(currentUserProvider).value?.displayName ?? '',
    upload: (folder, name, bytes) => uploadClubFileWith(
      storage,
      club.id,
      folder: folder,
      name: name,
      bytes: bytes,
    ),
  );
});

final maintenanceRequestsProvider = StreamProvider<List<MaintenanceRequest>>((
  ref,
) {
  return ref.watch(maintenanceRepositoryProvider).watchRequests();
});

final maintenanceDetailProvider =
    StreamProvider.family<MaintenanceRequest, String>((ref, requestId) {
      return ref.watch(maintenanceRepositoryProvider).watchRequest(requestId);
    });

final scheduledMaintenanceProvider = StreamProvider<List<ScheduledMaintenance>>(
  (ref) {
    return ref.watch(maintenanceRepositoryProvider).watchScheduledMaintenance();
  },
);

final criticalMaintenanceCountProvider = Provider<AsyncValue<int>>((ref) {
  final requests = ref.watch(maintenanceRequestsProvider);
  return requests.whenData(
    (items) => items
        .where(
          (r) =>
              r.priority == MaintenancePriority.critical &&
              r.status != MaintenanceStatus.completed &&
              r.status != MaintenanceStatus.deferred,
        )
        .length,
  );
});
