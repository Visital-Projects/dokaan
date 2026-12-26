# MULTI-RIDER ORDER ALERT & CONTINUOUS RINGTONE IMPLEMENTATION REPORT

**Date:** 2026-12-23  
**Project Root:** `D:\dokaan updated`  
**Final Verdict:** **`PARTIAL PASS — Implementation, Tests & APK Build COMPLETE; USB Reconnection Required for Physical Device Install & Audible Test`**

---

## 1. Architecture Overview

1. **Common Eligible Rider Pool (`OrderObserver.php`):**
   - When an order transitions to `ready_for_pickup` with `delivery_boy_id = NULL`, queries `DeliveryBoy` dynamically by `delivery_zone_id`, `status = 'active'`, and `verification_status = 'verified'` (fixed prior bug `where('status', true)` on enum column!).
   - Null-checks `$db->user` before logging and deduplicates by `user_id` so each eligible rider receives **exactly one** `OrderReadyForPickupNotification` per checkout regardless of seller or item count.
2. **Atomic First-Accept-Wins (`DeliveryBoyOrderApiController::acceptOrder()`):**
   - Wraps acceptance in `DB::beginTransaction()` with row-level `lockForUpdate()` on both `DeliveryBoy` and `Order`.
   - Revalidates rider eligibility (`active`, `verified`, matching zone) inside the transaction.
   - Winning rider repeat accept is **idempotent** (returns `200`, `idempotent: true`, zero duplicate assignment rows).
   - Losing riders receive **HTTP `409`** with `code: 'ORDER_ALREADY_ACCEPTED'`.
   - Atomic conditional update (`whereNull('delivery_boy_id')->where('status', 'ready_for_pickup')->update(...)`) ensures only **one** rider wins.
   - Historical duplicate check found `order_id = 53` already has 2 `delivery` rows in `delivery_boy_assignments` (untouched per rules); application-level guard prevents any new duplicate `delivery` assignment row.
   - Fixed prior bug on old line `189` (`$orderItem->store->seller->user = $order->user;`).
   - Dispatches `OrderStatusUpdated` and `order_offer_cancelled` **only after `DB::commit()`** (never on rollback).
3. **Coordinated Remote Cancellation (`order_offer_cancelled`):**
   - Data-only FCM message sent via `FirebaseService::sendDataOnlyMessage()` to all eligible zone riders (including the winning rider) with `{ type: 'order_offer_cancelled', order_id, reason: 'accepted', accepted_by_rider_id }`.
   - Rider App handles cancellation in both foreground and background, stops looping ringtone immediately, cancels order-specific notification (`100000 + orderId`), and marks the order resolved so delayed/duplicate messages never restart playback.
   - Winning rider stops ringtone immediately in `AcceptOrderBloc` upon API success (and losing rider stops immediately on `ORDER_ALREADY_ACCEPTED` / `ORDER_NOT_AVAILABLE`) without waiting for FCM.
4. **Continuous Custom Ringtone (`RingtoneAlertManager.kt` + `MainActivity.kt`):**
   - Native Android singleton loops `res/raw/new_order_ringtone.mp3` via `MediaPlayer` (`isLooping = true`) with `AudioAttributes.USAGE_NOTIFICATION_RINGTONE` and transient audio focus.
   - Respects silent/vibrate ringer modes, DND, and system volume.
   - Enforces a **bounded 60-second safety timeout** (configurable via `max_ring_seconds`, clamped `5..180s`). Audio timeout never cancels or alters order state.
   - Tracks `activeOrderIds` and `resolvedOrderIds` (capped LRU of 200) to prevent overlapping instances and block delayed/duplicate offers from restarting resolved alerts.
   - Stops cleanly on accept, `order_offer_cancelled`, notification tap, logout (`stopAllRingtones`), or timeout.
   - Uses legitimate foreground/background notification mechanisms only (no restricted foreground service abuse, exact alarms, or battery bypasses).
5. **Dokaan Notification Branding:**
   - Generated from `assets/png/logo.png` (transparent RGBA):
     - Monochrome white small icons: `res/drawable-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_notification.png`
     - Coloured large icon: `res/drawable-nodpi/ic_notification_large.png` (`192×192`)
   - Updated `AndroidManifest.xml`: `default_notification_icon = @drawable/ic_notification`, `default_notification_channel_id = new_order_ringtone_channel`.
   - Branded `OrderReadyForPickupNotification`: Title **`New Order Available!`**, body with Order ID + pickup store name(s) + drop distance (when available), **no** customer phone number or full address on lock screen.

---

## 2. Files Modified / Created

