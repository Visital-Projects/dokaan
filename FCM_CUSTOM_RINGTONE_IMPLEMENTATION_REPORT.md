# FCM SAFETY LAYER & CUSTOM RIDER RINGTONE — IMPLEMENTATION REPORT

**Date:** 2026-12-22  
**Project Root:** `D:\dokaan updated`  
**Firebase Project:** `dokaan-9ab83` (Sender ID `739136196193`, FCM HTTP v1)  
**Final Verdict:** **`PARTIAL PASS`** *(All code, fail-closed safety guard, custom ringtone integration, PHPUnit tests, and `flutter analyze` **PASS**; live device tests pending USB reconnection of `0025565BN000479` and explicit approval before enabling push)*

---

## 1. Files Created / Modified

| File | Action | Purpose |
|---|---|---|
| `admin/app/Services/FirebaseService.php` | Modified | Fail-closed local allowlist guard, `sendDataOnlyMessage()`, `sendToTopic()`/`sendToCondition()` blockers, token SHA-256 masking in logs, `AndroidConfig`/`ApnsConfig` support, env `FIREBASE_CREDENTIALS_PATH` |
| `admin/app/Broadcasting/FirebaseChannel.php` | Modified | Forwards optional `android` and `apns` configs from notifications to `FirebaseService` |
| `admin/app/Notifications/Delivery/OrderReadyForPickupNotification.php` | Modified | Targets `new_order_ringtone_channel` + `new_order_ringtone` + `tag: order_{id}` + stringified FCM HTTP v1 data payload |
| `admin/app/Http/Controllers/Api/FcmTokenApiController.php` | Created | Authenticated, ownership-enforced `store()` and `destroy()` for `user_fcm_tokens` |
| `admin/routes/api.php` | Modified | Registered `POST /api/fcm-token` and `DELETE /api/fcm-token` inside `auth:sanctum` |
| `admin/routes/delivery-boy-api.php` | Modified | Registered `POST /api/delivery-boy/fcm-token` and `DELETE /api/delivery-boy/fcm-token` inside `auth:sanctum` |
| `admin/docker-compose.yml` | Modified | Added `FIREBASE_LOCAL_ALLOWLIST_ONLY: "true"` and `FIREBASE_TEST_DEVICE_TOKENS: ""` (kept `FIREBASE_PUSH_ENABLED: "false"` and `MAIL_MAILER: log`) |
| `admin/tests/Unit/FirebaseServiceSafetyTest.php` | Created | 7 automated tests verifying fail-closed isolation and production compatibility |
| `rider app/.../android/app/src/main/res/raw/new_order_ringtone.mp3` | Created (copied) | Exact byte-for-byte copy of `ringtone/freesound_community-telephone-electronic-42654.mp3` (`84,960 bytes`, SHA-256 matched) |
| `rider app/.../lib/utils/notification_manager.dart` | Modified | Dedicated `new_order_ringtone_channel`, default channel preserved for non-order alerts, foreground dedupe cache, deterministic notification ID by `order_id`, `order_offer_cancelled` cancellation handler, fixed `_onNotificationTapped` stub, background sound config |

