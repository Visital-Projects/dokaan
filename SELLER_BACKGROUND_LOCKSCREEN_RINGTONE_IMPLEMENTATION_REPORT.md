# AUTOMATIC SELLER NOTIFICATIONS & NATIVE BACKGROUND LOOPING RINGTONE — IMPLEMENTATION REPORT

**Date:** 2026-12-24  
**Project Root:** `D:\dokaan updated`  
**Seller App:** `D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main` (`com.dokaan.orderapp.dokaan_order_app` / `Dokaan Orders`)  
**Laravel Backend:** `D:\dokaan updated\admin`  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Final Verdict:** **`PARTIAL PASS — Full Backend + Native Android + Flutter Implementation Built & Installed; Restart Docker Desktop to Run PHPUnit, Register Seller Token & Live Checkout Test`**

---

## 1. Complete Architecture

```text
Customer checkout (Customer App / Next.js Website)
  └─► OrderService fires OrderPlaced
        └─► App\Listeners\Order\NewOrderNotification::handle()
              └─► DB::afterCommit(...)  [never fires on rollback]
                    └─► Cache::add("seller_new_order_dispatched:{orderId}:{sellerId}", 30m)
                          └─► High-priority data-only FCM (type: seller_new_order)
                                └─► DokaanMessagingService.kt (native Kotlin, no MainActivity needed)
                                      ├─► RingtoneAlertManager.kt (loops res/raw/new_order_audio.aac, 60s cap)
                                      └─► Branded Dokaan notification (seller_new_order_ringtone_channel, id=200000+orderId)

Seller accepts / rejects (Dokaan Orders App OR Web Seller Panel)
  └─► OrderService::updateOrderStatusAndRelatedEntities() commits
        ├─► App stops native ringtone immediately on local action
        └─► Backend dispatchSellerOfferCancellationIfResolved()
              └─► If zero pending/awaiting_store_response items remain for THAT seller:
                    └─► High-priority data-only FCM (type: seller_order_offer_cancelled)
                          └─► DokaanMessagingService.kt stops ringtone & cancels notification 200000+orderId

Seller marks order as Preparing
  └─► Existing OrderObserver (READY_FOR_PICKUP) dispatches Rider App alerts (100% preserved)
```

---

## 2. Files Created & Modified

### Laravel Backend (`D:\dokaan updated\admin\`)
- **`routes/seller-api.php`** (modified) — Added authenticated, ownership-enforced:
  - `POST /api/seller/fcm-token` (`FcmTokenApiController::store`)
  - `DELETE /api/seller/fcm-token` (`FcmTokenApiController::destroy`)
- **`app/Listeners/Order/NewOrderNotification.php`** (modified) — Wrapped seller notification dispatch in `DB::afterCommit()`, added per-`(order_id, seller_id)` deduplication with `Cache::forget()` on failure so retries work, switched seller payload to `data_only: true` (`type: 'seller_new_order'`, `channel_id: 'seller_new_order_ringtone_channel'`, `sound: 'new_order_audio'`, `max_ring_seconds: '60'`, zero customer address/phone/OTP exposure).
- **`app/Services/OrderService.php`** (modified) — Added post-commit `dispatchSellerOfferCancellationIfResolved(int $orderId, int $sellerId, string $reason)` sending `seller_order_offer_cancelled` exclusively to that seller's devices when no pending items remain for that seller (covers both mobile app and web Seller Panel).
- **`tests/Feature/SellerOrderNotificationTest.php`** (created) — Feature tests verifying branded non-sensitive seller payload and seller-scoped cancellation.