### Laravel Backend (`D:\dokaan updated\admin\`)
- `app/Observers/OrderObserver.php` (modified)
- `app/Notifications/Delivery/OrderReadyForPickupNotification.php` (modified)
- `app/Http/Controllers/Api/DeliveryBoy/DeliveryBoyOrderApiController.php` (modified)
- `app/Services/FirebaseService.php` (modified — added optional `icon`/`color` in `applyPlatformConfig()`)
- `tests/Feature/MultiRiderOrderAlertTest.php` (created)

### Rider App (`D:\dokaan updated\rider app\...\`)
- `android/app/src/main/kotlin/com/dokaan/rider/RingtoneAlertManager.kt` (created)
- `android/app/src/main/kotlin/com/dokaan/rider/MainActivity.kt` (modified)
- `android/app/src/main/AndroidManifest.xml` (modified)
- `android/app/src/main/res/drawable-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_notification.png` (created)
- `android/app/src/main/res/drawable-nodpi/ic_notification_large.png` (created)
- `lib/utils/notification_manager.dart` (modified)
- `lib/screens/feed_page/bloc/accept_order_bloc/accept_order_bloc.dart` (modified)

**Customer App:** Untouched. **Seller-Level Delivery OTP:** Untouched.

---

## 3. Audit of Previous Synthetic FCM Send

The prior synthetic test (`SEND_RESULT={"success":true}`) used an **in-process temporary override** (`putenv` + `$_ENV` + `$_SERVER`) inside a single isolated PHP CLI invocation while the Docker container environment remained strictly `FIREBASE_PUSH_ENABLED=false`, `FIREBASE_LOCAL_ALLOWLIST_ONLY=true`, and `FIREBASE_TEST_DEVICE_TOKENS=` (empty). All negative safety checks (copied prod token `id=95`, topic, and condition) returned `PASS` (blocked) before the single send to Rider #8's fresh token (`id=97`). No safety bypass exists in `FirebaseService`.

---

## 4. Automated Test Results

- **PHP syntax lint:** All 5 modified/created PHP files passed (`No syntax errors detected`).
- **PHPUnit suites:**
  - `tests/Feature/MultiRiderOrderAlertTest.php` → **`OK (4 tests, 29 assertions)`**
  - `tests/Unit/FirebaseServiceSafetyTest.php` → **`OK (8 tests)`**
  - `tests/Feature/SellerLevelDeliveryOtpTest.php` → **`OK (10 tests)`**
  - **Total:** **`22/22` tests, `91` assertions passed**
- **Flutter analysis (`flutter analyze` on modified Rider Dart files):** **`No issues found!`**

---

## 5. Rider App APK Build & Asset Verification

- **Build command:**
  ```powershell
  flutter build apk --debug --android-skip-build-dependency-validation --dart-define=API_BASE_URL=http://127.0.0.1:8090 --dart-define=APP_NAME="Dokaan Rider DEV"
  ```
- **Result:** **PASS** (`200.1s`, exit `0`)
- **APK size:** `209,496,567` bytes (~199.8 MB)
- **Verified inside APK:**
  - `res/raw/new_order_ringtone.mp3` (`84,960` bytes)
  - `res/drawable-mdpi-v4/ic_notification.png` (`1,054` bytes)
  - `res/drawable-hdpi-v4/ic_notification.png` (`1,662` bytes)
  - `res/drawable-xhdpi-v4/ic_notification.png` (`2,452` bytes)
  - `res/drawable-xxhdpi-v4/ic_notification.png` (`3,997` bytes)
  - `res/drawable-xxxhdpi-v4/ic_notification.png` (`5,882` bytes)
  - `res/drawable-nodpi-v4/ic_notification_large.png` (`44,865` bytes)

---

## 6. Pending Physical Device & Multi-Device Tests

- **Device install & audible ringtone tests:** `0025565BN000479` was **not detected over USB** after the build completed (`error: device '0025565BN000479' not found`). Reconnect USB with USB Debugging enabled to install the rebuilt APK via `adb install -r` and run the live foreground / background / locked-screen ringtone, Dokaan icon, accept-stop, and synthetic cancellation tests.
- **Simultaneous 4-device testing:** Pending availability of 4 authorized Android test devices (atomic locking verified in Laravel tests).

---

## 7. Final Safety Configuration (Verified inside `dokaan_app`)

- `FIREBASE_PUSH_ENABLED=false`
- `FIREBASE_LOCAL_ALLOWLIST_ONLY=true`
- `FIREBASE_TEST_DEVICE_TOKENS=` (empty)
- `MAIL_MAILER=log`
- Production Firebase, live DB, and Customer App — **Untouched**
