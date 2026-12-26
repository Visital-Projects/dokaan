# FIREBASE AUTHENTICATION AND FCM AUDIT — DOKAAN MOBILE APPS

**Audit Date:** 2026-12-22  
**Project Root:** `D:\dokaan updated`  
**Mode:** Strictly Read-Only (no code, Firebase, DB, Docker, or credential changes; zero keys/tokens exposed)  
**Production Firebase Project:** `dokaan-9ab83`  
**Proposed Development Firebase Project:** `dokaan-dev`

---

## Final Verdict

> **`CONDITIONAL GO`** — Both apps can cleanly share **one** separate development Firebase project (`dokaan-dev`) with **two** Android app registrations (`com.dokaan.customer` and `com.dokaan.rider`).

**Conditions before enabling `FIREBASE_PUSH_ENABLED=true` locally:**
1. Create `dokaan-dev` in Firebase Console, register both Android apps with the debug SHA fingerprints below, and place dev `google-services.json` + dev backend service-account JSON (kept untracked).
2. Add env-driven credential path (`FIREBASE_CREDENTIALS_PATH`) in `FirebaseService.php` and `AuthApiController.php` so the existing production `service-account-file.json` is never overwritten.
3. Isolate the `95` copied production `user_fcm_tokens` rows in local `dokaan_db` (use test accounts only or filter/clear in a future approved step) so pushes can never reach real users.
4. Add missing token-refresh sync + logout token-cleanup endpoints before relying on multi-device rider alerts.

---

## 1. Customer App Firebase Status (`com.dokaan.customer`)

- **Dependencies (`pubspec.yaml`):** `firebase_core: ^4.4.0`, `firebase_messaging: ^16.1.1`, `firebase_auth: ^6.1.4`, `flutter_local_notifications: ^19.5.0`, `google_sign_in: ^7.2.0`, `sign_in_with_apple: ^7.0.1`.
- **Initialization (`lib/main.dart:102, 133, 138`):** Calls `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)` and `NotificationService(context: context).initFirebaseMessaging(context)`.
- **Current Config:**
  - `android/app/google-services.json`: `project_id = dokaan-9ab83` (contains **both** `com.dokaan.customer` and `com.dokaan.rider`, `oauth_clients = 2`).
  - `lib/firebase_options.dart`: `projectId: 'dokaan-9ab83'` (with one leftover placeholder `projectId: 'YOUR_PROJECT_ID'`).
- **Authentication Architecture:** **BOTH** Laravel auth AND Firebase Auth:
  - Custom SMS OTP (`POST /api/auth/send-otp`, `POST /api/auth/verify-otp`) — Laravel-only.
  - **Firebase Auth ID Token callbacks** (`AuthApiController.php`):
    - Google Sign-In (`POST /api/auth/google/callback`)
    - Apple Sign-In (`POST /api/auth/apple/callback`)
    - Firebase Phone OTP (`POST /api/auth/phone/callback`)
- **Required Auth Providers on `dokaan-dev` (Customer):** Enable only **Google** and **Phone** (if testing Firebase Phone OTP; Apple only needed for iOS).

---

## 2. Rider App Firebase Status (`com.dokaan.rider`)

- **Dependencies (`pubspec.yaml`):** `firebase_core: ^4.4.0`, `firebase_messaging: ^16.1.1`, `flutter_local_notifications: ^19.5.0`, `firebase_auth: ^6.1.4` *(no `google_sign_in`, no `sign_in_with_apple`)*.
- **Initialization (`lib/main.dart:64-84`):** Registers `FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler)` before `Firebase.initializeApp(...)`, then runs `NotificationManager().initialize()`.
- **Current Config:**
  - `android/app/google-services.json`: `project_id = dokaan-9ab83` (contains both `com.dokaan.customer` and `com.dokaan.rider`, `oauth_clients = 1`).
  - `lib/firebase_options.dart`: `projectId: 'dokaan-9ab83'` (all 6 entries).
- **Authentication Architecture:** **PURE LARAVEL AUTH** (`DeliveryBoyAuthApiController::register`, `DeliveryBoyAuthApiController::login` via `POST /api/delivery-boy/register`, `POST /api/delivery-boy/login`). **Firebase Auth is NOT required for riders.**
- **Notification Channels & Background Setup:**
  - Channel `'high_importance_channel'` (`notification_manager.dart:119-126`) with `RawResourceAndroidNotificationSound('notification')` (`res/raw/notification.mp3`).
  - Background handler (`notification_manager.dart:335-402`) creates `AndroidNotificationDetails` without specifying `sound` when `message.notification == null`.
  - `_onNotificationTapped` (`lines 259-262`) is currently an empty stub.
  - `AndroidManifest.xml:52-54` sets `firebase_messaging_auto_init_enabled = false`.
- **Token Refresh Gap (`lib/utils/fcm_token_helper.dart:89-94`):** `onTokenRefresh` only saves the refreshed token to local `SharedPreferences` — it does **not** send it to Laravel.

---

