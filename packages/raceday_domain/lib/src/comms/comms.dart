import 'package:meta/meta.dart';

enum BroadcastTarget {
  everyone('everyone'),
  skippersOnly('skippers_only'),
  onshore('onshore');

  const BroadcastTarget(this.wire);
  final String wire;
  static BroadcastTarget fromWire(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => everyone);
}

/// RC message to the fleet. [type] is free-form ('course_selection',
/// 'postponement', 'general_recall', ...).
@immutable
class FleetBroadcast {
  const FleetBroadcast({
    required this.id,
    required this.clubId,
    required this.message,
    this.eventId,
    this.sentBy,
    this.sentByName = '',
    this.type = 'general',
    this.target = BroadcastTarget.everyone,
    this.requiresAck = false,
    this.deliveryCount = 0,
    this.ackCount = 0,
    this.sentAt,
    this.isDemo = false,
  });

  final String id;
  final String clubId;
  final String message;
  final String? eventId;
  final String? sentBy;
  final String sentByName;
  final String type;
  final BroadcastTarget target;
  final bool requiresAck;
  final int deliveryCount;
  final int ackCount;
  final DateTime? sentAt;
  final bool isDemo;
}

@immutable
class FleetNotification {
  const FleetNotification({
    required this.id,
    required this.clubId,
    required this.type,
    this.eventId,
    this.boatId,
    this.sailNumber,
    this.boatName,
    this.userId,
    this.message = '',
    this.readAt,
    this.createdAt,
  });

  final String id;
  final String clubId;
  final String type;
  final String? eventId;
  final String? boatId;
  final String? sailNumber;
  final String? boatName;
  final String? userId;
  final String message;
  final DateTime? readAt;
  final DateTime? createdAt;
}

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.boatId,
    required this.text,
    this.authorId,
    this.authorName = '',
    this.createdAt,
  });

  final String id;
  final String boatId;
  final String text;
  final String? authorId;
  final String authorName;
  final DateTime? createdAt;
}

abstract interface class BroadcastRepository {
  Stream<List<FleetBroadcast>> watchBroadcasts(
    String clubId, {
    String? eventId,
    int limit = 50,
  });
  Future<String> sendBroadcast(FleetBroadcast broadcast);
  Future<void> deleteBroadcast(String broadcastId);
  Future<void> acknowledge(String clubId, String broadcastId);
  Stream<Set<String>> watchMyAcks(String clubId);

  Stream<List<FleetNotification>> watchNotifications(
    String clubId, {
    String? eventId,
  });
  Future<String> addNotification(FleetNotification notification);
  Future<void> markNotificationRead(String notificationId);
}

abstract interface class ChatRepository {
  Stream<List<ChatMessage>> watchBoatChat(String boatId, {int limit = 100});
  Future<void> send(
    String clubId,
    String boatId,
    String text, {
    required String authorName,
  });
  Future<void> delete(String messageId);
}
