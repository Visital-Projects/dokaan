# DOKAAN NOTIFICATION APP — COMPLETE TECHNICAL & FUNCTIONAL AUDIT REPORT

**Date:** 2026-12-23  
**Project Root:** `D:\dokaan updated`  
**Target Directory:** `D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main` *(nested one folder deep)*  
**Audit Type:** Strictly Read-Only Source Code Audit (no source, DB, Firebase, or Docker changes made)  
**Final Readiness Verdict:** **`NOT BUILDABLE AS-IS — CONDITIONAL GO (Missing Firebase Config Files & Local API Override Wiring)`**

---

## 1. Executive Summary

`dokaan-notification-app-main` (`dokaan_order_app`, labeled **"Dokaan Orders"**) is a **Seller / Vendor Order Receiving & Acceptance Flutter App** — *not* a rider app and *not* a customer app. It lets multi-vendor store owners sign in with their Dokaan seller email/phone + password, toggle store Online/Offline status, poll incoming pending order items every 8 seconds, loop a 60-second alarm ringtone (`new_order_audio.aac`), and accept, reject, or mark order items as preparing against the Dokaan Laravel Seller API (`/api/seller/*`).

**Key findings:**
- **Strong core concept & UI:** Clean Provider-based state management, grouped order cards (`OrderGroupModel`), store switcher, 60s persisted `RingingEngine` deadline tracker, and hardware-encrypted token storage (`flutter_secure_storage`).
- **Critical build blockers:** `lib/firebase_options.dart` (imported at `lib/main.dart:5`) and `android/app/google-services.json` (required by `android/app/build.gradle.kts:3`) are **both missing** from the repository.
- **Local dev override bug:** `ApiConstants.activeBaseUrl` supports `--dart-define=API_BASE_URL=...` (`lib/services/api_constants.dart:6–9`), **but `ApiService` (`lib/services/api_service.dart:15,41`) and `AuthProvider` (`lib/providers/auth_provider.dart:32`) hardcode `ApiConstants.productionBaseUrl` (`https://admin.dokaan.in/api`)**, ignoring `--dart-define`.
- **FCM gap:** The app never sends its FCM token to Laravel, uses non-standard `messaging.register()` / `messaging.onRegistered` calls (`lib/services/notification_service.dart:103–106`), has **no native Kotlin `FirebaseMessagingService`**, and its background handler (`lib/main.dart:14–21`) only logs `messageId` — so closed/background ringing relies solely on the 8-second foreground Dart polling timer!
- **Duplicate/stale assets:** Contains `order_alert.mp3` (unused), `new order audio.aac` (duplicate with space), two UUID-named scratch audio directories (`22cf34dc-...` and `e9f4f15a-...`), and `android/app/src/main/res/raw/new_order_audio.aac` (unused because notification channel sets `playSound: false`).

---

## 2. Actual Application Purpose

- **Role:** **Seller / Vendor** (`pubspec.yaml:2` — *"Dokaan Order Receiving & Acceptance App for Sellers"*).
- **Evidence:**
  - Authenticates via `POST /api/seller/login` (`lib/services/api_constants.dart:12`).
  - Loads seller-owned stores via `GET /api/seller/stores` and toggles online/offline via `POST /api/seller/stores/{id}/status`.
  - Lists seller order items via `GET /api/seller/orders` (grouped by `order_id` and filtered by `store_id`).
  - Triggers seller order decisions (`accept`, `reject`, `preparing`) via `POST /api/seller/orders/{orderItemId}/{status}`.
- **Does NOT duplicate the Rider App (`com.dokaan.rider`) or Customer App (`com.dokaan.customer`).** Instead, it complements the web Seller Panel (`/seller/orders`) as a dedicated mobile order-alert companion.

---

## 3. Technology Stack

