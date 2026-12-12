import 'package:meta/meta.dart';

enum MaintenancePriority {
  low,
  medium,
  high,
  critical;

  static MaintenancePriority fromWire(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => medium);
}

enum MaintenanceStatus {
  reported('reported'),
  acknowledged('acknowledged'),
  inProgress('in_progress'),
  awaitingParts('awaiting_parts'),
  completed('completed'),
  deferred('deferred');

  const MaintenanceStatus(this.wire);
  final String wire;
  static MaintenanceStatus fromWire(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => reported);
}

enum MaintenanceCategory {
  engine,
  electrical,
  hull,
  rigging,
  safety,
  electronics,
  general;

  static MaintenanceCategory fromWire(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => general);
}

@immutable
class MaintenanceRequest {
  const MaintenanceRequest({
    required this.id,
    required this.clubId,
    required this.title,
    this.boatId,
    this.boatName = '',
    this.description = '',
    this.priority = MaintenancePriority.medium,
    this.category = MaintenanceCategory.general,
    this.status = MaintenanceStatus.reported,
    this.reportedBy,
    this.reportedByName = '',
    this.reportedAt,
    this.assignedTo,
    this.photos = const [],
    this.completedAt,
    this.completionNotes,
    this.estimatedCost,
  });

  final String id;
  final String clubId;
  final String title;
  final String? boatId;
  final String boatName;
  final String description;
  final MaintenancePriority priority;
  final MaintenanceCategory category;
  final MaintenanceStatus status;
  final String? reportedBy;
  final String reportedByName;
  final DateTime? reportedAt;
  final String? assignedTo;
  final List<String> photos;
  final DateTime? completedAt;
  final String? completionNotes;
  final double? estimatedCost;
}

@immutable
class MaintenanceComment {
  const MaintenanceComment({
    required this.id,
    required this.text,
    this.authorId,
    this.authorName = '',
    this.photoPath,
    this.createdAt,
  });
  final String id;
  final String text;
  final String? authorId;
  final String authorName;
  final String? photoPath;
  final DateTime? createdAt;
}

@immutable
class ScheduledMaintenance {
  const ScheduledMaintenance({
    required this.id,
    required this.clubId,
    required this.title,
    required this.intervalDays,
    this.boatId,
    this.boatName = '',
    this.description = '',
    this.lastCompletedAt,
    this.nextDueAt,
  });

  final String id;
  final String clubId;
  final String title;
  final int intervalDays;
  final String? boatId;
  final String boatName;
  final String description;
  final DateTime? lastCompletedAt;
  final DateTime? nextDueAt;
}

abstract interface class MaintenanceRepository {
  Stream<List<MaintenanceRequest>> watchRequests(String clubId);
  Future<String> saveRequest(MaintenanceRequest request);
  Future<void> deleteRequest(String requestId);
  Stream<List<MaintenanceComment>> watchComments(String requestId);
  Future<void> addComment(
    String clubId,
    String requestId,
    String text, {
    required String authorName,
    String? photoPath,
  });

  Stream<List<ScheduledMaintenance>> watchSchedule(String clubId);
  Future<String> saveScheduled(ScheduledMaintenance item);
  Future<void> deleteScheduled(String id);
}
