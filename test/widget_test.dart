import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fcmtest/local_notification_service.dart';
import 'package:fcmtest/main.dart';
import 'package:fcmtest/notification_data.dart';
import 'package:fcmtest/notification_history.dart';

void main() {
  testWidgets('receives, stores, and displays a foreground notification', (
    WidgetTester tester,
  ) async {
    final client = FakeFcmClient();
    final presenter = FakeNotificationPresenter();
    final history = FakeNotificationHistory();
    await tester.pumpWidget(
      MyApp(client: client, presenter: presenter, history: history),
    );
    await tester.pumpAndSettle();

    expect(find.text('FCM Test Console'), findsOneWidget);
    expect(find.text('test-fid'), findsOneWidget);
    expect(find.text('No messages received yet.'), findsOneWidget);

    final notification = createNotification();
    client.messages.add(notification);
    await tester.pumpAndSettle();

    expect(find.text('Test title'), findsOneWidget);
    expect(find.text('Test body'), findsOneWidget);
    expect(presenter.notifications, [notification]);
    expect(history.notifications, [notification]);

    await tester.pumpWidget(const SizedBox.shrink());
    await client.dispose();
    await presenter.dispose();
  });

  testWidgets('mark-read action opens inbox and updates the message', (
    WidgetTester tester,
  ) async {
    final client = FakeFcmClient();
    final presenter = FakeNotificationPresenter();
    final history = FakeNotificationHistory();
    await tester.pumpWidget(
      MyApp(client: client, presenter: presenter, history: history),
    );
    await tester.pumpAndSettle();

    final notification = createNotification();
    presenter.actions.add(
      NotificationActionIntent(
        notification: notification,
        target: DemoActionTarget.markRead,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Inbox'), findsWidgets);
    expect(find.text('Read'), findsOneWidget);
    expect(history.notifications.single.isRead, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await client.dispose();
    await presenter.dispose();
  });
}

FcmNotificationData createNotification() {
  return FcmNotificationData(
    id: 'demo-id',
    title: 'Test title',
    body: 'Test body',
    type: 'text',
    receivedAt: DateTime.utc(2025),
  );
}

class FakeNotificationPresenter implements DemoNotificationPresenter {
  final StreamController<NotificationActionIntent> actions =
      StreamController<NotificationActionIntent>.broadcast();
  final List<FcmNotificationData> notifications = [];

  @override
  Stream<NotificationActionIntent> get actionIntents => actions.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> show(FcmNotificationData notification) async {
    notifications.add(notification);
  }

  @override
  NotificationActionIntent? takeInitialIntent() => null;

  Future<void> dispose() => actions.close();
}

class FakeNotificationHistory implements NotificationHistory {
  final List<FcmNotificationData> notifications = [];

  @override
  Future<List<FcmNotificationData>> load() async =>
      List.unmodifiable(notifications);

  @override
  Future<void> save(FcmNotificationData notification) async {
    notifications.removeWhere((item) => item.id == notification.id);
    notifications.insert(0, notification);
  }

  @override
  Future<void> markRead(String notificationId) async {
    final index = notifications.indexWhere((item) => item.id == notificationId);
    if (index >= 0) {
      notifications[index] = notifications[index].copyWith(isRead: true);
    }
  }
}

class FakeFcmClient implements FcmClient {
  final StreamController<String> registrations =
      StreamController<String>.broadcast();
  final StreamController<FcmNotificationData> messages =
      StreamController<FcmNotificationData>.broadcast();
  final StreamController<FcmNotificationData> notificationTaps =
      StreamController<FcmNotificationData>.broadcast();

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> register() async {
    registrations.add('test-fid');
  }

  @override
  Stream<String> get onRegistered => registrations.stream;

  @override
  Stream<FcmNotificationData> get onMessage => messages.stream;

  @override
  Stream<FcmNotificationData> get onNotificationTap => notificationTaps.stream;

  @override
  Future<FcmNotificationData?> getInitialMessage() async => null;

  Future<void> dispose() async {
    await registrations.close();
    await messages.close();
    await notificationTaps.close();
  }
}
