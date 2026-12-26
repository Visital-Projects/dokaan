# SELLER APP (`Dokaan Orders`) — BACKGROUND & LOCK-SCREEN NOTIFICATION FAILURE AUDIT REPORT

**Date:** 2026-12-24  
**Mode:** Strictly read-only audit (**no source code, database records, Firebase config, allowlist, permissions, or APKs were modified**)  
**Target App:** `com.dokaan.orderapp.dokaan_order_app` (`Dokaan Orders`)  
**Device:** `0025565BN000479` (Android 16 / API 36)

---

## 1. Executive Summary

**CONFIRMED SINGLE PRIMARY ROOT CAUSE: The Seller App's registered FCM token (`id=98`, `dEKLVE8l...77qZ4Q`) is NOT in `admin/docker-compose.local-fcm.yml`'s `FIREBASE_TEST_DEVICE_TOKENS` allowlist.**

- The strict local Firebase safety guard (`FIREBASE_LOCAL_ALLOWLIST_ONLY=true`) is working exactly as designed and is **actively blocking every Seller App FCM push notification** (`seller_new_order` AND `seller_order_offer_cancelled`) before it ever reaches Google FCM HTTP v1.
- The **foreground ringtone only works because of the existing 8-second HTTP order polling timer** (`order_provider.dart:251`), which uses Flutter `audioplayers` (`ringing_engine.dart:380`) — completely masking the blocked FCM pipeline.
- **No Seller App source code change or APK rebuild is required to fix the confirmed blocker.** Only the Seller App's verified token (`dEKLVE8l...77qZ4Q`) needs to be appended to `FIREBASE_TEST_DEVICE_TOKENS` in `admin/docker-compose.local-fcm.yml` (with user approval) and the `dokaan_app` container environment reloaded.

---

## 2. Confirmed Root Cause Evidence

### A. Seller FCM Token IS Registered in Local DB
From read-only query on `dokaan_db.user_fcm_tokens`:

| `id` | `user_id` | Account | `device_type` | Masked Token | `updated_at` |
|---:|---:|---|---|---|---|
| **98** | **2** | `seller@dokaan.in` (Seller `#1`, `THE LITTLE MART`) | `android` | **`dEKLVE8l...77qZ4Q`** | `2026-12-24 11:10:29` |
| 97 | 69 | `store@dokaan.in` (Rider `#8`) | `android` | `dH9dBolM...9BC8yA` | `2026-12-23 11:10:37` |
| 96 | 5 | Customer test account | `android` | `di7pIK3d...231IIE` | `2026-12-23 10:33:53` |

### B. Local Firebase Allowlist ONLY Contains the Rider Token
From `D:\dokaan updated\admin\docker-compose.local-fcm.yml`:
```yaml
services:
  app:
    environment:
      FIREBASE_PUSH_ENABLED: "true"
      FIREBASE_LOCAL_ALLOWLIST_ONLY: "true"
      FIREBASE_TEST_DEVICE_TOKENS: "dH9dBolM...9BC8yA"  # Rider #8 ONLY! Seller dEKLVE8l...77qZ4Q MISSING!
      MAIL_MAILER: "log"
```

### C. Laravel Logs Prove Order #202 Dispatched and Was Blocked
From `D:\dokaan updated\admin\storage\logs\laravel.log` (Order `#202` created `2026-12-24 11:49:01`, status `awaiting_store_response`):
```text
[2026-12-24 11:10:52] local.WARNING: Firebase sendBulkNotification blocked unapproved tokens by local allowlist guard {"requested":5,"allowed":0,"blocked":5}
[2026-12-24 11:10:53] local.WARNING: Firebase sendBulkNotification blocked unapproved tokens by local allowlist guard {"requested":4,"allowed":0,"blocked":4}
[2026-12-24 11:10:53] local.INFO: seller_order_offer_cancelled dispatch completed {"order_id":201,"seller_id":1,"token_count":4,"success":0,"failure":0,"blocked":4}
[2026-12-24 11:49:06] local.WARNING: Firebase sendBulkNotification blocked unapproved tokens by local allowlist guard {"requested":5,"allowed":0,"blocked":5}
[2026-12-24 11:49:09] local.WARNING: Firebase sendBulkNotification blocked unapproved tokens by local allowlist guard {"requested":4,"allowed":0,"blocked":4}
```
- **Order `#201` cancellation (`11:10:53`):** `token_count: 4, success: 0, failure: 0, blocked: 4`
- **Order `#202` new order (`11:49:09`):** `requested: 4, allowed: 0, blocked: 4` (Seller `#1` had 4 tokens in DB; all 4 — including the fresh `id=98` token — were blocked).

