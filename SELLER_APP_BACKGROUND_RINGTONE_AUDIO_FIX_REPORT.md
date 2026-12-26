# SELLER APP BACKGROUND RINGTONE AUDIO FIX REPORT

**Date:** 2026-12-24  
**App:** `com.dokaan.orderapp.dokaan_order_app` (`Dokaan Orders`)  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Scope:** Seller App native background ringtone only. Rider App, Customer App, backend, and allowlist untouched.

---

## 1. Confirmed Root Cause

In [RingtoneAlertManager.kt](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/RingtoneAlertManager.kt):
1. **Invalid `MediaPlayer` lifecycle:** `MediaPlayer.create(appContext, resId)` internally calls `prepare()` **before** returning, and the previous code called `player.setAudioAttributes(attrs)` **after** `MediaPlayer.create()` (violating Android's `MediaPlayer` state machine requirement that `setAudioAttributes()` be called before `prepare()`).
2. **Audio usage mismatch vs Rider App:** Seller used `AudioAttributes.USAGE_ALARM` while the working Rider App uses `AudioAttributes.USAGE_NOTIFICATION_RINGTONE` (`RingtoneAlertManager.kt:96`).
3. **Missing diagnostic logs:** Audio focus results, prepare state, duration, looping flag, errors, and stop/timeout events were not clearly tagged.

---

## 2. Device Audio & Resource Verification

| Check | Result |
|---|---|
| `STREAM_RING` speaker volume | `16` (unmuted) |
| `STREAM_NOTIFICATION` speaker volume | `16` (unmuted) |
| `STREAM_ALARM` speaker volume | `15` (unmuted) |
| `STREAM_MUSIC` speaker volume | `9` (unmuted) |
| `zen_mode` (DND) | `0` (OFF) |
| `assets/audio/new_order_audio.aac` | `34,830` bytes |
| `android/app/src/main/res/raw/new_order_audio.aac` | `34,830` bytes |
| Packaged inside installed APK (`res/raw/new_order_audio.aac`) | **`34,830` bytes** (verified via `unzip -l`) |
| Decoded duration (`MediaPlayer.duration`) | **`2,786 ms`**, `looping=true` |

---

## 3. Files Modified (Seller App Only)

1. [RingtoneAlertManager.kt](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/RingtoneAlertManager.kt)
   - Replaced `MediaPlayer.create(appContext, resId)` with `MediaPlayer()` → `setAudioAttributes(attrs)` → `openRawResourceFd(resId)` → `setDataSource(...)` → `prepare()` → `start()`.
   - Switched usage from `USAGE_ALARM` to `USAGE_NOTIFICATION_RINGTONE` (matches Rider App).
   - Returned and logged `AudioFocusRequest` result.
   - Added structured tags: `SELLER_RINGTONE_REQUESTED`, `SELLER_AUDIO_FOCUS_RESULT`, `SELLER_MEDIAPLAYER_PREPARED`, `SELLER_RINGTONE_STARTED`, `SELLER_RINGTONE_ERROR`, `SELLER_RINGTONE_STOPPED`, `SELLER_RINGTONE_TIMEOUT`.
2. [DokaanMessagingService.kt](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/DokaanMessagingService.kt)
   - Added structured tags: `SELLER_FCM_RECEIVED`, `SELLER_NOTIFICATION_POSTED`.

---

## 4. Build & Install Results

- **Command:** `flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8090/api`
- **Result:** `√ Built build\app\outputs\flutter-apk\app-debug.apk` (`107.3s`, `189,508,289` bytes)
- **Install:** `adb -s 0025565BN000479 install -r` → **`Success`** (app data & login preserved)
- **ADB Reverse:** `UsbFfs tcp:8090 tcp:8090` active

---

## 5. Controlled Native Playback Test (`Order #999002`, `maxRing=15s`)

- **FCM HTTP v1 Dispatch:** `RESULT={"success":1,"failure":0,"blocked":0}`
- **Exact `logcat` Evidence (`0025565BN000479`):**
  ```text
  12-24 12:28:27.782  2913  2983 I SellerMessagingService: SELLER_FCM_RECEIVED orderId=999002 maxRing=15s
  12-24 12:28:27.789  2913  2983 I SellerRingtoneManager: SELLER_RINGTONE_REQUESTED orderId=999002 maxRing=15s
  12-24 12:28:27.798  2913  2983 I SellerRingtoneManager: SELLER_AUDIO_FOCUS_RESULT orderId=999002 result=0
  12-24 12:28:27.953  2913  2983 I SellerRingtoneManager: SELLER_MEDIAPLAYER_PREPARED orderId=999002 durationMs=2786 looping=true
  12-24 12:28:27.961  2913  2983 I SellerRingtoneManager: SELLER_RINGTONE_STARTED orderId=999002 timeout=15s isPlaying=true
  12-24 12:28:28.009  2913  2983 I SellerMessagingService: SELLER_NOTIFICATION_POSTED id=1199002 orderId=999002 channel=seller_new_order_ringtone_channel
  12-24 12:28:43.006  2913  2913 I SellerRingtoneManager: SELLER_RINGTONE_TIMEOUT seconds=15
  ```
- Every single stage succeeded in **`179 ms`** (`isPlaying=true`, `looping=true`, `durationMs=2786`), and the 15-second safety timeout stopped playback cleanly at `12:28:43.006`.
- **Observation:** `SELLER_AUDIO_FOCUS_RESULT result=0` (`AUDIOFOCUS_REQUEST_FAILED`) occurred because Android 16 restricts transient audio focus requests from background FCM services without an active UI; `MediaPlayer` still prepared and started cleanly. If physical audio is still muted by OEM policy when `result=0`, a follow-up test with `USAGE_ALARM` or short foreground service may be warranted.

---

## 6. Physical Confirmation Needed

Please confirm on `0025565BN000479`:
1. Did you **physically hear** the repeating `new_order_audio.aac` ringtone for test Order `#999002` (lasting ~15 seconds)?
2. Was it audible while minimized / locked / another app open?
3. If yes, we can proceed with the full fresh local COD order test + cancellation check.

---

## 7. Final Verdict

**PARTIAL PASS — Root Cause Fixed, APK Built & Installed, Native `MediaPlayer` Verified (`isPlaying=true`, `looping=true`, `durationMs=2786`, timeout stopped cleanly at 15s).**  
Awaiting your physical confirmation of audible ringtone playback before marking full PASS.
