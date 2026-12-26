# DOKAAN ORDERS — LOGIN CONNECTION TIMEOUT DIAGNOSIS & FIX REPORT

**Date:** 2026-12-24  
**Project Root:** `D:\dokaan updated`  
**Flutter App:** `D:\dokaan updated\dokaan-notification-app-main\dokaan-notification-app-main`  
**Application ID:** `com.dokaan.orderapp.dokaan_order_app`  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Final Verdict:** **`PARTIAL PASS — Root Cause Identified (Docker Desktop Engine Hung) & Login Label Fixed; Restart Docker Desktop to Restore Port 8090`**

---

## 1. Exact Root Cause

The login timeout (`"Connection timed out. Please check your network connection."`) is **NOT** caused by Flutter, ADB reverse, URL formatting, or seller authentication code.

**Confirmed Root Cause:** The **Docker Desktop / WSL2 Linux engine VM is hung/unresponsive** on the Windows host:
- `wslrelay` still accepts TCP connections (`PORT 8090 = OPEN`, `3000 = OPEN`, `3307 = OPEN`, `8081 = OPEN`).
- However, **every HTTP request to `http://localhost:8090/api/settings` hangs and times out (`HTTP 000`, `TIME=8.005s`)**.
- **`docker ps` itself hangs past 10 seconds (`DOCKER_CLI_HUNG_OVER_10S`)**, and `docker exec dokaan_web ...` also hangs.
- Host RAM snapshot: `FreeMB=1011 / TotalMB=7522`, with `vmmemWSL` sitting at `142 MB` alongside `6` `docker.exe` and `4` `docker-compose.exe` processes.

Because `com.dokaan.orderapp.dokaan_order_app` has a 15-second Dio `connectTimeout`/`receiveTimeout`, its `POST http://127.0.0.1:8090/api/seller/login` connects to `wslrelay` over `adb reverse`, receives no HTTP response from the stalled Docker engine, and times out after 15s.

---

## 2. Connectivity & URL Verification

| Check | Result | Evidence |
| :--- | :---: | :--- |
| Connected Android device | **PASS** | `0025565BN000479` (`device`, `A001T`) |
| ADB reverse `tcp:8090` | **PASS** | `UsbFfs tcp:8090 tcp:8090` active |
| Runtime API URL (`activeBaseUrl`) | **PASS** | `http://127.0.0.1:8090/api` → `POST http://127.0.0.1:8090/api/seller/login` (no duplicate `/api` or slashes) |
| TCP Port `8090`, `3000`, `3307`, `8081` | **OPEN** | Accepted by `wslrelay` |
| HTTP `GET /api/settings` | **TIMEOUT** | `DIRECT_SETTINGS=000 TIME=8.005345s` |
| `docker ps` / `docker exec dokaan_web` | **HUNG** | `DOCKER_CLI_HUNG_OVER_10S` |
| Debug cleartext HTTP config | **PASS** | `android/app/src/debug/res/xml/network_security_config.xml` allows `127.0.0.1`, `localhost`, `10.0.2.2` |

---

## 3. Source Code Changes Made (Environment Label Fix)

1. **`lib/screens/login_screen.dart`**
   - Replaced hardcoded `"Dokaan Production System • SSL Encrypted"` with:
     - **`"Dokaan Local Development System"`** when `ApiConstants.isLocalOverride` is `true`
     - **`"Dokaan Production System • SSL Encrypted"`** for actual production HTTPS builds
2. **`lib/providers/auth_provider.dart`**
   - Updated the fallback connection error message to show `"Unable to connect to local server. Please check Docker and ADB reverse."` in local override mode.

**Unchanged:** Package ID (`com.dokaan.orderapp.dokaan_order_app`), app label (`Dokaan Orders`), Customer App, Rider App, Rider FCM allowlist, Seller-level Delivery OTP, and DB records.

---

## 4. Required Manual Recovery Step

Restart **Docker Desktop** cleanly on Windows (System Tray → right-click Docker Desktop → **Restart**; or **Quit**, run `wsl --shutdown` in PowerShell, then start Docker Desktop again).

*(Note: I did not forcibly kill Docker Desktop / `vmmemWSL` automatically so as not to interrupt your other paused `careid-*` containers without approval.)*

Once Docker Desktop is back up, verify with:
```powershell
cd "D:\dokaan updated"
.\start_local_android_dev.ps1
```
Then retry seller login (`seller@dokaan.in`) inside **Dokaan Orders** on `0025565BN000479`! *(Optionally rebuild/install `Dokaan Orders` when ready so the updated `"Dokaan Local Development System"` footer label appears on screen.)*