| Attribute | Value | Source |
| :--- | :--- | :--- |
| Framework | Flutter (Dart SDK `^3.12.0`) | `pubspec.yaml:7` |
| App Name / Label | `dokaan_order_app` / **"Dokaan Orders"** | `pubspec.yaml:1`, `AndroidManifest.xml:13` |
| Version | `1.0.0+1` | `pubspec.yaml:4` |
| Application ID / Namespace | `com.dokaan.orderapp.dokaan_order_app` | `android/app/build.gradle.kts:9,21` |
| Platforms Present | **Android** & **Windows** (no `ios/` directory) | directory scan |
| Android Gradle Plugin | `9.0.1` | `android/settings.gradle.kts:22` |
| Kotlin Version | `2.3.20` (JVM target 17) | `android/settings.gradle.kts:23`, `app/build.gradle.kts:41` |
| Google Services Plugin | `4.6.0` | `android/build.gradle.kts:3` |
| Core Library Desugaring | `desugar_jdk_libs:2.1.4` | `android/app/build.gradle.kts:50` |
| State Management | `provider: ^6.1.2` | `pubspec.yaml:14` |
| Networking | `dio: ^5.7.0` | `pubspec.yaml:13` |
| Audio | `audioplayers: ^6.1.0` | `pubspec.yaml:17` |
| Local Notifications | `flutter_local_notifications: ^18.0.1` | `pubspec.yaml:19` |
| Firebase Packages | `firebase_core: ^5.2.0`, `firebase_auth: ^7.1.0`, `firebase_messaging: ^17.1.0` | `pubspec.yaml:20–22` |
| Storage | `flutter_secure_storage: ^9.2.2`, `shared_preferences: ^2.3.3` | `pubspec.yaml:15–16` |
| Existing APKs/AABs | **None** in directory | file scan |
| Release Signing | **Uses debug signing key** (`TODO`) | `android/app/build.gradle.kts:31–34` |

---

## 4. Project Structure

Root: `D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main\`

- `pubspec.yaml` / `pubspec.lock` — Package definition and dependencies.
- `README.md` — Default Flutter boilerplate (no setup/run docs).
- `android/`
  - `build.gradle.kts`, `settings.gradle.kts`, `gradle.properties` — Gradle/AGP 9.0.1 config.
  - `app/build.gradle.kts` — App ID, Java 17, desugaring, debug-signed release.
  - `app/src/main/AndroidManifest.xml` — Permissions (`POST_NOTIFICATIONS`, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_DATA_SYNC`, `USE_FULL_SCREEN_INTENT`, `RECEIVE_BOOT_COMPLETED`, `VIBRATE`) and `showWhenLocked`/`turnScreenOn` on `MainActivity`.
  - `app/src/main/kotlin/com/dokaan/orderapp/dokaan_order_app/MainActivity.kt` — Default 5-line `FlutterActivity` stub (no MethodChannel, no native service).
  - `app/src/main/res/raw/new_order_audio.aac` — `34,830` bytes (currently unused by notifications).
  - `app/src/debug/AndroidManifest.xml` — Only declares `INTERNET` (no cleartext network security config).
- `assets/audio/`
  - `new_order_audio.aac` (`34,830` bytes) — **Actively played** by `RingingEngine` (`lib/services/ringing_engine.dart:380`).
  - `new order audio.aac` (`34,830` bytes) — Duplicate file with spaces (unused).
  - `order_alert.mp3` (`102,399` bytes) — Unused.
- `22cf34dc-d510-4c1c-8381-6248c7868b2b/audio/new_order_audio.aac` (`34,830` bytes) — Stray duplicate artifact.
- `e9f4f15a-b148-4351-abcf-bcb3a6d4612f/audio/new_order_audio.aac` (`34,830` bytes) — Stray duplicate artifact.
- `lib/`
  - `main.dart` — App entry, Firebase init, background handler stub, `AuthGate`.
  - `models/order_models.dart` — `StoreModel`, `SellerUser`, `SellerOrderItemModel`, `OrderGroupModel`.
  - `providers/auth_provider.dart` — Login, Remember Me, encrypted token storage, store selection, logout.
  - `providers/order_provider.dart` — 8-second polling, tab filtering, accept/reject/preparing actions, store availability toggle, `RingingEngine` orchestration.
  - `services/api_constants.dart` — Endpoint constants + unused `activeBaseUrl`.
  - `services/api_service.dart` — Singleton Dio client (hardcoded to `productionBaseUrl`).
  - `services/notification_service.dart` — Local notifications (`flutter_local_notifications`), channels, action buttons (`View Order`, `Silence Sound`), incomplete FCM setup.
  - `services/ringing_engine.dart` — Single `AudioPlayer` loop controller with 60s per-item deadlines, persistence in `SharedPreferences`, silence/resolve/restore logic.
  - `screens/login_screen.dart` — Purple-themed seller login form with Remember Me.
  - `screens/orders_dashboard_screen.dart` — 1,804-line monolithic dashboard with store selector, online/offline toggle, ringing banner, 5 category cards/tabs, grouped order cards, accept/reject/preparing dialogs.
  - `theme/app_theme.dart` — Dokaan purple palette (`#581478`, `#43105E`, `#F5F0FC`).
