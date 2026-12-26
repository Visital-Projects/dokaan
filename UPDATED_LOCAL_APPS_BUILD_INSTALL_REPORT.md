# UPDATED LOCAL FLUTTER APPS — BUILD & INSTALL REPORT

**Date:** 2026-12-23  
**Project Root:** `D:\dokaan updated`  
**Final Verdict:** **`PASS`** *(Both updated APKs built cleanly with Seller-Level Delivery OTP + custom Rider ringtone, installed on `0025565BN000479`, launched with zero fatal crashes, and verified hitting local Docker Laravel APIs)*

---

## 1. Connected Android Device

- **Serial:** `0025565BN000479`
- **Model:** `A001T` (`GalaxianIND`, `android-arm64`)
- **Android Version:** **Android 16 (API 36)**
- **ADB Reverse:** `UsbFfs tcp:8090 tcp:8090` (active & verified)

---

## 2. Flutter Project Paths & Exact Build Commands

### Customer App (`com.dokaan.customer`)
- **Path:** `D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0`
- **Verified `--dart-define` variable:** `API_BASE_URL` (plus optional `APP_NAME`)
- **Local API override:** `http://127.0.0.1:8090/api/`
- **Build command:**
  ```powershell
  flutter build apk --debug --android-skip-build-dependency-validation --dart-define=API_BASE_URL=http://127.0.0.1:8090/api/ --dart-define=APP_NAME="Dokaan Customer DEV"
  ```
- **APK path:** `...\customer-app-v1.2.0\build\app\outputs\flutter-apk\app-debug.apk`
- **APK size:** **`224,021,840` bytes** (~213.6 MB)
- **Build result:** **PASS** (`400.2s`)
- **Install result:** `adb -s 0025565BN000479 install -r` → **`Success`** (data preserved)

### Rider App (`com.dokaan.rider`)
- **Path:** `D:\dokaan updated\rider app\hyperLocal-multivendor-eCommerce-rider-app-v1.2.0\hyperLocal-multivendor-eCommerce-rider-app-v1.2.0`
- **Verified `--dart-define` variable:** `API_BASE_URL` (also supports `API_DOMAIN_URL`, plus optional `APP_NAME`)
- **Local API override:** `http://127.0.0.1:8090`
- **Build command:**
  ```powershell
  flutter build apk --debug --android-skip-build-dependency-validation --dart-define=API_BASE_URL=http://127.0.0.1:8090 --dart-define=APP_NAME="Dokaan Rider DEV"
  ```
- **APK path:** `...\hyperLocal-multivendor-eCommerce-rider-app-v1.2.0\build\app\outputs\flutter-apk\app-debug.apk`
- **APK size:** **`209,492,824` bytes** (~199.8 MB)
- **Custom ringtone verified inside APK:** `res/raw/new_order_ringtone.mp3` (**`84,960` bytes**)
- **Build result:** **PASS** (`186.1s`)
- **Install result:** `adb -s 0025565BN000479 install -r` → **`Success`** (data preserved)

---

## 3. Installed Package Verification

```text
package:com.dokaan.customer
package:com.dokaan.orderapp.dokaan_order_app   (pre-existing, untouched)
package:com.dokaan.rider
```

---

## 4. Startup & Local API Connectivity Evidence

- **Customer App launch:** `CUSTOMER_PID=26616` — zero fatal exceptions, zero `admin.dokaan.in` requests.
- **Rider App launch:** `RIDER_PID=26358` — zero fatal exceptions, zero `admin.dokaan.in` requests.
- **Live local Laravel hits (`dokaan_web` nginx log, `23/Dec/2026`):**
  ```text
  GET /api/settings HTTP/1.1" 200 6586 "-" "Dart/3.13 (dart:io)"
  GET /api/brands?latitude=20.226343927943006&longitude=85.73757701496653 HTTP/1.1" 200 140 "-" "Dart/3.13 (dart:io)"
  GET /api/settings HTTP/1.1" 200 6592 "-" "Dart/3.13 (dart:io)"
  GET /api/banners?latitude=20.226343927943006&longitude=85.73757701496653 HTTP/1.1" 200 1608 "-" "Dart/3.13 (dart:io)"
  GET /api/categories/sub-categories?... HTTP/1.1" 200 157 "-" "Dart/3.13 (dart:io)"
  GET /api/categories?per_page=30&page=1&... HTTP/1.1" 200 11875 "-" "Dart/3.13 (dart:io)"
  ```

---

## 5. Docker Container & Safety Flag Status

All **5** Dokaan containers running (`dokaan_db` healthy):
- `dokaan_app` (`:9000` internal) — Up
- `dokaan_web` (`:8090`) — Up (`/` → `302`, `/api/settings` → `200`)
- `dokaan_storefront` (`:3000`) — Up
- `dokaan_phpmyadmin` (`:8081`) — Up
- `dokaan_db` (`:3307`) — Up (healthy)

Safety flags verified inside `dokaan_app`:
- `FIREBASE_PUSH_ENABLED=false`
- `FIREBASE_LOCAL_ALLOWLIST_ONLY=true`
- `FIREBASE_TEST_DEVICE_TOKENS=` (empty)
- `MAIL_MAILER=log`

---

## 6. Pending Live Functional Tests (Not Performed Here)

Per task rules, **no** FCM notifications were sent, **no** test orders were placed, and **no** auth SMS was triggered. Building/installing confirms code and resource inclusion — live end-to-end tests of Delivery OTP order completion and custom ringtone playback remain ready for when you approve them.

## 7. Remaining Blockers

- **None** for local APK build, install, startup, and API connectivity.
- Pre-existing non-blocking warning: `liquid_glass_renderer` SkSL fallback shader warnings during Customer App debug build (Android 16 uses Impeller/Vulkan).
