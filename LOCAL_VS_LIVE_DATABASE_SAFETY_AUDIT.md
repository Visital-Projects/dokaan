# LOCAL VS LIVE DATABASE SAFETY AUDIT — Dokaan Updated

**Audit Date:** 2026-12-21  
**Project Root:** `D:\dokaan updated`  
**Mode:** Strictly Read-Only (no code, DB, migration, Docker, `.env`, API URL, or Firebase changes; no production connections; all credentials masked)

---

## Final Safety Verdict

> **`PARTIALLY SAFE`**

- **Local Laravel + Docker MySQL (`dokaan_db`) are 100% isolated** from the live production MySQL database (**Option A**: local Docker MySQL contains an independent copy imported from `dokaan (9).sql`).
- **HOWEVER**, **all three client applications (Next.js Website, Customer Flutter App, Rider Flutter App) currently point to the LIVE PRODUCTION API (`https://admin.dokaan.in`)**. Testing with those clients before switching their API base URLs would send real traffic and writes to production.

---

## 1. Local Laravel Database Configuration

| Setting | `admin/.env` | `dokaan_app` Container Env (`docker-compose.yml` override) |
|---|---|---|
| `APP_ENV` | `local` | `local` |
| `APP_URL` | `http://localhost:8090` | `http://localhost:8090` |
| `DB_CONNECTION` | `mysql` | `mysql` |
| `DB_HOST` | `127.0.0.1` | **`db`** (Docker Compose DNS for `dokaan_db`) |
| `DB_PORT` | `3306` | `3306` |
| `DB_DATABASE` | `dokaan` | `dokaan` |
| `DB_USERNAME` | `***` | `***` |
| `DB_PASSWORD` | `***` | `***` |
| Config cache (`bootstrap/cache/config.php`) | **Does not exist** (`CONFIG_CACHED=NO`) | Not cached |

---

## 2. Actual Active Laravel Database Connection (Verified Live)

Read-only identity check executed inside `dokaan_app` and cross-checked directly against `dokaan_db`:

| Field | Laravel Active Connection (`dokaan_app`) | Local Docker MySQL (`dokaan_db`) | Match? |
|---|---|---|---|
| `config('database.connections.mysql.host')` | `db` | Container service `db` (`172.18.0.2`) | **YES** |
| `config('database.connections.mysql.port')` | `3306` | `3306` | **YES** |
| `config('database.connections.mysql.database')` | `dokaan` | `dokaan` | **YES** |
| `@@hostname` | `e5161299f862` | `e5161299f862` | **EXACT MATCH** |
| `@@port` | `3306` | `3306` | **EXACT MATCH** |
| `@@version` | `8.0.46` | `8.0.46` | **EXACT MATCH** |
| `@@server_uuid` | `204de2b4-fd18-11f1-baf8-d6736b0d61cc` | `204de2b4-fd18-11f1-baf8-d6736b0d61cc` | **EXACT MATCH** |

---

## 3. Docker MySQL Configuration

- **Container Name:** `dokaan_db`
- **Image:** `mysql:8.0` (Server version `8.0.46`, healthy)
- **Network:** `admin_default`
  - `dokaan_db`: `172.18.0.2/16`
  - `dokaan_app`: `172.18.0.3/16`
  - `dokaan_phpmyadmin`: `172.18.0.4/16`
  - `dokaan_web`: `172.18.0.5/16`
- **Port Mapping:** `0.0.0.0:3307->3306/tcp` (host `localhost:3307` → container `3306`)
- **Persistent Volume:** `admin_mysql_data` → `/var/lib/mysql` (local Docker Desktop volume)
- **Other Dokaan Containers:**
  - `dokaan_web` (`nginx:alpine`): `0.0.0.0:8090->80/tcp`
  - `dokaan_phpmyadmin` (`phpmyadmin:latest`): `0.0.0.0:8081->80/tcp`
  - `dokaan_app` (`admin-app`): `9000/tcp` (internal PHP-FPM only)

---

## 4. Local Database Name

- **`dokaan`** (inside local container `dokaan_db`, volume `admin_mysql_data`).

---

## 5. Is Docker MySQL Independent?

