# DOKAAN ORDERS — LOCAL BUILD & INSTALL REPORT

**Date:** 2026-12-23  
**Project Root:** `D:\dokaan updated`  
**Flutter App:** `D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main`  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Final Verdict:** **`PASS (Build, Install, Launch & Firebase Init Verified — Ready for Seller Login Test)`**

---

## 1. Original Package Name Restoration

Per updated requirement (no `.dev` suffix):
- **Application ID / Namespace:** `com.dokaan.orderapp.dokaan_order_app` (both debug & release)
- **Application Label:** `Dokaan Orders`
- **Local API override preserved:** `--dart-define=API_BASE_URL=http://127.0.0.1:8090/api` via `ApiConstants.activeBaseUrl`
- **Release default preserved:** `https://admin.dokaan.in/api`
- **Debug-only cleartext HTTP preserved:** `127.0.0.1`, `localhost`, `10.0.2.2`

*(Also fixed AGP 9.0.1 build error where `resValue(...)` failed because `resValues` is disabled by default — removed `resValue` and restored `android:label="Dokaan Orders"` directly in `AndroidManifest.xml`.)*

---

## 2. Files Modified / Generated

- `android/app/build.gradle.kts` — Removed `applicationIdSuffix = ".dev"` and `resValue(...)`. *(Release buildType still uses debug signing key; must be replaced before production release.)*
- `android/app/src/main/AndroidManifest.xml` — Restored `android:label="Dokaan Orders"`.
- `lib/firebase_options.dart` — **Generated directly** from verified `android/app/google-services.json` (zero fabricated values).
- Previously applied & preserved: `lib/services/api_constants.dart`, `lib/services/api_service.dart`, `lib/providers/auth_provider.dart`, `lib/services/notification_service.dart` (masked token log), `android/app/src/debug/res/xml/network_security_config.xml`, `android/app/src/debug/AndroidManifest.xml`.

---

## 3. Firebase Configuration Verification

Inspected `android/app/google-services.json`:
- **Firebase Project ID:** `dokaan-9ab83`
- **Sender ID (Project Number):** `739136196193`
- **Storage Bucket:** `dokaan-9ab83.firebasestorage.app`
- **Android Client Package:** `com.dokaan.orderapp.dokaan_order_app`
- **Firebase App ID:** `1:739136196193:android:ce422f3f9b26cd7ec9e420`
- **Debug SHA-1 Match:** `2dc63a24778536c957f3a2bbdbbb49edcac64fa2` (**MATCHES** local `debug.keystore`!)
- **`.dev` package configuration present?** **No.**
- **Existing Customer & Rider registrations intact?** **Yes** (`com.dokaan.customer` and `com.dokaan.rider` remain untouched).

---

## 4. Verification & APK Build Results

- `flutter pub get` → **PASS** (`Changed 4 dependencies!`)
- `flutter analyze` → **PASS** (`No issues found!`)
- `flutter test` → **PASS** (`All tests passed! +9`)
- **Build command:**
  ```powershell
  flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8090/api
  ```
- **Build result:** **PASS** (`411.1s`, exit `0`)
- **APK path:** `D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main\build\app\outputs\flutter-apk\app-debug.apk`
- **APK size:** `165,942,542` bytes (~158.3 MB)
- **Badging verification (`aapt`):**
  - `package: name='com.dokaan.orderapp.dokaan_order_app' versionCode='1' versionName='1.0.0'`
  - `application-label:'Dokaan Orders'`
- **Signing certificate (`apksigner`):**
  - DN: `C=US, O=Android, CN=Android Debug`
  - SHA-1: `2dc63a24778536c957f3a2bbdbbb49edcac64fa2`
  - SHA-256: `bc9e9172b5e308f88f73db837ba84c41f7945d2e17939ced1b04e28fabbeead1`

---

## 5. Device Installation & Coexistence Verification

- **Connected device:** `0025565BN000479` (`A001T`, Android 16 / API 36)
- **ADB reverse:** `UsbFfs tcp:8090 tcp:8090` active
- **Prior installation check:** `com.dokaan.orderapp.dokaan_order_app` was **not** present on the device at install time, so no signature mismatch or downgrade occurred.
- **Install command:** `adb -s 0025565BN000479 install -r app-debug.apk` → **`Success`**
- **Installed Dokaan packages (all 3 coexist cleanly):**
  ```text
  package:com.dokaan.rider
  package:com.dokaan.orderapp.dokaan_order_app
  package:com.dokaan.customer
  ```

---

## 6. Startup & Firebase Initialization Evidence

- **Launched PID:** `12872`
- **Firebase init (`logcat`):**
  ```text
  12-23 19:22:52.517 12872 12872 I FirebaseApp: Device unlocked: initializing all Firebase APIs for app [DEFAULT]
  ```
- **Fatal exceptions:** **None.**
- **`POST_NOTIFICATIONS` permission:** `granted=false` (awaiting user acceptance of the runtime permission prompt on the phone).
- **FCM tokens:** Never printed or registered to Laravel (per Phase 8 rules).

---

## 7. Local Docker & Existing Rider Safety Flags

All **5** Dokaan containers running (`dokaan_db` healthy), `http://localhost:8090/api/settings` → `HTTP 200`.

Existing `dokaan_app` Rider FCM safety settings preserved untouched:
- `FIREBASE_PUSH_ENABLED=true` (local allowlisted Rider session)
- `FIREBASE_LOCAL_ALLOWLIST_ONLY=true`
- `MAIL_MAILER=log`

---

## 8. Pending Next Step (Seller Login Test)

Sign in inside **Dokaan Orders** on `0025565BN000479` using local Seller #1:
- **Email:** `seller@dokaan.in` (Store #2: `THE LITTLE MART`)

If you do not have Seller #1's local password, approve a local-only password reset and I will set one via Laravel `Hash::make()` and verify the dashboard & 8-second polling against `dokaan_web` nginx logs.

---

## 9. Exact PowerShell Commands for Future Local Builds

```powershell
cd "D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main"
flutter pub get
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8090/api
adb -s 0025565BN000479 reverse tcp:8090 tcp:8090
adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-debug.apk
```