## 3. Verified Package IDs & Debug Signing Fingerprints

| App | Package ID (`applicationId`) | Current Firebase Project |
|---|---|---|
| **Customer App** | `com.dokaan.customer` | `dokaan-9ab83` (**PRODUCTION**) |
| **Rider App** | `com.dokaan.rider` | `dokaan-9ab83` (**PRODUCTION**) |

**Debug Keystore Fingerprints** (`%USERPROFILE%\.android\debug.keystore`, alias `androiddebugkey`):
- **SHA-1:** `2D:C6:3A:24:77:85:36:C9:57:F3:A2:BB:DB:BB:49:ED:CA:C6:4F:A2`
- **SHA-256:** `BC:9E:91:72:B5:E3:08:F8:8F:73:DB:83:7B:A8:4C:41:F7:94:5D:2E:17:93:9C:ED:1B:04:E2:8F:AB:BE:EA:D1`

*(Required for Google Sign-In and Firebase Phone Auth on debug builds in `dokaan-dev`.)*

---

## 4. Connected Android Device Status

- **Current State:** Disconnected (`adb devices -l` returned empty during this audit).
- **Previously Verified (same session):** `A001T` (`0025565BN000479`, Android 16 / API 36) with `com.dokaan.customer`, `com.dokaan.rider`, and untouched `com.dokaan.orderapp.dokaan_order_app` installed, and `adb reverse tcp:8090 tcp:8090`.
- Reconnect USB and re-run `adb -s 0025565BN000479 reverse tcp:8090 tcp:8090` before testing.

---

## 5. Laravel Firebase Integration Audit

- **Credentials Path (Hardcoded in BOTH files):**
  - `admin/app/Services/FirebaseService.php:24`: `storage_path('app/private/settings/service-account-file.json')` (currently points to **`dokaan-9ab83`**).
  - `admin/app/Http/Controllers/Api/User/AuthApiController.php:100`: same hardcoded path.
- **Safety Guard (Active & Verified):**
  - `FIREBASE_PUSH_ENABLED=false` inside `dokaan_app` (blocks `FirebaseService::__construct()`).
  - `MAIL_MAILER=log` inside `dokaan_app`.
- **FCM Token Table (`dokaan.user_fcm_tokens`):**
  - Columns: `id`, `user_id`, `fcm_token` (`UNIQUE`), `device_type` (`enum('android','ios','web')`), `created_at`, `updated_at`.
  - Current rows: **`95` tokens across `44` distinct users** (copied from production dump `dokaan (9).sql`).
- **Missing API Endpoints / Gaps Found:**
  1. `Route::post('logout', [AuthApiController::class, 'logout'])` (`routes/api.php:67`) points to a **missing** method in `AuthApiController.php`.
  2. `routes/delivery-boy-api.php` has **no** rider logout route at all.
  3. No dedicated `POST /api/fcm-token` / token-refresh endpoint exists in `api.php` or `delivery-boy-api.php`.
  4. **Additional bug spotted in `AuthApiController.php:89, 156, 287, 436`:** `getFirebaseAuth()` returns an `array` (`['success' => true, 'data' => Auth]`), while the callbacks call `$auth->verifyIdToken(...)` directly on `$auth`.
- **FCM HTTP v1:** Uses `kreait/firebase-php: ^7.22` (`CloudMessage` + `sendMulticast`), which already speaks **FCM HTTP v1**. Currently calls `->withDefaultSounds()` with no `AndroidConfig` channel/sound targeting or data-only silent cancel method.

---

## 6. Production Credential & Token Isolation Plan

1. **Keep production `service-account-file.json` untouched**; add `FIREBASE_CREDENTIALS_PATH` env support in `FirebaseService.php` and `AuthApiController.php` (defaulting to the existing path).
2. Store the `dokaan-dev` service-account JSON at e.g. `admin/storage/app/private/settings/service-account-dev.json` (gitignored), and set `FIREBASE_CREDENTIALS_PATH=/var/www/html/storage/app/private/settings/service-account-dev.json` in `admin/docker-compose.yml` only.
3. Use a **separate Firebase project (`dokaan-dev`)** — tokens registered by `dokaan-9ab83` are cryptographically rejected by `dokaan-dev`'s credentials, giving **hard project-level isolation** even against the `95` copied tokens in local `dokaan_db`.
4. Only enable `FIREBASE_PUSH_ENABLED=true` locally **after** verifying `dokaan-dev` credentials are active.

---

## 7. Exact Manual Firebase Console Setup Steps (`dokaan-dev`)

