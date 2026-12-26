# Delivery OTP Architecture and Feasibility Audit — Dokaan Updated

**Audit Date:** 2026-12-21  
**Project Root:** `D:\dokaan updated`  
**Audit Mode:** Strictly Read-Only (no source files modified, no DB writes, no migrations, no Docker rebuilds, no restarts)  
**Scope:** `admin` (Laravel 12), `web` (Next.js 16), `customer app` (Flutter), `rider app` (Flutter), `dokaan` MySQL 8.0 database (`dokaan (9).sql` / running `dokaan_db`)

> **Important Distinction:** The codebase also contains **login/authentication SMS OTP** flows (`OtpApiController`, `OtpService`, `user_otps` table, `/api/auth/send-otp`, `/api/auth/verify-otp`). Those are separate from **delivery verification OTP** and are out of scope for order delivery changes except where noted in security observations.

---

## 1. Executive Summary

Dokaan is **already in a hybrid / partially migrated state**:

- **OTP generation is already order-level (single shared 6-digit code per checkout order)** in `OrderService::createOrderItemsAndSellerOrders()` (`admin/app/Services/OrderService.php:543-546`).
- **OTP *triggering* is still product-level** via `products.requires_otp` (default `0`). If *any* product in the cart has `requires_otp = 1`, a single 6-digit OTP is generated and copied into `order_items.otp` for each item whose product has `requires_otp = 1`.
- **OTP *storage* is still item-level** (`order_items.otp` and `order_items.otp_verified`). There is **no** `orders.delivery_otp` or `orders.otp_verified` column in the database.
- **OTP *display* is already consolidated at the order level** in:
  - Backend API resource `OrderResource` (`delivery_otp` derived from the first `order_items` row with a non-empty `otp`),
  - Customer mobile app (`DeliveryVerificationOtpCard` using `orderData.deliveryOtp`),
  - Next.js web storefront (`OrderDetailView/index.tsx` Consolidated Delivery Verification OTP Banner),
  - Rider mobile app (caches `_verifiedDeliveryOtp` per delivery session and reuses it for subsequent items in the same order).
- **OTP *verification* is still triggered per item** via `PUT /api/delivery-boy/order-items/{orderItemId}/status`, though the backend accepts any matching OTP from the same `order_id`.

**Bottom Line:** Moving completely from product-level OTP requirements to a **single delivery OTP per checkout order** is **POSSIBLE WITH CONDITIONS** (and straightforward because the UI, API consolidation, and single-rider-per-order data model are already aligned with it). The main conditions are: (1) adding proper order-level schema columns if removing `products.requires_otp` as a trigger, (2) fixing critical security flaws found in the current verification logic (especially the empty-OTP fallback bypass), and (3) deciding how `regular` / multi-parcel (`shipping_parcels`) orders behave if enabled in the future.

---

## 2. Current OTP Architecture (Verified Lifecycle)

```text
Customer places order
  → OrderService::createOrderItemsAndSellerOrders() [OrderService.php:540-553]
  → Checks: $cart->items->contains(fn($i) => (bool)($i->product?->requires_otp ?? false))
  → If TRUE: generates ONE 6-digit code via mt_rand(100000, 999999)
  → Copies that same code to order_items.otp for each item with product->requires_otp == 1 [OrderService.php:723]
  → Items with product->requires_otp == 0 receive otp = null
  → Does NOT create an OTP column on orders, seller_orders, or delivery_boy_assignments
  → Seller receives SellerOrder / SellerOrderItem (no OTP columns or visibility)
  → Delivery boy assigned at orders.delivery_boy_id (single rider per checkout order)
  → Customer views order:
      - API OrderResource exposes 'delivery_otp' = first non-empty order_items.otp [OrderResource.php:57]
      - Customer app renders DeliveryVerificationOtpCard [order_detail_page.dart:145-150]
      - Web storefront renders Consolidated Delivery Verification OTP Banner [OrderDetailView/index.tsx:228-284]
  → Rider marks each item delivered via PUT /api/delivery-boy/order-items/{orderItemId}/status
      - Rider app checks item.product?.requiresOtp == 1 [order_details_page.dart:838]
      - Prompts once; caches _verifiedDeliveryOtp and reuses it for subsequent items [order_details_page.dart:105, 274, 848-849]
      - Controller validates otp presence if $orderItem->product?->requires_otp [DeliveryBoyOrderApiController.php:390-394]
      - Service verifies otp against $orderItem->otp OR any sibling item in the same order_id [OrderService.php:1895-1901]
      - Service sets $orderItem->otp_verified = true and saves OUTSIDE the DB transaction [OrderService.php:1926-1927]
      - Service calls updateOrderStatusAndRelatedEntities() which opens DB::beginTransaction() [OrderService.php:1021, 1030]
      - When all non-rejected items are delivered, orders.status becomes DELIVERED [OrderService.php:1995-1997]
```

