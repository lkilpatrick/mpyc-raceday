import 'dart:async';
import 'dart:typed_data';

import 'package:raceday_domain/data.dart' as d;

import '../domain/checklists_repository.dart';
import 'models/checklist.dart';

/// Uploads a photo and returns its stored reference (`bucket/path`).
typedef ChecklistPhotoUploader =
    Future<String> Function(String folder, String name, Uint8List bytes);

/// [ChecklistsRepository] over the backend-neutral domain repository
/// (Supabase).
class DomainChecklistsRepository implements ChecklistsRepository {
  DomainChecklistsRepository({
    required this.clubId,
    required this.repo,
    required this.upload,
  });

  final String clubId;
  final d.ChecklistRepository repo;
  final ChecklistPhotoUploader upload;

  // ── Mapping ──

  static Checklist templateFromDomain(d.Checklist c) => Checklist(
    id: c.id,
    name: c.name,
    type: ChecklistType.values.byName(c.type.name),
    items: [
      for (final i in c.items)
        ChecklistItem(
          id: i.id,
          title: i.title,
          description: i.description,
          category: i.category,
          requiresPhoto: i.requiresPhoto,
          requiresNote: i.requiresNote,
          isCritical: i.isCritical,
          order: i.order,
        ),
    ],
    version: c.version,
    lastModifiedBy: c.lastModifiedBy ?? '',
    lastModifiedAt: c.updatedAt ?? DateTime.now(),
    isActive: c.isActive,
  );

  d.Checklist templateToDomain(Checklist c) => d.Checklist(
    id: c.id,
    clubId: clubId,
    name: c.name,
    type: d.ChecklistType.values.byName(c.type.name),
    items: [
      for (final i in c.items)
        d.ChecklistItem(
          id: i.id,
          title: i.title,
          description: i.description,
          category: i.category,
          requiresPhoto: i.requiresPhoto,
          requiresNote: i.requiresNote,
          isCritical: i.isCritical,
          order: i.order,
        ),
    ],
    version: c.version,
    isActive: c.isActive,
    lastModifiedBy: c.lastModifiedBy.isEmpty ? null : c.lastModifiedBy,
  );

  static ChecklistCompletion completionFromDomain(d.ChecklistCompletion c) =>
      ChecklistCompletion(
        id: c.id,
        checklistId: c.checklistId ?? '',
        eventId: c.eventId ?? '',
        completedBy: c.completedBy ?? '',
        startedAt: c.startedAt ?? DateTime.now(),
        completedAt: c.completedAt,
        items: [
          for (final i in c.items)
            CompletedItem(
              itemId: i.itemId,
              checked: i.checked,
              note: i.note,
              photoUrl: i.photoPath,
              timestamp: i.timestamp ?? c.startedAt ?? DateTime.now(),
            ),
        ],
        signOffBy: c.signedOffBy,
        signOffAt: c.signedOffAt,
        status: ChecklistCompletionStatus.values.byName(c.status.name),
      );

  static d.ChecklistCompletion _copy(
    d.ChecklistCompletion c, {
    List<d.CompletedItem>? items,
    d.ChecklistCompletionStatus? status,
    DateTime? completedAt,
  }) => d.ChecklistCompletion(
    id: c.id,
    clubId: c.clubId,
    checklistId: c.checklistId,
    checklistName: c.checklistName,
    eventId: c.eventId,
    boatName: c.boatName,
    completedBy: c.completedBy,
    startedAt: c.startedAt,
    completedAt: completedAt ?? c.completedAt,
    items: items ?? c.items,
    signedOffBy: c.signedOffBy,
    signedOffAt: c.signedOffAt,
    status: status ?? c.status,
  );

  Stream<List<d.ChecklistCompletion>> get _all => repo.watchCompletions(clubId);

  Future<d.ChecklistCompletion> _get(String id) async {
    final all = await _all.first;
    return all.firstWhere(
      (c) => c.id == id,
      orElse: () => throw StateError('Checklist completion $id not found'),
    );
  }

  // ── Templates ──

  @override
  Stream<List<Checklist>> watchTemplates() => repo
      .watchChecklists(clubId, activeOnly: false)
      .map((l) => l.map(templateFromDomain).toList());

