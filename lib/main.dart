import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'local_notification_service.dart';
import 'notification_data.dart';
import 'notification_history.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  final notification = FcmNotificationData.fromRemoteMessage(message);
  await SharedPreferencesNotificationHistory().save(notification);

  final presenter = LocalNotificationService();
  await presenter.initialize();
  await presenter.show(notification);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  final presenter = LocalNotificationService();
  await presenter.initialize();
  runApp(
    MyApp(presenter: presenter, initialIntent: presenter.takeInitialIntent()),
  );
}

abstract interface class FcmClient {
  Future<bool> requestPermission();
  Future<void> register();
  Stream<String> get onRegistered;
  Stream<FcmNotificationData> get onMessage;
  Stream<FcmNotificationData> get onNotificationTap;
  Future<FcmNotificationData?> getInitialMessage();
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
  Stream<FcmNotificationData> get onMessage =>
      FirebaseMessaging.onMessage.map(FcmNotificationData.fromRemoteMessage);

  @override
  Stream<FcmNotificationData> get onNotificationTap => FirebaseMessaging
      .onMessageOpenedApp
      .map(FcmNotificationData.fromRemoteMessage);

  @override
  Future<FcmNotificationData?> getInitialMessage() async {
    final message = await _messaging.getInitialMessage();
    return message == null
        ? null
        : FcmNotificationData.fromRemoteMessage(message);
  }
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    this.client,
    this.presenter,
    this.history,
    this.initialIntent,
  });

  final FcmClient? client;
  final DemoNotificationPresenter? presenter;
  final NotificationHistory? history;
  final NotificationActionIntent? initialIntent;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FCM Test',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: FcmHomePage(
        client: client ?? FirebaseFcmClient(),
        presenter: presenter ?? LocalNotificationService(),
        history: history ?? SharedPreferencesNotificationHistory(),
        initialIntent: initialIntent,
      ),
    );
  }
}

class FcmHomePage extends StatefulWidget {
  const FcmHomePage({
    super.key,
    required this.client,
    required this.presenter,
    required this.history,
    this.initialIntent,
  });

  final FcmClient client;
  final DemoNotificationPresenter presenter;
  final NotificationHistory history;
  final NotificationActionIntent? initialIntent;

  @override
  State<FcmHomePage> createState() => _FcmHomePageState();
}

class _FcmHomePageState extends State<FcmHomePage> {
  String? _fid;
  FcmNotificationData? _latestMessage;
  FcmNotificationData? _selectedNotification;
  List<FcmNotificationData> _notifications = const [];
  bool? _notificationsAllowed;
  bool _isLoading = true;
  String? _error;
  int _selectedTab = 0;
  late final StreamSubscription<String> _registrationSubscription;
  late final StreamSubscription<FcmNotificationData> _messageSubscription;
  late final StreamSubscription<FcmNotificationData>
  _notificationTapSubscription;
  late final StreamSubscription<NotificationActionIntent> _actionSubscription;

