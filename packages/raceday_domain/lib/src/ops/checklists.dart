import 'package:meta/meta.dart';

enum ChecklistType {
  preRace('pre_race'),
  postRace('post_race'),
  safety('safety'),
  custom('custom');

  const ChecklistType(this.wire);
  final String wire;
  static ChecklistType fromWire(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => custom);
}

enum ChecklistCompletionStatus {
  inProgress('in_progress'),
  completedPendingSignoff('completed_pending_signoff'),
  signedOff('signed_off');

  const ChecklistCompletionStatus(this.wire);
  final String wire;
  static ChecklistCompletionStatus fromWire(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => inProgress);
}

@immutable
class ChecklistItem {
  const ChecklistItem({
    required this.id,
    required this.title,
    this.description = '',
    this.category = '',
    this.requiresPhoto = false,
    this.requiresNote = false,
    this.isCritical = false,
    this.order = 0,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final bool requiresPhoto;
  final bool requiresNote;
  final bool isCritical;
  final int order;

  factory ChecklistItem.fromJson(Map<String, Object?> j) => ChecklistItem(
    id: j['id'] as String? ?? '',
    title: j['title'] as String? ?? '',
    description: j['description'] as String? ?? '',
    category: j['category'] as String? ?? '',
    requiresPhoto: j['requiresPhoto'] == true,
    requiresNote: j['requiresNote'] == true,
    isCritical: j['isCritical'] == true,
    order: (j['order'] as num?)?.toInt() ?? 0,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'category': category,
    'requiresPhoto': requiresPhoto,
    'requiresNote': requiresNote,
    'isCritical': isCritical,
    'order': order,
  };
}

@immutable
class Checklist {
  const Checklist({
    required this.id,
    required this.clubId,
    required this.name,
    this.type = ChecklistType.custom,
    this.items = const [],
    this.version = 1,
    this.isActive = true,
    this.lastModifiedBy,
    this.updatedAt,
  });

  final String id;
  final String clubId;
  final String name;
  final ChecklistType type;
  final List<ChecklistItem> items;
  final int version;
  final bool isActive;
  final String? lastModifiedBy;
  final DateTime? updatedAt;
}

@immutable
class CompletedItem {
  const CompletedItem({
    required this.itemId,
    required this.checked,
    this.note,
    this.photoPath,
    this.timestamp,
  });
  final String itemId;
  final bool checked;
  final String? note;
  final String? photoPath;
  final DateTime? timestamp;

  factory CompletedItem.fromJson(Map<String, Object?> j) => CompletedItem(
    itemId: j['itemId'] as String? ?? '',
    checked: j['checked'] == true,
    note: j['note'] as String?,
    photoPath: j['photoPath'] as String?,
    timestamp: j['timestamp'] is String
        ? DateTime.tryParse(j['timestamp'] as String)
        : null,
  );

  Map<String, Object?> toJson() => {
    'itemId': itemId,
    'checked': checked,
    if (note != null) 'note': note,
    if (photoPath != null) 'photoPath': photoPath,
    if (timestamp != null) 'timestamp': timestamp!.toUtc().toIso8601String(),
  };
}

@immutable
class ChecklistCompletion {
  const ChecklistCompletion({
    required this.id,
    required this.clubId,
    this.checklistId,
    this.checklistName = '',
    this.eventId,
    this.boatName,
    this.completedBy,
    this.startedAt,
    this.completedAt,
    this.items = const [],
    this.signedOffBy,
    this.signedOffAt,
    this.status = ChecklistCompletionStatus.inProgress,
  });

  final String id;
  final String clubId;
  final String? checklistId;
  final String checklistName;
  final String? eventId;
  final String? boatName;
  final String? completedBy;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final List<CompletedItem> items;
  final String? signedOffBy;
  final DateTime? signedOffAt;
  final ChecklistCompletionStatus status;
}

abstract interface class ChecklistRepository {
  Stream<List<Checklist>> watchChecklists(
    String clubId, {
    bool activeOnly = true,
  });
  Future<String> saveChecklist(Checklist checklist);
  Future<void> deleteChecklist(String checklistId);

  Stream<List<ChecklistCompletion>> watchCompletions(
    String clubId, {
    String? eventId,
  });
  Future<String> saveCompletion(ChecklistCompletion completion);
  Future<void> signOff(String completionId);
}