- **YES.** Both `@@hostname` (`e5161299f862`) and `@@server_uuid` (`204de2b4-fd18-11f1-baf8-d6736b0d61cc`) prove that Laravel connects strictly to the local `dokaan_db` container over the private `admin_default` Docker bridge network. There is **no** connection to any remote/production MySQL host.

---

## 6. Does the Data Appear to Be a Production Copy?

- **YES (static snapshot).** The database was imported from the local phpMyAdmin dump file `D:\dokaan updated\dokaan (9).sql` (exported from MySQL `8.0.45` on `Dec 21, 2026 at 02:41 PM`). It contains `93` tables, including `11,528` products, `50` orders, `2` sellers, `3` stores, `7` delivery boys (`5` verified/active), and `95` saved `user_fcm_tokens`.
- **Important warning about copied `user_fcm_tokens`:** Because the dump contains real-looking saved FCM tokens (`95` tokens across `44` users), enabling Firebase locally **could accidentally send test push notifications to real devices** if you trigger notifications on existing users instead of dedicated test accounts!

---

## 7. Client Application API Destinations

| Application | Config File | Current URL | Destination |
|---|---|---|---|
| **Next.js Website (`web`)** | `web/.env:5, 8, 11` (`web/.env.local` does **not** exist) | `https://admin.dokaan.in/api` | **LIVE PRODUCTION** |
| **Customer Flutter App** | `customer app/.../lib/config/constant.dart:2` | `https://admin.dokaan.in/api/` | **LIVE PRODUCTION** |
| **Rider Flutter App** | `rider app/.../lib/config/constant.dart:3-5` | `https://admin.dokaan.in` | **LIVE PRODUCTION** |

---

## 8. Production Impact Risks

1. **HIGH — Client apps hit live production:** Running `web`, `customer app`, or `rider app` as currently configured will read from and write to **`https://admin.dokaan.in`** (live production).
2. **HIGH — Copied FCM tokens in local DB:** Once local Firebase Admin credentials are added, triggering `OrderObserver` or notifications for copied production users in `dokaan_db` could send **real push notifications** to real users' phones.
3. **MEDIUM — Outbound SMTP in `admin/.env`:** `admin/.env` defines `MAIL_MAILER=smtp` (`smtp.gmail.com`). Because `OrderReadyForPickupNotification` sends via `'mail'` and `QUEUE_CONNECTION=sync`, triggering notifications locally could send real emails to copied user addresses unless switched to `MAIL_MAILER=log` for local testing.
4. **LOW — Local Docker MySQL writes:** Safe; all writes stay strictly inside local volume `admin_mysql_data`.

---

## 9. Required Changes Before Local Firebase / Feature Testing

1. **Point all three clients to local Laravel** (do NOT test against `https://admin.dokaan.in`):
   - `web`: create `web/.env.local` with `NEXT_PUBLIC_ADMIN_PANEL_URL=http://localhost:8090` and `NEXT_PUBLIC_API_URL=http://localhost:8090/api`.
   - `customer app` & `rider app`: make API base URL configurable (e.g. `--dart-define`) pointing to `http://10.0.2.2:8090` (Android emulator) or `http://<host-LAN-IP>:8090` (physical device), plus debug-only Android cleartext HTTP config.
2. **Isolate notifications on local DB before enabling Firebase:**
   - Either use a **separate Firebase dev project**, or clear/restrict `user_fcm_tokens` in the **local** `dokaan_db` copy so only your test devices receive pushes.
   - Switch local Docker `MAIL_MAILER=log` so `OrderReadyForPickupNotification` does not send real emails to copied user accounts.
3. **Do NOT commit** local `.env.local` or `service-account-file.json`.

---

## 10. Final Safety Verdict

> **`PARTIALLY SAFE`**

- Local Laravel backend & Docker MySQL (`dokaan_db`): **SAFE / ISOLATED** (exact server UUID match).
- Next.js Website, Customer App, Rider App: **UNSAFE FOR LOCAL TESTING AS-IS** (still point to `https://admin.dokaan.in`).
- Local copied `user_fcm_tokens` & SMTP mail settings: **Must be isolated** before enabling local Firebase push testing.

**STOPPED — no files, databases, containers, or settings were modified.**
