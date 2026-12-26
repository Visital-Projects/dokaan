# DOKAAN ORDERS DEV — LOCAL SETUP REPORT

**Date:** 2026-12-23  
**Project Root:** `D:\dokaan updated`  
**Target App:** `D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main`  
**Status:** **`PAUSED AT PHASE 3 CHECKPOINT (Waiting for Firebase DEV Registration & google-services.json)`**

---

## 1. Completed Changes (Phases 1 & 2)

| File | Change |
| :--- | :--- |
| `lib/services/api_constants.dart` | Normalized `activeBaseUrl` (strips trailing slashes, defaults to `productionBaseUrl` when unset) and added `isLocalOverride`. |
| `lib/services/api_service.dart` | Replaced hardcoded `ApiConstants.productionBaseUrl` with `ApiConstants.activeBaseUrl` (lines 15, 41). |
| `lib/providers/auth_provider.dart` | Replaced hardcoded `ApiConstants.productionBaseUrl` with `ApiConstants.activeBaseUrl` (line 32). |
| `lib/services/notification_service.dart` | Masked FCM token in `debugPrint` log (`onRegistered`, lines 104–106). |
| `android/app/build.gradle.kts` | Added `debug { applicationIdSuffix = ".dev"; resValue("string", "app_name", "Dokaan Orders DEV") }` and `release { resValue("string", "app_name", "Dokaan Orders") }`. **Preserved release signing risk note:** `release` currently still uses `signingConfigs.getByName("debug")` (must be replaced with a proper release keystore before production). |
| `android/app/src/main/AndroidManifest.xml` | Changed `android:label` to `@string/app_name`. |
| `android/app/src/debug/res/xml/network_security_config.xml` | **Created** debug-only cleartext HTTP allowance for `127.0.0.1`, `localhost`, and `10.0.2.2` only. |
| `android/app/src/debug/AndroidManifest.xml` | Wired `usesCleartextTraffic="true"` and `@xml/network_security_config` in debug builds only. |

**Unchanged:** Release application ID (`com.dokaan.orderapp.dokaan_order_app`), Customer App, Rider App, Laravel backend, Docker DB, and existing Rider FCM allowlist.

---

## 2. Phase 3 Checkpoint — Manual Firebase Registration Required

Because `lib/firebase_options.dart` and `android/app/google-services.json` are missing (and reusing Customer/Rider configs would fail package validation), **Phase 4 (build & install) is paused** pending these exact manual steps:

1. Open **Firebase Console** → project **`dokaan-9ab83`** → **Project settings** → **General** → **Your apps** → **Add app** → **Android**.
2. Enter the exact **DEV Android package name**:
   ```text
   com.dokaan.orderapp.dokaan_order_app.dev
   ```
3. Enter nickname: **`Dokaan Orders DEV`**.
4. Add **SHA-1** debug signing fingerprint:
   ```text
   2D:C6:3A:24:77:85:36:C9:57:F3:A2:BB:DB:BB:49:ED:CA:C6:4F:A2
   ```
5. Click **Register app**, then in **Project settings → Your apps → Dokaan Orders DEV**, also add **SHA-256**:
   ```text
   BC:9E:91:72:B5:E3:08:F8:8F:73:DB:83:7B:A8:4C:41:F7:94:5D:2E:17:93:9C:ED:1B:04:E2:8F:AB:BE:EA:D1
   ```
6. Download **`google-services.json`** and place it at:
   ```text
   D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main\android\app\google-services.json
   ```
7. Once placed, reply here — I will generate the matching **`lib/firebase_options.dart`** directly from the verified `google-services.json` (zero fabricated values), run `flutter pub get` / `flutter analyze`, build & install `com.dokaan.orderapp.dokaan_order_app.dev` alongside your existing apps, and verify seller login + local dashboard polling.

---

## 3. Local Test Seller Accounts Audit (`dokaan_db`, Read-Only, No Hashes)

| Seller ID | User ID | Name | Email | Mobile | Verification | Visibility | Delivery OTP | Stores |
| :---: | :---: | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| 1 | 2 | Dokaan | `seller@dokaan.in` | `9692625703` | `approved` | `visible` | `1` (ON) | #1 `THE LITTLE MART` (draft), #2 `THE LITTLE MART` (approved, online) |
| 2 | 38 | Foodesse | `fff@dokaan.in` | `1234567891` | `approved` | `visible` | `0` (OFF) | #3 `Foodesse` (approved, online) |

*(No password hashes inspected or reset. Approval will be requested if a local test password reset is needed for Phase 5.)*

---

## 4. Connected Device Status

- `adb devices -l` currently shows **no USB device connected**. Please also reconnect `0025565BN000479` when ready for Phase 4.

---

## 5. Future Local Build & Install Commands (Once Phase 3 Complete)

```powershell
cd "D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main"
flutter pub get
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8090/api
adb -s 0025565BN000479 reverse tcp:8090 tcp:8090
adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-debug.apk
```