- `test/` — `order_provider_test.dart`, `ringing_engine_test.dart`, `widget_test.dart`.
- `windows/` — Default Flutter Windows runner scaffold.

---

## 5. Complete Feature Inventory

| Feature | Implementation | Source |
| :--- | :--- | :--- |
| Seller Login (email or mobile + password) | Implemented | `lib/screens/login_screen.dart`, `lib/providers/auth_provider.dart:73` |
| Remember Me & encrypted session persistence | Implemented (`FlutterSecureStorage` `encryptedSharedPreferences: true`) | `lib/providers/auth_provider.dart:13–15,38–71,90–110` |
| Multi-store selector bottom sheet | Implemented | `lib/screens/orders_dashboard_screen.dart:40–158` |
| Store Online/Offline toggle (2-way synced with server) | Implemented | `lib/providers/order_provider.dart:166–237,332–354` |
| 8-second auto-polling order sync (up to 5 pages × 50 items) | Implemented | `lib/providers/order_provider.dart:249–327` |
| 5-tab order categorization (`Pending`, `Accepted`, `Ongoing`, `Rejected`, `Completed`) | Implemented | `lib/providers/order_provider.dart:45–108` |
| Order grouping by `order_id` (`OrderGroupModel`) | Implemented | `lib/models/order_models.dart:271–376` |
| Accept / Reject / Mark as Preparing per item | Implemented | `lib/providers/order_provider.dart:422–605`, `orders_dashboard_screen.dart:1628–1750` |
| 60-second looping alarm ringtone (`RingingEngine`) | Implemented (foreground Dart only) | `lib/services/ringing_engine.dart:17–465` |
| Lock-screen local notification with `View Order` & `Silence Sound` actions | Implemented (triggered from polling) | `lib/services/notification_service.dart:128–184` |
| Notification tap navigation | **Broken / Unwired** — `onSelectOrder` callback never passed in `main.dart:37` | `lib/main.dart:37`, `lib/services/notification_service.dart:32,60–62` |
| Splash screen | Missing (launches directly into `AuthGate`) | `lib/main.dart:59` |
| Notification history screen | Missing | — |
| Settings screen | Missing | — |
| Native Android background/killed-state ringing | Missing | `MainActivity.kt:1–5`, `lib/main.dart:14–21` |
| FCM token registration with Laravel | Missing | `lib/services/notification_service.dart:100–106` |

---

## 6. Screen Inventory

1. **`AuthGate`** (`lib/main.dart:65–78`) — Switches between `LoginScreen` and `OrdersDashboardScreen`.
2. **`LoginScreen`** (`lib/screens/login_screen.dart:6–341`) — Email/phone + password, visibility toggle, Remember Me checkbox, Sign In button, footer stating `"Dokaan Production System • SSL Encrypted"`.
3. **`OrdersDashboardScreen`** (`lib/screens/orders_dashboard_screen.dart:9–1804`) — AppBar with store selector dropdown, refresh, logout; Live Connected sync bar; Store Active/Inactive switch card; active ringing banner with Silence button; 5 summary category cards; grouped order list with Accept / Reject / Mark as Preparing confirmation dialogs.

---

## 7. API Endpoint Inventory

Current hardcoded base URL: **`https://admin.dokaan.in/api`** (`lib/services/api_constants.dart:3`, hardcoded at `lib/services/api_service.dart:15,41`).