### Key Lifecycle Answers

| Question | Verified Current Behavior | Evidence |
|---|---|---|
| When is OTP generated? | At order creation (not at dispatch or rider assignment) | `admin/app/Services/OrderService.php:543-546` |
| Generated per what? | **One shared code per checkout order**, conditionally triggered by `products.requires_otp`, duplicated onto matching `order_items` rows | `OrderService.php:544, 723` |
| Where is it stored? | `order_items.otp` (`varchar(191)`) and `order_items.otp_verified` (`tinyint(1)`) | Migration `2025_05_15_000000_add_otp_fields_to_products_and_order_items_tables.php:19-20` |
| Is it hashed? | **No** — stored as plaintext | `OrderService.php:723, 1896` |
| Does it expire? | **No** — no expiration column or TTL check | `order_items` schema |
| Can it be regenerated? | **No** — no endpoint or UI exists | `routes/delivery-boy-api.php`, `routes/api.php` |
| Attempt limits? | **No** — unlimited attempts on delivery OTP | `OrderService.php:1885-1928` |
| How is it delivered to customer? | In-app / web UI only (via `OrderResource.delivery_otp` and `OrderItemResource.otp`). No SMS/email delivery OTP sending found in inspected code. | `OrderResource.php:57`, `OrderItemResource.php:61` |
| Verification endpoint | `PUT /api/delivery-boy/order-items/{orderItemId}/status` | `routes/delivery-boy-api.php:47` |
| Controller & Service | `DeliveryBoyOrderApiController::updateOrderItemStatus()` → `OrderService::updateOrderItemStatusByDeliveryBoy()` | `DeliveryBoyOrderApiController.php:380-408`, `OrderService.php:1856` |
| Mandatory or optional? | Mandatory **only** when `orderItem->product->requires_otp` is truthy **and** an OTP exists on at least one item in the order | `DeliveryBoyOrderApiController.php:390`, `OrderService.php:1885, 1902-1911` |
| Can it be bypassed? | **Yes (condition-specific):** if a product's `requires_otp` is flipped from `0` to `1` after order creation and no item in the order has an OTP, **any 6-character string is accepted as valid** and saved as the OTP | `OrderService.php:1902-1911, 1921-1923` |
| Atomic verification + completion? | **No** — `$orderItem->otp_verified = true; $orderItem->save();` runs at lines 1926-1927, **before** `updateOrderStatusAndRelatedEntities()` opens `DB::beginTransaction()` at line 1030 | `OrderService.php:1926-1927, 1952, 1030` |

---

## 3. Database Findings

Verified against the running `dokaan_db` database (read-only `SELECT` / `SHOW COLUMNS` queries only; zero customer PII or OTP values exposed):

### Relevant Schema Summary

