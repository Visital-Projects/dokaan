# GOOGLE SIGN-IN LOCAL TEST REPORT — DOKAAN CUSTOMER APP

**Date:** 2026-12-23  
**Project Root:** `D:\dokaan updated`  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Package:** `com.dokaan.customer` (`PID 26616`)  
**Local API:** `http://127.0.0.1:8090/api/` (via `adb reverse tcp:8090 tcp:8090`)  
**Final Verdict:** **`FAIL — CONFIGURATION MISMATCH (Debug SHA-1 Not Registered)`**

---

## 1. Executive Summary

Google Sign-In failed **before** reaching Firebase Auth or the local Laravel backend.  
When the user tapped **Continue with Google** and selected a Google account in Android Credential Manager, Google Play Services rejected the app with:

```text
UNREGISTERED_ON_API_CONSOLE  ->  [16] Account reauth failed
```

**Exact Root Cause:**  
The debug APK installed on `0025565BN000479` is signed with this machine's Android Debug keystore (`SHA-1: 2D:C6:3A:24:77:85:36:C9:57:F3:A2:BB:DB:BB:49:ED:CA:C6:4F:A2`), which is **not registered** in Firebase project `dokaan-9ab83` for package `com.dokaan.customer`. Only SHA-1 `63:80:33:DF:5B:07:FD:0F:FA:05:BF:35:A3:A0:63:23:E0:4E:95:BB` is registered in the local `google-services.json`.

**Why "nothing happened" on screen:**  
When Android Credential Manager returned the `[16] Account reauth failed` error to `com.dokaan.customer`, the error path silently returned an empty string (`auth_repo.dart:265-266`) and `auth_bloc.dart:531-533` emitted `AuthInitial()` without displaying any error toast/snackbar.

No Firebase/OAuth/production settings were modified, no credentials/tokens were exposed, and `FIREBASE_PUSH_ENABLED=false` remained active.

---

## 2. Verification Checklist

| Check | Result | Details |
| :--- | :---: | :--- |
| Connected Android device | **PASS** | `0025565BN000479` (`device`) |
| ADB reverse `tcp:8090` | **PASS** | `UsbFfs tcp:8090 tcp:8090` active |
| Docker backend (5 containers) | **PASS** | `dokaan_app`, `dokaan_web`, `dokaan_db` (healthy), `dokaan_phpmyadmin`, `dokaan_storefront` up |
| Local API reachability | **PASS** | `http://localhost:8090/api/settings` → `HTTP 200` |
| Laravel `googleLogin` setting | **PASS** | `settings.authentication.googleLogin = TRUE`, `firebase = TRUE` |
| Laravel Firebase service account | **PASS** | `admin/storage/app/private/settings/service-account-file.json` exists (`project_id = dokaan-9ab83`) |
| Web OAuth Client ID (`client_type: 3`) | **PASS** | `AppConstant.serverClientId` matches `google-services.json` (`739136196193-ffc487cqgbk93a24tpn276jqcp997jpg.apps.googleusercontent.com`) |
| Debug APK SHA-1 registered in Firebase | **FAIL** | Debug SHA-1 (`2D:C6:...4F:A2`) != registered SHA-1 (`63:80:...95:BB`) |
| Google Sign-In flow completes | **FAIL** | `[8] Unknown error [status=UNREGISTERED_ON_API_CONSOLE]` → `[16] Account reauth failed` |
| Firebase ID token validation | **NOT REACHED** | Blocked at Google Play Services Credential Manager |
| Local Laravel `/api/auth/google/callback` called | **NOT REACHED** | `laravel.log` unchanged at `1054` lines; `0` `[GOOGLE_CALLBACK]` entries |
| Local DB `users` table updated | **NOT REACHED** | `users` count unchanged (`52` before → `52` after) |
| Navigation to Home screen | **FAIL** | App silently returned to Login (`AuthInitial()`) |

---

## 3. Fingerprint Comparison (Proven with `apksigner` & `keytool`)

### Installed Debug APK (`app-debug.apk`)
- **DN:** `C=US, O=Android, CN=Android Debug`
- **SHA-1:** `2D:C6:3A:24:77:85:36:C9:57:F3:A2:BB:DB:BB:49:ED:CA:C6:4F:A2`
- **SHA-256:** `BC:9E:91:72:B5:E3:08:F8:8F:73:DB:83:7B:A8:4C:41:F7:94:5D:2E:17:93:9C:ED:1B:04:E2:8F:AB:BE:EA:D1`
- Matches `$env:USERPROFILE\.android\debug.keystore` (`androiddebugkey`).

### Registered in `customer-app-v1.2.0/android/app/google-services.json` (`dokaan-9ab83`)
- **Package:** `com.dokaan.customer`
- **Android OAuth Client (`client_type: 1`):**
  - Client ID: `739136196193-kc20mtmefsgu7f492l51bjinkspl6ns9.apps.googleusercontent.com`
  - **SHA-1:** `63:80:33:DF:5B:07:FD:0F:FA:05:BF:35:A3:A0:63:23:E0:4E:95:BB` (**MISMATCH**)
