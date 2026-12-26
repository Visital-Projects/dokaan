# GOOGLE SIGN-IN LOCAL RETEST REPORT — DOKAAN CUSTOMER APP

**Date:** 2026-12-23  
**Project Root:** `D:\dokaan updated`  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Package:** `com.dokaan.customer` (`PID 15660`)  
**Local API:** `http://127.0.0.1:8090/api/` (via `adb reverse tcp:8090 tcp:8090`)  
**Final Verdict:** **`PASS`** *(Full end-to-end Google Sign-In → Firebase ID token verification → Local Docker Laravel Sanctum session → Home screen verified)*

---

## 1. Executive Summary

After registering the debug keystore SHA-1 and SHA-256 fingerprints in Firebase project `dokaan-9ab83` and rebuilding the Customer App with the updated `google-services.json`, Google Sign-In succeeded end-to-end on device `0025565BN000479`.

- The previous `UNREGISTERED_ON_API_CONSOLE` / `[16] Account reauth failed` error is **completely resolved**.
- Android Credential Manager returned a valid Google credential to `com.dokaan.customer`.
- The app sent the Firebase ID token (`idToken_len: 1137`) to the **local Docker Laravel** endpoint (`POST /api/auth/google/callback`, Docker bridge IP `172.18.0.1`).
- Laravel verified the Firebase ID token, matched existing local customer **`user_id=5`** (no duplicate user created), minted Sanctum token **`personal_access_tokens.id=597`** at `2026-12-23 10:33:53`, and the app navigated to the **Home** screen.

---

## 2. Firebase Configuration Verification

File inspected: `D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0\android\app\google-services.json` (`2,822` bytes, updated `12/23/2026 09:45:56`).  
*(Note: No `google-services*.json` was found in Windows `Downloads`; the updated file was already placed directly in `android/app/` before this run. Rider App configuration was not modified.)*

| Field | Verified Value | Status |
| :--- | :--- | :---: |
| Firebase project ID | `dokaan-9ab83` | **PASS** |
| Android package name | `com.dokaan.customer` | **PASS** |
| Debug SHA-1 (`client_type: 1`) | `2dc63a24778536c957f3a2bbdbbb49edcac64fa2` | **PASS** |
| Production SHA-1 (`client_type: 1`) | `638033df5b07fd0ffa05bf35a3a06323e04e95bb` | **PASS (intact)** |
| Web OAuth Client ID (`client_type: 3`) | `739136196193-ffc487cqgbk93a24tpn276jqcp997jpg.apps.googleusercontent.com` | **PASS (matches `AppConstant.serverClientId`)** |

---

## 3. Build, Install & Launch Summary

- **Build command:**
  ```powershell
  flutter clean
  flutter pub get
  flutter build apk --debug --android-skip-build-dependency-validation --dart-define=API_BASE_URL=http://127.0.0.1:8090/api/ --dart-define=APP_NAME="Dokaan Customer DEV"
  ```
- **Build result:** **PASS** (`689.3s`, exit `0`)
- **APK size:** `218,849,435` bytes (~208.7 MB)
- **ADB device:** `0025565BN000479` (`device`, `A001T`)
- **ADB reverse:** `UsbFfs tcp:8090 tcp:8090` (active)
- **Install:** `adb -s 0025565BN000479 install -r` → **`Success`** (app data preserved)
- **Launch:** `PID 15660`
- **Rider App rebuilt/modified:** **No**

---

## 4. End-to-End Verification Evidence (Redacted)

| Check | Result | Evidence |
| :--- | :---: | :--- |
| Google Sign-In succeeds | **PASS** | `[GoogleSignIn_flowRunner] Flow completed.` + `CredManProvService: GetCredentialResponse returned from framework` |
| `UNREGISTERED_ON_API_CONSOLE` resolved | **PASS** | `0` occurrences in post-test `logcat` |
| Firebase ID token verification succeeds | **PASS** | Laravel received `idToken_len=1137` and minted Sanctum token (`id=597`) with `0` errors |
| Local Laravel API used | **PASS** | `laravel.log` recorded `[GOOGLE_CALLBACK]` from Docker bridge `ip=172.18.0.1`; `0` `admin.dokaan.in` hits |
| Customer matched/created in local DB | **PASS** | Matched existing `users.id=5` (`users_count` stayed `52`) |
| Local auth session established | **PASS** | `personal_access_tokens.id=597` created for `tokenable_id=5` at `2026-12-23 10:33:53` |
| App navigates to Home screen | **PASS** | Confirmed by user on `0025565BN000479` |

### Redacted Log Snippets

**ADB Logcat (`10:33:28 – 10:33:31`):**
```text
12-23 10:33:31.463 13727 13727 I Auth.Api.Credentials: [GoogleSignIn_flowRunner] Flow completed. [CONTEXT service_id=68 ]
12-23 10:33:31.520 15660 16861 I CredManProvService: GetCredentialResponse returned from framework
```

**Local Laravel Log (`admin/storage/logs/laravel.log`, line `1055`, up from `1054`):**
```text
[2026-12-23 10:33:38] local.INFO: [GOOGLE_CALLBACK] Request received {"has_idToken":true,"idToken_len":1137,"device_type":"android","has_fcm_token":true,"method":"POST","ip":"172.18.0.1"}
```

**Local MySQL (`dokaan`):**
```text
users_count=52
latest_token_id=597 user_id=5 created_at=2026-12-23 10:33:53
```

---

## 5. Safety Rules Verification

- `FIREBASE_PUSH_ENABLED=false` — **Preserved**
- `FIREBASE_LOCAL_ALLOWLIST_ONLY=true` — **Preserved**
- `FIREBASE_TEST_DEVICE_TOKENS=` (empty) — **Preserved**
- `MAIL_MAILER=log` — **Preserved**
- Production Firebase / live Laravel DB — **Untouched**
- Rider App — **Not rebuilt or modified**
- Raw tokens / credentials / emails — **None exposed**

---

## 6. Optional Follow-Up Hardening (Not Applied Here)

From the earlier code audit, two small quality/security items remain in the Customer App for whenever you want them cleaned up:
1. Remove/redact `log('Firebase token via google  $firebaseUserToken');` in `lib/screens/auth/bloc/auth/auth_bloc.dart:530`.
2. Show a user-facing error message instead of silently returning `''` on non-cancel Credential Manager errors in `lib/screens/auth/repo/auth_repo.dart:265-266`.
