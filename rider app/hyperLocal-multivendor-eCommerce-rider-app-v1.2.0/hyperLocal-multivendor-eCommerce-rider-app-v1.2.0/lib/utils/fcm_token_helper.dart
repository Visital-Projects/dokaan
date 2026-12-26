import 'dart:developer';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FCMTokenHelper {
  static final FCMTokenHelper _instance = FCMTokenHelper._internal();

  factory FCMTokenHelper() => _instance;

  FCMTokenHelper._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  static const String _fcmTokenKey = 'fcm_token';
  static const String _apnsTokenKey = 'apns_token';

  /// Retrieve FCM token from Firebase and cache it
  Future<String?> getFCMToken() async {
    try {
      log('🔑 Retrieving FCM Token...');

      // Try to get cached token first
      final prefs = await SharedPreferences.getInstance();
      String? cachedToken = prefs.getString(_fcmTokenKey);

      if (cachedToken != null && cachedToken.isNotEmpty) {
        log('📦 Using cached FCM token: ${cachedToken.substring(0, 20)}...');
        return cachedToken;
      }

      // Request new token if no cache
      String? token = await _firebaseMessaging.getToken();

      if (token != null && token.isNotEmpty) {
        await prefs.setString(_fcmTokenKey, token);
        log('✅ FCM token retrieved and cached: ${token.substring(0, 20)}...');
        return token;
      } else {
        log('❌ FCM token is null or empty');
        return null;
      }
    } catch (e) {
      log('❌ Error retrieving FCM token: $e');
      return null;
    }
  }

  /// Retrieve APNS token (iOS only)
  Future<String?> getAPNSToken() async {
    if (!Platform.isIOS) {
      log('ℹ️ APNS token retrieval skipped (not iOS)');
      return null;
    }

    try {
      log('🍎 Retrieving APNS Token...');

      String? apnsToken = await _firebaseMessaging.getAPNSToken();
      int retryCount = 0;
      const maxRetries = 10;

      while (apnsToken == null && retryCount < maxRetries) {
        log(
          '🍎 Waiting for APNS token... attempt ${retryCount + 1}/$maxRetries',
        );
        await Future.delayed(const Duration(seconds: 2));
        apnsToken = await _firebaseMessaging.getAPNSToken();
        retryCount++;
      }

      if (apnsToken != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_apnsTokenKey, apnsToken);
        log('✅ APNS token retrieved: ${apnsToken.substring(0, 20)}...');
        return apnsToken;
      } else {
        log(
          '⚠️ APNS token failed after retries (might be null on some simulators)',
        );
        return null;
      }
    } catch (e) {
      log('❌ Error retrieving APNS token: $e');
      return null;
    }
  }

  /// Setup token refresh listener
  void setupTokenRefreshListener() {
    _firebaseMessaging.onTokenRefresh.listen((String newToken) {
      log('🔄 FCM Token refreshed: ${newToken.substring(0, 20)}...');
      _saveFCMTokenToPrefs(newToken);
    });
  }

  /// Save FCM token to SharedPreferences
  Future<void> _saveFCMTokenToPrefs(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_fcmTokenKey, token);
      log('💾 FCM token saved to cache');
    } catch (e) {
      log('❌ Error saving FCM token: $e');
    }
  }

  /// Retrieve all stored tokens (for debugging)
  Future<Map<String, String?>> getAllStoredTokens() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return {
        'fcm_token': prefs.getString(_fcmTokenKey),
        'apns_token': prefs.getString(_apnsTokenKey),
      };
    } catch (e) {
      log('❌ Error retrieving stored tokens: $e');
      return {};
    }
  }

  /// Clear all stored tokens
  Future<void> clearAllTokens() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_fcmTokenKey);
      await prefs.remove(_apnsTokenKey);
      log('🗑️ All tokens cleared');
    } catch (e) {
      log('❌ Error clearing tokens: $e');
    }
  }
}
