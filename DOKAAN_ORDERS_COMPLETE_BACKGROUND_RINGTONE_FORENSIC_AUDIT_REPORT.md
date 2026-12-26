# DOKAAN ORDERS — COMPLETE BACKGROUND RINGTONE FORENSIC AUDIT REPORT

**Date:** 2026-12-24  
**Mode:** Strictly read-only forensic audit (**no source code, APKs, permissions, DB records, volumes, or settings modified**)  
**App:** `com.dokaan.orderapp.dokaan_order_app` (`Dokaan Orders`)  
**Device:** `0025565BN000479` (Nothing Phone `A001T`, Android 16 / API 36, `targetSdk=36`)

---

## 1. Executive Summary

The user observes:
- New order **notifications arrive**.
- **Background and lock-screen ringtones are NOT audible**.
- **Ringtone starts playing the instant the user opens the Seller App**.

**Root cause divergence confirmed by static forensic audit:**
1. **What plays when the app opens is NOT the native background ringtone resuming** — it is the **separate Flutter `RingingEngine`** triggered by `OrderProvider`'s 8-second HTTP polling timer (`order_provider.dart:251,397`), which plays via `audioplayers` using **`AndroidUsageType.alarm` (`USAGE_ALARM`)** (`ringing_engine.dart:83`).
2. **The native background `RingtoneAlertManager.kt` uses `AudioAttributes.USAGE_NOTIFICATION_RINGTONE`** (changed during the previous audio audit from `USAGE_ALARM`), which does **NOT** match the working Flutter `RingingEngine`.
3. **Why earlier fixes were insufficient:**
   - Fix 1 (Allowlist): Fixed **FCM delivery** (confirmed working — notifications now arrive).
   - Fix 2 (`MediaPlayer.create()` → `MediaPlayer()`): Fixed **MediaPlayer state machine** (`setAudioAttributes` before `prepare`), **but simultaneously switched `USAGE_ALARM` → `USAGE_NOTIFICATION_RINGTONE`**.
   - Fix 3 (`SellerRingtoneForegroundService`): Fixed **Android 16 audio focus** (`result=0` → `result=1` `AUDIOFOCUS_REQUEST_GRANTED`), **while keeping `USAGE_NOTIFICATION_RINGTONE`**.

---

## 2. Complete Relevant Component Inventory

| Component | Path | Role |
|---|---|---|
| `main.dart` | `lib/main.dart` | Initializes Firebase & `NotificationService`, registers `_firebaseMessagingBackgroundHandler` (`line 30`) |
| `notification_service.dart` | `lib/services/notification_service.dart` | Token sync, `MethodChannel('com.dokaan.orders/ringtone_alert')`, `onMessage` listener (`line 216`), notification channels |
| `ringing_engine.dart` | `lib/services/ringing_engine.dart` | Single Flutter `AudioPlayer` (`audioplayers`), **`AndroidUsageType.alarm`** (`line 83`), 60s deadlines |
| `order_provider.dart` | `lib/providers/order_provider.dart` | 8-second `Timer.periodic` polling (`line 251`), calls `triggerAlertForItems` (`line 397`) & `stopNativeRingtone` (`lines 449,526`) |
| `DokaanMessagingService.kt` | `android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/DokaanMessagingService.kt` | Native `FirebaseMessagingService`, routes `seller_new_order` → `SellerRingtoneForegroundService` |
| `SellerRingtoneForegroundService.kt` | `android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/SellerRingtoneForegroundService.kt` | Non-exported `mediaPlayback` foreground service |
| `RingtoneAlertManager.kt` | `android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/RingtoneAlertManager.kt` | Native `MediaPlayer` manager, currently **`USAGE_NOTIFICATION_RINGTONE`** |
| `MainActivity.kt` | `android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/MainActivity.kt` | `MethodChannel` bridge calling `RingtoneAlertManager` directly |
| `AndroidManifest.xml` | `android/app/src/main/AndroidManifest.xml` | Registers `DokaanMessagingService`, `SellerRingtoneForegroundService`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK` |

---

## 3. Previous Fixes & Why Each Was Insufficient

| Previous Fix | What It Fixed | Why Audio Was Still Silent |
|---|---|---|
| Local FCM Allowlist (`docker-compose.local-fcm.yml`) | Blocked `seller_new_order` & cancel pushes | Unblocked delivery; did not touch audio |
| `RingtoneAlertManager.kt` `MediaPlayer()` rewrite | Fixed `setAudioAttributes()` after `prepare()` | **Introduced `USAGE_ALARM` → `USAGE_NOTIFICATION_RINGTONE` mismatch** |
| `SellerRingtoneForegroundService` (`mediaPlayback`) | Fixed Android 16 `AUDIOFOCUS_REQUEST_FAILED (0)` → `GRANTED (1)` | Kept `USAGE_NOTIFICATION_RINGTONE` instead of `USAGE_ALARM` |

---

## 4. Two Independent Ringtone Call Graphs

### Flow A — App Open (AUDIBLE)
```text
OrderProvider (Timer.periodic 8s, line 251)
  → RingingEngine.triggerAlertForItems() (line 397)
    → audioplayers.AudioPlayer
      → AndroidUsageType.alarm (USAGE_ALARM, ringing_engine.dart:83)
      → AndroidContentType.sonification
      → AssetSource('audio/new_order_audio.aac')
      → volume = 1.0
      → Audible ringtone on STREAM_ALARM (volume_alarm = 15/15)
