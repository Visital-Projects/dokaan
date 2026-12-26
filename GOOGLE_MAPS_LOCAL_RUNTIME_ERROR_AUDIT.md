# GOOGLE MAPS API LOCAL RUNTIME ERROR AUDIT — Dokaan Next.js Storefront

**Audit Date:** 2026-12-22  
**Project Root:** `D:\dokaan updated\web`  
**Local Storefront:** `http://localhost:3000` (`dokaan_storefront`, Next.js `16.2.4` Webpack)  
**Local Laravel API:** `http://localhost:8090/api` (`dokaan_web` → `dokaan_app`)  
**Mode:** Strictly Read-Only (no code, `.env`, DB, Docker, Google Cloud, or mobile app changes; all API keys masked)

---

## 1. Executive Summary

The runtime error **`Error: Google Maps API is not available.`** at `src/components/Location/LocationAutoComplete.tsx:398` is **NOT** caused by a missing Google Maps API key, **NOT** caused by a Next.js 16.2.4 incompatibility, and **NOT** caused by Google Maps key format validation failure.

Both `web/.env` (`NEXT_PUBLIC_GOOGLE_MAPS_KEY`) and the local Laravel database (`web.googleMapKey` returned by `http://localhost:8090/api/settings`) contain the **exact same valid 39-character `AIza...` key** matching the loader's regex `/^AIza[0-9A-Za-z-_]{35}$/`.

Instead, the **exact root cause** is a **local Docker SSR configuration mismatch**:
1. `web/.env.local` and `web/docker-compose.yml` set **`NEXT_PUBLIC_SSR="true"`** (whereas `web/.env` has `NEXT_PUBLIC_SSR=false`).
2. Inside the `dokaan_storefront` container, SSR fetches `http://localhost:8090/api/settings` (ignoring `INTERNAL_API_URL=http://dokaan_web/api`, which the app code does not read) → **`ECONNREFUSED`**.
3. Because `NEXT_PUBLIC_SSR=true`, `DefaultLayout` (`src/layouts/default.tsx:95`) sets `revalidateOnMount: !isSSR()` → **`false`**, so the browser never re-fetches `/api/settings` on mount and receives a broken/non-array `settings` object.
4. `getWebSettings(settings)` returns `undefined`, so `<GoogleMapsHeadScript>` (`src/components/Location/GoogleMapsScriptLoader.tsx:15-17`) returns **`null`** — the Google Maps `<script>` is **never injected into the page**.

---

## 2. Exact Root Cause Chain (Confirmed Live)

```text
web/docker-compose.yml & web/.env.local set NEXT_PUBLIC_SSR=true + NEXT_PUBLIC_API_URL=http://localhost:8090/api
  → SSR runs inside dokaan_storefront container
  → Calls http://localhost:8090/api/settings (self-loop inside container, NOT dokaan_web)
  → Fails with ECONNREFUSED [CONFIRMED in docker logs dokaan_storefront]
  → DefaultLayout.tsx:95 sets revalidateOnMount: !isSSR() === false
  → Browser never re-fetches /api/settings on mount
  → activeSettings is NOT an array [CONFIRMED by browser log: "settings.find is not a function" at FirebaseInitializer.tsx:193]
  → getWebSettings(settings) returns undefined [src/helpers/getters.ts:101-103]
  → GoogleMapsHeadScript returns null [src/components/Location/GoogleMapsScriptLoader.tsx:15-17]
  → window.google.maps.importLibrary is undefined
  → LocationSelector.tsx:214 logs "Google Maps API failed to load"
  → LocationAutoComplete.tsx:396-398 throws Error("Google Maps API is not available.")
```

---

## 3. Google Maps API Key Source

| Source | Variable / Path | Present? | Length | Matches Regex? |
|---|---|---|---|---|
| **Laravel Settings API** (`http://localhost:8090/api/settings`) | `data[variable='web'].value.googleMapKey` | **YES** | `39` | **`True`** |
| **Next.js `web/.env`** | `NEXT_PUBLIC_GOOGLE_MAPS_KEY` | **YES** | `39` | **`True`** |
| **Next.js `web/.env.local`** | `NEXT_PUBLIC_GOOGLE_MAPS_KEY` | NO | — | — |
| **Match between DB and `.env`** | — | **IDENTICAL** | `39` | — |

**Crucial code detail:** `GoogleMapsScriptLoader.tsx:10-12` reads **exclusively** from `getWebSettings(settings)?.googleMapKey` (from Laravel `/api/settings`). It does **not** read `process.env.NEXT_PUBLIC_GOOGLE_MAPS_KEY`.

---

## 4. Local Environment & Docker Findings

