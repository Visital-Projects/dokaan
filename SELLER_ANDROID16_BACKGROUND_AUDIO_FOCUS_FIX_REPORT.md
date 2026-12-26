# SELLER APP — ANDROID 16 BACKGROUND AUDIO FOCUS FIX REPORT

**Date:** 2026-12-24  
**App:** `com.dokaan.orderapp.dokaan_order_app` (`Dokaan Orders`)  
**Target SDK:** `36` (Android 16)  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)

---

## 1. Confirmed Root Cause

On **Android 15+ / 16 (API 35/36)**, apps targeting `targetSdk = 36` **cannot acquire audio focus (`requestAudioFocus()`) from a background `FirebaseMessagingService`** unless the app is either in the foreground UI or running an active **`mediaPlayback` foreground service**.

- **Before (`Order #999002`, direct `MediaPlayer` in `DokaanMessagingService`):**  
  `SELLER_AUDIO_FOCUS_RESULT orderId=999002 result=0` (`AUDIOFOCUS_REQUEST_FAILED`) → OS silenced background playback.
- **After (`Order #999003`, promoted `SellerRingtoneForegroundService` with `mediaPlayback`):**  
  **`SELLER_AUDIO_FOCUS_RESULT orderId=999003 result=1` (`AUDIOFOCUS_REQUEST_GRANTED`)** ✅

---

## 2. Files Modified & Added (Seller App Only)

1. [AndroidManifest.xml](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/AndroidManifest.xml)
   - Added `<uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK"/>`
   - Registered non-exported `<service android:name=".SellerRingtoneForegroundService" android:exported="false" android:foregroundServiceType="mediaPlayback" />`
2. [SellerRingtoneForegroundService.kt](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/SellerRingtoneForegroundService.kt) *(new)*
   - Promotes to foreground (`ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK`) **before** calling `RingtoneAlertManager.startOrderAlert()`.
   - Handles `ACTION_START`, `ACTION_STOP`, `ACTION_STOP_ALL`, and catches `ForegroundServiceStartNotAllowedException` / `SecurityException` safely.
   - Detaches notification cleanly on timeout (`STOP_FOREGROUND_DETACH`) and removes on cancellation (`STOP_FOREGROUND_REMOVE`).
3. [DokaanMessagingService.kt](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/DokaanMessagingService.kt)
   - Logs `SELLER_FCM_PRIORITY`, starts `SellerRingtoneForegroundService` via `ContextCompat.startForegroundService()` with fallback to direct notification post if denied, and sends `ACTION_STOP` on `seller_order_offer_cancelled`.
4. [RingtoneAlertManager.kt](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/RingtoneAlertManager.kt)
   - Added `onAlertFinished` callback to stop `SellerRingtoneForegroundService` cleanly on stop/timeout, plus `SELLER_AUDIO_ROUTE` logging.

---

## 3. Build, Install & Permissions

- **Build:** `flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8090/api` → **`√ Built` (`46.6s`, `189,508,289` bytes)**
- **Install:** `adb -s 0025565BN000479 install -r` → **`Success`**
- **Permission confirmed:** `android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK: granted=true`
- **ADB Reverse:** `UsbFfs tcp:8090 tcp:8090` active

---

## 4. Audio Focus Before vs After (`logcat`)

| Metric | Before (`#999002`, no FGS) | After (`#999003`, `mediaPlayback` FGS) |
|---|---|---|
| `SELLER_FCM_PRIORITY` | (not logged) | `priority=1 originalPriority=1` (HIGH) |
| `SELLER_FGS_STARTED` | N/A | **`id=1199003 type=mediaPlayback`** |
| **`SELLER_AUDIO_FOCUS_RESULT`** | **`0` (`AUDIOFOCUS_REQUEST_FAILED`)** | **`1` (`AUDIOFOCUS_REQUEST_GRANTED`)** |
| `SELLER_MEDIAPLAYER_PREPARED` | `durationMs=2786 looping=true` | `durationMs=2786 looping=true` |
| `SELLER_RINGTONE_STARTED` | `isPlaying=true` | `isPlaying=true` |

Exact `logcat` output for Order `#999003`:
```text
12-24 12:34:57.798 10115 10165 I SellerMessagingService: SELLER_FCM_RECEIVED orderId=999003 maxRing=15s
12-24 12:34:57.799 10115 10165 I SellerMessagingService: SELLER_FCM_PRIORITY orderId=999003 priority=1 originalPriority=1
12-24 12:34:57.799 10115 10165 I SellerMessagingService: SELLER_FGS_START_REQUESTED orderId=999003
12-24 12:34:57.829 10115 10115 I SellerRingtoneFGS:      SELLER_FGS_STARTED id=1199003 orderId=999003 type=mediaPlayback
12-24 12:34:57.832 10115 10115 I SellerRingtoneManager:  SELLER_RINGTONE_REQUESTED orderId=999003 maxRing=15s
12-24 12:34:57.842 10115 10115 I SellerRingtoneManager:  SELLER_AUDIO_FOCUS_RESULT orderId=999003 result=1
12-24 12:34:58.127 10115 10115 I SellerRingtoneManager:  SELLER_MEDIAPLAYER_PREPARED orderId=999003 durationMs=2786 looping=true
12-24 12:34:58.130 10115 10115 I SellerRingtoneManager:  SELLER_AUDIO_ROUTE orderId=999003 route=default
12-24 12:34:58.130 10115 10115 I SellerRingtoneManager:  SELLER_RINGTONE_STARTED orderId=999003 timeout=15s isPlaying=true
```

---

## 5. Preserved Systems

- Rider App, Customer App, backend, Firebase project, `docker-compose.local-fcm.yml` allowlist, Rush Delivery pricing, Delivery OTP, and payment calculations were **not** modified.

---

## 6. Final Verdict

**PARTIAL PASS — `AUDIOFOCUS_REQUEST_GRANTED (result=1)` Confirmed via `SellerRingtoneForegroundService` (`mediaPlayback`).**  
Awaiting your physical confirmation that Order `#999003` was **audibly heard** on `0025565BN000479`, followed by coordinated background, lock-screen, recent-apps, and fresh COD order checks.
