# LOCAL DOKAAN DEVELOPMENT ENVIRONMENT SETUP REPORT

**Date:** 2026-12-21  
**Project Root:** `D:\dokaan updated`  
**Final Verdict:** **`PARTIAL PASS`**

---

## 1. Docker Status (All 5 Containers Running)

```text
NAMES               IMAGE               STATUS                 PORTS
dokaan_storefront   web-storefront      Up                     0.0.0.0:3000->3000/tcp, [::]:3000->3000/tcp
dokaan_app          admin-app           Up                     9000/tcp
dokaan_web          nginx:alpine        Up                     0.0.0.0:8090->80/tcp, [::]:8090->80/tcp
dokaan_phpmyadmin   phpmyadmin:latest   Up                     0.0.0.0:8081->80/tcp, [::]:8081->80/tcp
dokaan_db           mysql:8.0           Up (healthy)           0.0.0.0:3307->3306/tcp, [::]:3307->3306/tcp
```

Existing MySQL volume `admin_mysql_data` was **preserved untouched** (no database reset, no destructive Docker commands).

---

## 2–4. Local Service URLs & Status

| Service | Local URL | Container | Verified Status |
|---|---|---|---|
| **Laravel Admin Panel** | `http://localhost:8090/admin/login` | `dokaan_web` → `dokaan_app` | **`200 OK`** |
| **Laravel Backend API** | `http://localhost:8090/api` | `dokaan_web` → `dokaan_app` | **`200 OK`** (`/api/settings`, `/api/categories`) |
| **Next.js Storefront** | `http://localhost:3000` | `dokaan_storefront` | **`200 OK`** (both inside container & from Windows host) |
| **Next.js → Laravel (Docker network)** | `http://dokaan_web/api/settings` | `dokaan_storefront` → `dokaan_web` | **`200 OK`** |
| **phpMyAdmin** | `http://localhost:8081` | `dokaan_phpmyadmin` | **`200 OK`** |
| **MySQL 8.0** | `localhost:3307` (internal `db:3306`) | `dokaan_db` | **Healthy** (isolated local copy) |

---

## 5–10. Connected Android Device & Flutter Apps

- **Connected Device:** `A001T` (`GalaxianIND`, `android-arm64`)
- **Device ID:** `0025565BN000479` (authorized `device`)
- **Android Version:** **Android 16 (API 36)**
- **Flutter SDK:** `3.47.2` (Dart `3.13.2`)
- **Existing Dokaan Package on Device:** `com.dokaan.orderapp.dokaan_order_app` (untouched)
- **Customer App Package ID:** `com.dokaan.customer` (distinct — can coexist safely)
- **Rider App Package ID:** `com.dokaan.rider` (distinct — can coexist safely)
- **Customer App Installation Status:** **BLOCKED** (not yet built/installed — Windows Developer Mode is OFF)
- **Rider App Installation Status:** **BLOCKED** (not yet built/installed — Windows Developer Mode is OFF)

---

## 11–13. Local API URLs & ADB Reverse Configuration

- **ADB Reverse Forwarding:** Active (`UsbFfs tcp:8090 tcp:8090` on device `0025565BN000479`)
- **Customer App Local Dev API URL:** `http://127.0.0.1:8090/api/` (via `--dart-define=API_BASE_URL=http://127.0.0.1:8090/api/`) — production default `https://admin.dokaan.in/api/` preserved
- **Rider App Local Dev API URL:** `http://127.0.0.1:8090` (via `--dart-define=API_DOMAIN_URL=http://127.0.0.1:8090`) — production default `https://admin.dokaan.in` preserved
- **Debug-only Cleartext HTTP:** Added `android/app/src/debug/res/xml/network_security_config.xml` allowing cleartext HTTP only for `127.0.0.1`, `localhost`, and `10.0.2.2`. Production manifests are untouched.
- **Dev App Labels (debug builds only):** `Dokaan Customer DEV` and `Dokaan Rider DEV`.

---

## 14. API Connectivity Test Results

- `http://localhost:8090/admin/login` → **`200 OK`**
- `http://localhost:8090/api/settings` → **`200 OK`**
- `http://localhost:8090/api/categories` → **`200 OK`**
- `http://localhost:8081/` → **`200 OK`**
- `http://127.0.0.1:3000/` (host) → **`200 OK`**
- `http://127.0.0.1:3000/` (inside `dokaan_storefront`) → **`200 OK`**
- `http://dokaan_web/api/settings` (inside `dokaan_storefront`) → **`200 OK`**

---

## 15. Notification Safety Status (**SAFE / SUPPRESSED**)

- **Discovery:** `admin/storage/app/private/settings/service-account-file.json` (`project_id: dokaan-9ab83`) **DOES exist** locally.
- **Protection Applied:**
  - Added `FIREBASE_PUSH_ENABLED: "false"` in `admin/docker-compose.yml` (`app` service).
  - Added early return guard in `admin/app/Services/FirebaseService.php` (`__construct()`) when `FIREBASE_PUSH_ENABLED=false`.
