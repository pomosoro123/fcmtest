import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fcmtest/main.dart';

void main() {
  testWidgets('shows the FCM installation ID and foreground messages', (
    WidgetTester tester,
  ) async {
    final client = FakeFcmClient();
    await tester.pumpWidget(MyApp(client: client));
    await tester.pumpAndSettle();

    expect(find.text('FCM Test Console'), findsOneWidget);
    expect(find.text('test-fid'), findsOneWidget);
    expect(find.text('No messages received yet.'), findsOneWidget);

    client.messages.add(
      const FcmMessage(title: 'Test title', body: 'Test body'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Test title'), findsOneWidget);
    expect(find.text('Test body'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await client.dispose();
  });
}

class FakeFcmClient implements FcmClient {
  final StreamController<String> registrations =
      StreamController<String>.broadcast();
  final StreamController<FcmMessage> messages =
      StreamController<FcmMessage>.broadcast();
  final StreamController<FcmMessage> notificationTaps =
      StreamController<FcmMessage>.broadcast();

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> register() async {
    registrations.add('test-fid');
  }

  @override
  Stream<String> get onRegistered => registrations.stream;

  @override
  Stream<FcmMessage> get onMessage => messages.stream;

  @override
  Stream<FcmMessage> get onNotificationTap => notificationTaps.stream;

  @override
  Future<FcmMessage?> getInitialMessage() async => null;

  Future<void> dispose() async {
    await registrations.close();
    await messages.close();
    await notificationTaps.close();
  }
}
