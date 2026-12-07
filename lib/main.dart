import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  runApp(const MyApp());
}

class FcmMessage {
  const FcmMessage({required this.title, required this.body});

  final String title;
  final String body;
}

abstract interface class FcmClient {
  Future<bool> requestPermission();
  Future<void> register();
  Stream<String> get onRegistered;
  Stream<FcmMessage> get onMessage;
  Stream<FcmMessage> get onNotificationTap;
  Future<FcmMessage?> getInitialMessage();
}

class FirebaseFcmClient implements FcmClient {
  FirebaseFcmClient([FirebaseMessaging? messaging])
    : _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<void> register() => _messaging.register();

  @override
  Stream<String> get onRegistered => _messaging.onRegistered;

  @override
  Stream<FcmMessage> get onMessage =>
      FirebaseMessaging.onMessage.map(_toFcmMessage);

  @override
  Stream<FcmMessage> get onNotificationTap =>
      FirebaseMessaging.onMessageOpenedApp.map(_toFcmMessage);

  @override
  Future<FcmMessage?> getInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null ? null : _toFcmMessage(message);
  }

  FcmMessage _toFcmMessage(RemoteMessage message) {
    return FcmMessage(
      title:
          message.notification?.title ??
          message.data['title']?.toString() ??
          'FCM message',
      body:
          message.notification?.body ?? message.data['body']?.toString() ?? '',
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.client});

  final FcmClient? client;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FCM Test',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: FcmHomePage(client: client ?? FirebaseFcmClient()),
    );
  }
}

class FcmHomePage extends StatefulWidget {
  const FcmHomePage({super.key, required this.client});

  final FcmClient client;

  @override
  State<FcmHomePage> createState() => _FcmHomePageState();
}

class _FcmHomePageState extends State<FcmHomePage> {
  String? _fid;
  FcmMessage? _latestMessage;
  bool? _notificationsAllowed;
  bool _isLoading = true;
  String? _error;
  late final StreamSubscription<String> _registrationSubscription;
  late final StreamSubscription<FcmMessage> _messageSubscription;
  late final StreamSubscription<FcmMessage> _notificationTapSubscription;

  @override
  void initState() {
    super.initState();
    _registrationSubscription = widget.client.onRegistered.listen(
      _updateFid,
      onError: _handleError,
    );
    _messageSubscription = widget.client.onMessage.listen(
      _showMessage,
      onError: _handleError,
    );
    _notificationTapSubscription = widget.client.onNotificationTap.listen(
      _showMessage,
      onError: _handleError,
    );
    unawaited(_loadFcmState());
  }

  Future<void> _loadFcmState() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final notificationsAllowed = await widget.client.requestPermission();
      await widget.client.register();
      final initialMessage = await widget.client.getInitialMessage();

      if (!mounted) return;
      setState(() {
        _notificationsAllowed = notificationsAllowed;
        _latestMessage = initialMessage ?? _latestMessage;
      });
    } catch (error) {
      _handleError(error);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _updateFid(String fid) {
    if (!mounted) return;
    setState(() => _fid = fid);
  }

  void _showMessage(FcmMessage message) {
    if (!mounted) return;
    setState(() => _latestMessage = message);
  }

  void _handleError(Object error) {
    if (!mounted) return;
    setState(() => _error = error.toString());
  }

  Future<void> _copyFid() async {
    final fid = _fid;
    if (fid == null) return;

    await Clipboard.setData(ClipboardData(text: fid));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('FCM FID copied')));
  }

  @override
  void dispose() {
    unawaited(_registrationSubscription.cancel());
    unawaited(_messageSubscription.cancel());
    unawaited(_notificationTapSubscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('FCM Test Console'),
        actions: [
          IconButton(
            tooltip: 'Refresh registration',
            onPressed: _isLoading ? null : _loadFcmState,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FCM installation ID (FID)',
                    style: textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isLoading
                        ? 'Requesting permission and registering...'
                        : _fid ?? 'Waiting for an FID. Try refreshing.',
                  ),
                  if (_fid != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _copyFid,
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy FID'),
                    ),
                  ],
                  if (_notificationsAllowed == false) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Notifications are not permitted. You can still copy '
                      'the token, but visible notifications may be blocked.',
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'FCM error: $_error',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Latest message', style: textTheme.titleLarge),
                  const SizedBox(height: 8),
                  if (_latestMessage == null)
                    const Text('No messages received yet.')
                  else ...[
                    Text(_latestMessage!.title, style: textTheme.titleMedium),
                    if (_latestMessage!.body.isNotEmpty)
                      Text(_latestMessage!.body),
                  ],
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Send a test notification to this token using the Render API. '
              'Keep the API key on a trusted machine; never add it to this app.',
            ),
          ),
        ],
      ),
    );
  }
}
