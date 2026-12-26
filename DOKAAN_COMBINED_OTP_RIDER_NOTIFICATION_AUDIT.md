# COMPLETE LOCAL SYSTEM AUDIT — SELLER OTP + MULTI-RIDER NOTIFICATION + CUSTOM RINGTONE + FIRST ACCEPT

**Audit Date:** 2026-12-21  
**Project Root:** `D:\dokaan updated`  
**Mode:** Strictly Read-Only (no code, DB, migration, Docker, `.env`, Firebase, Android, or ringtone modifications)  
**Prior Audits Re-Verified:** [DELIVERY_OTP_AUDIT_REPORT.md](file:///D:/dokaan%20updated/DELIVERY_OTP_AUDIT_REPORT.md), [SELLER_LEVEL_DELIVERY_OTP_FINAL_AUDIT.md](file:///D:/dokaan%20updated/SELLER_LEVEL_DELIVERY_OTP_FINAL_AUDIT.md)  
**Scope:** `admin` (Laravel 12), `web` (Next.js 16), `customer app` (Flutter), `rider app` (Flutter), `ringtone/`, Docker Compose, MySQL 8.0 (`dokaan_db`)

---

## 1. Executive Summary

Both **Feature A (Seller-Controlled, Order-Level Delivery OTP)** and **Feature B (Multi-Rider Notification + Custom Ringtone + First-Accept-Wins)** fit cleanly onto Dokaan's existing architecture. Much of the foundation already exists:

- **Feature A:** Order creation already generates **one shared 6-digit OTP per checkout order**, customer/web UIs already render a consolidated OTP banner, and hyperlocal checkout assigns a single rider (`orders.delivery_boy_id`). Moving the toggle from `products.requires_otp` to `sellers.delivery_otp_enabled` and snapshotting onto `orders` is straightforward.
- **Feature B:** `OrderObserver::updated()` **already** broadcasts `OrderReadyForPickupNotification` once per checkout order to all verified/active riders in the zone. The Rider Flutter app **already** uses `firebase_messaging` + `flutter_local_notifications` with a custom `res/raw/notification.mp3` channel.

**Critical blockers discovered during this audit (must be addressed during implementation):**
1. **All three client apps point to production (`https://admin.dokaan.in`)**, not local `http://localhost:8090`.
2. **Firebase service account JSON is MISSING locally** (`admin/storage/app/private/settings/service-account-file.json`), so local FCM sends currently fail silently with `'Firebase is not configured'`.
3. **Android cleartext HTTP is not configured** in Rider `AndroidManifest.xml` (blocks `http://10.0.2.2:8090` / LAN IP on Android 9+).
4. **No row lock on `acceptOrder()`** (`DeliveryBoyOrderApiController.php:119-141`) — simultaneous accepts can race.
5. **No remote ringtone-stop / order-accepted cancellation event** exists yet, and `FirebaseService.php` uses `->withDefaultSounds()` with no `AndroidConfig` channel/sound targeting or data-only silent push method.
6. **CRITICAL empty-OTP fallback bypass** in `OrderService.php:1902-1923` remains active.

**Final Verdict:** **CONDITIONAL GO** — see Section 28.

---

## 2. Current Local Architecture (Verified Live)

| Service / Component | Status / Config | Evidence | Confidence |
|---|---|---|---|
| **Laravel Admin & Seller Panel & API** | Running in Docker (`dokaan_app` + `dokaan_web`), `http://localhost:8090` (`/admin/login`, `/seller/login`, `/api`) | `admin/docker-compose.yml:1-38`, verified HTTP `200`/`302` | **CONFIRMED** |
| **MySQL 8.0** | Running (`dokaan_db`, healthy), host `localhost:3307` → container `3306` | `admin/docker-compose.yml:40-58` | **CONFIRMED** |
| **phpMyAdmin** | Running (`dokaan_phpmyadmin`), `http://localhost:8081` | `admin/docker-compose.yml:60-74`, verified HTTP `200` | **CONFIRMED** |
| **Queue Connection** | `QUEUE_CONNECTION=sync` (in Docker & `.env`) | `admin/docker-compose.yml:21` | **CONFIRMED** |
| **Next.js Storefront (`web`)** | Currently configured for **production** `https://admin.dokaan.in/api` | `web/.env` | **CONFIRMED** |
| **Customer App (Flutter)** | Currently configured for **production** `https://admin.dokaan.in/api/` | `customer app/.../lib/config/constant.dart:2` | **CONFIRMED** |
| **Rider App (Flutter)** | Currently configured for **production** `https://admin.dokaan.in` | `rider app/.../lib/config/constant.dart:3-5` | **CONFIRMED** |
| **Android Emulator Networking** | Requires `http://10.0.2.2:8090` + debug cleartext HTTP permission | `AndroidManifest.xml` lacks `usesCleartextTraffic` / `network_security_config` | **CONFIRMED** |
| **Physical Device Networking** | Requires reachable LAN IP (e.g. `http://<host-lan-ip>:8090`) via environment/build flag — never hardcoded | Windows host firewall must allow inbound `8090` | **CONFIRMED** |
| **Firebase Service Account (local)** | **MISSING** at `admin/storage/app/private/settings/service-account-file.json` | `FirebaseService.php:19`, file lookup empty | **CONFIRMED** |

*Note: Local API & MySQL traffic stay completely on your machine/LAN. FCM push delivery ALWAYS routes through Google's cloud servers over the internet even when Laravel runs locally.*

---

## 3. Existing OTP Architecture (Re-Verified)

- **Trigger:** `products.requires_otp` (`tinyint(1) default 0`; `5` of `11,528` products enabled).
- **Generation:** `OrderService::createOrderItemsAndSellerOrders()` (`admin/app/Services/OrderService.php:543-546`) generates **one** 6-digit code via `mt_rand(100000, 999999)` at order creation, copying it onto each `order_items.otp` row whose product has `requires_otp = 1` (`line 723`).
- **Storage:** Plaintext `order_items.otp` and `order_items.otp_verified` (`orders` has NO OTP columns).
- **Display:** Consolidated at order level via `OrderResource.php:57`, Customer App `DeliveryVerificationOtpCard` (`order_detail_page.dart:145-150`), and Web `OrderDetailView/index.tsx:228-284`.
- **Verification:** `PUT /api/delivery-boy/order-items/{orderItemId}/status` (`routes/delivery-boy-api.php:47`) → `DeliveryBoyOrderApiController::updateOrderItemStatus()` (`lines 380-408`) → `OrderService::updateOrderItemStatusByDeliveryBoy()` (`lines 1856-1958`).
- **Empty-OTP Bypass (CRITICAL):** Lines `1902-1911` & `1921-1923` accept **any** 6-character string if `requires_otp = 1` and no item in the order has a stored OTP.

---

## 4. Seller OTP Toggle Feasibility

- **Entity:** `sellers` table (NOT `stores` — DB has `2` sellers and `3` stores, so `1` seller owns multiple stores).
- **New Column:** `sellers.delivery_otp_enabled TINYINT(1) NOT NULL DEFAULT 0`.
- **Auth & Ownership:** Resolved server-side via `User::seller()` (`admin/app/Models/User.php:100-118`), supporting owner (`sellers.user_id`) and staff (`seller_user` pivot). Never accept `seller_id` from request payload.
- **Exact Toolbar Location:** `admin/resources/views/seller/products/index.blade.php:31-112`:
  - Place `[Delivery OTP: ON/OFF]` inside `.card-actions > .row.g-2`, immediately **before** `@if($createPermission ?? false)` (left of **Bulk Upload**), so it works regardless of product creation limits.
- **Product-Level Removal:** Safe to remove `Requires OTP` dropdown from `admin/resources/views/seller/products/form.blade.php:322-348` and `admin/resources/views/admin/products/show.blade.php:304-308`. `StoreUpdateProductRequest.php:58` is `nullable|boolean`, and `ProductService.php:62, 581, 842` defaults omitted values to `0`. Keep the `products.requires_otp` column deprecated for backward compatibility.

---

## 5. Multi-Seller OTP Compatibility

| Case | Result with Order-Level Snapshot |
|---|---|
| Seller 1 ON, Seller 2 OFF | `orders.delivery_otp_required = true` → **1** 6-digit OTP |
| Seller 1 OFF, Seller 2 ON | `orders.delivery_otp_required = true` → **1** 6-digit OTP |
| Seller 1 ON, Seller 2 ON | `orders.delivery_otp_required = true` → **1** 6-digit OTP |
| Seller 1 OFF, Seller 2 OFF | `orders.delivery_otp_required = false` → **0** OTPs |
| Single seller ON / OFF | `1` OTP / `0` OTPs |
| Toggle flipped after checkout | Existing orders unaffected (snapshot frozen at order creation) |

Snapshot expression in `OrderService::createOrderItemsAndSellerOrders()` (`line 544`):
```php
$otpRequired = $cart->items->contains(
    fn ($item) => (bool) ($item->store?->seller?->delivery_otp_enabled ?? false)
);
```
`seller_orders` has no rider or status column, and `ShippingParcel` is unused (`0` rows, zero controller/service references). Single-rider hyperlocal checkout works cleanly across multiple sellers.

---

## 6. Existing Rider Assignment Architecture

Live `dokaan_db` verification:
- `delivery_boys` total: **`7`**
- `delivery_boys` **verified + active** (all in `delivery_zone_id = 1`): **`5`** *(+ 1 rejected/inactive, 1 pending/inactive)*
- `delivery_zones` total: **`1`** (common pool for both sellers)
- `user_fcm_tokens`: **`95`** tokens across **`44`** distinct users
- Assignment column: `orders.delivery_boy_id` (nullable FK) + `delivery_boy_assignments` (`order_id`, `delivery_boy_id`, `order_item_id = null`, `status`).
- Anomaly observed: `order_id = 53` has `2` `delivery_boy_assignments` rows, both for the **same** `delivery_boy_id = 4` (indicates missing uniqueness/lock guard in `acceptOrder()`).

---

## 7. Multi-Rider Notification Feasibility

**Already implemented at its core:**
- `OrderObserver::updated()` (`admin/app/Observers/OrderObserver.php:17-51`) fires when `orders.status` changes to `READY_FOR_PICKUP`.
- Queries all `DeliveryBoy` rows matching `delivery_zone_id`, `verification_status = 'verified'`, and `status = true` (**BUG:** enum column is `'active'/'inactive'`; change to `->where('status', 'active')`!).
- Calls `$user->notify(new OrderReadyForPickupNotification($order))` **once per checkout order per eligible rider** — does NOT duplicate per seller or product.
- **Null-safety bug:** `OrderObserver.php:35` accesses `$user->id` before checking `if ($user)`.
- **Performance/sync note:** `OrderReadyForPickupNotification::via()` (`line 23`) includes `'mail'` alongside `'database'` and `FirebaseChannel::class`. With `QUEUE_CONNECTION=sync` in local Docker, slow SMTP mail delivery can block the seller's status update and delay FCM delivery!

---

## 8. First-Accept-Wins Feasibility

**Current gap (`DeliveryBoyOrderApiController.php:119-141`):**
- `acceptOrder()` wraps operations in `DB::beginTransaction()`, **but does NOT call `->lockForUpdate()`** on the `Order` query!
- Under simultaneous accepts by Rider 1 and Rider 2, both transactions can read `delivery_boy_id IS NULL`, and the second write can overwrite the first and create duplicate `DeliveryBoyAssignment` rows.

**Required fix:**
- Use `Order::where('id', $orderId)->where('delivery_zone_id', $deliveryBoy->delivery_zone_id)->whereNull('delivery_boy_id')->where('status', OrderStatusEnum::READY_FOR_PICKUP())->lockForUpdate()->first()` (or an atomic conditional `UPDATE` checking `affectedRows === 1`).
- Also enforce a DB-level guard / check for existing active `delivery_boy_assignments` row on the same `order_id`.
- On successful accept, return `200` to the winner and `409 Conflict` (or `success: false`, clear message `"Order already accepted by another rider"`) to all others.
- **Note bug at `DeliveryBoyOrderApiController.php:189`:** `$orderItem->store->seller->user = $order->user;` accidentally mutates the seller's user reference in memory to the customer before dispatching `OrderStatusUpdated`.

---

## 9. Custom Ringtone Asset Analysis

Inspected directly at `D:\dokaan updated\ringtone\freesound_community-telephone-electronic-42654.mp3`:

| Property | Verified Value |
|---|---|
| Filename | `freesound_community-telephone-electronic-42654.mp3` |
| File Size | `84,960` bytes (~83 KB) |
| Format / Header | `FF F3 E4 64` → **MPEG-2 Layer III (MP3)**, no CRC |
| Sample Rate | `24,000 Hz` |
| Bitrate | `160 kbps` (CBR frame length: `480 bytes`, `177` frames) |
| Channels | Joint Stereo |
| Duration | **`~4.25 seconds`** (`177 × 576 / 24,000 = 4.248 s`) |
| Android Compatibility | **YES** — **MUST copy/rename** to lowercase `[a-z0-9_]` without hyphens (e.g. `android/app/src/main/res/raw/new_order_ringtone.mp3`) |
| iOS Compatibility | **YES** — copy to Xcode bundle (`Runner/new_order_ringtone.mp3`), ≤ 30 s limit easily satisfied (4.25 s) |

*Original file in `D:\dokaan updated\ringtone\` stays untouched.*

---

## 10. Background Notification Feasibility (Rider App)

Current Rider app setup (`pubspec.yaml`, `AndroidManifest.xml`, `notification_manager.dart`):
- `minSdkVersion="23"`, `targetSdkVersion="34"`.
- Dependencies: `firebase_messaging: ^16.1.1`, `flutter_local_notifications: ^19.5.0`, `flutter_background_service: ^5.0.5`. (No `audioplayers` / `just_audio` package currently installed.)
- Permissions present: `INTERNET`, `POST_NOTIFICATIONS`, `WAKE_LOCK`, `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `ACCESS_FINE/COARSE/BACKGROUND_LOCATION`.
- Existing Android channel: `'high_importance_channel'` (`notification_manager.dart:119-126`) using `RawResourceAndroidNotificationSound('notification')` (`res/raw/notification.mp3`).
- **Two existing gaps:**
  1. `firebaseMessagingBackgroundHandler` (`notification_manager.dart:365-372`) creates `AndroidNotificationDetails` **without** specifying `sound: RawResourceAndroidNotificationSound(...)`.
  2. When `message.notification != null`, line `397` skips local display, relying on Android's system channel sound — which requires **both** a dedicated channel ID (e.g. `new_order_ringtone_channel`) created on the client AND matching `android.notification.channel_id` sent from Laravel `FirebaseService`! (Android caches channel sound immutably once created.)
  3. `_onNotificationTapped` (`notification_manager.dart:259-262`) is currently an empty stub.
  4. `AndroidManifest.xml:52-54` sets `firebase_messaging_auto_init_enabled = false`, so token init depends on `NotificationManager.initialize()`.

---

## 11. Locked-Screen Ringtone Limitations (Platform-Honest Matrix)

| App / Device State | Supported Behavior | Reliability |
|---|---|---|
| **App open (foreground)** | Custom ringtone (loopable bounded audio via `audioplayers`/`just_audio` OR notification sound) + in-app Accept modal | **HIGH** |
| **App minimized (background)** | High-priority FCM + custom notification channel sound (`new_order_ringtone.mp3`, 4.25 s) | **HIGH** (if channel & permission enabled) |
| **Phone locked / Screen off** | High-priority FCM wakes device & plays channel sound (`4.25 s`) once (or short repeating notification while permitted); **do NOT misuse Call/Alarm/FullScreenIntent categories** | **MEDIUM–HIGH** (OEM battery savers can delay) |
| **App process terminated (swiped away)** | System displays FCM `notification` payload using the pre-created channel sound | **MEDIUM–HIGH** |
| **App force-stopped (Android Settings)** | OS blocks all broadcasts & FCM until user manually relaunches app | **NONE** (OS restriction) |
| **Device offline** | FCM queues up to TTL; no alert until reconnected (must check `offer_expires_at` on receipt!) | **DEFERRED** |
| **Notifications disabled / DND** | Sound suppressed by OS | **NONE** (user setting) |

---

## 12. Remote Ringtone Stop Feasibility

When Rider 2 accepts Order `#1001`, Riders 1, 2, 3, and 4 should stop alerting:
1. Backend sends a **high-priority data-only FCM event** (`type: 'order_offer_cancelled'`, `order_id: '1001'`) to all notified rider tokens **plus** calls `cancel(notificationId)` on each client using a **deterministic notification ID derived from `order_id`**.
2. For **foreground** apps, stop local audio player immediately and remove Order `#1001` from Available Orders.
3. For **background/locked** devices, FCM data cancellation is **best-effort** (Doze/battery restrictions can delay it) — therefore ALWAYS pair remote stop with:
   - **Bounded ringtone duration** (e.g., max 20–30 s in foreground, single 4.25 s channel sound in background), and
   - **Server-side offer expiration** (`offer_expires_at` in payload so late FCM messages are silently ignored).

---

## 13. Local Firebase Integration

- `FirebaseService.php:19` reads `storage_path('app/private/settings/service-account-file.json')` — **currently missing locally**.
- **Required for local FCM testing:** Place the dev Firebase Admin SDK JSON at that exact path (keep it `.gitignore`d; never commit or expose it).
- Update `FirebaseService.php` to support:
  - `AndroidConfig` with `priority: 'high'`, `notification.channel_id`, `notification.sound`, `notification.tag` (for dedupe/replacement by `order_{id}`).
  - `ApnsConfig` with `aps.sound = 'new_order_ringtone.mp3'`.
  - A dedicated `sendDataOnlyMessage()` method for `order_offer_cancelled` ringtone-stop events.
  - Mask raw FCM tokens in error logs (`line 86`).

---

## 14–18. Component Impact Summary

- **14. Customer App (`customer app`):** Update `constant.dart` baseUrl for local dev (via `--dart-define`); update `order_detail_model.dart` (`delivery_otp_required`, `delivery_otp_verified`) and `order_detail_page.dart` banner gate.
- **15. Rider App (`rider app`):** Update `constant.dart` baseUrl (via `--dart-define`); add debug `network_security_config.xml` for `10.0.2.2`/LAN HTTP; add `res/raw/new_order_ringtone.mp3`; create `new_order_ringtone_channel`; wire `order_offer_cancelled` cancellation + deterministic notification ID; fix `_onNotificationTapped` stub; handle `409`/already-accepted gracefully; update `order_details_page.dart` & `item_card.dart` to gate OTP on order-level state.
- **16. Seller Panel (`admin`):** Add `[Delivery OTP: ON/OFF]` switch left of Bulk Upload in `seller/products/index.blade.php` + AJAX handler in `public/assets/js/product.js`; remove `Requires OTP` from `seller/products/form.blade.php` and `bulk_upload.blade.php` docs.
- **17. Admin Panel (`admin`):** Hide or label legacy `requires_otp` badge in `admin/products/show.blade.php`.
- **18. Next.js Storefront (`web`):** Configure local `.env.local` (`NEXT_PUBLIC_API_URL=http://localhost:8090/api`, `NEXT_PUBLIC_ADMIN_PANEL_URL=http://localhost:8090`); update `OrderDetailView/index.tsx` & `src/types/ApiResponse/index.ts` to use order-level `delivery_otp_required` / `delivery_otp_verified`.

---

## 19. Database Migration Requirements (Minimal & Additive — NOT Executed)

- **`sellers`**: add `delivery_otp_enabled` (`boolean`, `NOT NULL`, `default(false)`).
- **`orders`**: add `delivery_otp_required` (`boolean`, `default(false)`), `delivery_otp` (`text`, `nullable`, encrypted cast), `delivery_otp_hash` (`string(64)`, `nullable`), `delivery_otp_verified_at` (`timestamp`, `nullable`), `delivery_otp_expires_at` (`timestamp`, `nullable`), `delivery_otp_attempts` (`unsignedTinyInteger`, `default(0)`).
- **`order_offers` (optional minimal tracking table for dedupe/expiry/audit — recommended):** `id`, `order_id`, `delivery_boy_id`, `status` (`offered`/`accepted`/`expired`/`cancelled`), `notified_at`, `responded_at`, `expires_at`, `UNIQUE(order_id, delivery_boy_id)`. *(Alternatively, reuse `delivery_boy_assignments` only for accepted orders and add `offer_expires_at` on `orders`.)*
- **Keep deprecated columns:** `products.requires_otp`, `order_items.otp`, `order_items.otp_verified` (zero data loss).

---

## 20. Security Findings

| # | Finding | Severity | Location |
|---|---|---|---|
| 1 | Empty-OTP fallback bypass accepts any 6-char string | **CRITICAL** | `OrderService.php:1902-1923` |
| 2 | Race condition in `acceptOrder()` (missing `lockForUpdate()`) | **HIGH** | `DeliveryBoyOrderApiController.php:119-141` |
| 3 | No delivery OTP attempt limit / brute-force protection | **HIGH** | `OrderService.php:1885-1928` |
| 4 | Non-CSPRNG `mt_rand()` instead of `random_int()` | **HIGH** | `OrderService.php:545, 723` |
| 5 | Auth SMS OTP logged in plaintext (separate login flow) | **HIGH** | `OtpApiController.php:123,130`; `OtpService.php:192` |
| 6 | Raw FCM token logged on send error | **MEDIUM** | `FirebaseService.php:86` |
| 7 | Non-atomic OTP verify + order status update | **MEDIUM** | `OrderService.php:1926-1927, 1030` |
| 8 | Plaintext delivery OTP storage & `===` comparison | **MEDIUM** | `OrderService.php:723, 1896` |
| 9 | No OTP expiration or verification audit log | **MEDIUM** | `order_items` / `OrderService.php` |
| 10 | `OrderObserver` uses `status = true` on enum column & dereferences `$user->id` before null check | **MEDIUM** | `OrderObserver.php:28, 35` |
| 11 | `acceptOrder()` overwrites `$orderItem->store->seller->user = $order->user` | **MEDIUM** | `DeliveryBoyOrderApiController.php:189` |

---

## 21. Failure Recovery Matrix

| Scenario | Expected Behavior & Recovery |
|---|---|
| Two riders accept simultaneously | Row lock serializes requests; winner gets `200`, loser gets `409` and refreshes list |
| Wrong / expired / missing OTP | Rejected without bypass; attempts incremented; locked after max attempts |
| Reused OTP on verified order / other order | Verified order proceeds without re-prompt; cross-order OTP always rejected |
| Rider offline during offer | FCM delayed; on receipt, app checks `offer_expires_at` / fetches order status before ringing |
| App force-stopped / notifications off | OS blocks sound; rider sees order when manually opening Available Orders |
| Order cancelled before/after accept | Server rejects accept/verify; sends `order_offer_cancelled` data push |
| Rider logged out | Delete/deactivate `user_fcm_tokens` row on logout so stale devices stop receiving offers |
| Seller flips OTP after checkout | Existing orders keep snapshotted `delivery_otp_required` |
| Physical phone can't reach `localhost` | Use `--dart-define` with host LAN IP + allow TCP `8090` in Windows Firewall |

---

## 22. Exact File Change List (Not Applied)

- **DB Migrations:** new additive migration for `sellers`, `orders`, and optional `order_offers`. *(Risk: LOW)*
- **Laravel Backend:** `Seller.php`, `Order.php`, `ProductController.php`, `routes/seller-route.php`, `OrderService.php` *(HIGH)*, `DeliveryBoyOrderApiController.php` *(HIGH)*, `OrderObserver.php` *(MEDIUM)*, `FirebaseService.php` *(MEDIUM)*, `OrderReadyForPickupNotification.php`, `OrderResource.php`, `DeliveryBoyOrderResource.php`.
- **Seller/Admin UI:** `seller/products/index.blade.php`, `public/assets/js/product.js`, `seller/products/form.blade.php`, `seller/products/bulk_upload.blade.php`, `admin/products/show.blade.php`.
- **Rider App (Flutter/Android/iOS):** `pubspec.yaml`, `lib/config/constant.dart`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/debug/res/xml/network_security_config.xml` *(new)*, `android/app/src/main/res/raw/new_order_ringtone.mp3` *(copied/renamed)*, `lib/utils/notification_manager.dart`, `lib/screens/feed_page/view/order_detail/order_details_page.dart`, `lib/screens/feed_page/widgets/orderdetails_widgets/item_card.dart`, logout token cleanup.
- **Customer App (Flutter):** `lib/config/constant.dart`, `lib/screens/my_orders/model/order_detail_model.dart`, `lib/screens/my_orders/view/order_detail_page.dart`.
- **Next.js Website (`web`):** `.env.local` *(dev only, untracked)*, `src/views/OrderDetailView/index.tsx`, `src/types/ApiResponse/index.ts`.
- **Docker / Local Config:** No Dockerfile changes required; place dev Firebase JSON at `admin/storage/app/private/settings/service-account-file.json` (untracked).

---

## 23. Testing Matrix

### Automated (Backend Feature/Concurrency Tests)
- Seller OTP: ON, OFF, mixed multi-seller (ON+OFF, OFF+ON, ON+ON, OFF+OFF), toggle persistence, cross-seller authorization denial, snapshot immutability after checkout.
- Order OTP: single/multiple products, wrong/expired/missing/reused OTP, attempt lockout, legacy fallback, transaction rollback.
- Multi-Rider: Seller 1/2/multi-seller order notifies all eligible riders once each; rejects inactive/unverified riders.
- Acceptance: first-accept-wins, simulated concurrent accept (only 1 succeeds), cancelled order, already-assigned order, unauthorized rider.

### Physical Device / Emulator Tests
- Local connectivity: Docker Laravel (`localhost:8090`), Next.js (`localhost:8090/api`), Android emulator (`10.0.2.2:8090`), physical phone (`http://<LAN-IP>:8090`).
- Ringtone & FCM: foreground, background, locked screen, screen off, notification denied, device offline, remote cancellation on non-winning devices, stale FCM after assignment.

---

## 24. Recommended Implementation Sequence

1. **Local dev wiring:** Dev Firebase JSON + configurable `--dart-define` API URLs + Android debug cleartext config + `web/.env.local`.
2. **DB migration & Models** (`sellers`, `orders`, optional `order_offers`).
3. **Feature A backend & security hardening** (`OrderService`, `DeliveryBoyOrderApiController`, `OrderResource`, `ProductController`, seller toggle route).
4. **Feature B backend** (`OrderObserver` enum/null fix, `acceptOrder` `lockForUpdate()`, `FirebaseService` Android/APNs custom channel + data-only cancel push).
5. **Seller/Admin UI** (toggle left of Bulk Upload, remove `Requires OTP` dropdown).
6. **Next.js storefront & Customer App** (order-level OTP display).
7. **Rider App** (copy/rename ringtone, new channel, foreground audio + remote stop, order-level OTP prompt, tap handler fix).
8. **Automated + physical-device testing.**

---

## 25. Rollback Strategy

- Revert code commits without dropping legacy DB columns (`products.requires_otp`, `order_items.otp`, `order_items.otp_verified`).
- Existing Android channel `'high_importance_channel'` remains intact if reverting away from `'new_order_ringtone_channel'`.
- Additive migration `down()` safely removes only new columns/tables if rolling back before production reliance.

---

## 26. Risk Assessment

- **Overall Risk:** **MEDIUM–HIGH** (touches core checkout, delivery completion, rider race-condition locking, and push notification delivery).
- **Highest Risk Areas:** `acceptOrder()` concurrency lock, `OrderService` OTP verification transaction/bypass removal, and OEM-dependent Android locked-screen notification behavior.

---

## 27. Estimated Complexity

**Classification: MEDIUM–LARGE**
- **Feature A (Seller-level OTP):** MEDIUM
- **Feature B (Multi-rider + custom ringtone + remote stop + first-accept locking):** MEDIUM
- **Combined across 4 apps + Android/iOS + Firebase:** **MEDIUM–LARGE**

---

## 28. Final Verdict

> **Verdict: CONDITIONAL GO**  
> **Confidence Level: HIGH (95%+)** — verified directly against source files across `admin`, `web`, `customer app`, `rider app`, `ringtone/`, and the live `dokaan` MySQL schema.

**Conditions required to proceed safely:**
1. Configure local dev networking (`10.0.2.2` / LAN IP via `--dart-define`, debug cleartext config, `web/.env.local`).
2. Supply the local Firebase Admin service-account JSON for `FirebaseService.php`.
3. Fix the **CRITICAL** empty-OTP bypass and **HIGH** `acceptOrder()` race condition in the same implementation pass.
4. Copy/rename `freesound_community-telephone-electronic-42654.mp3` to a valid Android `res/raw/` name (e.g. `new_order_ringtone.mp3`) and target a dedicated immutable Android notification channel.

**STOPPED — awaiting your explicit approval before implementing any changes.**