| Table | OTP / Delivery-Relevant Columns | Notes |
|---|---|---|
| `orders` | `delivery_boy_id` (FK, nullable), `delivery_zone_id`, `fulfillment_type` (`hyperlocal` \| `regular`), `status`, `per_store_drop_off_fee` | **No** `otp`, `delivery_otp`, or `otp_verified` column |
| `order_items` | `order_id`, `product_id`, `store_id`, `status`, `otp` (`varchar(191)`, nullable), `otp_verified` (`tinyint(1)`, default `0`) | Current storage for delivery OTP |
| `products` | `requires_otp` (`tinyint(1)`, NOT NULL, default `0`) | Current trigger flag |
| `seller_orders` | `id`, `order_id`, `seller_id`, `total_price`, timestamps | **No** `status`, `delivery_boy_id`, or `otp` column |
| `delivery_boy_assignments` | `order_id`, `delivery_boy_id`, `order_item_id` (nullable), `return_id` (nullable), `assignment_type` (`delivery` \| `return_pickup`), `status`, `per_store_pickup_fee` | **No** `otp` column |
| `shipping_parcels` | `order_id`, `store_id`, `delivery_boy_id` (nullable), `status` (`pending` \| `shipped` \| `out_for_delivery` \| `delivered`) | **No** `otp` column; currently unused (`0` rows) |
| `user_otps` | `otp`, `verified_at` | Used **only** for auth/login SMS OTP, not delivery |

### Aggregate Data Counts (No PII / No OTP Values)

| Metric | Count |
|---|---|
| `products` total | `11,528` |
| `products` with `requires_otp = 1` | **`5`** (`0.04%`) |
| `products` with `requires_otp = 0` | `11,523` |
| `orders` total | `50` |
| `order_items` total | `163` |
| `order_items` with non-empty `otp` | `13` |
| `order_items` with `otp_verified = 1` | `8` |
| `orders` with multiple `seller_orders` | **`0`** |
| `delivery_boy_assignments` total | `49` |
| `shipping_parcels` total | `0` |

### Key Schema Conclusions
- **Existing `orders` table has no OTP column**, so moving away from `order_items.otp` requires a small additive migration (`delivery_otp` / `otp_hash`, `otp_verified_at`, `otp_attempts`, etc. on `orders`).
- **Schema supports multiple sellers per order** via `seller_orders` and `order_items.store_id`, even though current data has `0` multi-seller orders.
- **Schema models ONE delivery boy per checkout order** in `orders.delivery_boy_id` for the active hyperlocal flow.
- **`shipping_parcels` exists** (supports `store_id` + `delivery_boy_id` per parcel) for future/regular split shipments, but currently has `0` rows.

---

## 4. Product-Level OTP Findings (`requires_otp`)

1. **Template:** `admin/resources/views/seller/products/form.blade.php:324-348` renders the `Requires OTP` `<select name="requires_otp">` dropdown with tooltip `__('messages.require_otp_before_delivery')`, options `""` (Select Option), `"1"` (Yes), `"0"` (No, default when empty).
2. **Validation:** `admin/app/Http/Requests/Product/StoreUpdateProductRequest.php:58` defines `'requires_otp' => 'nullable|boolean'`. It is **not mandatory**.
3. **Persistence:** `admin/app/Services/ProductService.php` saves `'requires_otp' => (string)($validated['requires_otp'] ?? 0)` during create/update (`lines 581, 842`) and bulk upload (`line 62`).
4. **Model:** `admin/app/Models/Product.php:905` includes `'requires_otp'` in `$fillable` (with a commented-out legacy copy at line 68).
5. **Bulk Upload:** Supported as an optional CSV column (`admin/app/Http/Controllers/ProductController.php:881, 938, 996, 1052` and `admin/resources/views/seller/products/bulk_upload.blade.php:60`).
6. **Admin Product View:** Displays `requires_otp` as a read-only Yes/No badge in `admin/resources/views/admin/products/show.blade.php:304-308`.
7. **API Exposure:** Exposed in `ProductListResource.php:51`, `ProductResource.php:52`, `SellerProductResource.php:49`, `OrderItemResource.php:74`, and `DeliveryBoyOrderItemResource.php:44`.
8. **Other Purposes:** **None.** Code inspection confirms `requires_otp` is used exclusively as the trigger for delivery verification OTP.
9. **Safe to remove from seller UI?** **Yes**, *once* backend order-level OTP generation and verification stop gating on `$product->requires_otp`. Because validation is `nullable|boolean` and `ProductService` defaults missing values to `0`, removing the dropdown will not break product creation/editing validation. Keep the DB column temporarily for backward compatibility during transition.