| Method | App Endpoint Path | Auth | Purpose | App Source | Matching Laravel Route |
| :--- | :--- | :---: | :--- | :--- | :--- |
| `POST` | `/seller/login` | No | Seller login (`email` or `mobile` + `password`) | `api_constants.dart:12`, `api_service.dart:49` | `admin/routes/seller-api.php:26` (`SellerAuthApiController@login` via `AuthTrait`) |
| `POST` | `/seller/logout` | Sanctum Bearer | Revoke session token | `api_constants.dart:13`, `api_service.dart:69` | `admin/routes/seller-api.php:32` (`SellerAuthApiController@logout`) |
| `GET` | `/seller/stores` | Sanctum Bearer | List seller-owned stores | `api_constants.dart:16`, `api_service.dart:74` | `admin/routes/seller-api.php:48` (`SellerStoreApiController@index`) |
| `GET` | `/seller/stores/{storeId}` | Sanctum Bearer | Get single store details | `api_constants.dart:17`, `api_service.dart:85` | `admin/routes/seller-api.php:50` *(defined but unused in UI)* |
| `POST` | `/seller/stores/{storeId}/status` | Sanctum Bearer | Toggle store `online`/`offline` | `api_constants.dart:18`, `api_service.dart:90` | `admin/routes/seller-api.php:54` (`SellerStoreApiController@updateStatus`) |
| `GET` | `/seller/orders` | Sanctum Bearer | List paginated `SellerOrderItem` records (`store_id`, `status`, `range`, `search`, `page`, `per_page`, `sort_by`, `sort_dir`) | `api_constants.dart:21`, `api_service.dart:100` | `admin/routes/seller-api.php:109` (`SellerOrderApiController@index`) |
| `GET` | `/seller/orders/{sellerOrderId}` | Sanctum Bearer | Single order details | `api_constants.dart:22`, `api_service.dart:134` | `admin/routes/seller-api.php:111` *(defined but unused in UI)* |
| `POST` | `/seller/orders/{orderItemId}/{status}` | Sanctum Bearer | Update item status (`accept`, `reject`, `preparing`) | `api_constants.dart:26`, `api_service.dart:139` | `admin/routes/seller-api.php:112` (`SellerOrderApiController@updateStatus`) |

**Compatibility with Local Laravel API (`http://localhost:8090/api/` / `http://127.0.0.1:8090/api/` via `adb reverse`):**
- All 8 routes **exist and match** in `admin/routes/seller-api.php`.
- **Two changes needed** to hit local backend:
  1. Replace `ApiConstants.productionBaseUrl` with `ApiConstants.activeBaseUrl` in `lib/services/api_service.dart:15,41` and `lib/providers/auth_provider.dart:32`.
  2. Add a debug-only `network_security_config.xml` permitting cleartext HTTP to `127.0.0.1` / `10.0.2.2` (not currently present in `android/app/src/debug/AndroidManifest.xml`).

---

## 8. Authentication Architecture

- **Identifier:** Email or numeric phone (`lib/services/api_service.dart:51–61`).
- **Backend Verification:** Uses `AuthTrait` with `$role = 'seller'` (`SellerAuthApiController.php:21`), enforcing `access_panel === 'seller'` in multi-vendor mode (`AuthTrait.php:92–100`) and Sanctum tokens (`auth:sanctum`).
- **Seller/Store Ownership:** Enforced server-side on `SellerOrderApiController::index()` (checks `Store::where('id', $storeId)->where('seller_id', $seller->id)->exists()` at line 69) and `updateStatus()` (scopes `SellerOrderItem` to `seller_id` + `$this->authorize('updateStatus', $orderItem)` at lines 187–197).
- **Token Storage:** Stored in `FlutterSecureStorage` with `encryptedSharedPreferences: true` when Remember Me is enabled (`auth_provider.dart:13–15,96`); cleared on logout (`auth_provider.dart:220`).
- **Gaps:**
  - `auth_provider.dart:211` calls `FirebaseAuth.instance.signOut()` on logout even though the app never signs in via Firebase Auth.
  - No 401 token-expiration interceptor in `ApiService` (expired Sanctum tokens leave the user stuck on dashboard showing `"Connection Error"`).
  - No FCM token passed to `/seller/login` or registered via `POST /api/fcm-token` (`admin/routes/api.php:70`).

---

## 9. Firebase Configuration