```

### Flow B — App Background / Locked (SILENT)
```text
FCM data_only (seller_new_order, priority=1)
  → DokaanMessagingService.onMessageReceived()
    → ContextCompat.startForegroundService(SellerRingtoneForegroundService)
      → ServiceCompat.startForeground(type=mediaPlayback)
      → RingtoneAlertManager.startOrderAlert()
        → AudioManager.requestAudioFocus() → result=1 (GRANTED)
        → MediaPlayer (USAGE_NOTIFICATION_RINGTONE — MISMATCH!)
        → res/raw/new_order_audio.aac (identical SHA-256!)
        → isPlaying=true, looping=true, durationMs=2786
```

---

## 5. Installed APK Verification

- **Package:** `com.dokaan.orderapp.dokaan_order_app`
- **Version:** `versionName=1.0.0`, `versionCode=1`, `targetSdk=36`
- **Last update:** `2026-12-24 12:34:34` (matches latest build output)
- **Permission:** `android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK: granted=true`
- **Service registered:** `DokaanMessagingService` (`com.google.firebase.MESSAGING_EVENT`) and `SellerRingtoneForegroundService` present.

---

## 6. Flutter vs Native Audio Comparison

| Attribute | Working Flutter (`RingingEngine`) | Failing Native (`RingtoneAlertManager`) |
|---|---|---|
| Engine | `audioplayers` (`AudioPlayer`) | Android `MediaPlayer` |
| Audio file | `assets/audio/new_order_audio.aac` | `res/raw/new_order_audio.aac` |
| SHA-256 Hash | `E58ABCA7CD5C077B...33BA61E5E2` | `E58ABCA7CD5C077B...33BA61E5E2` (**IDENTICAL**) |
| Size | `34,830` bytes | `34,830` bytes (**IDENTICAL**) |
| **Usage Type** | **`AndroidUsageType.alarm` (`USAGE_ALARM`)** | **`AudioAttributes.USAGE_NOTIFICATION_RINGTONE`** |
| Content Type | `CONTENT_TYPE_SONIFICATION` | `CONTENT_TYPE_SONIFICATION` |
| Audio Focus | `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK` | `AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK` |
| Explicit `setVolume(1.0f, 1.0f)` | **YES (`line 379`)** | **NO (relies on default)** |
| Looping | `ReleaseMode.loop` | `player.isLooping = true` |

---

## 7. Audio Resource Analysis

- `assets/audio/new_order_audio.aac`: `34,830` bytes, SHA-256 `E58ABCA7CD5C077B54F7D5EF0A6C43767C2C6B48B9E2775C59236933BA61E5E2`
- `android/app/src/main/res/raw/new_order_audio.aac`: `34,830` bytes, SHA-256 `E58ABCA7CD5C077B54F7D5EF0A6C43767C2C6B48B9E2775C59236933BA61E5E2`
- Packaged in installed APK (`res/raw/new_order_audio.aac`): `34,830` bytes
- Decoded duration: `2,786 ms`
- **Verdict:** Byte-for-byte identical. **Corrupted/wrong native audio file is RULED OUT.**

---

## 8. Audio Stream & Device Routing Analysis

From `dumpsys audio` on `0025565BN000479`:
- `STREAM_ALARM`: speaker `15`, earpiece `16`, bt_a2dp `12` (unmuted)
- `STREAM_RING`: speaker `16`, earpiece `16`, **bt_a2dp `1`** (unmuted)
- `STREAM_NOTIFICATION`: speaker `16`, earpiece `16`, **bt_a2dp `1`** (unmuted)
- `STREAM_MUSIC`: speaker `9`, bt_a2dp `5` (unmuted)
- `zen_mode`: `0` (DND off)
- Device history shows Nothing OS `FLIP_TO_GLYPH_SILENT` / `RINGER_MODE_SILENT` events and `bt_a2dp=1` for `STREAM_RING`/`STREAM_NOTIFICATION`.

---

## 9. Root Cause Classification Matrix

| Candidate Cause | Classification | Evidence |
|---|---|---|
| Wrong installed APK | **RULED OUT** | `lastUpdateTime=2026-12-24 12:34:34`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK: granted=true` |
| Silent or incorrect native audio file | **RULED OUT** | Identical SHA-256 `E58ABCA7...33BA61E5E2` (`34,830` bytes), `durationMs=2786` |
| Firebase delivery failure | **RULED OUT** | `RESULT={"success":1,"failure":0,"blocked":0}`, notifications physically arrive |
| Audio focus failure | **RULED OUT** | `SellerRingtoneForegroundService` fixed `result=0` → `result=1` (`AUDIOFOCUS_REQUEST_GRANTED`) |
| Foreground service start denied | **RULED OUT** | `SELLER_FGS_STARTED id=1199003 type=mediaPlayback` |
| **Audio stream mismatch (`USAGE_NOTIFICATION_RINGTONE` vs `USAGE_ALARM`)** | **CONFIRMED** | Working Flutter uses `AndroidUsageType.alarm` (`ringing_engine.dart:83`); failing native uses `USAGE_NOTIFICATION_RINGTONE` (`RingtoneAlertManager.kt:95`) |
| **Opening app starts separate Flutter polling player** | **CONFIRMED** | `order_provider.dart:251,397` triggers `RingingEngine` (`audioplayers`, `USAGE_ALARM`) |
| Missing explicit `player.setVolume(1.0f, 1.0f)` in native `MediaPlayer` | **CONFIRMED (secondary)** | Flutter calls `setVolume(1.0)` (`ringing_engine.dart:379`); native does not |
| Device-specific Nothing OS `STREAM_RING` / `STREAM_NOTIFICATION` / `bt_a2dp=1` attenuation | **UNVERIFIED (contributing risk)** | `dumpsys audio` shows `bt_a2dp=1` on ring/notification streams vs `12` on alarm |
| Audio focus loss after grant during live playback | **UNVERIFIED** | Requires live synchronized test while ringtone is playing |

