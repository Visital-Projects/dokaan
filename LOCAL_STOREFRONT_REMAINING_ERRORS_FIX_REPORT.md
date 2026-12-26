# LOCAL STOREFRONT REMAINING ERRORS — AUDIT & FIX REPORT

**Date:** 2026-12-22  
**Project Root:** `D:\dokaan updated`  
**Local Storefront:** `http://localhost:3000` (`dokaan_storefront`)  
**Local Laravel:** `http://localhost:8090` (`dokaan_web` → `dokaan_app`)

---

## Individual & Overall Verdicts

| Issue | Verdict | Summary |
|---|---|---|
| **1. Google Maps Address Autocomplete (`403 PERMISSION_DENIED`)** | **`PARTIAL PASS` (External Google Cloud blocker)** | SDK, map, current location, reverse geocoding, delivery zone check, and Confirm Location all **PASS**. Autocomplete fails externally with `403 PERMISSION_DENIED` on `Places API (New)`; requires manual Google Cloud Console config (not modified per rules). |
| **2. Product Images (`net::ERR_BLOCKED_BY_ORB`)** | **`PARTIAL PASS` (Local storage asset gap)** | Added `CORP`, `nosniff`, and CORS headers on nginx `/storage/`; all locally present images (`1,050` dirs) now serve **`200 OK`** with valid MIME/bytes and display in the browser. Remaining `ERR_BLOCKED_BY_ORB` entries are **confirmed `404` HTML responses** for ~685 newer media files missing from `admin/storage/app/public/`. |
| **Overall** | **`PARTIAL PASS`** | Local app, API, nginx headers, existing images, map, geolocation, and delivery zone confirmation all verified working with zero production requests. |

---

## 1. Google Maps Autocomplete Root Cause & Permission Findings

- **Failing Endpoint:** `POST https://places.googleapis.com/$rpc/google.maps.places.v1.Places/AutocompletePlaces` → **`HTTP 403`** (`RpcError(PERMISSION_DENIED): Permission denied on the service.`).
- **Confirmed NOT the cause:**
  - Not a missing key (`web.googleMapKey` and `NEXT_PUBLIC_GOOGLE_MAPS_KEY` are valid 39-char `AIza...` keys).
  - Not `RefererNotAllowedMapError`, `InvalidKeyMapError`, or `BillingNotEnabledMapError` (none occurred; `maps.googleapis.com/maps/api/js`, `AuthenticationService.Authenticate`, and `GeocodeService.Search` all returned `200 OK`).
- **Exact Code Observation (`web/src/components/Location/LocationAutoComplete.tsx:98-107`):**
  - `isPlacesApiDisabledError()` only triggers the legacy `AutocompleteService` fallback when the error message includes **both** `"places api (new)"` **and** `"disabled"` / `"has not been used"`. Because the RPC error message is `"Permission denied on the service."`, the fallback was skipped.
- **Exact Cause:** `Places API (New)` is either disabled on the Google Cloud project or excluded from the API key's API restrictions.

### Required Manual Google Cloud Console Steps (Production Key NOT Modified)
1. In Google Cloud Console, create a **separate development API key** (recommended) for the project (or use an approved dev project).
2. Enable **Maps JavaScript API**, **Geocoding API**, and **Places API (New)** (and optionally **Places API** if legacy fallback is desired).
3. Restrict the dev key by **HTTP referrer**: `http://localhost:3000/*`.
4. Restrict the dev key by **API restrictions** to only the APIs above.
5. Update only the local `web.googleMapKey` setting in your local `dokaan_db` (via local admin panel / phpMyAdmin) — do **not** modify the production key.
6. *Billing note:* Google Maps Platform APIs require an active billing account on the GCP project (within the monthly free credit tier for typical dev testing).

---

## 2. Product Image `net::ERR_BLOCKED_BY_ORB` Root Cause & Header Evidence

### Root Cause
1. **Missing media files (primary cause of remaining `ERR_BLOCKED_BY_ORB`):**
   - `dokaan.media` table (from `dokaan (9).sql`, dated Dec 21, 2026) has **`1,735`** rows (`MAX(id) = 2007`).
   - Local `admin/storage/app/public/` has only **`1,050`** numbered directories.
   - Newer files (`1129`, `1137`, `1177`, `1178`, `1191`, `1193`, `1195`, `1978`, `1980`, `1986`, `1998`, and `settings/site-*-1788172044.png`) do **not** exist on local disk.
   - Nginx returns its default **`404 Not Found` (`Content-Type: text/html`)** for those missing files. Chrome's **ORB (Opaque Response Blocking)** blocks cross-origin `<img>` requests that return `text/html` and reports `net::ERR_BLOCKED_BY_ORB`.