  @override
  void initState() {
    super.initState();
    _registrationSubscription = widget.client.onRegistered.listen(
      _updateFid,
      onError: _handleError,
    );
    _messageSubscription = widget.client.onMessage.listen(
      _receiveMessage,
      onError: _handleError,
    );
    _notificationTapSubscription = widget.client.onNotificationTap.listen(
      (notification) => unawaited(
        _applyIntent(
          NotificationActionIntent(
            notification: notification,
            target: DemoActionTarget.details,
          ),
        ),
      ),
      onError: _handleError,
    );
    _actionSubscription = widget.presenter.actionIntents.listen(
      (intent) => unawaited(_applyIntent(intent)),
      onError: _handleError,
    );
    unawaited(_loadFcmState());
    unawaited(_refreshHistory());

    final initialIntent = widget.initialIntent;
    if (initialIntent != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_applyIntent(initialIntent));
      });
    }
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
        if (initialMessage != null) {
          _latestMessage = initialMessage;
        }
      });
    } catch (error) {
      _handleError(error);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _updateFid(String fid) {
    if (!mounted) return;
    setState(() => _fid = fid);
  }

  void _receiveMessage(FcmNotificationData notification) {
    if (!mounted) return;
    setState(() {
      _latestMessage = notification;
      _selectedNotification = notification;
    });
    unawaited(_saveAndShow(notification));
  }

  Future<void> _saveAndShow(FcmNotificationData notification) async {
    try {
      await widget.history.save(notification);
      await _refreshHistory();
    } catch (error) {
      _handleError(error);
    }

    try {
      await widget.presenter.show(notification);
    } catch (error) {
      _handleError(error);
    }
  }

  Future<void> _applyIntent(NotificationActionIntent intent) async {
    final notification = intent.notification;
    try {
      await widget.history.save(notification);
      if (intent.target == DemoActionTarget.markRead) {
        await widget.history.markRead(notification.id);
      }
      final history = await widget.history.load();
      if (!mounted) return;

      setState(() {
        _notifications = history;
        _latestMessage = notification;
        _selectedNotification = intent.target == DemoActionTarget.markRead
            ? notification.copyWith(isRead: true)
            : notification;
        _selectedTab = switch (intent.target) {
          DemoActionTarget.home => 0,
          DemoActionTarget.inbox || DemoActionTarget.markRead => 1,
          DemoActionTarget.details => 2,
        };
      });
    } catch (error) {
      _handleError(error);
    }
  }

  Future<void> _refreshHistory() async {
    try {
      final notifications = await widget.history.load();
      if (mounted) setState(() => _notifications = notifications);
    } catch (error) {
      _handleError(error);
    }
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

  void _openDetails(FcmNotificationData notification) {
    setState(() {
      _selectedNotification = notification;
      _selectedTab = 2;
    });
  }

  @override
  void dispose() {
    unawaited(_registrationSubscription.cancel());
    unawaited(_messageSubscription.cancel());
    unawaited(_notificationTapSubscription.cancel());
    unawaited(_actionSubscription.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['FCM Test Console', 'Inbox', 'Message details'];
    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_selectedTab]),
        actions: [
          if (_selectedTab == 0)
            IconButton(
              tooltip: 'Refresh registration',
              onPressed: _isLoading ? null : _loadFcmState,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: IndexedStack(
        index: _selectedTab,
        children: [
          _buildHome(context),
          _buildInbox(context),
          _buildDetails(context),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) {
          setState(() => _selectedTab = index);
          if (index == 1) unawaited(_refreshHistory());
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.notifications_active_outlined),
            label: 'Console',
          ),
          NavigationDestination(
            icon: Icon(Icons.inbox_outlined),
            label: 'Inbox',
          ),
          NavigationDestination(
            icon: Icon(Icons.article_outlined),
            label: 'Details',
          ),
        ],
      ),
    );
  }

  Widget _buildHome(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final latest = _latestMessage;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('FCM installation ID (FID)', style: textTheme.titleLarge),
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
                    'Notifications are not permitted. Visible notifications '
                    'may be blocked until permission is granted.',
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
                if (latest == null)
                  const Text('No messages received yet.')
                else ...[
                  Text(latest.title, style: textTheme.titleMedium),
                  if (latest.body.isNotEmpty) Text(latest.body),
                  TextButton(
                    onPressed: () => _openDetails(latest),
                    child: const Text('View details'),
                  ),
                ],
              ],
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text(
            'Send text or image notifications with up to three demo action '
            'buttons through the Render API. Keep the API key on a trusted '
            'machine; never add it to this app.',
          ),
        ),
      ],
    );
  }

  Widget _buildInbox(BuildContext context) {
    if (_notifications.isEmpty) {
      return const Center(child: Text('No notifications saved yet.'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: _notifications.length,
      itemBuilder: (context, index) {
        final notification = _notifications[index];
        return Card(
          child: ListTile(
            title: Text(notification.title),
            subtitle: Text(
              notification.body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            leading: Icon(
              notification.isRead
                  ? Icons.drafts_outlined
                  : Icons.mark_email_unread,
            ),
            trailing: Text(notification.isRead ? 'Read' : 'New'),
            onTap: () => _openDetails(notification),
          ),
        );
      },
    );
  }

  Widget _buildDetails(BuildContext context) {
    final notification = _selectedNotification;
    if (notification == null) {
      return const Center(child: Text('Select a message to see its details.'));
    }
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(notification.title, style: textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(notification.body),
                const SizedBox(height: 12),
                Text('Type: ${notification.type}'),
                Text('Received: ${notification.receivedAt.toLocal()}'),
                Text('Status: ${notification.isRead ? 'Read' : 'Unread'}'),
                if (notification.imageUrl != null) ...[
                  const SizedBox(height: 16),
                  Image.network(
                    notification.imageUrl!,
                    errorBuilder: (context, error, stackTrace) =>
                        const Text('Could not load the notification image.'),
                  ),
                ],
                if (notification.actions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Notification actions', style: textTheme.titleMedium),
                  for (final action in notification.actions)
                    Text('${action.label} - ${action.target.wireValue}'),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
