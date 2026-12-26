import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../models/order_models.dart';
import 'api_service.dart';
import 'ringing_engine.dart';

/// NotificationService handles high-priority lock-screen notifications and action buttons
/// ('View Order' & 'Silence Sound') using flutter_local_notifications.
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  bool _isInitialized = false;

  static const String sellerNewOrderChannelId = 'seller_new_order_ringtone_channel';
  static const String sellerNewOrderChannelName = 'Seller New Order Alerts';
  static const String orderAlertChannelId = 'dokaan_order_alerts_channel_v2';
  static const String orderAlertChannelName = 'Dokaan New Order Alerts';
  static const String orderAlertChannelDescription =
      'High-priority notifications with lock-screen visibility for new incoming store orders';

  static const String backgroundMonitorChannelId =
      'dokaan_background_monitor_channel';
  static const String backgroundMonitorChannelName = 'Order Monitoring Status';
  static const String backgroundMonitorChannelDescription =
      'Maintains background order synchronization and connectivity for sellers';

  static const MethodChannel _ringtoneChannel = MethodChannel(
    'com.dokaan.orders/ringtone_alert',
  );

  String? _lastKnownToken;
  bool _tokenRefreshBound = false;

  static String _maskToken(String token) {
    if (token.length <= 10) return '***';
    return '${token.substring(0, 6)}...${token.substring(token.length - 4)}';
  }

  static Future<void> startNativeRingtone(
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
      debugPrint('Native ringtone start skipped: $e');
    }
  }

  static Future<void> stopNativeRingtone(String orderId) async {
    if (!Platform.isAndroid || orderId.trim().isEmpty) return;
    try {
      await _ringtoneChannel.invokeMethod('stopOrderRingtone', {
        'order_id': orderId.trim(),
      });
    } catch (e) {
      debugPrint('Native ringtone stop skipped: $e');
    }
  }

  static Future<void> stopAllNativeRingtones() async {
    if (!Platform.isAndroid) return;
    try {
      await _ringtoneChannel.invokeMethod('stopAllRingtones');
    } catch (e) {
      debugPrint('Native stop all ringtones skipped: $e');
    }
  }

  static Future<bool> isNativeRinging() async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _ringtoneChannel.invokeMethod<bool>('isRinging');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Registers the current device FCM token with the authenticated seller session.
  Future<void> syncFcmTokenWithBackend() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.trim().isEmpty) return;
      _lastKnownToken = token.trim();
      await ApiService().registerFcmToken(
        _lastKnownToken!,
        deviceType: Platform.isIOS ? 'ios' : 'android',
      );
      debugPrint('✅ Seller FCM token synced (masked): ${_maskToken(_lastKnownToken!)}');
    } catch (e) {
      debugPrint('⚠️ Seller FCM token sync skipped: $e');
    }
  }

  /// Removes the current device FCM token from the authenticated seller session on logout.
  Future<void> removeFcmTokenFromBackend() async {
    try {
      final token = _lastKnownToken ?? await FirebaseMessaging.instance.getToken();
      if (token != null && token.trim().isNotEmpty) {
        await ApiService().removeFcmToken(token.trim());
        debugPrint('✅ Seller FCM token removed (masked): ${_maskToken(token.trim())}');
      }
      _lastKnownToken = null;
    } catch (e) {
      debugPrint('⚠️ Seller FCM token removal skipped: $e');
    }
  }

  NotificationService._internal();

  Future<void> initialize({Function(int orderId)? onSelectOrder}) async {
    if (_isInitialized) return;

    const androidSettings = AndroidInitializationSettings(
      '@drawable/ic_notification',
    );
    const initSettings = InitializationSettings(android: androidSettings);

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) async {
        final payload = response.payload;
        final actionId = response.actionId;

        debugPrint(
          '🔔 Notification response: action=$actionId, payload=$payload',
        );

        final payloadParts = payload?.split('|') ?? const <String>[];
        if (actionId == 'silence_sound') {
          final orderId = payloadParts.isNotEmpty ? payloadParts.first : '';
          if (orderId.isNotEmpty) {
            await stopNativeRingtone(orderId);
          }
          final itemId = payloadParts.length > 1
              ? int.tryParse(payloadParts.last)
              : null;
          if (itemId != null) {
            await RingingEngine().silenceItemById(itemId);
          }
        } else if (payload != null && payload.isNotEmpty) {
          final orderId = int.tryParse(payloadParts.first);
          if (orderId != null && onSelectOrder != null) {
            onSelectOrder(orderId);
          }
        }
      },
    );

    // Create high-importance Android Notification Channel
    const androidChannel = AndroidNotificationChannel(
      orderAlertChannelId,
      orderAlertChannelName,
      description: orderAlertChannelDescription,
      importance: Importance.max,
      playSound:
          false, // Audio is driven continuously by RingingEngine to prevent double-audio
      enableVibration: true,
      showBadge: true,
    );

    const monitorChannel = AndroidNotificationChannel(
      backgroundMonitorChannelId,
      backgroundMonitorChannelName,
      description: backgroundMonitorChannelDescription,
      importance: Importance.low,
      playSound: false,
      enableVibration: false,
      showBadge: false,
    );

    const sellerNativeChannel = AndroidNotificationChannel(
      sellerNewOrderChannelId,
      sellerNewOrderChannelName,
      description: 'High-priority alerts for incoming seller orders.',
      importance: Importance.max,
      playSound: false, // Driven natively by RingtoneAlertManager to avoid overlapping audio
      enableVibration: true,
      showBadge: true,
    );

    final androidImplementation = _notificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (androidImplementation != null) {
      await androidImplementation.createNotificationChannel(sellerNativeChannel);
      await androidImplementation.createNotificationChannel(androidChannel);
      await androidImplementation.createNotificationChannel(monitorChannel);
      await androidImplementation.requestNotificationsPermission();
    }

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      if (!_tokenRefreshBound) {
        _tokenRefreshBound = true;
        messaging.onTokenRefresh.listen((newToken) async {
          if (newToken.trim().isEmpty) return;
          _lastKnownToken = newToken.trim();
          debugPrint('🔄 Seller FCM token refreshed (masked): ${_maskToken(_lastKnownToken!)}');
          try {
            await ApiService().registerFcmToken(
              _lastKnownToken!,
              deviceType: Platform.isIOS ? 'ios' : 'android',
            );
          } catch (e) {
            debugPrint('⚠️ Refreshed seller FCM token sync skipped: $e');
          }
        });
      }
      FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
        debugPrint('📩 Foreground FCM message: ${message.messageId}');
        final type = message.data['type']?.toString().toLowerCase() ?? '';
        final orderIdStr = message.data['order_id']?.toString().trim() ?? '';

        if (type == 'seller_order_offer_cancelled' && orderIdStr.isNotEmpty) {
          await stopNativeRingtone(orderIdStr);
          final parsed = int.tryParse(orderIdStr);
          if (parsed != null && parsed > 0) {
            await _notificationsPlugin.cancel(200000 + parsed);
          }
          return;
        }

        if (type == 'seller_new_order' && orderIdStr.isNotEmpty) {
          final maxSec =
              int.tryParse(message.data['max_ring_seconds']?.toString() ?? '') ??
              60;
          await startNativeRingtone(orderIdStr, maxRingSeconds: maxSec);
          return;
        }

        final orderItemId = int.tryParse(
          message.data['order_item_id']?.toString() ?? '',
        );
        final storeId = int.tryParse(
          message.data['store_id']?.toString() ?? '',
        );
        if (orderItemId != null) {
          final key = 'store${storeId ?? 0}_item$orderItemId';
          RingingEngine().triggerAlertForItems([key], durationSeconds: 60);
        }
      });
    } catch (e) {
      debugPrint('⚠️ FCM listener setup skipped/failed: $e');
    }

    _isInitialized = true;
  }

  /// Show high-priority lock-screen notification for incoming order
  Future<void> showOrderAlertNotification({
    required SellerOrderItemModel item,
    required String storeName,
  }) async {
    final orderId = item.orderId ?? item.sellerOrderId;
    final formattedAmount = item.formattedSubtotal.isNotEmpty
        ? item.formattedSubtotal
        : '₹${item.subtotal.toStringAsFixed(2)}';

    final androidDetails = AndroidNotificationDetails(
      orderAlertChannelId,
      orderAlertChannelName,
      channelDescription: orderAlertChannelDescription,
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public, // Visible on Lock-Screen
      fullScreenIntent: true,
      color: const Color(0xFF1B5E20), // AppTheme.primaryGreen
      ongoing: false,
      autoCancel: true,
      playSound: false, // RingingEngine loops custom AAC without double audio
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 500, 250, 500]),
      styleInformation: BigTextStyleInformation(
        'Store: $storeName\n'
        'Amount: $formattedAmount\n'
        'Item: ${item.productTitle} (Qty: ${item.quantity})\n'
        'Status: Action Required (Ringing)',
        contentTitle: '🚨 New Order Received (#$orderId)',
        summaryText: storeName,
      ),
      actions: const [
        AndroidNotificationAction(
          'view_order',
          'View Order',
          showsUserInterface: true,
        ),
        AndroidNotificationAction(
          'silence_sound',
          'Silence Sound',
          showsUserInterface: false,
          cancelNotification: false,
        ),
      ],
    );

    final notificationDetails = NotificationDetails(android: androidDetails);

    await _notificationsPlugin.show(
      item.orderItemId,
      '🚨 New Order Received (#$orderId)',
      '$storeName: $formattedAmount - ${item.productTitle}',
      notificationDetails,
      payload: '${item.orderId ?? item.sellerOrderId}|${item.orderItemId}',
    );
  }

  /// Cancel specific order notification when resolved
  Future<void> cancelOrderNotification(int orderItemId) async {
    await _notificationsPlugin.cancel(orderItemId);
  }

  /// Cancel all active notifications
  Future<void> cancelAllNotifications() async {
    try {
      await _notificationsPlugin.cancelAll();
    } catch (e) {
      debugPrint('Notice cancelling all notifications: $e');
    }
  }
}
