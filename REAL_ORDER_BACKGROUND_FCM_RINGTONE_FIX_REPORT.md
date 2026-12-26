# REAL ORDER BACKGROUND FCM & CONTINUOUS RINGTONE FIX REPORT

**Date:** 2026-12-23  
**Project Root:** `D:\dokaan updated`  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Test Order:** Order `#179` (`ready_for_pickup`, `delivery_zone_id = 1`, `delivery_boy_id = NULL`, `delivery_otp_required = 1`)  
**Rider:** Rider `#8` (`user_id = 69`, fresh local token `id=97`, masked `dH9dBolM...9BC8yA`)  
**Final Verdict:** **`PASS (Background Native FCM + Looping Ringtone + Branded Notification Verified in Live Logcat — Awaiting User Audible Confirmation)`**

---

## 1. Exact Root Causes Found (Order #179)

1. **`FIREBASE_PUSH_ENABLED=false` & empty allowlist:** Every real offer for Order `#179` logged `Firebase push notifications suppressed by FIREBASE_PUSH_ENABLED=false` inside `dokaan_app`.
2. **Duplicate `OrderObserver` dispatch per order:** `laravel.log` showed `OrderObserver READY_FOR_PICKUP offer dispatched` fired **3 times** for Order `#179` (`14:46:44`, `14:46:55`, `14:47:00`) — once per order item (`284`, `285`, `286`).
3. **Background looping ringtone architecture gap:**
   - Dart's `MethodChannel('com.dokaan.rider/ringtone_alert')` is only registered while `MainActivity` is alive, so background/locked Dart isolates cannot invoke it.
   - `notification` + `data` FCM payloads are displayed directly by Android's FCM SDK (playing sound only once) and bypass the Dart background handler.

---

## 2. Fixes Implemented

### Laravel Backend (`D:\dokaan updated\admin\`)
- **`app/Observers/OrderObserver.php`:** Added `Cache::add("order_offer_dispatched:{$order->id}", true, now()->addMinutes(30))` so each order dispatches **at most one** round of offers per eligible rider even if `Order::updated()` fires multiple times.
- **`app/Notifications/Delivery/OrderReadyForPickupNotification.php`:** Switched to **`data_only: true`** high-priority Android data payload (including `title`, `body`, `order_id`, `order_slug`, `zone_id`, `store_name`, `type`, `sound`, `channel_id`, `max_ring_seconds: "60"`).
- **`app/Broadcasting/FirebaseChannel.php`:** Routes `data_only: true` messages through `FirebaseService::sendDataOnlyMessage()`, preserving all fail-closed allowlist guards.

### Rider App (`D:\dokaan updated\rider app\...\`)
- **`android/app/src/main/kotlin/com/dokaan/rider/DokaanMessagingService.kt` (new):** Extends `FlutterFirebaseMessagingService` and handles:
  - `order_ready_for_pickup` / `new_order_offer`: Starts `RingtoneAlertManager.startOrderAlert()` **natively in Kotlin** (zero `MainActivity`/Dart dependency, 60s bounded timeout) and posts the branded Dokaan notification (`R.drawable.ic_notification` small icon + `R.drawable.ic_notification_large` large icon, `setSilent(true)` to avoid overlapping audio, tap `PendingIntent` opening `MainActivity`, deterministic ID `100000 + orderId`).
  - `order_offer_cancelled`: Stops `RingtoneAlertManager.stopOrderAlert()` and cancels notification `100000 + orderId` natively in Kotlin.
  - All other FCM types: delegated to `super.onMessageReceived()`.
- **`android/app/src/main/AndroidManifest.xml`:** Registered `.DokaanMessagingService` and removed the raw `FlutterFirebaseMessagingService` entry via `tools:node="remove"`.

---

## 3. Automated Tests & Build

- **PHP syntax lint:** All 3 modified PHP files passed (`No syntax errors detected`).
- **PHPUnit (all 4 suites):** **`OK (26 tests, 125 assertions)`** (`MultiRiderOrderAlertTest`, `OrderLevelDeliveryTest`, `SellerLevelDeliveryOtpTest`, `FirebaseServiceSafetyTest`).
- **Rider App APK Build:** **PASS** (`130.9s`, `209,503,503` bytes, `DokaanMessagingService.kt` compiled cleanly).
- **Installed & Verified on `0025565BN000479`:** `adb install -r` → **`Success`** (`RIDER_PID=13049`); `dumpsys package com.dokaan.rider` confirmed `com.dokaan.rider/.DokaanMessagingService` handles `com.google.firebase.MESSAGING_EVENT`.

---

## 4. Live Physical Device Background Test Evidence (Order #179)

Rider App was placed in the **background** (`KEYCODE_HOME`) before dispatching the real `OrderReadyForPickupNotification` payload for Order `#179` exclusively to Rider `#8`'s fresh token (`id=97`) via an isolated in-process override:

```text
SEND_DATA_ONLY={"success":1,"failure":0,"blocked":0}
TITLE=New Order Available!
BODY=Order #179 • Pickup: THE LITTLE MART
ORDER_ID=179

12-23 14:58:03.597 13049 13664 I DokaanMessagingService: Handling native order offer: orderId=179 maxRing=60s
12-23 14:58:03.741 13049 13664 I RingtoneAlertManager: Started looping ringtone for order=179 (timeout=60s)
12-23 14:58:03.756 13049 13664 I DokaanMessagingService: Posted native branded notification id=100179 for order=179
```

- **Time from native receipt to looping audio + branded notification:** **159 ms**.
- **Order #127 status:** `delivered`, `payment_status = completed`, `delivery_boy_id = 8` (confirmed end-to-end Delivery OTP worked live!).
- **Order #179 status:** Left untouched in `ready_for_pickup` (not forced or mutated).

---

## 5. Safety Configuration & Remaining Items

- **Container env preserved:** `FIREBASE_PUSH_ENABLED=false`, `FIREBASE_LOCAL_ALLOWLIST_ONLY=true`, `FIREBASE_TEST_DEVICE_TOKENS=` (empty), `MAIL_MAILER=log`.
- **Production / Customer App / copied prod tokens:** Untouched (never transmitted to).
- **Awaiting user confirmation:** Audible confirmation of repeating ringtone and visual inspection of the Dokaan logo icon on `0025565BN000479`.
- **Pending multi-device test:** Simultaneous 4-device acceptance test requires 4 authorized physical Android devices.
