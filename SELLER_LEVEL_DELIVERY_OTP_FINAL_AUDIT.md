# FINAL READ-ONLY AUDIT — SELLER-LEVEL DELIVERY OTP (Dokaan Updated)

**Audit Date:** 2026-12-21  
**Project Root:** `D:\dokaan updated`  
**Mode:** Strictly Read-Only (no code edits, no DB writes, no migrations, no Docker restarts/rebuilds, no `.env` changes)  
**Prior Audit Verified:** [DELIVERY_OTP_AUDIT_REPORT.md](file:///D:/dokaan%20updated/DELIVERY_OTP_AUDIT_REPORT.md) (independently re-verified against source code and live `dokaan_db`)  
**Scope:** `admin` (Laravel 12), `web` (Next.js 16), `customer app` (Flutter), `rider app` (Flutter), `dokaan` MySQL 8.0 DB

> **Disclaimer:** Auth/login SMS OTP (`OtpApiController`, `OtpService`, `user_otps` table, `/api/auth/send-otp`, `/api/auth/verify-otp`) is a separate subsystem from **delivery verification OTP**. No real OTP values, credentials, or customer PII are included in this report.

---

## 1. Executive Summary

**CONFIRMED:** Moving Dokaan to **Seller-Level Delivery OTP** (where each seller toggles Delivery OTP ON/OFF from `/seller/products` immediately left of **Bulk Upload**, product-level `Requires OTP` is removed from Add/Edit forms, and any order containing at least one OTP-enabled seller generates **exactly one** delivery OTP verified once by the single assigned delivery boy) is **fully supported by the existing architecture** with a small, additive database migration and targeted updates across `admin`, `web`, `customer app`, and `rider app`.

Independent verification of [DELIVERY_OTP_AUDIT_REPORT.md](file:///D:/dokaan%20updated/DELIVERY_OTP_AUDIT_REPORT.md) **confirmed every major claim**:
- OTP generation in `OrderService::createOrderItemsAndSellerOrders()` already generates **one shared 6-digit code per checkout order** (`OrderService.php:543-546`).
- Triggering still depends on `products.requires_otp` (`OrderService.php:544, 723`).
- Storage is duplicated onto `order_items.otp` / `order_items.otp_verified` — `orders` has no OTP columns.
- Active hyperlocal fulfillment assigns **one `delivery_boy_id` on `orders`** (`DeliveryBoyOrderApiController.php:138-141`).
- `ShippingParcel` exists as two unused model classes with `0` rows in DB and **zero** controller/service/route references.
- The **CRITICAL** empty-OTP fallback bypass vulnerability in `OrderService.php:1902-1911, 1921-1923` is **CONFIRMED**.

**Final Verdict:** **GO (with mandatory security remediation)** — see Section 20.

---

## 2. Verified Current Architecture

| Layer | Current Verified Behavior | Evidence | Confidence |
|---|---|---|---|
| **Trigger** | `products.requires_otp` (`tinyint(1) default 0`) | `admin/database/migrations/2025_05_15_000000_add_otp_fields_to_products_and_order_items_tables.php:15`; `OrderService.php:544` | **CONFIRMED** |
| **Generation** | At order creation inside `DB::beginTransaction()`, generates **one** 6-digit OTP via `mt_rand(100000, 999999)` if any cart item has `product->requires_otp == 1` | `admin/app/Services/OrderService.php:82, 113, 384, 543-546` | **CONFIRMED** |
| **Storage** | Copies same plaintext OTP into `order_items.otp` for items with `requires_otp == 1`; `null` otherwise | `admin/app/Services/OrderService.php:723`; `order_items` schema | **CONFIRMED** |
| **Assignment** | Single rider accepts ready order and is written to `orders.delivery_boy_id`; creates `delivery_boy_assignments` row with `order_item_id = null` | `admin/app/Http/Controllers/Api/DeliveryBoy/DeliveryBoyOrderApiController.php:119-172` | **CONFIRMED** |
| **Customer API** | `OrderResource` exposes `delivery_otp` = first non-empty `order_items.otp`; `OrderItemResource` exposes per-item `otp` & `otp_verified` | `OrderResource.php:57`, `OrderItemResource.php:61-62` | **CONFIRMED** |
| **Customer App** | `DeliveryVerificationOtpCard` displays `orderData.deliveryOtp` when `isOrderActive && hasOtpRequiredItem` | `customer app/.../order_detail_model.dart:243-271`, `order_detail_page.dart:145-150` | **CONFIRMED** |
| **Next.js Web** | Renders Consolidated Delivery Verification OTP Banner when `isOrderActive && hasOtpRequirement && consolidatedOtp` | `web/src/views/OrderDetailView/index.tsx:130-143, 228-284` | **CONFIRMED** |
| **Rider App** | Prompts once per order when `item.product?.requiresOtp == 1`, caches `_verifiedDeliveryOtp`, and reuses it for subsequent items | `rider app/.../order_details_page.dart:102-106, 273-274, 837-870`; `item_card.dart:45-52` | **CONFIRMED** |
| **Verification API** | `PUT /api/delivery-boy/order-items/{orderItemId}/status` → `DeliveryBoyOrderApiController::updateOrderItemStatus()` → `OrderService::updateOrderItemStatusByDeliveryBoy()` | `routes/delivery-boy-api.php:47`; `DeliveryBoyOrderApiController.php:380-408`; `OrderService.php:1856-1958` | **CONFIRMED** |
| **Order Completion** | `determineDeliveryOrderStatus()` sets `orders.status = DELIVERED` when all non-rejected items are `delivered` | `OrderService.php:1982-2006` | **CONFIRMED** |

---

## 3. Seller Toggle Feasibility

### Schema & Ownership Verification (Read-Only DB Inspection)

| Metric / Fact | Value | Evidence |
|---|---|---|
| `sellers` total | `2` | `SELECT COUNT(*) FROM dokaan.sellers` |
| `stores` total | `3` | `SELECT COUNT(*) FROM dokaan.stores` |
| `sellers` with multiple stores | **`1`** | `GROUP BY seller_id HAVING COUNT(*) > 1` |
| `users` with multiple `sellers` rows | `0` | `GROUP BY user_id HAVING COUNT(*) > 1` |
| `seller_user` pivot rows | `1` | Staff/sub-user linked to a seller |
| Existing OTP columns on `sellers` or `stores` | **None** | `SHOW COLUMNS FROM dokaan.sellers / stores` |

### Answers to Storage Questions
1. **Where should the toggle live?** On **`sellers`**, as a dedicated boolean column: `delivery_otp_enabled TINYINT(1) NOT NULL DEFAULT 0` (NOT on `stores`, and NOT nested inside `sellers.metadata` JSON).
2. **Why `sellers` instead of `stores`?**
   - Business requirement is explicitly **seller-level**.
   - `1` seller already owns multiple stores (`2` sellers, `3` stores). On `/seller/products` there is no selected store context, so a store-level toggle would be ambiguous.
   - `sellers` already holds seller-wide settings (`verification_status`, `visibility_status`, `metadata`).
3. **How is the authenticated seller resolved?** `User::seller()` (`admin/app/Models/User.php:100-118`):
   - First checks `Seller::where('user_id', $this->id)->first()` (direct owner).
   - Fallback checks `SellerUser::where('user_id', $this->id)->first()` (team member / staff account).
   - Returns cached `Seller` model per request.
4. **How is ownership verified?** Toggle endpoint MUST resolve `$seller = $request->user()?->seller()` server-side and **never** accept an arbitrary `seller_id` from the request payload. Update only that seller's row.
5. **Can sellers update independently?** Yes — updating `sellers.delivery_otp_enabled` by `sellers.id` affects zero other sellers.
6. **How should existing sellers be initialized?** Default `0` (OFF) — preserves current behavior for all sellers unless you choose to backfill `1` for any seller who currently has a product with `requires_otp = 1` (5 products total across `11,528`).
7. **Is a migration required?** Yes (additive, zero data loss).

---

## 4. Seller Products Page Audit (`/seller/products`)

- **Route:** `Route::get('/', [ProductController::class, 'index'])->name('index')` inside `Route::prefix('seller')` (`admin/routes/seller-route.php:30, 173-174`).
- **Middleware:** `['seller.query.token', 'validate.seller']` (`admin/routes/seller-route.php:45`).
- **Controller:** `ProductController::index()` (`admin/app/Http/Controllers/ProductController.php:72-122`), checks `$this->authorize('viewAny', Product::class)`.
- **Exact Blade Template:** `admin/resources/views/seller/products/index.blade.php`
- **Toolbar Structure (lines 31–112):**
  ```html
  <div class="card-actions">
      <div class="row g-2">
          <!-- INSERT DELIVERY OTP TOGGLE HERE (immediately left of Bulk Upload, outside @if($createPermission)) -->
          @if($createPermission ?? false)
              <div class="col-auto"> <!-- Bulk Upload (lines 34-65) --> </div>
              <div class="col-auto"> <!-- Add New Product (lines 66-96) --> </div>
          @endif
          <div class="col-auto"> <!-- Refresh #refresh (lines 98-110) --> </div>
      </div>
  </div>
  ```
- **JS Dependencies:** `admin/public/assets/js/product.js` pushed via `@push('scripts')` at line 205. Existing scripts use standard `fetch(...)` JSON calls (`product.js:15-50`).
- **CSRF Handling:** `layouts/seller/app.blade.php` does not itself declare a `<meta name="csrf-token">` tag (checked directly); the new toggle JS should send `'X-CSRF-TOKEN': '{{ csrf_token() }}'` or read the meta tag if present in a head partial.
- **Mobile Responsiveness:** Toolbar uses Bootstrap/Tabler `row g-2` with `col-auto` items. Note that `Bulk Upload` and `Add New Product` have `d-none d-sm-inline-block`. The Delivery OTP switch should omit `d-none d-sm-inline-block` (or use `d-flex align-items-center`) so sellers on mobile can still toggle it cleanly.
- **Permissions:** Place toggle outside `@if($createPermission)` and `@if($productCreateLimitReached)` so reaching the subscription product limit does not block a seller from turning Delivery OTP ON/OFF. Gate the backend POST endpoint to authenticated sellers (and optionally staff with seller product/settings permission).

---

## 5. Product-Level OTP Removal Audit

Every confirmed dependency on `products.requires_otp`:

| File | Lines | Role | Impact of Removing Visible Dropdown |
|---|---|---|---|
| `admin/resources/views/seller/products/form.blade.php` | 322–348 | Add/Edit Product Step 3 `<select name="requires_otp">` | Remove/hide UI block cleanly |
| `admin/resources/views/admin/products/show.blade.php` | 304–308 | Admin read-only Yes/No badge | Hide or label "Legacy" |
| `admin/resources/views/seller/products/bulk_upload.blade.php` | 60 | CSV optional fields documentation text | Remove `requires_otp` from docs |
| `admin/app/Http/Requests/Product/StoreUpdateProductRequest.php` | 58 | `'requires_otp' => 'nullable\|boolean'` | **Does NOT break validation** when omitted |
| `admin/app/Services/ProductService.php` | 62, 581, 842 | Saves `(string)($validated['requires_otp'] ?? 0)` | Safe — defaults to `0` |
| `admin/app/Http/Controllers/ProductController.php` | 881, 938, 996, 1052 | Bulk upload CSV column template/mapping | Safe — keep parser tolerant of old CSVs |
| `admin/app/Models/Product.php` | 68 (comment), 905 | `$fillable` entry | Keep temporarily while DB column exists |
| `admin/app/Http/Resources/Product/*.php` | `ProductListResource:51`, `ProductResource:52`, `SellerProductResource:49` | API exposure | Keep for backward compatibility with existing apps |
| `admin/app/Http/Resources/User/OrderItemResource.php` | 74 | Order item product metadata | Keep temporarily |
| `admin/app/Http/Resources/DeliveryBoy/DeliveryBoyOrderItemResource.php` | 44 | Rider item metadata | Keep temporarily |
| `admin/app/Http/Controllers/Api/DeliveryBoy/DeliveryBoyOrderApiController.php` | 390 | Delivery validation gate | **MUST change** to order-level check |
| `admin/app/Services/OrderService.php` | 544, 723, 1885 | OTP trigger & verification gate | **MUST change** to seller-level snapshot |

**Conclusion:** Removing the visible `Requires OTP` dropdown from Seller Add/Edit forms is **100% safe** once `OrderService` and `DeliveryBoyOrderApiController` stop gating on `$product->requires_otp`. Keep `products.requires_otp` column in the DB (deprecated, not dropped) for zero-risk backward compatibility.

---

## 6. Multi-Seller Checkout Audit

Scenario: **Seller 1 (`delivery_otp_enabled = 1`)** + **Seller 2 (`delivery_otp_enabled = 0`)** in **ONE checkout order**.

| Question | Confirmed Code / DB Evidence | Status |
|---|---|---|
| 1. How are checkout orders created? | Single `orders` row in `OrderService::createOrder()` → `processOrderCreation()` inside `DB::beginTransaction()` (`OrderService.php:82, 110`) | **CONFIRMED** |
| 2. How are `seller_orders` created? | Cart items grouped by `store_id` (`OrderService.php:549`); one `SellerOrder` row created per store group with `order_id`, `seller_id`, `total_price` (`OrderService.php:582-586`) | **CONFIRMED** |
| 3. How do `order_items` link to sellers? | `order_items.store_id` → `stores.seller_id`, and `seller_order_items.order_item_id` links to `order_items.id` (`OrderService.php:730-737`) | **CONFIRMED** |
| 4. How is `orders.delivery_boy_id` assigned? | One rider calls `acceptOrder()` where `orders.delivery_boy_id IS NULL` and `status = READY_FOR_PICKUP`; sets single `orders.delivery_boy_id` and creates `DeliveryBoyAssignment` (`DeliveryBoyOrderApiController.php:119-172`) | **CONFIRMED** |
| 5. Do `seller_orders` have independent delivery statuses? | **No** — table only has `id`, `order_id`, `seller_id`, `total_price`, `created_at`, `updated_at` | **CONFIRMED** |
| 6. Do `order_items` have independent delivery statuses? | **Yes** — `order_items.status` tracks each item through `awaiting_store_response`, `accepted`, `preparing`, `collected`, `delivered`, `rejected` | **CONFIRMED** |
| 7. Is a single delivery boy guaranteed for all sellers? | **Yes in hyperlocal mode** — `orders.delivery_boy_id` is a single scalar FK, and `OrderService.php:1871` restricts item delivery updates to `$q->where('delivery_boy_id', $deliveryBoyId)`. Note: Order `53` in DB has `2` `delivery_boy_assignments` rows, but **both belong to the same `delivery_boy_id = 4`**. | **CONFIRMED** |
| 8. Does delivery completion update the entire checkout order? | **Yes** — `determineDeliveryOrderStatus()` (`OrderService.php:1982-2006`) sets `orders.status = DELIVERED` once all non-rejected items are `delivered`. | **CONFIRMED** |
| 9. Is partial delivery supported? | Item-level statuses allow marking items `delivered` one by one and handling `rejected`/`cancelled` items; overall order status remains `OUT_FOR_DELIVERY` until all non-rejected items are `delivered`. | **CONFIRMED** |
| 10. Do cancellations/returns affect OTP? | Current code has no OTP invalidation/recalculation on item cancellation. In Seller 1 (ON) + Seller 2 (OFF), if Seller 1's items are all cancelled before delivery, snapshot `delivery_otp_required = 1` remains conservative (still requires OTP once) — safe and predictable. | **CONFIRMED** |
| 11. Can multiple delivery assignments exist? | DB allows multiple rows (`order_id=53` has 2 rows for `delivery_boy_id=4`), so there is **no UNIQUE constraint** on `(order_id, assignment_type='delivery')`, though `orders.delivery_boy_id` only authorizes one rider at a time. | **CONFIRMED** |
| 12. Can `shipping_parcels` override single-rider? | **No** — `ShippingParcel` and `ShippingParcelItem` are unused model classes only (`0` rows, zero references in controllers/services/routes). All `50` DB orders are `fulfillment_type = 'hyperlocal'`. | **CONFIRMED** |

**Conflicts with desired behavior:** **None** for the active hyperlocal flow. One checkout order = one rider = one OTP works cleanly even across multiple sellers.

---

## 7. OTP Generation Audit

- **Current timing:** `OrderService::createOrder()` → `finalizeOrderCreation()` → `createOrderItemsAndSellerOrders()` (`OrderService.php:113, 384, 540-546`).
- **Payment timing:** For **WALLET**, `payment_status = COMPLETED` before `createOrderItemsAndSellerOrders()` (`OrderService.php:362, 384`). For **COD**, `payment_status = PENDING` (`OrderService.php:463`). For online gateways, order creation runs inside the checkout flow (`OrderService.php:82-118`).
- **Shared OTP?** **Yes** — one `$orderDeliveryOtp` generated once before looping over `$itemsByStore` (`OrderService.php:544-553`).
- **Depends on `products.requires_otp`?** **Yes** — currently line 544 checks `$cart->items->contains(fn($i) => (bool)($i->product?->requires_otp ?? false))`.
- **Proposed snapshot condition (safest point — right at order creation inside `DB::beginTransaction()`):**
  ```php
  $otpRequired = $cart->items->contains(
      fn ($item) => (bool) ($item->store?->seller?->delivery_otp_enabled ?? false)
  );
  ```
  - **Snapshotting at order creation** guarantees that toggling `sellers.delivery_otp_enabled` later **never affects existing orders**.
  - **Seller 1 ON + Seller 2 OFF** → `$otpRequired = true` → **exactly 1 OTP** generated.
  - **Both OFF** → `$otpRequired = false` → **no OTP** generated.
  - **Never regenerated** when order items are updated or edited.

---

## 8. OTP Verification Audit

- **Endpoint:** `PUT /api/delivery-boy/order-items/{orderItemId}/status` (`admin/routes/delivery-boy-api.php:47`).
- **Can it safely support order-level verification?** **Yes** — once updated to:
  1. Load `$order` with `lockForUpdate()` inside `DB::beginTransaction()`.
  2. Authorize `$order->delivery_boy_id === $deliveryBoyId`.
  3. Check `$order->delivery_otp_required`:
     - If `false` → proceed without OTP.
     - If `true` and `$order->delivery_otp_verified_at !== null` → already verified for this order; proceed without re-prompting.
     - If `true` and `$order->delivery_otp_verified_at === null` → require 6-digit OTP, check expiry & attempt cap, verify using `hash_equals()`, increment attempts on failure, set `delivery_otp_verified_at = now()` on success.
  4. Support legacy fallback **only** when `$order->delivery_otp_hash === null` **and** `order_items` for that order has a non-empty legacy `otp` (never accept an arbitrary code when no OTP exists!).
  5. Update item/order statuses inside the **same** transaction.
- **Atomicity currently:** **NOT atomic** — `OrderService.php:1926-1927` saves `otp_verified = true` **before** `updateOrderStatusAndRelatedEntities()` opens `DB::beginTransaction()` at line 1030.

---

## 9. Security Findings

| # | Finding | Severity | Evidence | Remediation |
|---|---|---|---|---|
| 1 | **Empty-OTP fallback bypass:** When `requires_otp` is enabled after order creation and no item has a stored OTP, **any 6-character string is accepted** and saved as the valid OTP | **CRITICAL** | `OrderService.php:1902-1911, 1921-1923` | Remove fallback completely; snapshot `delivery_otp_required` on `orders` at creation |
| 2 | **No attempt limit / brute-force protection** on 6-digit delivery OTP | **HIGH** | `OrderService.php:1885-1928` | Track `delivery_otp_attempts`; lock after max attempts (e.g., 5) + route throttle |
| 3 | **Non-CSPRNG generator** (`mt_rand`) | **HIGH** | `OrderService.php:545, 723` | Use `random_int(100000, 999999)` |
| 4 | **Auth SMS OTP logged in plaintext** (separate login flow) | **HIGH** | `OtpApiController.php:123, 130`; `OtpService.php:192` | Mask/remove OTP values from logs |
| 5 | **Non-atomic verification + delivery update** | **MEDIUM** | `OrderService.php:1926-1927, 1030` | Move OTP verification + `delivery_otp_verified_at` inside `DB::beginTransaction()` with `lockForUpdate()` |
| 6 | **Plaintext storage & non-constant-time comparison (`===`)** | **MEDIUM** | `OrderService.php:723, 1896` | Store `delivery_otp_hash` (HMAC-SHA256) + encrypted `delivery_otp` (only if customer UI must read it back); compare via `hash_equals()` |
| 7 | **No OTP expiration** | **MEDIUM** | `order_items` schema | Add `delivery_otp_expires_at` (e.g., 7 days or configurable) |
| 8 | **No verification audit log** | **MEDIUM** | `OrderService.php:1885-1928` | Log order_id, delivery_boy_id, outcome (never plaintext OTP) |
| 9 | **Missing UNIQUE constraint on active delivery assignment** | **LOW** | `delivery_boy_assignments` (order `53` has 2 rows for rider `4`) | Add guard in `acceptOrder()` with `lockForUpdate()` |

*(Confirmed present controls: server-side verification, `auth:sanctum` + `verified.delivery.boy` + `active.delivery.boy` middleware, and rider assignment check `$q->where('delivery_boy_id', $deliveryBoyId)` at `OrderService.php:1871`.)*

---

## 10. Backward Compatibility & Existing Data

| Scenario | Recommended Handling |
|---|---|
| Orders created before migration | `orders.delivery_otp_required` defaults `0`; if an item has non-empty legacy `order_items.otp` and `otp_verified == 0`, verify against legacy `order_items.otp` (read-only fallback, no empty-OTP bypass) |
| Existing `products.requires_otp = 1` (`5` products) | Column retained as deprecated; ignored for new orders. Optionally notify/seed those sellers' `delivery_otp_enabled = 1` during rollout |
| Existing `products.requires_otp = 0` (`11,523` products) | Untouched; ignored for new orders |
| Partially delivered orders | Continue working because `order_items.status` tracks per-item state and `delivery_otp_verified_at` unlocks remaining items |
| Cancelled orders | OTP never accepted when `orders.status` is `cancelled` or `rejected_by_seller` |
| Seller toggles OTP after order creation | Existing orders unaffected because `orders.delivery_otp_required` is snapshotted at creation |
| Existing mobile apps / web clients | Keep `OrderResource.delivery_otp` key name unchanged; add `delivery_otp_required` and `delivery_otp_verified` as additive fields |

---

## 11. Recommended Database Migration (Minimal & Additive — NOT Executed)

### `sellers` table
- `delivery_otp_enabled` — `boolean`, `NOT NULL`, `default(false)` (placed after `visibility_status`)

### `orders` table
- `delivery_otp_required` — `boolean`, `NOT NULL`, `default(false)`
- `delivery_otp` — `text`, `nullable` *(encrypted via Laravel `'encrypted'` cast so customer app/web can still display the OTP without plaintext at rest)*
- `delivery_otp_hash` — `string(64)`, `nullable` *(HMAC-SHA256 keyed by `APP_KEY` for constant-time `hash_equals` verification)*
- `delivery_otp_verified_at` — `timestamp`, `nullable`
- `delivery_otp_expires_at` — `timestamp`, `nullable`
- `delivery_otp_attempts` — `unsignedTinyInteger`, `NOT NULL`, `default(0)`

*No columns dropped from `products` or `order_items` during initial rollout.*

---

## 12. Impact Summary by Component

- **Laravel Backend (`admin`):** Migration, `Seller` model, `Order` model, `ProductController` / new `SellerDeliveryOtpController` endpoint (`POST /seller/products/delivery-otp-toggle`), `OrderService` (snapshot + generation + atomic verification + remove bypass), `DeliveryBoyOrderApiController`, `OrderResource`, `DeliveryBoyOrderResource`.
- **Seller Panel UI:** `admin/resources/views/seller/products/index.blade.php` (add switch left of Bulk Upload), `admin/resources/views/seller/products/form.blade.php` (remove `Requires OTP` dropdown), `admin/resources/views/seller/products/bulk_upload.blade.php` (remove docs mention), `admin/public/assets/js/product.js` (AJAX toggle handler with CSRF).
- **Admin Panel UI:** `admin/resources/views/admin/products/show.blade.php` (hide or label legacy `requires_otp` badge).
- **Customer App (`customer app`):** `order_detail_model.dart` (read `delivery_otp_required`, `delivery_otp_verified`, `delivery_otp`), `order_detail_page.dart` (render banner when `isOrderActive && deliveryOtpRequired && !deliveryOtpVerified`).
- **Rider App (`rider app`):** `order_details_page.dart` & `item_card.dart` (prompt once based on order-level `deliveryOtpRequired && !deliveryOtpVerified` instead of `item.product?.requiresOtp == 1`).
- **Next.js Storefront (`web`):** `web/src/views/OrderDetailView/index.tsx` & `web/src/types/ApiResponse/index.ts` (drive banner from order-level `delivery_otp_required && !delivery_otp_verified`).

---

## 13. Exact File Change List (Not Applied)

| Layer | File Path | Change Summary | Risk |
|---|---|---|---|
| DB | `admin/database/migrations/2026_xx_xx_add_seller_and_order_delivery_otp_fields.php` *(new)* | Add columns to `sellers` and `orders` | LOW |
| Model | `admin/app/Models/Seller.php` | Add `delivery_otp_enabled` to `$fillable` & `casts()` | LOW |
| Model | `admin/app/Models/Order.php` | Add OTP fields to `$fillable` & `casts()` (`encrypted`, `datetime`, `boolean`, `integer`) | LOW |
| Route | `admin/routes/seller-route.php` | Add `POST /seller/products/delivery-otp-toggle` | LOW |
| Controller | `admin/app/Http/Controllers/ProductController.php` | Pass `deliveryOtpEnabled` to `products.index`; add `toggleDeliveryOtp()` (or separate controller) | MEDIUM |
| Service | `admin/app/Services/OrderService.php` | Snapshot seller toggles at creation; `random_int`; HMAC hash; atomic transaction + `lockForUpdate()`; remove empty-OTP bypass; attempt limit; legacy fallback | **HIGH** |
| Controller | `admin/app/Http/Controllers/Api/DeliveryBoy/DeliveryBoyOrderApiController.php` | Replace `product->requires_otp` check with order-level check | MEDIUM |
| Resource | `admin/app/Http/Resources/User/OrderResource.php` | Expose `delivery_otp_required`, `delivery_otp_verified`, `delivery_otp` (with legacy fallback) | LOW |
| Resource | `admin/app/Http/Resources/DeliveryBoy/DeliveryBoyOrderResource.php` | Expose `delivery_otp_required`, `delivery_otp_verified` | LOW |
| View | `admin/resources/views/seller/products/index.blade.php` | Add Delivery OTP ON/OFF switch left of Bulk Upload | LOW |
| JS | `admin/public/assets/js/product.js` | Handle toggle change via `fetch` POST with CSRF + toast feedback | LOW |
| View | `admin/resources/views/seller/products/form.blade.php` | Remove `Requires OTP` dropdown (`lines 322-348`) | LOW |
| View | `admin/resources/views/seller/products/bulk_upload.blade.php` | Remove `requires_otp` from docs (`line 60`) | LOW |
| View | `admin/resources/views/admin/products/show.blade.php` | Hide/mark legacy badge (`lines 304-308`) | LOW |
| Customer | `customer app/.../lib/screens/my_orders/model/order_detail_model.dart` | Add `deliveryOtpRequired` / `deliveryOtpVerified` parsing | MEDIUM |
| Customer | `customer app/.../lib/screens/my_orders/view/order_detail_page.dart` | Gate banner on order-level fields | LOW |
| Rider | `rider app/.../lib/screens/feed_page/view/order_detail/order_details_page.dart` | Gate prompt on order-level fields | MEDIUM |
| Rider | `rider app/.../lib/screens/feed_page/widgets/orderdetails_widgets/item_card.dart` | Update `shouldOpenOtpDialog` | MEDIUM |
| Web | `web/src/views/OrderDetailView/index.tsx` | Drive banner from order-level fields | LOW |
| Web | `web/src/types/ApiResponse/index.ts` | Add `delivery_otp_required?`, `delivery_otp_verified?` | LOW |

---

## 14. Testing Matrix

| # | Case | Expected Behavior |
|---|---|---|
| 1 | Seller 1 ON, Seller 2 OFF (multi-seller order) | `delivery_otp_required = true`, **1** OTP generated, rider verifies once |
| 2 | Seller 1 OFF, Seller 2 ON (multi-seller order) | `delivery_otp_required = true`, **1** OTP generated, rider verifies once |
| 3 | Both sellers ON | `delivery_otp_required = true`, **1** OTP generated (not 2) |
| 4 | Both sellers OFF | `delivery_otp_required = false`, no OTP generated, no OTP prompt |
| 5 | Single seller ON | `delivery_otp_required = true`, **1** OTP generated |
| 6 | Single seller OFF | `delivery_otp_required = false`, no OTP generated |
| 7 | Multiple products from 1 seller (ON) | **1** OTP for entire order |
| 8 | Seller toggles ON → OFF after order created | Existing order still requires its snapshotted OTP |
| 9 | Seller toggles OFF → ON after order created | Existing order still requires NO OTP |
| 10 | Wrong OTP | Rejected, `delivery_otp_attempts` incremented, locks after max attempts |
| 11 | Expired OTP | Rejected with clear expiry message |
| 12 | Missing OTP when required | Rejected (`422`), never triggers bypass |
| 13 | Reused OTP on already-verified order | Order already verified — no re-prompt needed; OTP from Order A rejected on Order B |
| 14 | Unauthorized rider | Rejected (`403` / not found) |
| 15 | Cancelled order | OTP verification rejected |
| 16 | Partial delivery | First item requires & verifies OTP; remaining items deliver cleanly; order completes when all non-rejected items are delivered |
| 17 | Old pre-migration order with legacy `order_items.otp` | Verifies via legacy fallback; no empty-OTP bypass |
| 18 | Existing rider app | Still sends `otp` on item status endpoint; receives consistent order-level behavior |
| 19 | Existing customer app & website | `OrderResource.delivery_otp` remains populated in same JSON key |

---

## 15. Risk Assessment

- **Overall Risk:** **MEDIUM** (core fulfillment path `OrderService.php` is touched, though schema changes are purely additive).
- **Highest Risk Area:** `OrderService::updateOrderItemStatusByDeliveryBoy()` transaction & lock handling — must be covered by automated feature tests before rollout.
- **Unresolved Operational Question:** Decide whether the 2 existing sellers owning the 5 `requires_otp = 1` products should start with `delivery_otp_enabled = 1` or `0` after migration.

---

## 16. Implementation Complexity

**Classification: MEDIUM**
- Backend + DB + Seller UI + Web: small and straightforward.
- Total effort is MEDIUM due to coordinated updates across `admin`, `web`, `customer app`, and `rider app` plus security hardening and automated tests.

---

## 17. Recommended Implementation Sequence

1. **Migration + Models** (`sellers.delivery_otp_enabled` and `orders.delivery_otp*` columns).
2. **Backend Service + Security Fixes** (`OrderService.php` snapshot, `random_int`, HMAC hash, encrypted display copy, atomic `DB::transaction` + `lockForUpdate`, remove bypass, attempt cap).
3. **Seller Panel Toggle + Product Form Cleanup** (`products/index.blade.php`, `product.js`, `seller-route.php`, `form.blade.php`, `bulk_upload.blade.php`, `admin/products/show.blade.php`).
4. **API Resources & Rider Controller** (`OrderResource`, `DeliveryBoyOrderResource`, `DeliveryBoyOrderApiController`).
5. **Automated Feature Tests** (all 19 cases in Section 14).
6. **Next.js Storefront (`web`) Update**.
7. **Customer & Rider Flutter App Updates**.

---

## 18. Rollback Strategy

- **Application Rollback:** Revert code commit. Because `products.requires_otp` and `order_items.otp` / `otp_verified` are **not dropped**, the previous release continues working without data loss.
- **Database Rollback:** Additive migration `down()` drops only the new columns on `sellers` and `orders` (only if rolling back permanently before new orders rely on them).

---

## 19. Limitations / Unverified Areas

- No live write/delivery verification tests were executed (strictly read-only audit).
- Auth SMS OTP plaintext logging (`OtpApiController.php`, `OtpService.php`) was noted during search but belongs to the separate login subsystem.
- Push/SMS/email notification delivery of delivery OTP was not found in inspected code; verify externally if configured outside this repo.

---

## 20. Final GO / NO-GO Verdict

> **Verdict: GO** (with mandatory security fixes in `OrderService.php`)  
> **Confidence Level: HIGH (95%+)** — verified directly against source files across all 4 applications and the live `dokaan` MySQL schema.

Seller-level Delivery OTP fits Dokaan's existing architecture cleanly: `sellers` is the right entity (since sellers own multiple stores), `/seller/products` has an exact slot left of **Bulk Upload**, removing `Requires OTP` from product Add/Edit is safe, and single-rider hyperlocal multi-seller checkout naturally supports **one snapshotted OTP per order**.

**STOPPED — awaiting your approval before implementing any changes.**