| Item | Status in `dokaan-notification-app-main` | Comparison with `dokaan-9ab83` |
| :--- | :--- | :--- |
| `lib/firebase_options.dart` | **MISSING** (yet imported at `lib/main.dart:5`) | Present in Customer & Rider apps (`dokaan-9ab83`) |
| `android/app/google-services.json` | **MISSING** (yet plugin applied at `android/app/build.gradle.kts:3`) | Present in Customer & Rider apps (`dokaan-9ab83`) |
| Firebase Project ID | Cannot be determined from repo (missing files) | Existing project: `dokaan-9ab83` (Sender ID `739136196193`) |
| Package Registration | `com.dokaan.orderapp.dokaan_order_app` | Needs Android app registration under `dokaan-9ab83` (if sharing project) + debug SHA-1/SHA-256 |
| FCM Token Upload to Laravel | **Missing** (only `debugPrint` at `notification_service.dart:105`) | Customer & Rider apps register tokens via `POST /api/fcm-token` & `/api/delivery-boy/fcm-token` |
| FCM Token Removal on Logout | **Missing** | Needed via `DELETE /api/fcm-token` |
| Topic Subscriptions | None found | Local safety policy forbids topics |
| Foreground FCM Handler | Exists (`notification_service.dart:107–119`), reads `order_item_id` & `store_id` | **Payload mismatch:** Laravel's `NewOrderNotification` sends `order_id` — check exact payload before relying on it |
| Background FCM Handler | Stub only (`lib/main.dart:14–21`) — prints `messageId` and exits | Rider app uses native `DokaanMessagingService.kt` |

---

## 10. Notification & 11. Ringtone / Background Alert Architecture

- **Channels (`lib/services/notification_service.dart:19–28,68–87`):**
  1. `dokaan_order_alerts_channel_v2` (`Importance.max`, `playSound: false`, `enableVibration: true`, `fullScreenIntent: true`, `visibility: public`, `category: alarm`).
  2. `dokaan_background_monitor_channel` (`Importance.low`, unused — no foreground service is actually started!).
- **Looping Ringtone (`lib/services/ringing_engine.dart`):**
  - Uses `audioplayers` (`ReleaseMode.loop`, `AndroidUsageType.alarm`, `AndroidContentType.sonification`, `AndroidAudioFocus.gainTransientMayDuck`, `stayAwake: true`).
  - Plays `assets/audio/new_order_audio.aac` (`34,830` bytes) continuously up to **60 seconds** per unseen `store{storeId}_item{orderItemId}` key.
  - Persists `deadlines`, `terminal`, and `silenced` sets in `SharedPreferences` (`dokaan_order_alert_state_v2`) so polling and restarts do not revive resolved/expired alerts.
  - Stops on: `Accept`, `Reject`, `Silence Sound` notification action, manual Silence banner button, Seller Offline toggle, store switch, logout, or 60-second expiry.
  - Restores item into ringing state if `accept`/`reject` API request fails (`restoreItem()`).
- **Verified Execution Matrix (Code-Based — Not Device-Tested):**

| App State | Polling Alert | FCM Alert & Looping Ringtone |
| :--- | :---: | :---: |
| **App Open (Foreground)** | Works (every 8s) | Partial (only if `order_item_id` sent & Firebase initialized) |
| **Backgrounded** | Fragile (Android pauses Dart timers) | **No** (background handler is a log-only stub; no native service) |
| **Screen Locked** | Fragile / Doze-throttled | **No** (no native `FirebaseMessagingService` / `MediaPlayer`) |
| **Process Terminated** | **No** | **No** |
| **Network Reconnect** | Resumes on next 8s poll when foreground | **No** |

- **Android 13–16 Compatibility Notes:**
  - `POST_NOTIFICATIONS` permission is declared and requested (`AndroidManifest.xml:4`, `notification_service.dart:97`).
  - `USE_FULL_SCREEN_INTENT` is restricted by Play Store / Android 14+ unless app qualifies as alarm/calling (users must grant manually in Settings on Android 14–16).
  - `FOREGROUND_SERVICE_DATA_SYNC` is declared (`AndroidManifest.xml:9`) with **no `<service>` element**, and Android 15/16 enforces a 6-hour/24h timeout on `dataSync` foreground services.
  - Silent mode & DND: `AndroidUsageType.alarm` can bypass normal silent mode (volume follows Alarm stream) and may be blocked by DND unless overridden by user.