---

## 10. Rider App Comparison

- **Rider App (`com.dokaan.rider`)** declares `targetSdkVersion="34"` in `AndroidManifest.xml:4` (overridden to `36` by Gradle), includes `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, and uses `FOREGROUND_SERVICE_LOCATION`.
- **Seller App** has `targetSdk=36`, no `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, and now has `SellerRingtoneForegroundService` (`mediaPlayback`).

---

## 11. Recommended Minimum Permanent Fix (Awaiting Approval)

1. In [RingtoneAlertManager.kt](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/RingtoneAlertManager.kt):
   - Switch `AudioAttributes.USAGE_NOTIFICATION_RINGTONE` → **`AudioAttributes.USAGE_ALARM`** (both in `MediaPlayer` and `AudioFocusRequest`) to match the working Flutter `RingingEngine` (`ringing_engine.dart:83`).
   - Add explicit **`player.setVolume(1.0f, 1.0f)`** (matches `ringing_engine.dart:379`).
   - Log `SELLER_AUDIO_FOCUS_CHANGE` via `setOnAudioFocusChangeListener` to detect any mid-playback focus loss.
2. In [SellerRingtoneForegroundService.kt](file:///D:/dokaan%20updated/dokaan-notification-app-main/dokaan-notification-app-main/android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/SellerRingtoneForegroundService.kt):
   - Add `onTaskRemoved()` log so swipe-from-recents behavior is observable.
3. Also verify in a **controlled synchronized live test** (one state at a time: minimized, another app open, screen locked, removed from recents, fresh COD order) — capturing `dumpsys audio` **during** playback to verify active `AudioPlaybackConfiguration` + `routedDevice` + physical sound confirmation.

**Status:** Read-only forensic audit complete. **No code or APKs modified.** Awaiting your approval to apply the `USAGE_ALARM` + `setVolume(1.0f, 1.0f)` fix, rebuild the Seller App APK, and run synchronized live playback tests.