---

## 5. Order-Level OTP Feasibility

**Verdict: POSSIBLE WITH CONDITIONS**

### Why it is feasible
1. Dokaan **already generates one shared OTP per checkout order** (`OrderService.php:543-546`).
2. The customer mobile app (`DeliveryVerificationOtpCard`), web storefront (`OrderDetailView`), and backend `OrderResource` **already display a single order-level OTP banner**.
3. The rider mobile app **already caches and reuses `_verifiedDeliveryOtp`** across items in the same order session.
4. The active hyperlocal fulfillment model assigns **a single `delivery_boy_id` on `orders`** to pick up from one or more stores and deliver the order together.

### Conditions required before switching completely
1. Add order-level OTP fields on `orders` (or a dedicated `order_delivery_otps` table) so OTP does **not** depend on `products.requires_otp` or get duplicated onto `order_items.otp`.
2. Remove the `$orderItem->product->requires_otp` gate from both `DeliveryBoyOrderApiController::updateOrderItemStatus()` and `OrderService::updateOrderItemStatusByDeliveryBoy()`.
3. Fix the security defects listed in Section 9 (remove the empty-OTP bypass, switch `mt_rand` to `random_int`, add attempt limiting, wrap verification + status update in a single DB transaction).
4. Clarify business rule for `regular` / split-parcel orders (`shipping_parcels`): if separate riders or delivery dates are used in the future, switch those to per-assignment/parcel OTP (Option C).

---

## 6. Multi-Vendor & Partial Delivery Findings

Scenario: **Order #1001** containing Seller A (Product A, Product B) and Seller B (Product C).

| Question | Confirmed Code/DB Reality |
|---|---|
| Is one checkout order split into seller orders? | **Yes** — `OrderService::createOrderItemsAndSellerOrders()` groups cart items by `store_id` (`line 549`) and creates `seller_orders` + `seller_order_items` (`line 730`). |
| Can different sellers dispatch independently? | Partially — `order_items.status` tracks per-item status (`awaiting_store_response`, `accepted`, `preparing`, `collected`, `delivered`, `rejected`), while `seller_orders` has no `status` column. |
| Can multiple delivery agents be assigned in hyperlocal flow? | **No** — `orders.delivery_boy_id` holds a single rider ID (`OrderService.php:1871` verifies `$q->where('delivery_boy_id', $deliveryBoyId)`). The rider picks up from multiple stores (`per_store_pickup_fee` / `delivery_route`). |
| Can products arrive on different dates? | In **hyperlocal** mode, no (one rider route). In **regular** mode, `shipping_parcels` exists in schema (`store_id`, `delivery_boy_id`, `status`), though currently unused (`0` rows). |
| Can an order be partially delivered? | `order_items.status` supports item-level `delivered` / `rejected`, and `determineDeliveryOrderStatus()` (`OrderService.php:1982-2006`) waits until all non-rejected items are `delivered` before marking `orders.status = DELIVERED`. |
| Would one OTP per checkout order create issues? | **Safe for hyperlocal (1 rider per checkout order)** — in fact it matches the current UX. **Risky for future split-shipment multi-rider orders** — if Seller A's rider and Seller B's rider arrive on different days with the same checkout OTP, Seller A's rider could theoretically know the OTP before Seller B's delivery occurs. |

### Option Comparison