---

## 12. Order Notification Workflow

```text
Customer places order (Customer App / Next.js)
   └─► Laravel OrderService fires OrderPlaced
         └─► App\Listeners\Order\NewOrderNotification sends database + FirebaseChannel
               └─► [Currently suppressed in local Docker by FIREBASE_PUSH_ENABLED=false]
               └─► [Notification App has no FCM token registered with Laravel anyway]

Meanwhile, when Notification App is open (foreground):
   └─► Timer.periodic(8s) calls GET /api/seller/orders?store_id={id}&per_page=50
         └─► Finds unseen items with status ∈ {awaiting_store_response, pending}
               └─► RingingEngine starts looping new_order_audio.aac (60s deadline)
               └─► NotificationService posts lock-screen notification with View Order / Silence Sound
                     └─► Seller taps Accept → POST /api/seller/orders/{orderItemId}/accept
                           └─► RingingEngine silences & resolves item
                     └─► Seller taps Mark as Preparing → POST /api/seller/orders/{orderItemId}/preparing
                           └─► Backend transitions parent order to ready_for_pickup
                                 └─► OrderObserver dispatches Rider alerts (Dokaan Rider App)
```

---

## 13. Compatibility with Current Dokaan Ecosystem

- **Seller-Level Delivery OTP:** Completely unaffected (sellers do not verify delivery OTPs).
- **Common Deliver Order & Rider Assignment:** Unaffected (owned by Rider App).
- **Local FCM Safety Layer (`FIREBASE_LOCAL_ALLOWLIST_ONLY=true`):** Ready to protect any future Seller Notification App token once registered via `POST /api/fcm-token` (`admin/routes/api.php:70`).
- **Package ID Conflict Check:**
  - `com.dokaan.customer` — Customer App
  - `com.dokaan.rider` — Rider App
  - `com.dokaan.orderapp.dokaan_order_app` — Notification App *(already pre-installed on `0025565BN000479`, so installing a new build will overwrite it!)*
- **Reusable Patterns from Rider App:** The native Kotlin `DokaanMessagingService.kt` + `RingtoneAlertManager.kt` architecture built for `com.dokaan.rider` can be directly adapted for `dokaan_order_app` to give sellers true background/locked-screen looping ringtones.

---

## 14. Security Audit Findings

| Severity | Finding | Location |
| :---: | :--- | :--- |
| **High** | Hardcoded production API URL (`https://admin.dokaan.in/api`) used unconditionally, ignoring `--dart-define=API_BASE_URL` | `lib/services/api_service.dart:15,41`, `lib/providers/auth_provider.dart:32` |
| **High** | Release buildType signed with **debug keystore** | `android/app/build.gradle.kts:31–34` |
| **Medium** | `USE_FULL_SCREEN_INTENT` + `showWhenLocked`/`turnScreenOn` without user-facing permission rationale or Android 14+ fallback | `AndroidManifest.xml:10,22–23` |
| **Medium** | `NotificationService` logs full FCM token to `debugPrint` | `lib/services/notification_service.dart:105` |
| **Low** | No 401 token-expiry interceptor / auto-logout on invalidated Sanctum token | `lib/services/api_service.dart:33–36` |
| **Low** | `unitPrice` omitted in optimistic `SellerOrderItemModel` rebuild on accept/reject/preparing (briefly displays `₹0.00`) | `lib/providers/order_provider.dart:444–466,509–531,568–590` |
| **Low** | Lock-screen notification displays store name, order ID, amount, and item title (no customer phone/address — good) | `lib/services/notification_service.dart:152–159` |
| **Info** | No hardcoded passwords, private keys, or Firebase service-account JSON files found in repo | full scan |

---

## 15. Local Development Readiness & Recommended Commands (DO NOT RUN YET)

Before building/running against local Docker Laravel (`http://127.0.0.1:8090/api/`):
1. Register `com.dokaan.orderapp.dokaan_order_app` in Firebase `dokaan-9ab83` (or decide whether to keep a separate dev config), add `google-services.json`, and generate `lib/firebase_options.dart` (via FlutterFire CLI).
2. Wire `ApiConstants.activeBaseUrl` into `ApiService` and `AuthProvider`.
3. Add a debug-only `network_security_config.xml` for `127.0.0.1` / `10.0.2.2`.
4. Note: Installing on `0025565BN000479` will overwrite the pre-existing `com.dokaan.orderapp.dokaan_order_app` unless you use a flavor/suffix.