- **Verified inside `dokaan_app`:** `FCM_ENABLED='false'`.
- **Copied `user_fcm_tokens` (`95` rows):** Preserved untouched; **no** push notifications can be sent from local Docker while `FIREBASE_PUSH_ENABLED=false`.

---

## 16. Email Safety Status (**SAFE / LOG ONLY**)

- Added `MAIL_MAILER: log` override in `admin/docker-compose.yml` (`app` service).
- **Verified inside `dokaan_app`:** `MAIL=log`.
- `admin/.env` was **not** modified.

---

## 17. Files Created / Modified

| File | Action | Purpose |
|---|---|---|
| `admin/docker-compose.yml` | Modified | Added local overrides `MAIL_MAILER: log` and `FIREBASE_PUSH_ENABLED: "false"` |
| `admin/app/Services/FirebaseService.php` | Modified | Added `FIREBASE_PUSH_ENABLED` guard to prevent accidental live pushes |
| `web/Dockerfile.dev` | Created | Node 22 Alpine dev container for Next.js 16 |
| `web/docker-compose.yml` | Created | Runs `dokaan_storefront` on `:3000` attached to `admin_default` network |
| `web/.dockerignore` | Created | Excludes `node_modules`, `.next`, `out` from Docker build context |
| `web/.env.local` | Created | Local dev overrides pointing to `http://localhost:8090` / `http://dokaan_web/api` |
| `customer app/.../lib/config/constant.dart` | Modified | Supports `--dart-define=API_BASE_URL` & `APP_NAME` (prod default preserved) |
| `customer app/.../android/app/src/debug/res/xml/network_security_config.xml` | Created | Debug-only cleartext HTTP for `127.0.0.1`, `localhost`, `10.0.2.2` |
| `customer app/.../android/app/src/debug/AndroidManifest.xml` | Modified | Debug label `Dokaan Customer DEV` + debug network security config |
| `rider app/.../lib/config/constant.dart` | Modified | Supports `--dart-define=API_DOMAIN_URL` & `APP_NAME` (prod default preserved) |
| `rider app/.../android/app/src/debug/res/xml/network_security_config.xml` | Created | Debug-only cleartext HTTP for `127.0.0.1`, `localhost`, `10.0.2.2` |
| `rider app/.../android/app/src/debug/AndroidManifest.xml` | Modified | Debug label `Dokaan Rider DEV` + debug network security config |

---

## 18. Commands Executed / Remaining Commands to Run After Enabling Developer Mode

Once you enable **Windows Developer Mode** (`start ms-settings:developers` → toggle **Developer Mode ON**), run:

```powershell
# 1. Ensure ADB reverse is active
adb -s 0025565BN000479 reverse tcp:8090 tcp:8090

# 2. Build & install Customer App (DEV)
cd "D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0"
flutter build apk --debug --dart-define=API_BASE_URL=http://127.0.0.1:8090/api/ --dart-define=APP_NAME="Dokaan Customer DEV"
adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-debug.apk

# 3. Build & install Rider App (DEV)
cd "D:\dokaan updated\rider app\hyperLocal-multivendor-eCommerce-rider-app-v1.2.0\hyperLocal-multivendor-eCommerce-rider-app-v1.2.0"
flutter build apk --debug --dart-define=API_DOMAIN_URL=http://127.0.0.1:8090 --dart-define=APP_NAME="Dokaan Rider DEV"
adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-debug.apk
```

---

## 19–20. Errors Encountered & Remaining Blockers

1. **Windows Developer Mode disabled (BLOCKER for Flutter APKs):**
   - Exact error: `Building with plugins requires symlink support. Please enable Developer Mode in your system settings. Run start ms-settings:developers to open settings.`
   - Cannot be bypassed by the agent; requires toggling **Developer Mode → ON** in Windows Settings.
2. **Resolved during setup:** Added `web/.dockerignore` after initial Docker context transfer included `node_modules/` (~405 MB → 20.97 MB).
3. **Resolved during setup:** `customer app`'s `flutter pub get` completed cleanly (`5` patch bumps in lockfile: `intl`, `matcher`, `meta`, `test_api`, `vector_math`).

---

## 21. Final Verdict

> **`PARTIAL PASS`**
> - **PASS:** Local Laravel Docker (`:8090`), MySQL (`:3307`), phpMyAdmin (`:8081`), Next.js Docker (`:3000`), internal container-to-container API, `MAIL_MAILER=log`, `FIREBASE_PUSH_ENABLED=false` suppression, connected Android 16 device detection, `adb reverse tcp:8090 tcp:8090`, and both Flutter apps' local dev configuration.
> - **BLOCKED (user action required):** Flutter APK compilation and installation on `0025565BN000479` require enabling **Windows Developer Mode** (`start ms-settings:developers`).
