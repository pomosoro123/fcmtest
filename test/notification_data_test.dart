import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fcmtest/notification_data.dart';

void main() {
  test('parses string-valued FCM data and round-trips the action payload', () {
    final message = RemoteMessage(
      messageId: 'message-id',
      data: {
        'id': 'demo-id',
        'type': 'image',
        'title': 'Demo image',
        'body': 'Message body',
        'sentAt': '2025-01-02T03:04:05.000Z',
        'imageUrl': 'https://example.com/image.jpg',
        'actions': jsonEncode([
          {'id': 'read', 'label': 'Mark read', 'target': 'mark_read'},
        ]),
      },
    );

    final notification = FcmNotificationData.fromRemoteMessage(message);
    final restored = FcmNotificationData.fromJson(notification.toJson());

    expect(restored.id, 'demo-id');
    expect(restored.type, 'image');
    expect(restored.imageUrl, 'https://example.com/image.jpg');
    expect(restored.actions.single.target, DemoActionTarget.markRead);
    expect(restored.actions.single.label, 'Mark read');
  });

  test('rejects action targets outside the demo allowlist', () {
    expect(
      () => FcmNotificationData.fromMap({
        'id': 'demo-id',
        'title': 'Demo',
        'body': 'Message body',
        'receivedAt': '2025-01-02T03:04:05.000Z',
        'actions': [
          {'id': 'unsafe', 'label': 'Run', 'target': 'arbitrary'},
        ],
      }),
      throwsFormatException,
    );
  });
}
