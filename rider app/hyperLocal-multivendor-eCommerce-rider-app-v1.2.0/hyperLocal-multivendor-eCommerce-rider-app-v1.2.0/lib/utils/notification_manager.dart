import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:hyper_local/router/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fcm_token_helper.dart';

class NotificationManager {
  static final NotificationManager _instance = NotificationManager._internal();
  factory NotificationManager() => _instance;
  NotificationManager._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final FCMTokenHelper _fcmTokenHelper = FCMTokenHelper();

  static const String defaultChannelId = 'high_importance_channel';
  static const String newOrderChannelId = 'new_order_ringtone_channel';
  static const String newOrderChannelName = 'New Order Alerts';
  static const String newOrderSoundName = 'new_order_ringtone';
  static const String smallIconName = 'ic_notification';
  static const String largeIconName = 'ic_notification_large';
  static const MethodChannel _ringtoneChannel = MethodChannel(
    'com.dokaan.rider/ringtone_alert',
  );

  final Set<String> _seenMessageIds = <String>{};
  final Set<String> _resolvedOrderIds = <String>{};
  final StreamController<String> _orderOfferChangedController =
      StreamController<String>.broadcast();
  bool _initialized = false;

  /// Emits order IDs whenever an offer arrives, is accepted, or is cancelled.
  Stream<String> get orderOfferChanged => _orderOfferChangedController.stream;

  static Future<void> startOrderRingtone(
    String orderId, {
    int maxRingSeconds = 60,
  }) async {
    if (!Platform.isAndroid || orderId.trim().isEmpty) return;
    try {
      await _ringtoneChannel.invokeMethod('startOrderRingtone', {
        'order_id': orderId.trim(),
        'max_ring_seconds': maxRingSeconds,
      });
    } catch (e) {
      log('⚠️ Ringtone start skipped (platform channel unavailable): $e');
    }
  }

  static Future<void> stopOrderRingtone(String orderId) async {
    if (!Platform.isAndroid || orderId.trim().isEmpty) return;
    try {
      await _ringtoneChannel.invokeMethod('stopOrderRingtone', {
        'order_id': orderId.trim(),
      });
    } catch (e) {
      log('⚠️ Ringtone stop skipped: $e');
    }
  }

  static Future<void> stopAllRingtones() async {
    if (!Platform.isAndroid) return;
    try {
      await _ringtoneChannel.invokeMethod('stopAllRingtones');
    } catch (e) {
      log('⚠️ Stop all ringtones skipped: $e');
    }
  }

  static bool isNewOrderAlert(Map<String, dynamic> data) {
    final type = data['type']?.toString().toLowerCase() ?? '';
    return type == 'order_ready_for_pickup' || type == 'new_order_offer';
  }

  static int notificationIdForOrder(Map<String, dynamic> data, int fallback) {
    final rawOrderId = data['order_id']?.toString();
    if (rawOrderId != null && rawOrderId.isNotEmpty) {
      final parsed = int.tryParse(rawOrderId);
      if (parsed != null && parsed > 0) {
        return 100000 + parsed;
      }
    }
    return fallback;
  }

  Future<void> initialize() async {
    if (_initialized) {
      log('⚠️ NotificationManager already initialized');
      return;
    }

    try {
      log('🔔 Initializing NotificationManager...');

      // Request permission
      await requestPermission();

      // Initialize local notifications
      await _initializeLocalNotifications();

      // Setup message handlers
      _setupMessageHandlers();

      // Handle terminated state (initial message)
      RemoteMessage? initialMessage =
          await _firebaseMessaging.getInitialMessage();
      if (initialMessage != null) {
        log(
          '🚀 App launched from notification (terminated): ${initialMessage.messageId}',
        );
        // Small delay to ensure router is ready
        Future.delayed(const Duration(milliseconds: 500), () {
          _handleNotificationTap(initialMessage);
        });
      }

      // Get and save FCM token
      await _retrieveAndSaveFCMToken();

      _initialized = true;
      log('✅ NotificationManager initialization complete');
    } catch (e) {
      log('❌ NotificationManager initialization error: $e');
      rethrow;
    }
  }

