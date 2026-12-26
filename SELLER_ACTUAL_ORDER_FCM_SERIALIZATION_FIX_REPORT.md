# SELLER ACTUAL ORDER FCM SERIALIZATION FIX — FINAL VERIFICATION REPORT

**Date:** 2026-12-24  
**Device:** `0025565BN000479` (Android 16 / API 36, `targetSdk=36`)  
**Seller App:** `com.dokaan.orderapp.dokaan_order_app` (`Dokaan Orders`)  
**Real Checkout Verified:** Order **`#208`** (`cod`, `₹325.00`, `awaiting_store_response`, `created_at = 2026-12-24 13:15:19`)  
**Physical Confirmation:** User explicitly confirmed: **`"hear the ringtone"`** while `Dokaan Orders` was minimized with the Home button.

---

## 1. Root Cause Fixed

Previously, `App\Events\Order\OrderPlaced` used `SerializesModels` without declaring `public ?array $firebaseNotification = null;`. When `App\Listeners\Order\NewOrderNotification` dynamically attached `$event->firebaseNotification` and dispatched `App\Notifications\NewOrderNotification` (`implements ShouldQueue`), serialization dropped the `data_only: true` / `seller_new_order` payload.

As a result, every real Customer App checkout (`#202`–`#207`) fell back to `sendBulkNotification()` with `type: "order"`, which Android handled in the system tray without ever calling `DokaanMessagingService`, `SellerRingtoneForegroundService`, or `RingtoneAlertManager`.

---

## 2. Files Modified (Backend Only — ZERO Seller APK Changes)

1. [OrderPlaced.php](file:///D:/dokaan%20updated/admin/app/Events/Order/OrderPlaced.php) — Declared `public ?array $firebaseNotification = null;`.
2. [Notifications/NewOrderNotification.php](file:///D:/dokaan%20updated/admin/app/Notifications/NewOrderNotification.php) — Added `public ?array $firebaseNotification` constructor parameter (survives `ShouldQueue` serialization) and seller-specific `data_only: true` fallback (`type: 'seller_new_order'`, `seller_new_order_ringtone_channel`, `new_order_audio`, `max_ring_seconds: '60'`). Customer notification fallback unchanged.
3. [Listeners/Order/NewOrderNotification.php](file:///D:/dokaan%20updated/admin/app/Listeners/Order/NewOrderNotification.php) — Explicitly passes `$firebasePayload` into `new \App\Notifications\NewOrderNotification($event, $firebasePayload)`.
4. [SellerNewOrderSerializationTest.php](file:///D:/dokaan%20updated/admin/tests/Feature/SellerNewOrderSerializationTest.php) — Added 4 PHPUnit regression tests.

---

## 3. Automated Verification (PHPUnit)

`docker exec dokaan_app php artisan test tests/Feature/SellerNewOrderSerializationTest.php`:
- **`Tests: 4 passed (15 assertions)`** (`19.34s`)
  1. `seller payload survives event and notification serialization` ✅
  2. `firebase channel calls send data only message for serialized seller notification` ✅
  3. `seller fallback without explicit payload still sends data only` ✅
  4. `customer notification remains standard non data only` ✅

---

## 4. Real Checkout End-to-End Evidence (`Order #208`, Minimized)

- **Customer push (`13:15:23`):** `Firebase sendBulkNotification blocked unapproved tokens by local allowlist guard {"requested":5,"allowed":0,"blocked":5}` (unchanged customer behavior).
- **Seller native Android `logcat` (85 ms end-to-end startup):**
  ```text
  12-24 13:15:29.344 I/SellerMessagingService(24031): SELLER_FCM_RECEIVED orderId=208 maxRing=60s
  12-24 13:15:29.344 I/SellerMessagingService(24031): SELLER_FCM_PRIORITY orderId=208 priority=1 originalPriority=1
  12-24 13:15:29.344 I/SellerMessagingService(24031): SELLER_FGS_START_REQUESTED orderId=208
  12-24 13:15:29.367 I/SellerRingtoneFGS(24031):      SELLER_FGS_STARTED id=200208 orderId=208 type=mediaPlayback
  12-24 13:15:29.367 I/SellerRingtoneManager(24031):  SELLER_RINGTONE_REQUESTED orderId=208 maxRing=60s
  12-24 13:15:29.371 I/SellerRingtoneManager(24031):  SELLER_AUDIO_FOCUS_RESULT orderId=208 result=1
  12-24 13:15:29.375 I/SellerRingtoneManager(24031):  SELLER_AUDIO_ATTRIBUTES orderId=208 usage=USAGE_ALARM contentType=CONTENT_TYPE_SONIFICATION
  12-24 13:15:29.375 I/SellerRingtoneManager(24031):  SELLER_STREAM_VOLUME orderId=208 stream=STREAM_ALARM volume=15/16 ringerMode=2
  12-24 13:15:29.417 I/SellerRingtoneManager(24031):  SELLER_MEDIAPLAYER_PREPARED orderId=208 durationMs=2786 looping=true
  12-24 13:15:29.417 I/SellerRingtoneManager(24031):  SELLER_AUDIO_SESSION_ID orderId=208 sessionId=90761
  12-24 13:15:29.428 I/SellerRingtoneManager(24031):  SELLER_AUDIO_ROUTE orderId=208 route=default
  12-24 13:15:29.429 I/SellerRingtoneManager(24031):  SELLER_RINGTONE_STARTED orderId=208 timeout=60s isPlaying=true
  ```
- **User Physical Confirmation:** **`"hear the ringtone"`** ✅

---

## 5. Final Verdict

**PASS — Real Checkout Background Notification & Audible Repeating Ringtone Verified End-to-End (Order `#208`)!**

- All 3 core fixes are now live together and verified:
  1. **Local FCM allowlist** (Rider `#8` + Seller `#1` only; copied production tokens remain blocked).
  2. **Android 16 `SellerRingtoneForegroundService` (`mediaPlayback`) + `USAGE_ALARM` + `player.setVolume(1.0f, 1.0f)`** (`AUDIOFOCUS_REQUEST_GRANTED = 1`, `isPlaying=true`, `looping=true`).
  3. **Laravel `NewOrderNotification` / `OrderPlaced` serialization fix** (real checkouts now dispatch `data_only: true` + `seller_new_order`).
- **Next optional checks (whenever you're ready):** Test C (another app open), Test D (phone screen locked), and verify accepting/rejecting Order `#208` stops the ringtone immediately.