2. **Missing cross-origin headers on `/storage/` (fixed):**
   - Added `Cross-Origin-Resource-Policy: cross-origin`, `X-Content-Type-Options: nosniff`, and `Access-Control-Allow-Origin: *` to `location /storage/` in `admin/docker/nginx/default.conf`.
3. **Note on `/_next/image/`:** Next.js image optimizer returns `400 Bad Request` on `http://localhost:8090/storage/...` URLs due to private-IP SSRF protection in Next.js 16 (not used by the rendered direct `<img>` tags).

### Verified Response Header Evidence (After Fix)
```http
GET http://localhost:8090/storage/208/swe.jpg
HTTP/1.1 200 OK
Content-Type: image/jpeg
Content-Length: 86274
Cross-Origin-Resource-Policy: cross-origin
X-Content-Type-Options: nosniff
Access-Control-Allow-Origin: *
(Magic bytes: FF D8 FF E0 00 10 4A 46 49 46 — valid JFIF JPEG)
```
```http
GET http://localhost:8090/storage/206/rice.webp
HTTP/1.1 200 OK
Content-Type: image/webp
Content-Length: 49814
```
```http
GET http://localhost:8090/storage/nonexistent_test.jpg
HTTP/1.1 404 Not Found
Content-Type: text/html
Content-Length: 154
```

---

## 3. Files Modified

| File | Change |
|---|---|
| `admin/docker/nginx/default.conf` | Added `Cross-Origin-Resource-Policy: cross-origin`, `X-Content-Type-Options: nosniff`, and `Access-Control-Allow-Origin: *` to `location /storage/`. Validated with `nginx -t` and reloaded. |

---

## 4. Browser Verification Results (`http://localhost:3000/`)

- **Local images displaying properly (`200 OK`):** Verified visually on product cards (`ENGINE Mustard Oil (b) 2lt`) and confirmed across 10+ `/storage/*` URLs (`352`, `373`, `353`, `374`, `366`, `378`, `338`, `380`, `517`, `714`, `product-placeholder.jpg`, plus `/logos/*`).
- **Missing local images (`404` → `ERR_BLOCKED_BY_ORB`):** Confirmed in nginx `error.log` (`No such file or directory`) for `1129`, `1137`, `1177`, `1178`, `1191`, `1193`, `1195`, `1978`, `1980`, `1986`, `1998`, and `settings/*-1788172044.png`.
- **Location Selector, Map, Current Location, Reverse Geocoding, Delivery Zone Check, Confirm Location:** **ALL PASS** (`"Delivery Available"` → `"Location confirmed successfully"` → header updated → all `/__dev_api/*` sections loaded `200 OK`).
- **Errors verified ABSENT:** `Google Maps API is not available` (`0`), `ECONNREFUSED` (`0`), `settings.find is not a function` (`0`).
- **Unexpected production API requests (`https://admin.dokaan.in`):** **`0`**.
- **Out-of-scope error recorded:** `Failed to initialize messaging: [object DOMException]` (Firebase Web Messaging — left untouched for future Firebase dev task).

---

## 5. Docker Container Status & Production Safety

All 5 containers remain operational:
- `dokaan_storefront` (`:3000`) — Up
- `dokaan_app` (`:9000` internal) — Up (`MAIL_MAILER=log`, `FIREBASE_PUSH_ENABLED=false`)
- `dokaan_web` (`:8090`) — Up (nginx reloaded cleanly)
- `dokaan_phpmyadmin` (`:8081`) — Up
- `dokaan_db` (`:3307`) — Up (healthy, `admin_mysql_data` untouched)

No production files, keys, databases, Firebase configs, Flutter apps, OTP logic, or rider assignment logic were touched.

---

## 6. Remaining Action Items (Manual / Optional)

1. **Missing media files:** Sync the ~685 newer media directories (`1129+`, `1978+`, `settings/*-1788172044.png`) from the server's `storage/app/public/` backup into `D:\dokaan updated\admin\storage\app\public\` to eliminate all remaining `404` / `ERR_BLOCKED_BY_ORB` image errors.
2. **Google Maps autocomplete:** Enable `Places API (New)` on a separate dev Google Maps API key restricted to `http://localhost:3000/*`.
3. **Firebase Web Messaging:** Address during the upcoming local Firebase Development setup task.
