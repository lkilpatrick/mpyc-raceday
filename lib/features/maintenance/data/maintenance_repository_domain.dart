import 'dart:async';
import 'dart:typed_data';

import 'package:raceday_domain/data.dart' as d;

import '../domain/maintenance_repository.dart';
import 'models/maintenance_request.dart';

/// Uploads a photo and returns its stored reference (`bucket/path`).
typedef PhotoUploader =
    Future<String> Function(String folder, String name, Uint8List bytes);

/// [MaintenanceRepository] over the backend-neutral domain repository
/// (Supabase). Comments live in their own table and are joined in.
class DomainMaintenanceRepository implements MaintenanceRepository {
  DomainMaintenanceRepository({
    required this.clubId,
    required this.repo,
    required this.upload,
    this.authorName = '',
  });

  final String clubId;
  final d.MaintenanceRepository repo;
  final PhotoUploader upload;
  final String authorName;

  // ── Mapping ──

  static MaintenanceRequest fromDomain(
    d.MaintenanceRequest r, [
    List<d.MaintenanceComment> comments = const [],
  ]) => MaintenanceRequest(
    id: r.id,
    title: r.title,
    description: r.description,
    priority: MaintenancePriority.values.byName(r.priority.name),
    reportedBy: r.reportedByName.isNotEmpty
        ? r.reportedByName
        : (r.reportedBy ?? ''),
    reportedAt: r.reportedAt ?? DateTime.now(),
    assignedTo: r.assignedTo,
    status: MaintenanceStatus.values.byName(r.status.name),
    photos: r.photos,
    completedAt: r.completedAt,
    completionNotes: r.completionNotes,
    boatName: r.boatName,
    category: MaintenanceCategory.values.byName(r.category.name),
    estimatedCost: r.estimatedCost,
    comments: [
      for (final c in comments)
        MaintenanceComment(
          id: c.id,
          authorId: c.authorId ?? '',
          authorName: c.authorName,
          text: c.text,
          photoUrl: c.photoPath,
          createdAt: c.createdAt ?? DateTime.now(),
        ),
    ],
  );

  d.MaintenanceRequest toDomain(
    MaintenanceRequest r, {
    d.MaintenanceRequest? base,
  }) => d.MaintenanceRequest(
    id: r.id,
    clubId: clubId,
    title: r.title,
    boatId: base?.boatId,
    boatName: r.boatName,
    description: r.description,
    priority: d.MaintenancePriority.values.byName(r.priority.name),
    category: d.MaintenanceCategory.values.byName(r.category.name),
    status: d.MaintenanceStatus.values.byName(r.status.name),
    reportedBy: base?.reportedBy,
    reportedByName: base?.reportedByName ?? r.reportedBy,
    reportedAt: r.reportedAt,
    assignedTo: r.assignedTo,
    photos: r.photos,
    completedAt: r.completedAt,
    completionNotes: r.completionNotes,
    estimatedCost: r.estimatedCost,
  );

  static d.ScheduledMaintenance _schedToDomain(
    String clubId,
    ScheduledMaintenance s,
  ) => d.ScheduledMaintenance(
    id: s.id,
    clubId: clubId,
    title: s.title,
    intervalDays: s.intervalDays,
    boatName: s.boatName,
    description: s.description,
    lastCompletedAt: s.lastCompletedAt,
    nextDueAt: s.nextDueAt,
  );

  Future<MaintenanceRequest> _withComments(d.MaintenanceRequest r) async {
    List<d.MaintenanceComment> comments = const [];
    try {
      comments = await repo.watchComments(r.id).first;
    } catch (_) {}
    return fromDomain(r, comments);
  }

  Future<d.MaintenanceRequest> _get(String id) async {
    final all = await repo.watchRequests(clubId).first;
    return all.firstWhere(
      (r) => r.id == id,
      orElse: () => throw StateError('Maintenance request $id not found'),
    );
  }

  Future<void> _patch(
    String id,
    MaintenanceRequest Function(MaintenanceRequest) f,
  ) async {
    final base = await _get(id);
    await repo.saveRequest(toDomain(f(fromDomain(base)), base: base));
  }

  // ── MaintenanceRepository ──

  @override
  Stream<List<MaintenanceRequest>> watchRequests() => repo
      .watchRequests(clubId)
      .asyncMap((l) => Future.wait(l.map(_withComments)));

  @override
  Stream<MaintenanceRequest> watchRequest(String requestId) {
    final requests = repo
        .watchRequests(clubId)
        .map((l) => l.where((r) => r.id == requestId).firstOrNull)
        .where((r) => r != null)
        .cast<d.MaintenanceRequest>();
    // Re-emit when comments change too.
    return requests.asyncExpand(
      (r) => repo.watchComments(r.id).map((c) => fromDomain(r, c)),
    );
  }

  @override
  Future<MaintenanceRequest> createRequest(MaintenanceRequest request) async {
    final id = await repo.saveRequest(toDomain(request.copyWith(id: '')));
    return request.copyWith(id: id);
  }

  @override
  Future<void> updateRequest(MaintenanceRequest request) async {
    final base = await _get(request.id);
    await repo.saveRequest(toDomain(request, base: base));
  }

  @override
  Future<void> updateStatus(
    String requestId,
    MaintenanceStatus status, {
    String? completionNotes,
  }) => _patch(
    requestId,
    (r) => r.copyWith(
      status: status,
      completionNotes: completionNotes ?? r.completionNotes,
      completedAt: status == MaintenanceStatus.completed
          ? DateTime.now()
          : r.completedAt,
    ),
  );

  @override
  Future<void> assignRequest(String requestId, String assignedTo) =>
      _patch(requestId, (r) => r.copyWith(assignedTo: assignedTo));

  @override
  Future<void> bulkUpdateStatus(
    List<String> requestIds,
    MaintenanceStatus status,
  ) async {
    for (final id in requestIds) {
      await updateStatus(id, status);
    }
  }

  @override
  Future<void> deleteRequest(String requestId) => repo.deleteRequest(requestId);

  @override
  Future<void> addComment(String requestId, MaintenanceComment comment) =>
      repo.addComment(
        clubId,
        requestId,
        comment.text,
        authorName: comment.authorName.isNotEmpty
            ? comment.authorName
            : authorName,
        photoPath: comment.photoUrl,
      );

  @override
  Future<String> uploadPhoto({
    required String requestId,
    required Uint8List imageBytes,
    String? fileName,
  }) => upload(
    'maintenance/${requestId.isEmpty ? 'new' : requestId}',
    fileName ?? 'photo.jpg',
    imageBytes,
  );

  @override
  Stream<List<ScheduledMaintenance>> watchScheduledMaintenance() => repo
      .watchSchedule(clubId)
      .map(
        (l) => [
          for (final s in l)
            ScheduledMaintenance(
              id: s.id,
              boatName: s.boatName,
              title: s.title,
              description: s.description,
              intervalDays: s.intervalDays,
              lastCompletedAt: s.lastCompletedAt,
              nextDueAt: s.nextDueAt,
            ),
        ],
      );

  @override
  Future<void> saveScheduledMaintenance(ScheduledMaintenance item) =>
      repo.saveScheduled(_schedToDomain(clubId, item));

  @override
  Future<void> deleteScheduledMaintenance(String id) =>
      repo.deleteScheduled(id);
}
