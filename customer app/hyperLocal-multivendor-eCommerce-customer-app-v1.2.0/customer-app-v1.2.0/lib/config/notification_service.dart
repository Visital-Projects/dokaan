import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:hyper_local/bloc/settings_bloc/settings_bloc.dart';
import 'package:hyper_local/firebase_options.dart';
import 'package:hyper_local/router/app_routes.dart';
import 'package:permission_handler/permission_handler.dart';

import '../screens/notification_page/bloc/notification_bloc.dart';
import 'api_routes.dart';
import 'fcm_token_helper.dart';
import 'global.dart';
import 'global_keys.dart';
import 'helper.dart';

const String _broadcastChannelId = 'dokaan_broadcast_channel';
const String _broadcastChannelName = 'Dokaan Broadcast Notifications';
const String _broadcastChannelDescription =
    'Important Dokaan updates and broadcast notifications';

const AndroidNotificationChannel _broadcastChannel = AndroidNotificationChannel(
  _broadcastChannelId,
  _broadcastChannelName,
  description: _broadcastChannelDescription,
  importance: Importance.high,
  playSound: true,
  enableVibration: true,
  showBadge: true,
);

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
  }

  log('FCM_BACKGROUND_MESSAGE => ${message.messageId ?? 'no_message_id'}');
  final parsed = _parseIncomingPayload(message);
  log('FCM_NOTIFICATION_TITLE => ${parsed.title}');
  log('FCM_NOTIFICATION_BODY => ${parsed.body}');
  log('FCM_NOTIFICATION_DATA => ${jsonEncode(parsed.data)}');

  // In background/terminated, let OS render notification payload to avoid duplicates.
  if (message.notification != null) {
    return;
  }

  final flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
  await _initializeLocalNotifications(
    plugin: flutterLocalNotificationsPlugin,
    createChannel: true,
  );

  final payloadJson = jsonEncode(parsed.data);
  if (!NotificationService._markAndCheckNotificationId(message, parsed.data)) {
    return;
  }
  final int id = NotificationService._notificationId(message, parsed.data);

  await flutterLocalNotificationsPlugin.show(
    id,
    parsed.title,
    parsed.body,
    _highPriorityNotificationDetails(),
    payload: payloadJson,
  );
  log('LOCAL_NOTIFICATION_SHOWN => id=$id source=background');
}

class NotificationService {
  NotificationService({this.context});

  final BuildContext? context;
  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();
  final FCMTokenHelper _fcmTokenHelper = FCMTokenHelper();

  static bool _initialized = false;
  static String? _lastOpenedMessageId;

  static final Set<String> _shownMessageCache = <String>{};