| Dimension | Option A: Product-Level OTP (Current Hybrid) | Option B: One OTP per Checkout Order | Option C: One OTP per Delivery Assignment / Parcel |
|---|---|---|---|
| Technical Feasibility | Already live | **High (Recommended now)** | High (future-proof for split shipments) |
| Database Changes | None | Small additive migration on `orders` | Migration on `delivery_boy_assignments` / `shipping_parcels` |
| Backend Changes | Minimal (still needs security fixes) | Small (`OrderService`, `DeliveryBoyOrderApiController`, `OrderResource`) | Medium–Large (new assignment/parcel lifecycle hooks) |
| Seller Panel Changes | Keep `requires_otp` | Remove/hide `requires_otp` dropdown | Remove/hide `requires_otp` dropdown |
| Customer App Changes | None | Small (stop gating banner on `hasOtpRequiredItem`) | Medium (display OTP per shipment/rider) |
| Rider App Changes | None | Small (stop gating prompt on `item.product?.requiresOtp`) | Medium (verify per shipment/assignment) |
| Multi-Vendor (1 rider, hyperlocal) | Works | **Works cleanly** | Over-engineered for 1 rider |
| Multi-Vendor (multi-rider split) | Fails / leaks shared OTP | **Risky (OTP reuse across deliveries)** | **Best fit** |
| Security (with fixes) | Fragmented | Clean single verification point | Strongest for split fulfillment |
| Backward Compatibility | Baseline | High (fallback read of `order_items.otp` for old orders) | Medium |
| Complexity | — | **SMALL–MEDIUM** | **LARGE** |

---

## 7. Recommended Architecture

**Adopt Option B (One OTP per Checkout Order) now**, with clean schema/service boundaries so it can evolve to **Option C (Per Delivery Assignment / Parcel)** if multi-rider `shipping_parcels` are activated later.

Key design elements:
1. **Generate** a 6-digit OTP using `random_int(100000, 999999)` for every eligible checkout order at creation (or at `out_for_delivery` transition if you want to reduce early exposure).
2. **Store** on `orders`: `delivery_otp` (or HMAC/hashed value), `delivery_otp_verified_at` (`timestamp nullable`), `delivery_otp_attempts` (`unsignedTinyInteger default 0`). *(If customers must see the plaintext OTP inside the app, encrypt it at rest using Laravel `encrypted` cast instead of one-way hashing.)*
3. **Verify once** at the order level inside a **single `DB::transaction()`** with row locking (`lockForUpdate()`), checking `delivery_boy_id` ownership, attempt cap (e.g., max 5), and constant-time comparison (`hash_equals`).
4. **Mark order/items verified atomically** and record an audit log entry (without logging the plaintext OTP!).
5. **Fallback read** to legacy `order_items.otp` only for pre-migration open orders.

---

## 8. Required Code Changes (Impact Analysis — Not Applied)

### 1. Database
- New migration: add `delivery_otp` (nullable, encrypted cast or hashed), `delivery_otp_verified_at` (nullable timestamp), `delivery_otp_attempts` (tinyint default 0) to `orders`. Keep `products.requires_otp` and `order_items.otp` / `otp_verified` deprecated for backward compatibility. *(Risk: LOW)*

### 2. Laravel Backend
- `admin/app/Models/Order.php` — add new OTP fields to `$fillable` / `$casts`. *(Risk: LOW)*
- `admin/app/Services/OrderService.php` — generate order-level OTP with `random_int` (lines 543-546, 723); verify against `orders` with `lockForUpdate()`, attempt limit, `hash_equals`, and wrap inside `DB::beginTransaction()` (lines 1856-1958). Remove the empty-OTP bypass (lines 1902-1911). *(Risk: HIGH — core fulfillment path)*
- `admin/app/Http/Controllers/Api/DeliveryBoy/DeliveryBoyOrderApiController.php` — replace `$orderItem->product?->requires_otp` check (lines 384-395) with order-level OTP requirement check (skip if `delivery_otp_verified_at` is already set). *(Risk: MEDIUM)*
- `admin/app/Http/Requests/DeliveryBoy/UpdateOrderItemStatusRequest.php` — keep `otp` rule `sometimes|required|string|size:6` (or `digits:6`). *(Risk: LOW)*
- `admin/app/Http/Resources/User/OrderResource.php` — return `$this->delivery_otp` with fallback to legacy `items->first()->otp` (line 57). *(Risk: LOW)*
- `admin/app/Http/Resources/User/OrderItemResource.php` — deprecate per-item `otp` exposure (line 61). *(Risk: LOW)*
- `admin/app/Http/Resources/DeliveryBoy/DeliveryBoyOrderItemResource.php` — include order-level `otp_verified` status if needed. *(Risk: LOW)*