  Future<void> requestPermission() async {
    try {
      log('📱 Requesting notification permission...');

      // Match working project sequence
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);

      if (Platform.isIOS) {
        await _firebaseMessaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      NotificationSettings settings = await _firebaseMessaging
          .requestPermission(
            alert: true,
            badge: true,
            sound: true,
            provisional: true,
          );

      log('📱 Permission status: ${settings.authorizationStatus}');
    } catch (e) {
      log('❌ Error requesting permission: $e');
    }
  }

  Future<void> _initializeLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@drawable/ic_notification',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    // Create notification channels for Android (immutable once created)
    if (Platform.isAndroid) {
      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      const defaultChannel = AndroidNotificationChannel(
        defaultChannelId,
        'High Importance Notifications',
        description: 'This channel is used for important notifications.',
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('notification'),
      );

      const newOrderChannel = AndroidNotificationChannel(
        newOrderChannelId,
        newOrderChannelName,
        description: 'High-priority alerts for new delivery orders.',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        sound: RawResourceAndroidNotificationSound(newOrderSoundName),
      );

      await androidPlugin?.createNotificationChannel(defaultChannel);
      await androidPlugin?.createNotificationChannel(newOrderChannel);
    }
  }

  void _setupMessageHandlers() {
    // Setup token refresh listener
    _fcmTokenHelper.setupTokenRefreshListener();

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      log('📨 Foreground message received: ${message.messageId}');
      final msgId = message.messageId;
      if (msgId != null && msgId.isNotEmpty) {
        if (!_seenMessageIds.add(msgId)) {
          log('Skipping duplicate foreground message: $msgId');
          return;
        }
        if (_seenMessageIds.length > 100) {
          _seenMessageIds.remove(_seenMessageIds.first);
        }
      }

      if (message.data['type']?.toString() == 'order_offer_cancelled') {
        cancelOrderAlert(message.data);
        return;
      }

      if (isNewOrderAlert(message.data)) {
        final orderId = message.data['order_id']?.toString() ?? '';
        if (orderId.isNotEmpty && _resolvedOrderIds.contains(orderId)) {
          log('Skipping delayed offer for resolved order=$orderId');
          return;
        }
        final maxSec =
            int.tryParse(message.data['max_ring_seconds']?.toString() ?? '') ??
            60;
        startOrderRingtone(orderId, maxRingSeconds: maxSec);
        _orderOfferChangedController.add(orderId);
      }

      _showLocalNotification(message);
    });

    // Handle notification taps when app is in background
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      log('📬 Notification tapped (background): ${message.messageId}');
      _handleNotificationTap(message);
    });

    // Handle background messages - now called in main.dart
    // FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  // Future<void> _retrieveAndSaveFCMToken() async {
  //   try {
  //     log('🔑 Retrieving FCM token...');
  //
  //     // For iOS, get APNS token first
  //     if (Platform.isIOS) {
  //       String? apnsToken = await _firebaseMessaging.getAPNSToken();
  //       log('🍎 APNS Token: $apnsToken');
  //
  //       if (apnsToken == null) {
  //         // Wait a bit and try again
  //         await Future.delayed(Duration(seconds: 3));
  //         apnsToken = await _firebaseMessaging.getAPNSToken();
  //         log('🍎 APNS Token (retry): $apnsToken');
  //       }
  //     }
  //
  //     // Get FCM token
  //     String? token = await _firebaseMessaging.getToken();
  //     log('🔑 FCM Token retrieved: $token');
  //
  //     if (token != null && token.isNotEmpty) {
  //       // Save to SharedPreferences
  //       final prefs = await SharedPreferences.getInstance();
  //       await prefs.setString('fcm_token', token);
  //       log('✅ FCM Token saved to SharedPreferences');
  //     } else {
  //       log('⚠️ FCM Token is null or empty');
  //     }
  //
  //     // Listen for token refresh
  //     _firebaseMessaging.onTokenRefresh.listen((newToken) {
  //       log('🔄 FCM Token refreshed: $newToken');
  //       _saveTokenToPrefs(newToken);
  //     });
  //   } catch (e) {
  //     log('❌ Error retrieving FCM token: $e');
  //   }
  // }

  Future<void> _retrieveAndSaveFCMToken() async {
    try {
      // Use centralized FCM token helper for token management
      await _fcmTokenHelper.getFCMToken();

      if (Platform.isIOS) {
        await _fcmTokenHelper.getAPNSToken();
      }

      log('✅ FCM tokens initialized');
    } catch (e) {
      log('❌ Error retrieving tokens: $e');
    }
  }

  Future<String?> getFCMToken() async {
    return await _fcmTokenHelper.getFCMToken();
  }

  Future<void> cancelOrderAlert(Map<String, dynamic> data) async {
    final orderId = data['order_id']?.toString() ?? '';
    await stopAndClearOrderAlert(orderId);
  }

  Future<void> stopAndClearOrderAlert(String orderId) async {
    final cleanId = orderId.trim();
    if (cleanId.isNotEmpty) {
      _resolvedOrderIds.add(cleanId);
      if (_resolvedOrderIds.length > 200) {
        _resolvedOrderIds.remove(_resolvedOrderIds.first);
      }
      await stopOrderRingtone(cleanId);
      final parsed = int.tryParse(cleanId);
      if (parsed != null && parsed > 0) {
        await _localNotifications.cancel(100000 + parsed);
        log('🔕 Cancelled order alert notification id=${100000 + parsed}');
      }
      _orderOfferChangedController.add(cleanId);
    }
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    final notification = message.notification;
    final isNewOrder = isNewOrderAlert(message.data);

    final String channelId = isNewOrder ? newOrderChannelId : defaultChannelId;
    final String channelName =
        isNewOrder ? newOrderChannelName : 'High Importance Notifications';
    final String channelDesc =
        isNewOrder
            ? 'High-priority alerts for new delivery orders.'
            : 'This channel is used for important notifications.';
    final String soundName = isNewOrder ? newOrderSoundName : 'notification';
    final int notificationId = notificationIdForOrder(
      message.data,
      notification?.hashCode ?? DateTime.now().millisecondsSinceEpoch % 100000,
    );

    final String? title =
        notification?.title ?? message.data['title']?.toString();
    final String? body =
        notification?.body ??
        message.data['message']?.toString() ??
        message.data['body']?.toString();

    if (title != null || body != null) {
      await _localNotifications.show(
        notificationId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: channelDesc,
            importance: Importance.max,
            priority: Priority.high,
            icon: smallIconName,
            largeIcon: const DrawableResourceAndroidBitmap(largeIconName),
            playSound: !isNewOrder,
            sound:
                isNewOrder
                    ? null
                    : RawResourceAndroidNotificationSound(soundName),
            tag:
                isNewOrder && message.data['order_id'] != null
                    ? 'order_${message.data['order_id']}'
                    : null,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            sound: isNewOrder ? '$soundName.mp3' : null,
          ),
        ),
        payload: jsonEncode(message.data),
      );
    }
  }

  void _onNotificationTapped(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) {
      return;
    }
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map) {
        final data = Map<String, dynamic>.from(decoded);
        final type = data['type']?.toString();
        if (type != null) {
          handleTypeRedirection(type, data);
        }
      }
    } catch (e) {
      log('❌ Failed to parse tapped notification payload: $e');
    }
  }

  void _handleNotificationTap(RemoteMessage message) {
    log('📬 Handling notification tap: ${message.data}');
    final type = message.data['type']?.toString();
    final metadata = message.data;

    if (type != null) {
      handleTypeRedirection(type, metadata);
    }
  }

  void handleTypeRedirection(String type, dynamic metadata) {
    log('🧭 Redirecting for type: $type');

    try {
      switch (type) {
        case 'wallet_transaction':
          MyAppRoute.router.push(AppRoutes.allEarnings);
          break;
        case 'withdrawal_request':
        case 'withdrawal_process':
          MyAppRoute.router.push(AppRoutes.withdrawalHistory);
          break;
        case 'settlement_process':
        case 'settlement_create':
          MyAppRoute.router.push(AppRoutes.earnings);
          break;
        case 'order_ready_for_pickup':
        case 'new_order_offer':
        case 'delivery':
          // Stop ringing when rider opens the offer
          final orderId = metadata?['order_id']?.toString() ?? '';
          if (orderId.isNotEmpty) {
            stopOrderRingtone(orderId);
          }
          // FeedPage available orders tab
          MyAppRoute.router.go('${AppRoutes.feed}?tab=0');
          break;
        case 'return_order_available':
        case 'return_order':
          // FeedPage return orders tab
          MyAppRoute.router.go('${AppRoutes.feed}?tab=2');
          break;
        case 'order_update':
          if (metadata != null && metadata['order_id'] != null) {
            MyAppRoute.router.push(
              AppRoutes.orderDetails,
              extra: {
                'orderId': int.parse(metadata['order_id'].toString()),
                'from': true,
              },
            );
          }
          break;
        default:
          log('⚠️ Unknown notification type: $type');
          // Default to notifications list if type is unknown but tapped
          MyAppRoute.router.push(AppRoutes.notifications);
      }
    } catch (e) {
      log('❌ Redirection error: $e');
    }
  }

  Future<void> deleteToken() async {
    try {
      await stopAllRingtones();
      _resolvedOrderIds.clear();
      await _firebaseMessaging.deleteToken();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('fcm_token');
      log('✅ FCM token deleted');
    } catch (e) {
      log('❌ Error deleting token: $e');
    }
  }
}