  Future<void> initFirebaseMessaging(BuildContext context) async {
    if (_initialized) {
      return;
    }

    await _requestNotificationPermissions();

    await _initializeLocalNotifications(
      plugin: _flutterLocalNotificationsPlugin,
      createChannel: true,
      onTap: (payload) {
        if (payload == null || payload.isEmpty) {
          return;
        }

        try {
          final Map<String, dynamic> data =
              Map<String, dynamic>.from(jsonDecode(payload) as Map);
          log('NOTIFICATION_TAP => local_notification_payload');
          handleNotificationNavigation(data);
          _triggerInAppNotificationRefresh();
        } catch (e) {
          log('NOTIFICATION_TAP => payload_parse_error: $e');
        }
      },
    );

    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    await _setupInitialTokenState();
    _listenForTokenRefresh();

    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      final parsed = _parseIncomingPayload(message);
      log('FCM_FOREGROUND_MESSAGE => ${message.messageId ?? 'no_message_id'}');
      log('FCM_NOTIFICATION_TITLE => ${parsed.title}');
      log('FCM_NOTIFICATION_BODY => ${parsed.body}');
      log('FCM_NOTIFICATION_DATA => ${jsonEncode(parsed.data)}');

      // Foreground messages must be shown manually to appear as heads-up/shade.
      if (!_markAndCheckNotificationId(message, parsed.data)) {
        return;
      }

      final id = _notificationId(message, parsed.data);
      await _flutterLocalNotificationsPlugin.show(
        id,
        parsed.title,
        parsed.body,
        _highPriorityNotificationDetails(),
        payload: jsonEncode(parsed.data),
      );

      log('LOCAL_NOTIFICATION_SHOWN => id=$id source=foreground');
      _triggerInAppNotificationRefresh();
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      if (_isDuplicateTap(message.messageId)) {
        return;
      }

      final parsed = _parseIncomingPayload(message);
      log('NOTIFICATION_TAP => onMessageOpenedApp');
      handleNotificationNavigation(parsed.data);
      _triggerInAppNotificationRefresh();
    });

    final RemoteMessage? initialMessage =
        await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null && !_isDuplicateTap(initialMessage.messageId)) {
      final parsed = _parseIncomingPayload(initialMessage);
      log('NOTIFICATION_TAP => getInitialMessage');
      handleNotificationNavigation(parsed.data);
      _triggerInAppNotificationRefresh();
    }

    _initialized = true;
  }

  Future<void> _requestNotificationPermissions() async {
    if (Platform.isAndroid) {
      final status = await Permission.notification.request();
      log('NOTIFICATION_PERMISSION_STATUS => ${status.name}');
    }

    final NotificationSettings settings =
        await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      announcement: false,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
    );

    log('NOTIFICATION_PERMISSION_STATUS => ${settings.authorizationStatus.name}');
  }

  Future<void> _setupInitialTokenState() async {
    final String? token = await _fcmTokenHelper.getFCMToken();
    if (token != null && token.isNotEmpty) {
      log('FCM_TOKEN => ${token.substring(0, 20)}...');
      await _bestEffortUploadToken(token);
    }

    if (Platform.isIOS) {
      await _fcmTokenHelper.getAPNSToken();
    }
  }

  void _listenForTokenRefresh() {
    _firebaseMessaging.onTokenRefresh.listen((String newToken) async {
      log('FCM_TOKEN => refresh ${newToken.substring(0, 20)}...');
      await _bestEffortUploadToken(newToken);
    });
  }

  Future<void> _bestEffortUploadToken(String token) async {
    if (Global.userData == null || (Global.token?.isEmpty ?? true)) {
      log('FCM_TOKEN_UPLOAD => skipped_user_not_authenticated');
      return;
    }

    try {
      // Existing API contract already accepts fcm_token in auth flows.
      // Use profile update endpoint as best-effort authenticated token sync.
      final response = await AppHelpers.apiBaseHelper.postAPICall(
        ApiRoutes.updateUserProfileApi,
        {
          'fcm_token': token,
          'device_type': Platform.isAndroid ? 'android' : 'ios',
          'app_type': 'customer',
        },
      );

      log('FCM_TOKEN_UPLOAD_RESPONSE => ${response.statusCode}');
    } catch (e) {
      log('FCM_TOKEN_UPLOAD => failed: $e');
    }
  }

  static void handleNotificationNavigation(Map<String, dynamic> data) {
    final navigatorContext = GlobalKeys.navigatorKey.currentContext;

    if (navigatorContext == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        handleNotificationNavigation(data);
      });
      return;
    }

    final String type = (data['type'] ?? '').toString();
    final String? orderSlug = data['order_slug']?.toString();
    final String? route = data['route']?.toString();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final router = GoRouter.of(navigatorContext);

      if (route != null && route.isNotEmpty) {
        router.push(route);
        return;
      }

      if (type == 'order' ||
          type == 'delivery' ||
          type == 'new_order' ||
          type == 'order_update') {
        if (orderSlug != null && orderSlug.isNotEmpty) {
          router.push(
            AppRoutes.deliveryTracking,
            extra: {'order-slug': orderSlug},
          );
          return;
        }
      }

      if (type == 'delivered') {
        if (orderSlug != null && orderSlug.isNotEmpty) {
          router.push(
            AppRoutes.orderDetail,
            extra: {'order-slug': orderSlug},
          );
          return;
        }
      }

      if (type == 'wallet_transaction') {
        router.push(AppRoutes.transactions);
        return;
      }

      // Default to app notification center for broadcast/unknown payloads.
      router.push(AppRoutes.notifications);
    });
  }

  static bool _isDuplicateTap(String? messageId) {
    if (messageId == null || messageId.isEmpty) {
      return false;
    }

    if (_lastOpenedMessageId == messageId) {
      return true;
    }

    _lastOpenedMessageId = messageId;
    return false;
  }

  static void _triggerInAppNotificationRefresh() {
    final context = GlobalKeys.navigatorKey.currentContext;
    if (context == null) {
      return;
    }

    try {
      context.read<NotificationBloc>().add(FetchNotifications());
      context.read<SettingsBloc>().add(FetchSettingsData(context: context));
      log('IN_APP_NOTIFICATION_REFRESH => triggered');
    } catch (_) {
      // Ignore when providers are not mounted yet.
    }
  }

  static int _notificationId(RemoteMessage message, Map<String, dynamic> data) {
    final String? rawId = data['notification_id']?.toString() ??
        data['broadcast_id']?.toString() ??
        message.messageId;

    if (rawId != null && rawId.isNotEmpty) {
      return rawId.hashCode.abs() % 2147483647;
    }

    return DateTime.now().millisecondsSinceEpoch % 2147483647;
  }

  static bool _markAndCheckNotificationId(
    RemoteMessage message,
    Map<String, dynamic> data,
  ) {
    final String? rawId = data['notification_id']?.toString() ??
        data['broadcast_id']?.toString() ??
        message.messageId;

    if (rawId == null || rawId.isEmpty) {
      return true;
    }

    if (_shownMessageCache.contains(rawId)) {
      return false;
    }

    _shownMessageCache.add(rawId);

    if (_shownMessageCache.length > 200) {
      _shownMessageCache.remove(_shownMessageCache.first);
    }

    return true;
  }
}

