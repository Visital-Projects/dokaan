# SELLER APP ACTUAL ORDER RINGTONE — STRICT READ-ONLY AUDIT REPORT

**Date:** 2026-12-24  
**Mode:** Strictly read-only audit (**no source code modified, no APKs rebuilt, no synthetic FCM sent, no DB or device settings changed**)  
**Real Checkout Tested:** Order **`#207`** (`cod`, `₹352.00`, `awaiting_store_response`, `created_at = 2026-12-24 13:06:03`)  
**Condition:** TEST B — `Dokaan Orders` minimized with Home button (NOT removed from recents)  
**Device:** `0025565BN000479` (Android 16 / API 36, `targetSdk=36`)

---

## 1. Executive Summary — **100% CONFIRMED ROOT CAUSE**

**Every real Customer App checkout (`#202`, `#204`, `#205`, `#206`, `#207`) drops the `seller_new_order` `data_only: true` payload inside Laravel and falls back to a generic `notification` + `data` message (`type: "order"`).**

Because Android intercepts `notification` + `data` payloads in the system tray when the app is minimized or locked:
- **`DokaanMessagingService.onMessageReceived()` is NEVER invoked.**
- **`SellerRingtoneForegroundService` is NEVER started.**
- **`RingtoneAlertManager` is NEVER called.**
- **Zero native ringtone audio plays.**

All previous synthetic tests passed because they called `FirebaseService::sendDataOnlyMessage()` directly, **bypassing `App\Notifications\NewOrderNotification`**.

---

## 2. Exact Root Cause in Backend Source Code

1. **`admin/app/Events/Order/OrderPlaced.php:10-16`:**
   ```php
   class OrderPlaced
   {
       use Dispatchable, InteractsWithSockets, SerializesModels;

       public Order $order;
       public object $orderItem;
       // NO public ?array $firebaseNotification = null; property!
   }
   ```
2. **`admin/app/Listeners/Order/NewOrderNotification.php:87,106`:**
   Sets a **dynamic** property `$event->firebaseNotification = [...]` (containing `'data_only' => true`, `'type' => 'seller_new_order'`, `'channel_id' => 'seller_new_order_ringtone_channel'`, `'sound' => 'new_order_audio'`) and calls `$user->notify(new \App\Notifications\NewOrderNotification($event))`.
3. **`admin/app/Notifications/NewOrderNotification.php:15,70-99`:**
   `NewOrderNotification` `implements ShouldQueue`. Laravel's `SerializesModels` drops the undeclared dynamic `$firebaseNotification` property during serialization/unserialization (even with `QUEUE_CONNECTION=sync`!).
   Therefore `empty($this->event->firebaseNotification)` is **`true`**, so `toFirebase()` executes the **fallback** (lines `86-99`):
   - **NO `'data_only' => true`**
   - **`'type' => NotificationTypeEnum::ORDER()`** (`"order"`, NOT `"seller_new_order"`)
   - **NO `channel_id: 'seller_new_order_ringtone_channel'`**
   - **NO `sound: 'new_order_audio'`**
   - **NO `max_ring_seconds: '60'`**
4. **`admin/app/Broadcasting/FirebaseChannel.php:35,54`:**
   Because `$message['data_only']` is empty/missing, `FirebaseChannel` calls **`sendBulkNotification()`** (standard `notification` + `data` FCM) instead of **`sendDataOnlyMessage()`**!

---

## 3. Live Evidence for Real Order `#207` (`13:06:03`)

### Database (`dokaan_db.orders`)
```text
id   status                   payment_method  total_payable  created_at
207  awaiting_store_response  cod             352.00         2026-12-24 13:06:03
206  awaiting_store_response  cod             608.00         2026-12-24 12:56:48
205  awaiting_store_response  cod             410.00         2026-12-24 12:39:04
```
*(Order `#205` also confirms live dynamic Rush Delivery pricing: `₹360 + ₹50 = ₹410.00`.)*