### 3. Seller Dashboard
- `admin/resources/views/seller/products/form.blade.php` — remove/hide the `Requires OTP` dropdown (lines 322-348). *(Risk: LOW)*
- `admin/resources/views/seller/products/bulk_upload.blade.php` — remove `requires_otp` from documented optional fields (line 60). *(Risk: LOW)*
- `admin/app/Http/Controllers/ProductController.php` & `admin/app/Services/ProductService.php` — ignore/default `requires_otp` to `0` on save/import so existing CSVs don't break. *(Risk: LOW)*

### 4. Admin Dashboard
- `admin/resources/views/admin/products/show.blade.php` — remove or mark legacy `requires_otp` badge (lines 304-308). *(Risk: LOW)*

### 5. Customer Mobile App
- `customer app/.../lib/screens/my_orders/model/order_detail_model.dart` — update `hasOtpRequiredItem` (lines 261-271) to check order-level OTP presence & unverified state instead of `item.product?.requiresOtp == 1`. *(Risk: MEDIUM)*
- `customer app/.../lib/screens/my_orders/view/order_detail_page.dart` — render `DeliveryVerificationOtpCard` whenever order is active and order-level OTP is unverified (lines 145-150). *(Risk: LOW)*

### 6. Rider Mobile App
- `rider app/.../lib/screens/feed_page/view/order_detail/order_details_page.dart` — prompt for OTP once per order based on order-level verification state rather than `item.product?.requiresOtp == 1` (lines 837-870). *(Risk: MEDIUM)*
- `rider app/.../lib/screens/feed_page/widgets/orderdetails_widgets/item_card.dart` — update `shouldOpenOtpDialog` logic (lines 45-52). *(Risk: MEDIUM)*

### 7. Next.js Storefront (`web`)
- `web/src/views/OrderDetailView/index.tsx` — update `hasOtpRequirement` (lines 132-136) to check `Boolean(consolidatedOtp)` without requiring `item.product?.requires_otp`. *(Risk: LOW)*
- `web/src/types/ApiResponse/index.ts` — mark `delivery_otp_verified?: boolean` / optionalize legacy `Product.requires_otp`. *(Risk: LOW)*

### 8. API Contracts
- Existing endpoints remain compatible if `orders.delivery_otp` stays in `OrderResource` and `PUT /api/delivery-boy/order-items/{id}/status` keeps accepting `otp` on the first item delivered (or add a dedicated `POST /api/delivery-boy/orders/{orderId}/verify-delivery-otp` endpoint in a future iteration).

### 9. Automated Tests
- Feature tests covering: order creation OTP generation, valid OTP delivery, invalid OTP rejection, attempt lockout, cross-order OTP rejection, wrong-rider rejection, legacy order fallback, multi-item single-OTP flow, multi-seller hyperlocal order, and DB transaction rollback on failure.

---

## 9. Risk Assessment

| Finding | Severity | Location |
|---|---|---|
| **Empty-OTP fallback bypass:** When `requires_otp` is flipped to `1` after order creation and no item has a stored OTP, **any 6-char string is accepted** and saved as the OTP | **CRITICAL** | `OrderService.php:1902-1911, 1921-1923` |
| **No attempt limit / brute-force protection** on delivery OTP verification (6-digit space = 1,000,000) | **HIGH** | `OrderService.php:1885-1928` |
| **Non-CSPRNG generator** (`mt_rand` instead of `random_int`) | **HIGH** | `OrderService.php:545, 723` |
| **Non-atomic verification + status update** (`otp_verified` saved before `DB::beginTransaction()`) | **MEDIUM** | `OrderService.php:1926-1927, 1030` |
| **Plaintext OTP storage & non-constant-time comparison** (`===` instead of `hash_equals`) | **MEDIUM** | `OrderService.php:723, 1896` |
| **No OTP expiry** (remains valid indefinitely until delivered) | **MEDIUM** | `order_items` schema |
| **No audit log** for failed/successful delivery OTP verification attempts | **MEDIUM** | `OrderService.php:1885-1928` |
| **Shared OTP risk in future multi-rider split shipments** (`shipping_parcels`) | **MEDIUM** | `shipping_parcels` schema |
| **Auth SMS OTP logged in plaintext** (separate login flow observed during audit) | **HIGH** | `OtpApiController.php:123, 130`, `OtpService.php:192` |