// Background message handler (must be top-level function)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  log('📨 Background message received: ${message.messageId}');
  log('Title: ${message.notification?.title}');
  log('Body: ${message.notification?.body}');
  log('Data: ${message.data}');

  // If no notification object exists, show a local notification using data payload
  if (message.notification == null && message.data.isNotEmpty) {
    try {
      final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
          FlutterLocalNotificationsPlugin();

      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@drawable/ic_notification');
      const DarwinInitializationSettings initializationSettingsIOS =
          DarwinInitializationSettings();
      const InitializationSettings initializationSettings =
          InitializationSettings(
            android: initializationSettingsAndroid,
            iOS: initializationSettingsIOS,
          );

      await flutterLocalNotificationsPlugin.initialize(initializationSettings);

      if (message.data['type']?.toString() == 'order_offer_cancelled') {
        final orderId = message.data['order_id']?.toString() ?? '';
        await NotificationManager.stopOrderRingtone(orderId);
        final cancelId = NotificationManager.notificationIdForOrder(
          message.data,
          -1,
        );
        if (cancelId > 0) {
          await flutterLocalNotificationsPlugin.cancel(cancelId);
        }
        return;
      }

      final isNewOrder = NotificationManager.isNewOrderAlert(message.data);
      if (isNewOrder) {
        final orderId = message.data['order_id']?.toString() ?? '';
        final maxSec =
            int.tryParse(message.data['max_ring_seconds']?.toString() ?? '') ??
            60;
        await NotificationManager.startOrderRingtone(
          orderId,
          maxRingSeconds: maxSec,
        );
      }
      final title =
          message.data['title']?.toString() ??
          (isNewOrder ? 'New Order Available!' : 'Notification');
      final body =
          message.data['message']?.toString() ??
          message.data['body']?.toString() ??
          '';

      final AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
            isNewOrder
                ? NotificationManager.newOrderChannelId
                : NotificationManager.defaultChannelId,
            isNewOrder
                ? NotificationManager.newOrderChannelName
                : 'High Importance Notifications',
            importance: Importance.max,
            priority: Priority.high,
            icon: NotificationManager.smallIconName,
            largeIcon: const DrawableResourceAndroidBitmap(
              NotificationManager.largeIconName,
            ),
            playSound: true,
            sound: RawResourceAndroidNotificationSound(
              isNewOrder
                  ? NotificationManager.newOrderSoundName
                  : 'notification',
            ),
            tag:
                isNewOrder && message.data['order_id'] != null
                    ? 'order_${message.data['order_id']}'
                    : null,
          );

      final DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBadge: true,
        sound: isNewOrder ? '${NotificationManager.newOrderSoundName}.mp3' : null,
      );

      final NotificationDetails notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      );

      final id = NotificationManager.notificationIdForOrder(
        message.data,
        DateTime.now().millisecondsSinceEpoch % 100000,
      );
      await flutterLocalNotificationsPlugin.show(
        id,
        title,
        body,
        notificationDetails,
        payload: jsonEncode(message.data),
      );
      log('Displayed background local notification');
    } catch (e) {
      log('Error displaying background notification: $e');
    }
  } else {
    log(
      'Background message contained notification object; skipping local display',
    );
  }
}