*Original ringtone file in `D:\dokaan updated\ringtone\` is untouched.*  
*Customer App authentication, Google Sign-In, Apple Sign-In, OTP, and default notification sound were untouched.*

---

## 2. FCM Safety Isolation Architecture

Direct SDK audit confirmed **`FirebaseService.php` is the ONLY class in `admin/app/`** calling `createMessaging()`, `CloudMessage`, `send()`, or `sendMulticast()` — **zero bypass paths exist**.

Layered fail-closed protections in `FirebaseService.php`:
1. **`FIREBASE_PUSH_ENABLED=false`** (master kill-switch, active in `dokaan_app`) → blocks all sends unconditionally.
2. **`FIREBASE_LOCAL_ALLOWLIST_ONLY=true`** (active in `dokaan_app`):
   - Requires verified `APP_ENV` (`local` or `testing`); otherwise rejects sends.
   - Parses `FIREBASE_TEST_DEVICE_TOKENS`; if empty (current default `""`), **blocks all sends**.
   - `sendNotification()`, `sendBulkNotification()`, and `sendDataOnlyMessage()` strictly allow only tokens present in the allowlist.
   - `sendToTopic()` and `sendToCondition()` are **unconditionally blocked**.
   - Raw FCM tokens are never logged (masked as `sha256:<12hex> (len=N)`).
3. **Production preserved:** When `FIREBASE_LOCAL_ALLOWLIST_ONLY` is unset/`false`, production behavior is unchanged.
4. **Copied local DB tokens (`95` rows):** Completely untouched and blocked by the allowlist.

---

## 3. Automated Validation Results

| Check | Result |
|---|---|
| `php -l` on all 6 modified/created PHP files | **PASS** (0 syntax errors) |
| `phpunit tests/Unit/FirebaseServiceSafetyTest.php` | **PASS** — `OK (7 tests, 25 assertions)` |
| `flutter analyze lib/utils/notification_manager.dart` (Rider App) | **PASS** — `No issues found! (ran in 68.4s)` |
| Ringtone MP3 integrity (`SHA-256` match) | **PASS** — `SRC_SIZE=84960 DST_SIZE=84960 HASH_MATCH=True` |
| Direct Firebase SDK bypass audit | **PASS** — 0 bypass paths |
| Docker containers (all 5) | **PASS** — all running (`dokaan_db` healthy) |
| Active safety env vars inside `dokaan_app` | **PASS** — `FIREBASE_PUSH_ENABLED=false`, `FIREBASE_LOCAL_ALLOWLIST_ONLY=true`, `FIREBASE_TEST_DEVICE_TOKENS=`, `MAIL_MAILER=log` |

---

## 4. Custom Ringtone & Android Channel Configuration

- **Channel ID:** `new_order_ringtone_channel` (new immutable channel; existing `high_importance_channel` untouched)
- **Channel Name:** `New Order Alerts`
- **Importance / Priority:** `Importance.max` / `Priority.high`
- **Sound:** `RawResourceAndroidNotificationSound('new_order_ringtone')` → `res/raw/new_order_ringtone.mp3` (~4.25 s MPEG-2 L3)
- **Scope:** Used **only** for `order_ready_for_pickup` / `new_order_offer` alerts; all other notifications use `high_importance_channel` (`notification.mp3`).
- **Cancellation Readiness:** Deterministic notification ID `100000 + order_id` and `order_offer_cancelled` handler in both foreground and background handlers (no multi-rider assignment logic implemented).
- **Duplicate Prevention:** In-memory `_seenMessageIds` set in foreground + FCM `android.notification.tag = "order_{id}"`.

---

## 5. Customer & Rider App FCM Status

- **Customer App (`com.dokaan.customer`):** Existing FCM init, foreground/background handling, auth flows, and default sound preserved untouched. Backend now provides authenticated `POST/DELETE /api/fcm-token` for token sync & logout cleanup.
- **Rider App (`com.dokaan.rider`):** Custom ringtone channel, foreground/background sound routing, dedupe, cancellation hook, and tap handler implemented and analyzed cleanly. Backend now provides authenticated `POST/DELETE /api/delivery-boy/fcm-token`.

---

## 6. Device Connectivity & Pending Tests

- **Android Device `0025565BN000479`:** Currently **disconnected** (`adb devices -l` empty).
- **Pending physical-device tests (require USB reconnection + explicit approval before enabling `FIREBASE_PUSH_ENABLED=true` with test token in `FIREBASE_TEST_DEVICE_TOKENS`):**
  1. Customer foreground & background notification
  2. Rider foreground custom ringtone
  3. Rider background custom ringtone
  4. Rider locked-screen custom ringtone
  5. Duplicate notification prevention
  6. Token refresh sync via `POST /api/(delivery-boy/)fcm-token`
  7. Unauthorized / production token rejection (already unit-tested; ready to verify live)

---

## 7. Production Safety Confirmed

- `dokaan-9ab83` live Firebase settings untouched.
- No service account keys created/rotated.
- Billing untouched.
- Zero notifications sent (`FIREBASE_PUSH_ENABLED=false`).
- Zero database records modified/deleted.
- `MAIL_MAILER=log` intact.
- Seller-level Delivery OTP and multi-rider assignment logic untouched.

**STOPPED — awaiting USB reconnection and your explicit approval before enabling or sending any test push notifications.**