*(Confirmed present controls: server-side verification, `auth:sanctum` + `verified.delivery.boy` + `active.delivery.boy` middleware, and rider-to-order assignment check via `where('delivery_boy_id', $deliveryBoyId)` at `OrderService.php:1871`.)*

---

## 10. Estimated Implementation Complexity

**Classification: MEDIUM**

- Backend, database migration, seller UI, and web changes are straightforward because order-level OTP consolidation already exists.
- Classified as `MEDIUM` (rather than `SMALL`) because it touches **four codebases** (`admin`, `web`, `customer app`, `rider app`), requires coordinated mobile app releases, and should include fixing the critical/high security gaps during the same change.

---

## 11. Backward Compatibility

- Existing **11,528 products** (`5` with `requires_otp = 1`, `11,523` with `requires_otp = 0`) remain untouched if the `products.requires_otp` column is kept deprecated.
- Existing **open orders** with `order_items.otp` can continue to be verified via a fallback read when `orders.delivery_otp` is null.
- Existing **CSV bulk upload templates** containing a `requires_otp` column will continue to work if the parser simply ignores/defaults the column.

---

## 12. Testing Requirements

1. **Order Creation:** Single-item and multi-item orders always get one 6-digit OTP regardless of `products.requires_otp`.
2. **Delivery Verification (Happy Path):** Rider submits valid OTP on first item → order OTP marked verified → subsequent items in same order complete without re-prompting.
3. **Security Tests:** Invalid OTP rejected; wrong rider rejected; OTP from Order A rejected on Order B; attempt cap locks out brute force; empty/missing OTP never triggers bypass; concurrent requests are serialized safely.
4. **Transaction Safety:** Forced exception in `updateOrderStatusAndRelatedEntities()` rolls back `delivery_otp_verified_at`.
5. **Legacy Compatibility:** Pre-migration order with only `order_items.otp` still verifies properly.
6. **Multi-Seller Hyperlocal:** Order with Seller A + Seller B assigned to one rider verifies cleanly with one OTP.
7. **Seller Panel & CSV:** Product create/edit/bulk upload succeed without `requires_otp` field.
8. **Cross-Client UI:** Customer app, rider app, and Next.js storefront display/prompt correctly across `pending`, `out_for_delivery`, `delivered`, and `cancelled` states.

---

## 13. Final Verdict

> **Can Dokaan support one delivery OTP per order instead of product-level OTP?**

**YES — POSSIBLE WITH CONDITIONS.**  
**Confidence Level: HIGH (95%+)** — based on direct inspection of `admin`, `web`, `customer app`, `rider app`, and the live `dokaan` MySQL schema.

In fact, Dokaan **already generates and displays a single delivery OTP per checkout order**. Completing the transition requires moving storage and the trigger condition from `products.requires_otp` / `order_items.otp` to `orders`, updating the client apps' conditional checks, removing the seller dropdown, and closing the verified security weaknesses in `OrderService::updateOrderItemStatusByDeliveryBoy()`.

---

### Missing Evidence / Unverified Runtime Areas
- Live end-to-end delivery OTP submission on physical/emulated Flutter apps was not executed (audit is strictly read-only).
- SMS/email notification gateway templates for delivery OTP were not found in inspected backend routes/services; if configured externally via a third-party webhook/panel, verify separately before rollout.
- `shipping_parcels` flow has `0` rows in the current database; if `fulfillment_type = 'regular'` is planned for production with multiple carriers, re-evaluate Option C before launch.
