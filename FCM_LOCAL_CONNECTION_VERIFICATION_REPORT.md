# FCM LOCAL CONNECTION VERIFICATION REPORT — DOKAAN

**Date:** 2026-12-22  
**Project Root:** `D:\dokaan updated`  
**Firebase Project:** `dokaan-9ab83` (Sender ID `739136196193`, Spark plan, FCM HTTP v1 enabled, Legacy API disabled)  
**Mode:** Verification only — **no notifications sent**, **`FIREBASE_PUSH_ENABLED=false` intact**, **zero credentials/tokens exposed**

---

## Final Verdict

> **`CONDITIONAL GO`** — **Laravel FCM HTTP v1 OAuth 2.0 authentication is LIVE and VERIFIED**, and both Flutter apps match `dokaan-9ab83` / `739136196193`.

**Conditions required before enabling any local push sends:**
1. Implement the **fail-closed test-device allowlist** (Section 6) inside `FirebaseService.php` so the `95` copied production tokens in `dokaan.user_fcm_tokens` can **never** receive local notifications.
2. Reconnect Android device **`0025565BN000479`** via USB and re-apply `adb reverse tcp:8090 tcp:8090`.
3. Add a dedicated ringtone channel (`new_order_ringtone_channel`) + `res/raw/new_order_ringtone.mp3` + `AndroidConfig` targeting + `sendDataOnlyMessage()` cancellation before testing custom rider ringtone.

---

## 1. Customer & Rider App Firebase Config Verification

| Check | Customer App (`com.dokaan.customer`) | Rider App (`com.dokaan.rider`) | Result |
|---|---|---|---|
| `google-services.json` `project_id` | `dokaan-9ab83` | `dokaan-9ab83` | **MATCH** |
| `google-services.json` `project_number` (Sender ID) | `739136196193` | `739136196193` | **MATCH** |
| `firebase_options.dart` contains `739136196193` | Yes (`2` entries) | Yes (`8` entries) | **MATCH** |
| Local API config (`constant.dart`) | `--dart-define=API_BASE_URL` (prod default preserved) | `--dart-define=API_BASE_URL` / `API_DOMAIN_URL` (prod default preserved) | **VERIFIED** |

---

## 2. Laravel Service Account & FCM HTTP v1 OAuth 2.0 Verification

- **File:** `admin/storage/app/private/settings/service-account-file.json`
- **Project ID:** `dokaan-9ab83` (**MATCH**)
- **Type:** `service_account`
- **Required fields present:** `private_key = True`, `client_email = True`
- **FCM HTTP v1 Library:** `admin/app/Services/FirebaseService.php` uses `Kreait\Firebase\Messaging\CloudMessage` and `$this->messaging->sendMulticast(...)` (`kreait/firebase-php ^7.22`) — **FCM HTTP v1 confirmed** (Legacy API is not used).
- **Live OAuth 2.0 Token Mint Test (NO notification sent, NO token printed):**
  - Scope: `https://www.googleapis.com/auth/firebase.messaging`
  - Result: **`OAUTH2_TOKEN_MINTED=YES`**, `EXPIRES_IN=3599`, `TOKEN_TYPE=Bearer`
- **Safety Flags Active inside `dokaan_app`:**
  - `FIREBASE_PUSH_ENABLED=false` (**active — all sends suppressed**)
  - `MAIL_MAILER=log` (**active**)

---

## 3. Connected Android Device Status

- **Current ADB check:** Disconnected (`adb devices -l` returned empty; `error: device '0025565BN000479' not found`).
- **Previously installed & verified (same device):** `com.dokaan.customer` and `com.dokaan.rider` alongside untouched `com.dokaan.orderapp.dokaan_order_app` (Android 16 / API 36).
- **Action needed before device tests:** Reconnect USB cable and run:
  ```powershell
  adb -s 0025565BN000479 reverse tcp:8090 tcp:8090
  ```

---

## 4. Local Database Copied Production Tokens (Aggregates Only — Zero Token Values)

```text
device_type   token_count   distinct_users
android       36            22
web           59            30
------------------------------------------
TOTAL         95            44
```

*All `95` rows are copied from the production dump `dokaan (9).sql` and are valid `dokaan-9ab83` tokens. Sending without a strict allowlist WOULD reach real customers/riders!*

---

## 5. FCM Token Registration & Refresh Audit

- **Customer App:** Uses `NotificationService.initFirebaseMessaging(context)` on launch (`lib/main.dart:138`).
- **Rider App:** Registers `FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler)` before `Firebase.initializeApp(...)` (`lib/main.dart:64-84`).
- **Gaps identified:**
  - Rider `FCMTokenHelper.setupTokenRefreshListener()` (`lib/utils/fcm_token_helper.dart:89-94`) saves refreshed tokens only to local `SharedPreferences` (never syncs to Laravel).
  - No dedicated `POST /api/fcm-token` endpoint exists yet.
  - `routes/api.php:67` references missing `AuthApiController::logout()`; `routes/delivery-boy-api.php` has no rider logout endpoint.

