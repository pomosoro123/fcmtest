import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

enum DemoActionTarget {
  home,
  inbox,
  details,
  markRead;

  static DemoActionTarget parse(String value) {
    return switch (value) {
      'home' => home,
      'inbox' => inbox,
      'details' => details,
      'mark_read' => markRead,
      _ => throw FormatException('Unsupported notification action target'),
    };
  }

  String get wireValue => switch (this) {
    home => 'home',
    inbox => 'inbox',
    details => 'details',
    markRead => 'mark_read',
  };
}

class DemoNotificationAction {
  const DemoNotificationAction({
    required this.id,
    required this.label,
    required this.target,
  });

  final String id;
  final String label;
  final DemoActionTarget target;

  factory DemoNotificationAction.fromMap(Map<String, dynamic> map) {
    return DemoNotificationAction(
      id: map['id'] as String,
      label: map['label'] as String,
      target: DemoActionTarget.parse(map['target'] as String),
    );
  }

  Map<String, Object> toMap() => {
    'id': id,
    'label': label,
    'target': target.wireValue,
  };
}

class FcmNotificationData {
  const FcmNotificationData({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.receivedAt,
    this.imageUrl,
    this.actions = const [],
    this.isRead = false,
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final DateTime receivedAt;
  final String? imageUrl;
  final List<DemoNotificationAction> actions;
  final bool isRead;

  factory FcmNotificationData.fromRemoteMessage(RemoteMessage message) {
    final data = message.data;
    final actionsJson = data['actions'];

    return FcmNotificationData(
      id:
          data['id']?.toString() ??
          message.messageId ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title:
          message.notification?.title ??
          data['title']?.toString() ??
          'FCM message',
      body: message.notification?.body ?? data['body']?.toString() ?? '',
      type: data['type']?.toString() ?? 'text',
      receivedAt:
          DateTime.tryParse(data['sentAt']?.toString() ?? '') ?? DateTime.now(),
      imageUrl: data['imageUrl']?.toString(),
      actions: _decodeActions(actionsJson),
    );
  }

  factory FcmNotificationData.fromJson(String json) {
    return FcmNotificationData.fromMap(
      jsonDecode(json) as Map<String, dynamic>,
    );
  }

  factory FcmNotificationData.fromMap(Map<String, dynamic> map) {
    return FcmNotificationData(
      id: map['id'] as String,
      title: map['title'] as String,
      body: map['body'] as String,
      type: map['type'] as String? ?? 'text',
      receivedAt: DateTime.parse(map['receivedAt'] as String),
      imageUrl: map['imageUrl'] as String?,
      actions: _decodeActions(map['actions']),
      isRead: map['isRead'] as bool? ?? false,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'body': body,
    'type': type,
    'receivedAt': receivedAt.toIso8601String(),
    'imageUrl': imageUrl,
    'actions': actions.map((action) => action.toMap()).toList(),
    'isRead': isRead,
  };

  String toJson() => jsonEncode(toMap());

  FcmNotificationData copyWith({bool? isRead}) {
    return FcmNotificationData(
      id: id,
      title: title,
      body: body,
      type: type,
      receivedAt: receivedAt,
      imageUrl: imageUrl,
      actions: actions,
      isRead: isRead ?? this.isRead,
    );
  }

  static List<DemoNotificationAction> _decodeActions(Object? value) {
    if (value == null) return const [];
    final decoded = value is String ? jsonDecode(value) : value;
    if (decoded is! List) {
      throw const FormatException('Notification actions must be a list');
    }
    return decoded
        .map(
          (action) => DemoNotificationAction.fromMap(
            Map<String, dynamic>.from(action as Map),
          ),
        )
        .toList(growable: false);
  }
}

class NotificationActionIntent {
  const NotificationActionIntent({
    required this.notification,
    required this.target,
  });

  final FcmNotificationData notification;
  final DemoActionTarget target;

  factory NotificationActionIntent.fromResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null) {
      throw const FormatException('Notification action has no payload');
    }

    final notification = FcmNotificationData.fromJson(payload);
    final actionId = response.actionId;
    final action = actionId == null
        ? null
        : notification.actions
              .where((candidate) => candidate.id == actionId)
              .firstOrNull;

    return NotificationActionIntent(
      notification: notification,
      target: action?.target ?? DemoActionTarget.details,
    );
  }
}