- **Web OAuth Client (`client_type: 3`):**
  - Client ID: `739136196193-ffc487cqgbk93a24tpn276jqcp997jpg.apps.googleusercontent.com` (**MATCHES** `lib/config/constant.dart:14`)

---

## 4. Captured Log Evidence (Redacted)

### ADB Logcat (`09:40:47`, immediately after account selection)
```text
12-23 09:40:47.425   433   433 W Auth.Api.Credentials: [AccountReauth_flowRunner] Flow failed. [CONTEXT service_id=68 ]
12-23 09:40:47.425   433   433 W Auth.Api.Credentials: cyzs: [8] Unknown error [status=UNREGISTERED_ON_API_CONSOLE].
12-23 09:40:47.425   433   433 W Auth.Api.Credentials: [GoogleSignIn_flowRunner] Flow failed. [CONTEXT service_id=68 ]
12-23 09:40:47.425   433   433 W Auth.Api.Credentials: cyzs: [16] Account reauth failed.
12-23 09:40:47.426   433   433 W Auth.Api.Credentials: [GoogleSignInChimeraActivity] Activity finished with error. [CONTEXT service_id=363 ]
12-23 09:40:47.426   433   433 W Auth.Api.Credentials: cyzs: [16] Account reauth failed.
12-23 09:40:47.463  1959  1959 I CredentialManager: onUiEntrySelected with entryType: credential_key
12-23 09:40:47.469 26616  8158 I CredManProvService: GetCredentialResponse error returned from framework
```

### Local Laravel & MySQL Evidence
- `admin/storage/logs/laravel.log`: `1054` lines before and `1054` lines after (`0` `[GOOGLE_CALLBACK]` entries).
- Local MySQL `dokaan.users`: `52` rows before and `52` rows after.

---

## 5. Additional Code Audit Findings

1. **Silent error suppression on UI (`auth_repo.dart:265-266`, `auth_bloc.dart:531-534`):**  
   When Google Sign-In fails via Credential Manager (`[16]`), `googleLogin()` returns `''` (empty string) and `_onGoogleLoginRequest()` emits `AuthInitial()` with no error feedback.
2. **Sensitive token logging (`auth_bloc.dart:530`):**  
   `log('Firebase token via google  $firebaseUserToken');` logs the full Firebase ID token in debug builds. Recommend removing or redacting this log line.
3. **Laravel `AuthApiController.php` is ready:**  
   Line 154 properly unwraps `$auth = $auth['data'];` before calling `$auth->verifyIdToken($request->idToken)` and matches/creates the user in `users` by email, minting a Sanctum token (`access_token`).

---

## 6. Required Fix (Requires Your Approval Before Applying)

To fix local Google Sign-In on this Windows machine **without breaking production** (keep the existing `63:80:...95:BB` SHA-1 intact):

1. Open **Firebase Console** → project **`dokaan-9ab83`** → **Project settings** → **General** → **Your apps** → Android app **`com.dokaan.customer`**.
2. Click **Add fingerprint** and add **both** debug fingerprints from this PC:
   - **SHA-1:** `2D:C6:3A:24:77:85:36:C9:57:F3:A2:BB:DB:BB:49:ED:CA:C6:4F:A2`
   - **SHA-256:** `BC:9E:91:72:B5:E3:08:F8:8F:73:DB:83:7B:A8:4C:41:F7:94:5D:2E:17:93:9C:ED:1B:04:E2:8F:AB:BE:EA:D1`
   *(Adding a debug fingerprint is additive and does **not** affect the existing production release SHA-1 `63:80:...95:BB`.)*
3. Download the updated `google-services.json` and replace `customer-app-v1.2.0/android/app/google-services.json` (wait ~1–5 minutes for Google OAuth propagation).
4. Note: Because Google Play Services validates the app signing cert + package name against Google Cloud OAuth servers directly, re-testing can work as soon as Google propagates the SHA-1 — and rebuilding with the updated `google-services.json` keeps the local project in sync.
5. Re-run this exact test on `0025565BN000479` to confirm `[GOOGLE_CALLBACK]` appears in `laravel.log` and the user lands on the Home screen.

*(Note: For the Rider App `com.dokaan.rider`, its `google-services.json` only has `4aefcb299452e77d5acda6b98d73ba0697560885`. Add the same debug SHA-1/SHA-256 there too if you ever test Google Sign-In in the Rider App.)*

---

## 7. Safety Rules Confirmed

- Production Firebase/OAuth settings: **Untouched**
- Live Laravel database: **Untouched**
- `FIREBASE_PUSH_ENABLED=false`: **Preserved**
- FCM notifications / SMS: **None sent**
- APK rebuilt: **No**
- Credentials / tokens exposed: **None**