### Laravel Log (`admin/storage/logs/laravel.log`)
```text
[2026-12-24 13:06:03] local.INFO: getPaymentSummary starting {"cart_id":2,"latitude":20.22284337,"longitude":85.72664659,"promo_code":null}
[2026-12-24 13:06:07] local.WARNING: Firebase sendBulkNotification blocked unapproved tokens by local allowlist guard {"requested":5,"allowed":0,"blocked":5}
[2026-12-24 13:06:09] local.WARNING: Firebase sendBulkNotification blocked unapproved tokens by local allowlist guard {"requested":4,"allowed":1,"blocked":3}
```
- **Smoking gun:** Line at `13:06:09` logged **`Firebase sendBulkNotification`**, NOT `sendDataOnlyMessage`!
- **`allowed: 1, blocked: 3`** proves Seller `#1`'s fresh token (`id=98`, `dEKLVE8l...77qZ4Q`) WAS allowlisted and sent — **with the wrong fallback payload**.

### Physical Device `logcat` & `dumpsys` (`0025565BN000479`)
- **`logcat` (`SellerMessagingService`, `SellerRingtoneFGS`, `SellerRingtoneManager`):** **COMPLETELY EMPTY** (zero invocations!).
- **`dumpsys notification`:** Only Flutter-polled local notifications `id=322` and `id=323` on **`dokaan_order_alerts_channel_v2`** — **NO** native notification `id=1200207` on **`seller_new_order_ringtone_channel`**.
- **`dumpsys activity services`:** `DokaanMessagingService` had `startForegroundCount=0`.

---

## 4. Failure Stage Classification

| Candidate Cause | Classification | Evidence |
|---|---|---|
| **Fallback payload in `NewOrderNotification::toFirebase()` (dynamic `$firebaseNotification` lost on `OrderPlaced`)** | **CONFIRMED** | `laravel.log` shows `sendBulkNotification` (`allowed: 1, blocked: 3`) at `13:06:09`; `logcat` shows 0 native invocations |
| Actual checkout did not dispatch FCM | **RULED OUT** | Dispatched at `13:06:09`, 6s after Order `#207` created at `13:06:03` |
| Local allowlist blocked Seller token | **RULED OUT** | `allowed: 1, blocked: 3` |
| Wrong Seller APK installed | **RULED OUT** | `lastUpdateTime=2026-12-24 12:48:15`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK: granted=true` |
| Device volume / DND muted | **RULED OUT** | `volume_alarm=15`, `volume_ring=16`, `volume_notification=16`, `zen_mode=0` |
| Native `SellerRingtoneForegroundService` failure | **RULED OUT (for #207)** | Never called at all (`startForegroundCount=0`) |
| Flutter/native overlap guard bug | **UNVERIFIED** | Not reached because native FCM never fired |
| Conditions A (Open), C (Other app open), D (Phone locked) | **UNVERIFIED** | Blocked by the same backend fallback bug until fixed |

---

## 5. Recommended Minimum Fix (Backend Only — NO APK Rebuild Needed!)

1. **`admin/app/Events/Order/OrderPlaced.php`:** Add `public ?array $firebaseNotification = null;` so it exists explicitly on the event.
2. **`admin/app/Notifications/NewOrderNotification.php`:** Pass `public ?array $firebaseNotification = null` directly as a constructor parameter to `NewOrderNotification` (`__construct($event, ?array $firebaseNotification = null)`) — **never rely on a dynamic property on a `SerializesModels` event!** In `toFirebase()`, prefer `$this->firebaseNotification` (and fall back cleanly to building the `seller_new_order` `data_only: true` payload for sellers even if omitted).
3. **`admin/app/Listeners/Order/NewOrderNotification.php`:** Pass `$firebasePayload` explicitly into `new \App\Notifications\NewOrderNotification($event, $firebasePayload)`.
4. Add a PHPUnit test verifying that a serialized/unserialized `NewOrderNotification` for a seller still returns **`data_only: true`**, **`type: 'seller_new_order'`**, and calls **`sendDataOnlyMessage()`** (NOT `sendBulkNotification()`).

**Status:** Strictly read-only audit complete. **No code or APK modified.** Awaiting your approval to apply this 3-file backend fix and retest with a real Customer App COD order (Test B minimized, Test C another app open, Test D screen locked).
