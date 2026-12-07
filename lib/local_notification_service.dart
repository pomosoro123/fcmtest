import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;

import 'notification_data.dart';

abstract interface class DemoNotificationPresenter {
  Stream<NotificationActionIntent> get actionIntents;
  Future<void> initialize();
  Future<void> show(FcmNotificationData notification);
  NotificationActionIntent? takeInitialIntent();
}

class LocalNotificationService implements DemoNotificationPresenter {
  LocalNotificationService({
    FlutterLocalNotificationsPlugin? plugin,
    http.Client? httpClient,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _httpClient = httpClient ?? http.Client();

  static const _channelId = 'fcm_messages';
  static const _channelName = 'FCM messages';
  static const _channelDescription = 'Messages received from Firebase';
  static const _maxImageBytes = 5 * 1024 * 1024;
  static const _channel = AndroidNotificationChannel(
    _channelId,
    _channelName,
    description: _channelDescription,
    importance: Importance.high,
  );

  final FlutterLocalNotificationsPlugin _plugin;
  final http.Client _httpClient;
  final StreamController<NotificationActionIntent> _actionController =
      StreamController<NotificationActionIntent>.broadcast();
  NotificationActionIntent? _initialIntent;

  @override
  Stream<NotificationActionIntent> get actionIntents =>
      _actionController.stream;

  @override
  Future<void> initialize() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;

    await _plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _handleResponse,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);

    final launchDetails = await _plugin.getNotificationAppLaunchDetails();
    final response = launchDetails?.notificationResponse;
    if (launchDetails?.didNotificationLaunchApp == true && response != null) {
      _initialIntent = NotificationActionIntent.fromResponse(response);
    }
  }

  @override
  Future<void> show(FcmNotificationData notification) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;

    Uint8List? imageBytes;
    if (notification.imageUrl != null) {
      try {
        imageBytes = await _downloadImage(notification.imageUrl!);
      } catch (error) {
        debugPrint('Could not load notification image: $error');
      }
    }

    final actions = notification.actions
        .map(
          (action) => AndroidNotificationAction(
            action.id,
            action.label,
            showsUserInterface: true,
            cancelNotification: true,
          ),
        )
        .toList(growable: false);
    final androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
      actions: actions,
      styleInformation: imageBytes == null
          ? null
          : BigPictureStyleInformation(
              ByteArrayAndroidBitmap(imageBytes),
              contentTitle: notification.title,
              summaryText: notification.body,
            ),
    );

    await _plugin.show(
      notification.id.hashCode & 0x7fffffff,
      notification.title,
      notification.body,
      NotificationDetails(android: androidDetails),
      payload: notification.toJson(),
    );
  }

  @override
  NotificationActionIntent? takeInitialIntent() {
    final intent = _initialIntent;
    _initialIntent = null;
    return intent;
  }

  Future<Uint8List> _downloadImage(String imageUrl) async {
    final uri = Uri.parse(imageUrl);
    if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) {
      throw const FormatException('Notification images must use HTTPS');
    }

    final request = http.Request('GET', uri);
    final response = await _httpClient
        .send(request)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('Image request failed with ${response.statusCode}');
    }
    final contentType = response.headers['content-type']?.split(';').first;
    if (contentType == null || !contentType.startsWith('image/')) {
      throw const FormatException('Notification URL did not return an image');
    }
    final length = response.contentLength;
    if (length != null && length > _maxImageBytes) {
      throw const FormatException('Notification image exceeds 5 MB');
    }

    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 10),
    )) {
      if (bytes.length + chunk.length > _maxImageBytes) {
        throw const FormatException('Notification image exceeds 5 MB');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }

  void _handleResponse(NotificationResponse response) {
    try {
      _actionController.add(NotificationActionIntent.fromResponse(response));
    } catch (error) {
      debugPrint('Could not handle notification action: $error');
      _actionController.addError(error);
    }
  }
}

class HttpException implements Exception {
  const HttpException(this.message);

  final String message;

  @override
  String toString() => message;
}