Future<void> _initializeLocalNotifications({
  required FlutterLocalNotificationsPlugin plugin,
  required bool createChannel,
  void Function(String? payload)? onTap,
}) async {
  const androidSettings =
      AndroidInitializationSettings('@drawable/notification');
  const iosSettings = DarwinInitializationSettings(
    requestAlertPermission: true,
    requestBadgePermission: true,
    requestSoundPermission: true,
  );

  const initSettings = InitializationSettings(
    android: androidSettings,
    iOS: iosSettings,
  );

  await plugin.initialize(
    initSettings,
    onDidReceiveNotificationResponse: onTap == null
        ? null
        : (NotificationResponse response) => onTap(response.payload),
  );

  if (createChannel) {
    final androidPlugin = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(_broadcastChannel);
  }
}

NotificationDetails _highPriorityNotificationDetails() {
  const androidDetails = AndroidNotificationDetails(
    _broadcastChannelId,
    _broadcastChannelName,
    channelDescription: _broadcastChannelDescription,
    importance: Importance.high,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
    ticker: 'Dokaan',
    icon: '@drawable/notification',
    sound: RawResourceAndroidNotificationSound('notification_sound'),
  );

  const iosDetails = DarwinNotificationDetails(
    presentAlert: true,
    presentBadge: true,
    presentSound: true,
  );

  return const NotificationDetails(
    android: androidDetails,
    iOS: iosDetails,
  );
}

_ParsedNotificationPayload _parseIncomingPayload(RemoteMessage message) {
  final data = Map<String, dynamic>.from(message.data);

  final String title = message.notification?.title?.trim().isNotEmpty == true
      ? message.notification!.title!.trim()
      : (data['title']?.toString().trim().isNotEmpty == true
          ? data['title'].toString().trim()
          : 'Dokaan');

  final String body = message.notification?.body?.trim().isNotEmpty == true
      ? message.notification!.body!.trim()
      : (data['body']?.toString().trim().isNotEmpty == true
          ? data['body'].toString().trim()
          : (data['message']?.toString().trim().isNotEmpty == true
              ? data['message'].toString().trim()
              : 'You have a new notification'));

  data.putIfAbsent('title', () => title);
  data.putIfAbsent('body', () => body);

  return _ParsedNotificationPayload(title: title, body: body, data: data);
}

class _ParsedNotificationPayload {
  _ParsedNotificationPayload({
    required this.title,
    required this.body,
    required this.data,
  });

  final String title;
  final String body;
  final Map<String, dynamic> data;
}

Future<String?> getFCMToken() async {
  try {
    if (Platform.isAndroid) {
      final status = await Permission.notification.request();
      log('NOTIFICATION_PERMISSION_STATUS => ${status.name}');
    }

    final NotificationSettings settings =
        await FirebaseMessaging.instance.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    log('NOTIFICATION_PERMISSION_STATUS => ${settings.authorizationStatus.name}');

    if (settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional) {
      final fcmTokenHelper = FCMTokenHelper();
      final fcmToken = await fcmTokenHelper.getFCMToken();

      if (Platform.isIOS) {
        await fcmTokenHelper.getAPNSToken();
      }

      if (fcmToken != null && fcmToken.isNotEmpty) {
        log('FCM_TOKEN => ${fcmToken.substring(0, 20)}...');
      }

      return fcmToken;
    }

    log('FCM_TOKEN => permission_denied');
    return null;
  } catch (e) {
    log('FCM_TOKEN => error: $e');
    return null;
  }
}