---

## 3. Why Foreground Ringtone Works (Masking the FCM Block)

| Mechanism | Source | Behavior |
|---|---|---|
| **8-second HTTP polling** | `lib/providers/order_provider.dart:251` (`Timer.periodic(const Duration(seconds: 8), ...)`) | Detects new orders directly over HTTP while app is in foreground. |
| **Flutter audio player** | `lib/services/ringing_engine.dart:380` (`_audioPlayer.play(AssetSource('audio/new_order_audio.aac'))`) | Plays ringtone inside the Flutter process. |
| **Channel used** | `dokaan_order_alerts_channel_v2` | `mLastNotificationUpdateTimeMs=1798093208381` (non-zero — posted locally while open). |
| **Native FCM channel** | `seller_new_order_ringtone_channel` | `mLastNotificationUpdateTimeMs=0` (**never received a single notification**). |

---

## 4. Environment, Installed APK & Device Checks

| Check | Result |
|---|---|
| Docker containers (`dokaan_app`, `dokaan_web`, `dokaan_db`) | All Up (`dokaan_db` healthy, PHP responsive) |
| `QUEUE_CONNECTION` (`admin/.env`) | `sync` (dispatch runs immediately after DB commit — no queue worker needed) |
| Installed package & version | `com.dokaan.orderapp.dokaan_order_app`, `versionName=1.0.0`, `versionCode=1`, `targetSdk=36` |
| `lastUpdateTime` | `2026-12-24 11:10:16` |
| `stopped=` state | `stopped=false`, `notLaunched=false` |
| `POST_NOTIFICATIONS` permission | **`granted=true`** |
| `DokaanMessagingService` in installed APK | **Present** (`8640de8 com.dokaan.orderapp.dokaan_order_app/.DokaanMessagingService`, action `com.google.firebase.MESSAGING_EVENT`) |
| `seller_new_order_ringtone_channel` | **Exists**, `mImportance=5` (HIGH), `mSound=null` (intentional — native `MediaPlayer` plays ringtone), `mVibrationEnabled=true` |
| Standby bucket | `10` (`ACTIVE` — best bucket) |
| Doze / Battery optimization whitelist | Not whitelisted (secondary hardening note; **not** the current failure cause) |
| Native source resources | `DokaanMessagingService.kt`, `RingtoneAlertManager.kt`, `res/raw/new_order_audio.aac` all present (`True`) |
| Existing ADB logcat | Zero entries from `DokaanMessagingService` / `RingtoneAlertManager` / `seller_new_order` — confirms no FCM message reached the device |

---

## 5. Backend Payload & Native Service Verification

- `admin/app/Listeners/Order/NewOrderNotification.php` (lines `126-156`) generates the correct `data_only: true` payload:
  - `type`: `'seller_new_order'`
  - `channel_id`: `'seller_new_order_ringtone_channel'`
  - `sound`: `'new_order_audio'`
  - `max_ring_seconds`: `'60'`
  - `android.priority`: `'high'`
- Dispatched strictly inside `DB::afterCommit()` (line `39`) with per-`(order_id, seller_id)` deduplication (`Cache::add("seller_new_order_dispatched:{$orderId}:{$sellerId}", ...)`).

---

## 6. Rider vs Seller Implementation Comparison

| Area | Rider App (`com.dokaan.rider`) | Seller App (`com.dokaan.orderapp.dokaan_order_app`) |
|---|---|---|
| Fresh FCM token registered in DB | Yes (`id=97`, `user_id=69`) | Yes (`id=98`, `user_id=2`) |
| **Token in `docker-compose.local-fcm.yml` allowlist** | **YES (`dH9dBolM...9BC8yA`)** | **NO (`dEKLVE8l...77qZ4Q` MISSING)** |
| `DokaanMessagingService` registered | Yes | Yes |
| `data_only: true` high-priority payload | Yes | Yes |
| Native ringtone channel importance | `5` (HIGH) | `5` (HIGH) |
| Background/lock-screen FCM receipt | **Verified working** (Order `#179`) | **Blocked before leaving Laravel** |