1. Open [Firebase Console](https://console.firebase.google.com/) → **Add project** → name it `dokaan-dev` (Google Analytics optional).
2. **Project settings → General → Add app → Android** (Customer):
   - Package name: `com.dokaan.customer`
   - App nickname: `Dokaan Customer DEV`
   - SHA-1: `2D:C6:3A:24:77:85:36:C9:57:F3:A2:BB:DB:BB:49:ED:CA:C6:4F:A2`
   - SHA-256: `BC:9E:91:72:B5:E3:08:F8:8F:73:DB:83:7B:A8:4C:41:F7:94:5D:2E:17:93:9C:ED:1B:04:E2:8F:AB:BE:EA:D1`
   - Download `google-services.json` (keep separate for dev, e.g. `android/app/src/debug/google-services.json` — Gradle merges `src/debug/` automatically in debug builds while leaving production `android/app/google-services.json` untouched!).
3. **Add app → Android** (Rider):
   - Package name: `com.dokaan.rider`
   - App nickname: `Dokaan Rider DEV`
   - Add same debug SHA-1 / SHA-256.
   - Download `google-services.json` → place in Rider's `android/app/src/debug/google-services.json`.
4. **Authentication → Sign-in method** (Customer only):
   - Enable **Google** (required for `google_sign_in`).
   - Enable **Phone** (only if testing Firebase Phone OTP; optional if testing Laravel custom SMS OTP / email login).
   - Riders do **not** need Firebase Auth.
5. **Cloud Messaging:** Verify **Firebase Cloud Messaging API (V1)** is enabled (enabled by default on new projects).
6. **Project settings → Service accounts → Generate new private key:**
   - Save locally (gitignored) as `admin/storage/app/private/settings/service-account-dev.json`.
   - Never commit or share this file.
7. *(Optional)* Run `flutterfire configure --project=dokaan-dev` only if updating `firebase_options.dart` via a dev flavor; do not overwrite production `firebase_options.dart`.

---

## 8. Billing Requirements

- **Firebase Cloud Messaging (FCM HTTP v1):** **FREE** (Spark plan, no billing required).
- **Firebase Auth — Google Sign-In:** **FREE** (Spark plan).
- **Firebase Auth — Phone OTP (real SMS):** Requires **Blaze plan** (pay-as-you-go). For free local testing, use **Firebase Auth test phone numbers** (configured in Console without sending real SMS) or Laravel login.

---

## 9. Future Notification Readiness Summary

| Capability | Current Readiness | Gap to Close Later |
|---|---|---|
| Foreground push | **Ready** | Wire custom ringtone audio + cancel event |
| Background push | **Partial** | Add `AndroidConfig` channel/sound in `FirebaseService.php` + dedicated `new_order_ringtone_channel` |
| Locked-screen alert | **Partial** | Same dedicated channel + bounded sound (`4.25 s` `res/raw/new_order_ringtone.mp3`) |
| Multiple rider devices | **Ready** | `user_fcm_tokens` supports multiple rows per `user_id` |
| Token refresh sync | **Missing** | Add backend endpoint + call it from `onTokenRefresh` |
| Order-specific cancellation | **Missing** | Add `sendDataOnlyMessage()` + deterministic notification ID by `order_id` |
| Logout token removal | **Missing** | Implement `AuthApiController::logout()` + rider logout endpoint |

---

## 10. Required Files (For Future Implementation — NOT Modified)

- `admin/app/Services/FirebaseService.php` (env `FIREBASE_CREDENTIALS_PATH`, `AndroidConfig`/`ApnsConfig` sound, `sendDataOnlyMessage()`, mask token in logs)
- `admin/app/Http/Controllers/Api/User/AuthApiController.php` (env `FIREBASE_CREDENTIALS_PATH`, fix `$auth['data']` bug, add `logout()`)
- `admin/app/Http/Controllers/Api/DeliveryBoy/DeliveryBoyAuthApiController.php` + `admin/routes/delivery-boy-api.php` (add rider `logout()` + token sync endpoint)
- `admin/docker-compose.yml` (add `FIREBASE_CREDENTIALS_PATH` pointing to dev JSON; keep `FIREBASE_PUSH_ENABLED=false` until verified)
- `customer app/.../android/app/src/debug/google-services.json` (new, gitignored)
- `rider app/.../android/app/src/debug/google-services.json` (new, gitignored)
- `rider app/.../lib/utils/fcm_token_helper.dart` (sync refreshed token to backend)

---

## 11. Testing Plan (After `dokaan-dev` Is Created)

1. Reconnect `0025565BN000479` and run `adb reverse tcp:8090 tcp:8090`.
2. Verify `dokaan_app` loads `service-account-dev.json` (`project_id = dokaan-dev`), never `dokaan-9ab83`.
3. Verify Customer App Google Sign-In / Phone test number against `dokaan-dev`.
4. Verify Rider App pure-Laravel login registers FCM token for `dokaan-dev` in `user_fcm_tokens`.
5. Enable `FIREBASE_PUSH_ENABLED=true` locally **only** for `dokaan-dev`, send one test push to the connected device token only, and confirm delivery in foreground & background.
6. Confirm zero copied production tokens (`dokaan-9ab83`) receive any push.

---

## 12. Remaining Blockers

- Manual creation of the **`dokaan-dev`** Firebase project in Google/Firebase Console (requires owner account access).
- Connected Android device `0025565BN000479` currently disconnected (reconnect before testing).

**STOPPED — read-only audit complete; awaiting your approval before making any changes.**