### Seller App (`D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main\`)
- **`android/app/build.gradle.kts`** (modified) — Added `firebase-bom:35.2.0` + `firebase-messaging` (matching `firebase_core 5.2.0`) so native Kotlin compiles against `com.google.firebase.messaging.*`.
- **`android/app/src/main/AndroidManifest.xml`** (modified) — Registered `.DokaanMessagingService`, removed duplicate `FlutterFirebaseMessagingService`, set `default_notification_icon = @drawable/ic_notification`, `default_notification_channel_id = seller_new_order_ringtone_channel`.
- **`android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/RingtoneAlertManager.kt`** (created) — Loops `res/raw/new_order_audio.aac` with `USAGE_ALARM`, transient audio focus, silent/vibrate/DND respect, 60s bounded timeout, `activeOrderIds` + `resolvedOrderIds` duplicate suppression, clean `MediaPlayer` release.
- **`android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/DokaanMessagingService.kt`** (created) — Handles `seller_new_order` and `seller_order_offer_cancelled` natively without requiring `MainActivity`.
- **`android/app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/MainActivity.kt`** (modified) — Exposes `MethodChannel('com.dokaan.orders/ringtone_alert')`.
- **`android/app/src/main/res/drawable-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_notification.png`** (created) — Official Dokaan monochrome small notification icons.
- **`android/app/src/main/res/drawable-nodpi/ic_notification_large.png`** (created) — Official Dokaan coloured large icon (`192×192`).
- **`lib/services/api_constants.dart`** & **`lib/services/api_service.dart`** (modified) — Added `registerFcmToken()` and `removeFcmToken()` calling `/seller/fcm-token`.
- **`lib/services/notification_service.dart`** (modified) — Added `seller_new_order_ringtone_channel`, native MethodChannel bridge, authenticated `syncFcmTokenWithBackend()` / `removeFcmTokenFromBackend()`, token refresh listener, masked logging, and foreground handling of `seller_new_order` & `seller_order_offer_cancelled`.
- **`lib/providers/auth_provider.dart`** (modified) — Syncs token on login & resumed session; stops native ringtones & removes token on logout.
- **`lib/providers/order_provider.dart`** (modified) — Stops native ringtone immediately on accept/reject (when seller has no remaining pending items on that order) and on silence.

**Rider App & Customer App:** Completely untouched. **Seller-Level Delivery OTP & Rider Flow:** Completely preserved.

---

## 3. Build, Asset & Device Verification Results

- **`flutter analyze`:** **0 errors** (3 deprecation info hints for `firebase_messaging 17.x` `getToken`/`onTokenRefresh`).
- **`flutter test`:** **`All tests passed! +9`**.
- **Debug APK Build:** **PASS** (`68.4s`, `189,508,289` bytes, package `com.dokaan.orderapp.dokaan_order_app`, label `Dokaan Orders`).
- **Verified inside APK:**
  - `res/raw/new_order_audio.aac` (`34,830` bytes)
  - `res/drawable-{mdpi..xxxhdpi}-v4/ic_notification.png`
  - `res/drawable-nodpi-v4/ic_notification_large.png` (`44,865` bytes)
- **Install & Launch (`0025565BN000479`):**
  - `adb reverse tcp:8090 tcp:8090` active
  - `adb install -r` → **`Success`** (app data preserved)
  - Launched (`PID=22398`)
  - `dumpsys package` confirmed **`com.dokaan.orderapp.dokaan_order_app/.DokaanMessagingService`** handles `com.google.firebase.MESSAGING_EVENT` (no duplicate `FlutterFirebaseMessagingService`).
  - All 3 apps coexist cleanly: `com.dokaan.customer`, `com.dokaan.rider`, `com.dokaan.orderapp.dokaan_order_app`.

---

## 4. Remaining Blockers (Pending Docker Desktop Recovery)

1. **Docker Desktop / WSL2 engine is currently hung** (`PORT_8090=OPEN`, `API=000 TIME=6.008s`). Restart Docker Desktop cleanly from the Windows System Tray, then run `.\start_local_android_dev.ps1`.
2. **Backend PHPUnit tests** (`SellerOrderNotificationTest` + existing 4 suites) could not be executed while Docker is hung — run once Docker is back.
3. **Seller FCM token allowlisting & live checkout test:** After Docker restarts:
   - Log in as `seller@dokaan.in` in **Dokaan Orders** so `POST /api/seller/fcm-token` stores the fresh local device token.
   - Add that single verified token (alongside the existing Rider token `id=97`) to `admin/docker-compose.local-fcm.yml` (`FIREBASE_LOCAL_ALLOWLIST_ONLY=true` remains ON).
   - Place a fresh Customer App order and confirm audible looping ringtone across foreground, background, locked screen, and screen-off states, plus immediate stop on accept/reject (app and web Seller Panel).