  @override
  Future<Checklist?> getTemplate(String checklistId) async {
    final all = await repo.watchChecklists(clubId, activeOnly: false).first;
    final c = all.where((c) => c.id == checklistId).firstOrNull;
    return c == null ? null : templateFromDomain(c);
  }

  @override
  Future<String> saveTemplate(Checklist checklist) =>
      repo.saveChecklist(templateToDomain(checklist));

  @override
  Future<void> deleteTemplate(String checklistId) =>
      repo.deleteChecklist(checklistId);

  // ── Completions ──

  @override
  Stream<List<ChecklistCompletion>> watchActiveCompletions() => _all.map(
    (l) => [
      for (final c in l)
        if (c.status == d.ChecklistCompletionStatus.inProgress)
          completionFromDomain(c),
    ],
  );

  @override
  Stream<ChecklistCompletion> watchCompletion(String completionId) => _all
      .map((l) => l.where((c) => c.id == completionId).firstOrNull)
      .where((c) => c != null)
      .map((c) => completionFromDomain(c!));

  @override
  Stream<List<ChecklistCompletion>> watchCompletionHistory({
    String? userId,
    String? checklistId,
    DateTime? startDate,
    DateTime? endDate,
  }) => _all.map((l) {
    final out = [
      for (final c in l)
        if ((userId == null || c.completedBy == userId) &&
            (checklistId == null || c.checklistId == checklistId) &&
            (startDate == null ||
                (c.startedAt != null && !c.startedAt!.isBefore(startDate))) &&
            (endDate == null ||
                (c.startedAt != null && !c.startedAt!.isAfter(endDate))))
          completionFromDomain(c),
    ];
    out.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return out;
  });

  @override
  Future<ChecklistCompletion> startChecklist({
    required String checklistId,
    required String eventId,
    required String userId,
  }) async {
    final all = await repo.watchChecklists(clubId, activeOnly: false).first;
    final template = all.where((c) => c.id == checklistId).firstOrNull;
    if (template == null) throw Exception('Checklist template not found');
    final now = DateTime.now();
    final completion = d.ChecklistCompletion(
      id: '',
      clubId: clubId,
      checklistId: checklistId,
      checklistName: template.name,
      eventId: eventId.isEmpty ? null : eventId,
      completedBy: userId.isEmpty ? null : userId,
      startedAt: now,
      items: [
        for (final i in template.items)
          d.CompletedItem(itemId: i.id, checked: false, timestamp: now),
      ],
    );
    final id = await repo.saveCompletion(completion);
    return completionFromDomain(_copy(completion).withId(id));
  }

  @override
  Future<void> updateItem({
    required String completionId,
    required String itemId,
    required bool checked,
    String? note,
    String? photoUrl,
  }) async {
    final c = await _get(completionId);
    final now = DateTime.now();
    await repo.saveCompletion(
      _copy(
        c,
        items: [
          for (final i in c.items)
            i.itemId != itemId
                ? i
                : d.CompletedItem(
                    itemId: i.itemId,
                    checked: checked,
                    note: note ?? i.note,
                    photoPath: photoUrl ?? i.photoPath,
                    timestamp: now,
                  ),
        ],
      ),
    );
  }

  @override
  Future<void> requestSignOff(String completionId) async {
    final c = await _get(completionId);
    await repo.saveCompletion(
      _copy(
        c,
        status: d.ChecklistCompletionStatus.completedPendingSignoff,
        completedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> signOff({
    required String completionId,
    required String signOffUserId,
  }) => repo.signOff(completionId);

  @override
  Future<String> uploadPhoto({
    required String completionId,
    required String itemId,
    required Uint8List imageBytes,
  }) => upload('checklists/$completionId', '$itemId.jpg', imageBytes);
}

extension on d.ChecklistCompletion {
  d.ChecklistCompletion withId(String id) => d.ChecklistCompletion(
    id: id,
    clubId: clubId,
    checklistId: checklistId,
    checklistName: checklistName,
    eventId: eventId,
    boatName: boatName,
    completedBy: completedBy,
    startedAt: startedAt,
    completedAt: completedAt,
    items: items,
    signedOffBy: signedOffBy,
    signedOffAt: signedOffAt,
    status: status,
  );
}