Example future PowerShell commands *(not executed in this audit)*:
```powershell
cd "D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main"
flutter pub get
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8090/api
adb -s 0025565BN000479 reverse tcp:8090 tcp:8090
adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-debug.apk
```

---

## 16. Feature Status Matrix

| Feature | Status | Evidence | Priority |
| :--- | :---: | :--- | :---: |
| Seller Login / Remember Me / Secure Token Storage | **Implemented (untested)** | `auth_provider.dart:13–15,73–110` | — |
| Multi-store Selector & Store Online/Offline Toggle | **Implemented (untested)** | `orders_dashboard_screen.dart:40–158`, `order_provider.dart:166–237` | — |
| 8s Order Polling & 5-Tab Grouped Dashboard | **Implemented (untested)** | `order_provider.dart:249–327`, `order_models.dart:271–376` | — |
| Accept / Reject / Mark as Preparing | **Partial** (`unitPrice` dropped optimistically) | `order_provider.dart:422–605` | P2 |
| Local Dev API Override (`--dart-define`) | **Broken** (hardcoded prod URL) | `api_service.dart:15,41` | **P0** |
| Firebase Init (`firebase_options.dart` & `google-services.json`) | **Missing / Broken build** | `main.dart:5`, `app/build.gradle.kts:3` | **P0** |
| FCM Token Upload / Refresh / Logout Removal | **Missing** | `notification_service.dart:103–106` | **P0** |
| Background / Locked / Killed Looping Ringtone | **Missing** (foreground Dart only) | `main.dart:14–21`, `MainActivity.kt` | **P1** |
| Notification Tap Navigation (`onSelectOrder`) | **Broken / Unwired** | `main.dart:37`, `notification_service.dart:60` | P1 |
| Release Signing Config | **Broken (uses debug key)** | `app/build.gradle.kts:31–34` | P1 (before prod) |
| Duplicate Audio Cleanup | **Partial** (4 redundant copies) | `assets/audio/`, UUID dirs | P3 |
| 401 Session Expiry Handling | **Missing** | `api_service.dart:33–36` | P2 |
| Notification History / Settings / Splash | **Missing** | `lib/screens/` | P3 |

---

## 17. Prioritized Implementation Roadmap & Complexity

1. **P0 — Unblock Build & Local Testing (Low, ~1–2 hrs):** Add `google-services.json` + `firebase_options.dart`, wire `ApiConstants.activeBaseUrl`, add debug cleartext network config, fix `unitPrice` in `order_provider.dart`.
2. **P0 — Wire Seller FCM Lifecycle (Low–Medium, ~2–3 hrs):** Replace `messaging.register()`/`onRegistered` with standard `getToken()`/`onTokenRefresh`, upload token to `POST /api/fcm-token` (or new `POST /api/seller/fcm-token`) with `auth:sanctum`, remove on logout, redact token logs.
3. **P1 — Native Background Looping Ringtone (Medium, ~3–4 hrs):** Port `DokaanMessagingService.kt` + `RingtoneAlertManager.kt` pattern from Rider App, trigger on Laravel's `NewOrderNotification` (`order_placed`) data-only payload, handle `onSelectOrder` tap navigation.
4. **P1 — Production Hardening (Low–Medium, ~2 hrs):** Proper release keystore, 401 auto-logout interceptor, Android 14+ `USE_FULL_SCREEN_INTENT` fallback UX.
5. **P3 — Cleanup & Polish (Low, ~1 hr):** Remove duplicate audio files and stray UUID directories, modularize 1,804-line `orders_dashboard_screen.dart`.

---

## 18. Strict Rules Confirmation

- Read-only audit: **Yes** (only this report file was created).
- Source code / DB / Firebase / Docker modified: **No**.
- FCM notifications sent / production APIs accessed: **No**.
- Credentials or raw FCM tokens exposed: **No**.
- Working Customer App, Rider App, Seller Panel, and local FCM safety configuration: **Completely undisturbed**.