- `web/.env`: `NEXT_PUBLIC_SSR=false`, `NEXT_PUBLIC_GOOGLE_MAPS_KEY=<SET, len=39, prefix=AIzaSy...>`.
- `web/.env.local`: **`NEXT_PUBLIC_SSR=true`**, `NEXT_PUBLIC_API_URL=http://localhost:8090/api`, `INTERNAL_API_URL=http://dokaan_web/api`.
- `web/docker-compose.yml`: **`NEXT_PUBLIC_SSR: "true"`**, `NEXT_PUBLIC_API_URL: http://localhost:8090/api`, `INTERNAL_API_URL: http://dokaan_web/api`.
- **Docker container env:** `NEXT_PUBLIC_GOOGLE_MAPS_KEY` is not injected directly via `docker-compose.yml` (loaded from `.env` if needed, though unused by `GoogleMapsScriptLoader.tsx`).
- **Docker logs (`dokaan_storefront`) confirmed:**
  - Server-side `AggregateError ... code: 'ECONNREFUSED'` during `GET / 200`
  - Browser: `Error processing Firebase initialization: settings.find is not a function` (`FirebaseInitializer.tsx:193`)
  - Browser: `Google Maps API failed to load` (`LocationSelector.tsx:214`)
  - Browser: `Error geocoding current location: Error: Google Maps API is not available.` (`LocationAutoComplete.tsx:398`)

---

## 5. Browser Runtime & SDK Loading Status

- `window.google`, `window.google.maps`, and `window.google.maps.importLibrary` are **not defined** because `<GoogleMapsHeadScript>` returned `null` before inserting the `<script>` tag.
- **Note:** This same broken `activeSettings` object also breaks **Firebase Web initialization** (`FirebaseInitializer.tsx:193`: `settings.find is not a function`).
- **No duplicate script loading** was observed; the script was simply never mounted.

---

## 6. API Key Restriction Findings

- Because `<GoogleMapsHeadScript>` never injected the Google Maps `<script>`, **no request was even sent to `maps.googleapis.com` yet**.
- **Unverified (no Google Cloud Console access):** Once the settings fetch fix is applied and the `<script>` loads in the browser, verify the console for `RefererNotAllowedMapError`. If the production key restricts HTTP referrers to `dokaan.in`, `http://localhost:3000/*` will either need a separate dev API key or an added referrer restriction by the project owner.

---

## 7. Next.js 16.2.4 / Webpack Compatibility

- **No framework incompatibility found.** `next/script` with `strategy="afterInteractive"`, `window.google.maps.importLibrary`, and `LocationAutoComplete.tsx` are compatible with Next.js `16.2.4` (Webpack). The failure is purely upstream settings delivery in local Docker.

---

## 8. Feature & App Impact

- **Affected on `web` (`http://localhost:3000`):** Current location detection, address autocomplete, reverse geocoding, delivery zone selection, location-based product availability, **and Firebase Web initialization** (all depend on `activeSettings`!).
- **Customer & Rider Flutter Apps:** **Unaffected.** Both use their own embedded native/Dart Google Maps keys (`customer app/.../lib/config/constant.dart`, `rider app/.../android/app/src/main/AndroidManifest.xml`), both verified present.

---

## 9. Recommended Smallest Safe Local-Only Fix (Not Applied)

**Option 1 — Recommended (Zero code changes, matches production `web/.env`):**
- Change `NEXT_PUBLIC_SSR` from `"true"` to **`"false"`** in:
  1. `web/.env.local`
  2. `web/docker-compose.yml` (`environment:` section)
- Restart only `dokaan_storefront` (`docker compose up -d` in `D:\dokaan updated\web`).
- **Effect:** Matches `web/.env`, causes `DefaultLayout` (`revalidateOnMount: !isSSR()`) to be **`true`**, fetches `http://localhost:8090/api/settings` directly from the browser (which reaches Laravel cleanly!), populates `activeSettings` as an array, **fixes BOTH Google Maps SDK loading AND `FirebaseInitializer`**, and leaves all source code and production files untouched.

**Option 2 (Alternative if SSR is specifically desired later):**
- Update server-side Axios base URL helper in `web/src/routes/api.ts` / interceptor to prefer `process.env.INTERNAL_API_URL` when `typeof window === "undefined"`.

---

## 10. Testing Plan (After Approval)

1. Apply `NEXT_PUBLIC_SSR=false` in `web/.env.local` and `web/docker-compose.yml`.
2. Restart `dokaan_storefront`.
3. Open `http://localhost:3000`:
   - Confirm no `ECONNREFUSED` in `docker logs dokaan_storefront`.
   - Confirm no `settings.find is not a function` error in browser console.
   - Confirm `maps.googleapis.com/maps/api/js` loads in Network tab (check for `RefererNotAllowedMapError` if prod key restricts `localhost`).
   - Confirm `typeof window.google?.maps?.importLibrary === "function"`.
   - Test current location detection & address autocomplete in `LocationAutoComplete`.

---

## 11. Production Impact Assessment

- **Zero production impact.** Changes are strictly local (`web/.env.local`, `web/docker-compose.yml`). `web/.env`, Laravel, MySQL, Firebase (`FIREBASE_PUSH_ENABLED=false`), Mail (`MAIL_MAILER=log`), and Flutter apps remain untouched.

---

## 12. Remaining Blockers / Risks

- **Potential secondary issue (unverified until script loads):** Google Cloud Console HTTP referrer restrictions on the existing `AIza...` key may reject `http://localhost:3000` with `RefererNotAllowedMapError`. If that happens, a separate dev key restricted to `http://localhost:3000/*` will be needed.

---

## 13. Final Verdict

> **Verdict: `GO`** (for applying the 2-line local-only `NEXT_PUBLIC_SSR=false` fix)  
> **Confidence Level: HIGH (99%)** — exact error chain proven verbatim from source files, live API response, and `dokaan_storefront` server/browser logs.

**STOPPED — awaiting your explicit approval before applying any fix.**
