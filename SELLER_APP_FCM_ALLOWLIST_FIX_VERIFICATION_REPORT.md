# SELLER APP FCM ALLOWLIST FIX — VERIFICATION REPORT

**Date:** 2026-12-24  
**Device:** `0025565BN000479` (`A001T`, Android 16 / API 36)  
**Seller App:** `com.dokaan.orderapp.dokaan_order_app` (`Dokaan Orders`)  
**Rider App:** `com.dokaan.rider`  
**Local Only:** No source code modified, no APKs rebuilt, no DB records modified, no production calls.

---

## 1. Configuration Change

Updated [docker-compose.local-fcm.yml](file:///D:/dokaan%20updated/admin/docker-compose.local-fcm.yml) (gitignored local override):
- Preserved `FIREBASE_PUSH_ENABLED: "true"`
- Preserved `FIREBASE_LOCAL_ALLOWLIST_ONLY: "true"`
- Preserved `MAIL_MAILER: "log"`
- Appended verified Seller `#1` token (`user_fcm_tokens.id=98`, `user_id=2`, `seller@dokaan.in`) alongside existing Rider `#8` token (`user_fcm_tokens.id=97`, `user_id=69`, `store@dokaan.in`):
  - `ALLOW_1`: `dH9dBolM...9BC8yA` (Rider `#8`)
  - `ALLOW_2`: `dEKLVE8l...77qZ4Q` (Seller `#1`)
- Reloaded **only** `dokaan_app` via `docker compose -f docker-compose.yml -f docker-compose.local-fcm.yml up -d --no-deps app`, followed by `php artisan config:clear`.
- Preserved `dokaan_db`, `dokaan_web`, `dokaan_phpmyadmin`, `dokaan_storefront`, and all volumes.

---

## 2. Runtime & API Verification

| Check | Result |
|---|---|
| `ENV_PUSH_ENABLED` inside `dokaan_app` | **`true`** |
| `FIREBASE_LOCAL_ALLOWLIST_ONLY` | **`true`** |
| `ALLOWLIST_COUNT` | **`2`** (Rider `#8` + Seller `#1` only) |
| Local API `GET http://localhost:8090/api/settings` | **`HTTP 200`** (`11.496s`) |
| Negative allowlist test (`fake-unapproved-production-token-check-000000`) | **`{"success":0,"failure":0,"blocked":1,"error":"All recipients blocked by local FCM allowlist guard"}`** |

---

## 3. Controlled Seller FCM Push Verification

Dispatched one synthetic `data_only` `seller_new_order` message (Order `#999001`) strictly to `user_fcm_tokens.id=98` (`dEKLVE8l...77qZ4Q`) via `FirebaseService::sendDataOnlyMessage()`:

- **FCM HTTP v1 Result:** `{"success":1,"failure":0,"blocked":0}`
- **Physical Device `dumpsys notification` Evidence (`0025565BN000479`):**
  ```text
  NotificationRecord(0x0b95d4fa: pkg=com.dokaan.orderapp.dokaan_order_app user=UserHandle{0} id=1199001 tag=null importance=5 key=0|com.dokaan.orderapp.dokaan_order_app|1199001|null|10483: Notification(channel=seller_new_order_ringtone_channel shortcut=null contentView=null vibrate=null sound=null defaults=0 flags=AUTO_CANCEL|SILENT color=0x00000000 category=status vis=PUBLIC))
  ```
  - Native `DokaanMessagingService` received the `data_only` FCM push and posted notification **`id=1199001`** on **`seller_new_order_ringtone_channel`** with **`importance=5`** (HIGH) and **`vis=PUBLIC`** (lock-screen visible).

---

## 4. Physical Confirmation Needed (Not Claimed from Logs)

Please confirm physically on phone `0025565BN000479`:
1. Did you **hear** the custom `new_order_audio.aac` ringtone loop for Order `#999001`?
2. Did you **see** the **Dokaan - New Order** notification (`#999001`) on the notification shade / lock screen?
3. Remaining live user-driven matrix checks to confirm:
   - Minimized / another app open
   - Screen locked
   - Swiped from recent apps (not Force Stopped)
   - Fresh local COD order end-to-end (automatic trigger + ringtone stop on Accept/Reject)
   - Ringtone 60-second safety timeout

---

## 5. Preserved Systems

- Rider `#8` allowlisted token (`dH9dBolM...9BC8yA`) preserved.
- No copied production tokens allowlisted.
- Rush Delivery dynamic pricing, payment calculations, Seller Delivery OTP, and order lifecycle untouched.

---

## 6. Final Verdict

**PARTIAL PASS — Server Dispatch & Native Device Receipt Verified (`success: 1`, `NotificationRecord id=1199001` posted on `seller_new_order_ringtone_channel`, `importance=5`, `vis=PUBLIC`).**  
Awaiting your physical confirmation of **audible ringtone playback** and **lock-screen / background / recent-apps tests** before marking full PASS.