---

## 7. Failure Point Matrix

| # | Stage | Status | Notes |
|---:|---|---|---|
| 1 | Seller login | **PASS** | User ID `2` authenticated (`seller@dokaan.in`) |
| 2 | Firebase initialization | **PASS** | Token generated and registered |
| 3 | Seller FCM token generation | **PASS** | `dEKLVE8l...77qZ4Q` |
| 4 | Token registration API (`POST /api/seller/fcm-token`) | **PASS** | Stored as `user_fcm_tokens.id=98` at `2026-12-24 11:10:29` |
| 5 | Correct seller ownership | **PASS** | Linked to `user_id=2` (Seller `#1`, `THE LITTLE MART`) |
| 6 | **Local Firebase allowlist** | **FAIL** | **Seller token `dEKLVE8l...77qZ4Q` missing from `FIREBASE_TEST_DEVICE_TOKENS`** |
| 7 | Automatic checkout notification dispatch | **PASS** | Order `#202` triggered dispatch at `11:49:09` (`QUEUE_CONNECTION=sync`) |
| 8 | FCM payload generation | **PASS** | `data_only: true`, `seller_new_order`, `priority: high` |
| 9 | Firebase HTTP v1 acceptance | **FAIL** | Never sent — blocked by allowlist guard (`blocked: 4, allowed: 0`) |
| 10 | Android native message receipt | **UNVERIFIED** | Blocked upstream at stage 6 |
| 11 | Notification permission (`POST_NOTIFICATIONS`) | **PASS** | `granted=true` |
| 12 | Notification channel (`seller_new_order_ringtone_channel`) | **PASS** | Exists, `mImportance=5`, `mLastNotificationUpdateTimeMs=0` |
| 13 | Background notification display | **UNVERIFIED** | Blocked upstream at stage 6 |
| 14 | Background ringtone | **UNVERIFIED** | Blocked upstream at stage 6 |
| 15 | Locked-screen notification display | **UNVERIFIED** | Blocked upstream at stage 6 |
| 16 | Locked-screen ringtone | **UNVERIFIED** | Blocked upstream at stage 6 |
| 17 | Recent-apps removal behavior | **UNVERIFIED** | Blocked upstream at stage 6 |
| 18 | Ringtone cancellation after seller action | **FAIL** | Order `#201` cancel blocked (`blocked: 4, success: 0`) for the same reason |

*(Note: Android Force Stop prevents delivery until the user manually reopens the app; that is separate from ordinary recent-apps swipe/backgrounding.)*

---

## 8. Recommended Minimum Fix (Awaiting User Approval)

1. **No Seller APK rebuild needed.**
2. **No backend PHP code change needed.**
3. Append the verified Seller App test token (`user_fcm_tokens.id=98`, `dEKLVE8l...77qZ4Q`) alongside the existing Rider App token (`id=97`, `dH9dBolM...9BC8yA`) in `admin/docker-compose.local-fcm.yml` (comma-separated in `FIREBASE_TEST_DEVICE_TOKENS`).
4. Recreate only `dokaan_app` with the local override compose file so the new env var is loaded (preserving `dokaan_db` and all volumes).
5. Run a live test: place one fresh local order with `Dokaan Orders` minimized, then locked, and confirm:
   - Laravel log shows `allowed: 1, blocked: 3` (only Seller `#1`'s fresh token receives the message; copied production tokens remain blocked).
   - `DokaanMessagingService` receives `seller_new_order` and starts the native looping ringtone on `seller_new_order_ringtone_channel`.
   - Accepting/rejecting the order sends `seller_order_offer_cancelled` and stops the ringtone immediately.

**Status:** Audit complete. Waiting for your approval to add the Seller test token to `admin/docker-compose.local-fcm.yml` and run the live background & lock-screen verification.
