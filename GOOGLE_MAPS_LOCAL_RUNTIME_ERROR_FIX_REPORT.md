# GOOGLE MAPS LOCAL RUNTIME ERROR FIX REPORT

**Date:** 2026-12-22  
**Project Root:** `D:\dokaan updated\web`  
**Local Storefront:** `http://localhost:3000` (`dokaan_storefront`)  
**Final Verdict:** **`PARTIAL PASS`** *(Core runtime error **FIXED** and verified live; address autocomplete blocked externally by Google Cloud `Places API (New)` `403 PERMISSION_DENIED`)*

---

## 1. Root Cause (Two-Part)

1. **Local SSR mismatch:** `web/.env.local` and `web/docker-compose.yml` set `NEXT_PUBLIC_SSR=true` (while `web/.env` had `false`). Inside `dokaan_storefront`, SSR fetched `http://localhost:8090/api/settings` (self-loop → `ECONNREFUSED`), and `DefaultLayout` set `revalidateOnMount: !isSSR()` → `false`, leaving `activeSettings` broken (`settings.find is not a function`) and preventing `<GoogleMapsHeadScript>` from rendering.
2. **Next.js dev proxy target mismatch (caught during live browser verification):** Even with `NEXT_PUBLIC_SSR=false`, Next.js dev mode proxies client calls through `/__dev_api/:path*` (`web/next.config.ts:49-74`), which used `NEXT_PUBLIC_API_URL` (`http://localhost:8090/api` inside the container) instead of `INTERNAL_API_URL` (`http://dokaan_web/api`). All 5 `/__dev_api/*` endpoints returned `500 Internal Server Error` until `next.config.ts` was updated to prefer `INTERNAL_API_URL` when set.

---

## 2. Files Modified

| File | Before | After |
|---|---|---|
| `web/.env.local` | `NEXT_PUBLIC_SSR=true` | `NEXT_PUBLIC_SSR=false` |
| `web/docker-compose.yml` | `NEXT_PUBLIC_SSR: "true"` | `NEXT_PUBLIC_SSR: "false"` |
| `web/next.config.ts` | `const apiBaseUrl = process.env.NEXT_PUBLIC_API_URL...` | `const apiBaseUrl = process.env.INTERNAL_API_URL?.trim().replace(/\/$/, "") \|\| process.env.NEXT_PUBLIC_API_URL...` *(server-side only; zero production impact when `INTERNAL_API_URL` is unset)* |

---

## 3. Docker Container Status (All 5 Running)

```text
NAMES               STATUS                  PORTS
dokaan_storefront   Up                      0.0.0.0:3000->3000/tcp, [::]:3000->3000/tcp
dokaan_app          Up 24 hours             9000/tcp
dokaan_web          Up 26 hours             0.0.0.0:8090->80/tcp, [::]:8090->80/tcp
dokaan_phpmyadmin   Up 26 hours             0.0.0.0:8081->80/tcp, [::]:8081->80/tcp
dokaan_db           Up 26 hours (healthy)   0.0.0.0:3307->3306/tcp, [::]:3307->3306/tcp
```

---

## 4. API & Browser Verification Results

### `/__dev_api/*` Endpoints (Live Browser)
- `GET /__dev_api/settings/` → **`200 OK`** (`success: true`, `data` is array, `12` items)
- `GET /__dev_api/banners/?per_page=50` → **`200 OK`**
- `GET /__dev_api/brands/` → **`200 OK`**
- `GET /__dev_api/stores/` → **`200 OK`**
- `GET /__dev_api/featured-sections/` → **`200 OK`**
- `GET /__dev_api/delivery-zone/?per_page=100` → **`200 OK`**
- `POST /__dev_api/stores/map/` → **`200 OK`**

### Google Maps SDK Status
- `GET https://maps.googleapis.com/maps/api/js?libraries=maps&key=***MASKED***&v=weekly&callback=google.maps.__ib__` → **`200 OK`**
- Supporting modules loaded: `main.js`, `map.js`, `marker.js`, `places.js`, `places_impl.js`, `geocoding.js`, `geocoder.js`, `AuthenticationService.Authenticate`, `GeocodeService.Search` (`200 OK`)
- Map rendered inside the Location Selector modal with tiles, pin, store markers (`THE LITTLE MART`, `Foodesse`), and controls.

### Console Error Checklist
| Error | Observed? |
|---|---|
| `Google Maps API is not available` | **NO (FIXED)** |
| `ECONNREFUSED` | **NO (FIXED)** |
| `settings.find is not a function` | **NO (FIXED)** |
| `RefererNotAllowedMapError` | **NO** |
| `BillingNotEnabledMapError` | **NO** |
| `InvalidKeyMapError` | **NO** |
| `ApiNotActivatedMapError` | **NO** |
| `RpcError(PERMISSION_DENIED)` on `places.googleapis.com/.../AutocompletePlaces` | **YES (HTTP 403 — Google Cloud Console setting)** |
| `Failed to initialize messaging: [object DOMException]` | **YES (browser messaging/SW context — unrelated to Maps)** |

### Location Functionality Results
- **Location selection modal & map rendering:** **PASS**
- **Current location detection & reverse geocoding (`GeocodeService.Search`):** **PASS** (populated address & enabled `"Confirm Location"`)
- **Delivery zone validation (`/__dev_api/delivery-zone/`):** **PASS (`200 OK`)**
- **Address autocomplete (`Places API (New)`):** **BLOCKED** — `POST https://places.googleapis.com/$rpc/google.maps.places.v1.Places/AutocompletePlaces` returned HTTP `403 PERMISSION_DENIED` (Google Cloud Console issue — not modified per instructions)

---

## 5. Direct Storage & Minor Remaining Issues

- Direct curl to `http://localhost:8090/storage/208/swe.jpg` returns **`200 OK`**.
- Browser subagent observed `net::ERR_BLOCKED_BY_ORB` on cross-origin `http://localhost:8090/storage/...` image loads (separate from Google Maps; can be resolved later with `Cross-Origin-Resource-Policy: cross-origin` header in nginx if desired).

---

## 6. Production Safety Confirmed

- `web/.env` untouched.
- Google Maps API key, Google Cloud Console, and billing untouched.
- Database untouched.
- `FIREBASE_PUSH_ENABLED=false` and `MAIL_MAILER=log` intact.
- Customer App and Rider App untouched.
- OTP and rider assignment logic untouched.

---

## 7. Final Verdict

> **`PARTIAL PASS`**
> - **FIXED & VERIFIED:** `Google Maps API is not available`, `ECONNREFUSED`, `settings.find is not a function`, all 7 `/__dev_api/*` endpoints (`200 OK`), Google Maps JS SDK loading (`200 OK`), map rendering, current location detection, reverse geocoding, and delivery zone API.
> - **EXTERNAL BLOCKER (no changes made):** `Places API (New)` returned `403 PERMISSION_DENIED` on autocomplete — requires enabling/allowing `Places API (New)` for the key in Google Cloud Console (or using a dev key that has it enabled).
