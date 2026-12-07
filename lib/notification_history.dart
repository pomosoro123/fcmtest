import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'notification_data.dart';

abstract interface class NotificationHistory {
  Future<List<FcmNotificationData>> load();
  Future<void> save(FcmNotificationData notification);
  Future<void> markRead(String notificationId);
}

class SharedPreferencesNotificationHistory implements NotificationHistory {
  static const _storageKey = 'fcm_notification_history';
  static const _maxHistory = 50;

  @override
  Future<List<FcmNotificationData>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final value = preferences.getString(_storageKey);
    if (value == null) return const [];

    final decoded = jsonDecode(value);
    if (decoded is! List) {
      throw const FormatException('Stored notification history is invalid');
    }
    return decoded
        .map(
          (item) => FcmNotificationData.fromMap(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> save(FcmNotificationData notification) async {
    final notifications = await load();
    final updated = [
      notification,
      ...notifications.where((item) => item.id != notification.id),
    ].take(_maxHistory);
    await _write(updated);
  }

  @override
  Future<void> markRead(String notificationId) async {
    final notifications = await load();
    await _write(
      notifications.map(
        (notification) => notification.id == notificationId
            ? notification.copyWith(isRead: true)
            : notification,
      ),
    );
  }

  Future<void> _write(Iterable<FcmNotificationData> notifications) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      _storageKey,
      jsonEncode(notifications.map((item) => item.toMap()).toList()),
    );
    if (!saved) {
      throw StateError('Could not save notification history');
    }
  }
}