---

## 6. Fail-Closed Local Notification Isolation Design (Not Yet Applied)

Add to `admin/docker-compose.yml` (local only):
```yaml
FIREBASE_PUSH_ENABLED: "false"          # Flip to "true" ONLY when allowlist is set
FIREBASE_LOCAL_ALLOWLIST_ONLY: "true"   # Fail-closed guard when APP_ENV=local
FIREBASE_TEST_DEVICE_TOKENS: ""         # Comma-separated approved test device token(s)
```

Enforce in `FirebaseService.php` (zero impact in production when `FIREBASE_LOCAL_ALLOWLIST_ONLY` is false/unset):
1. If `FIREBASE_PUSH_ENABLED === false` → block all sends (already live).
2. If `FIREBASE_LOCAL_ALLOWLIST_ONLY === true`:
   - Parse `FIREBASE_TEST_DEVICE_TOKENS` into a trimmed non-empty set.
   - If the allowlist is **empty** → **block all sends** (fail-closed) and log reason.
   - In `sendNotification($token, ...)` → reject unless `in_array($token, $allowlist, true)`.
   - In `sendBulkNotification($tokens, ...)` → intersect `$tokens` with `$allowlist`; if empty, send nothing and return `skipped`.
   - **Block** any topic or condition broadcasts while `FIREBASE_LOCAL_ALLOWLIST_ONLY === true`.
3. Never delete the `95` copied rows in `dokaan.user_fcm_tokens`; never log raw tokens.

---

## 7. Custom Ringtone & Android Readiness Audit

- **Source Asset:** `ringtone/freesound_community-telephone-electronic-42654.mp3`
  - Valid **MPEG-2 Layer III (MP3)**, `24 kHz`, `160 kbps`, Joint Stereo, `84,960 bytes`, **`~4.25 s`** (`177` frames).
  - **Must copy/rename** (leaving original untouched) to `android/app/src/main/res/raw/new_order_ringtone.mp3` (Android `res/raw/` forbids hyphens).
- **Existing Rider Channel:** `'high_importance_channel'` (`notification_manager.dart:119-126`) uses `notification.mp3` (channels are immutable once created on Android — **must create a new channel ID**, e.g. `'new_order_ringtone_channel'`).
- **Existing Background Handler Gap:** `firebaseMessagingBackgroundHandler` (`notification_manager.dart:365-372`) omits `sound: RawResourceAndroidNotificationSound(...)` on `AndroidNotificationDetails`.
- **Existing Tap Handler Gap:** `_onNotificationTapped` (`notification_manager.dart:259-262`) is currently an empty stub.
- **Permissions:** `POST_NOTIFICATIONS`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` are all present in `AndroidManifest.xml`.

---

## 8. Implementation Plan — Custom Rider Ringtone & Order-Specific Cancellation

1. **Fail-closed allowlist guard** in `FirebaseService.php` + `admin/docker-compose.yml` (test-device-only sends).
2. **`FirebaseService.php` HTTP v1 upgrade:** Add `AndroidConfig` (`priority: 'high'`, `notification.channel_id: 'new_order_ringtone_channel'`, `notification.sound: 'new_order_ringtone'`, `notification.tag: "order_{$orderId}"`), `ApnsConfig` (`new_order_ringtone.mp3`), and `sendDataOnlyMessage()` for `type: 'order_offer_cancelled'`. Mask raw tokens in error logs.
3. **`OrderObserver.php` fixes:** Change `where('status', true)` → `where('status', 'active')` and move `Log::debug` inside `if ($user)`.
4. **Rider App asset & channel:** Copy/rename ringtone to `android/app/src/main/res/raw/new_order_ringtone.mp3`; create `'new_order_ringtone_channel'` in `NotificationManager._initializeLocalNotifications()` and pass matching `channelId` + `sound` in `firebaseMessagingBackgroundHandler`.
5. **Foreground ringtone & cancellation:** Use deterministic notification ID derived from `order_id`, handle `order_offer_cancelled` data message to stop foreground alert and call `cancel(notificationId)`.
6. **Verify on `0025565BN000479`** with **only** its own FCM token in `FIREBASE_TEST_DEVICE_TOKENS`.

---

## 9. Remaining Blockers

1. Reconnect Android device **`0025565BN000479`** via USB and re-apply `adb reverse tcp:8090 tcp:8090`.
2. Add the fail-closed allowlist in `FirebaseService.php` before ever flipping `FIREBASE_PUSH_ENABLED=true`.

**STOPPED — zero notifications sent, zero files modified except this report.**
