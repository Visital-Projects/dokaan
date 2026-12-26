# CUSTOMER APP — RUSH DELIVERY BILLING AUDIT REPORT

**Date:** 2026-12-24  
**Scope:** Strictly read-only audit of the Rush Delivery charge calculation bug in `D:\dokaan updated`  
**Status:** Read-only completed — **no source code, database records, settings, or APKs were modified.**

---

## 1. Executive Summary

When a customer selects **Rush Delivery** in the Dokaan Customer App cart screen, the UI displays:
- **Rush Delivery:** `+₹50`
- **Rush Delivery Active:** `ON`
- **Items total:** `₹360.00`
- **Delivery charge:** `FREE`
- **Per store drop off fees:** `FREE`
- **Handling charge:** `FREE`
- **Grand total:** `₹360.00` (expected `₹410.00` based on the displayed `+₹50`)

**This is NOT a Flutter Grand Total arithmetic bug.** The Customer App displays the exact `payable_amount` returned by the Laravel backend (`CartService::getPaymentSummary()`). The discrepancy is caused by **two combined defects**:

1. **Hardcoded UI price in the Flutter Customer App:**  
   `cart_page.dart` line `693` hardcodes `rushDeliveryCharge: 50.0` (and `delivery_type_widget.dart` line `194` hardcodes the `₹` symbol) instead of reading the configured `rush_delivery_charges` value from the backend API.
2. **Zero Rush Delivery charge in the Delivery Zone database configuration:**  
   In `dokaan (9).sql`, Zone `1` (`Bhubaneswar`) has `rush_delivery_enabled = 1`, `rush_delivery_time_per_km = 40`, and **`rush_delivery_charges = 0`**. Because `CartService::isRushDeliveryAvailable()` checks `isset($zone['rush_delivery_charges'])` (which is `true` for `0`), the backend enables Rush Delivery at a charge of **`₹0`**.

---

## 2. Exact Root Cause

| Layer | Finding | Evidence |
|---|---|---|
| **Flutter UI (Primary mismatch)** | `rushDeliveryCharge` is hardcoded to `50.0` instead of coming from the backend delivery zone / payment summary. | `cart_page.dart:693` (`rushDeliveryCharge: 50.0,`) |
| **Flutter Currency Hardcode** | The `+₹` prefix is hardcoded instead of using `AppHelpers.currency`. | `delivery_type_widget.dart:194` (`'+₹${extraCharge.toStringAsFixed(0)}'`) |
| **Backend API Gap** | `PaymentSummaryResource` does not expose `rush_delivery_charges` separately when regular delivery is selected (only `delivery_charges` for the currently active mode). | `PaymentSummaryResource.php:17-37` |
| **Database Zone Config (SQL dump)** | Zone `1` (`Bhubaneswar`) has `rush_delivery_enabled = 1` with **`rush_delivery_charges = 0`**, `distance_based_delivery_charges = 0`, `per_store_drop_off_fee = 0`, `handling_charges = 0`, and `free_delivery_amount = 0`. | `dokaan (9).sql` (`INSERT INTO delivery_zones`) |
| **Backend Availability Check** | `isRushDeliveryAvailable()` uses `isset($zone['rush_delivery_charges'])`, which evaluates to `true` even when `rush_delivery_charges` is `0`. | `CartService.php:1182-1188` |

---

## 3. Source Directories Audited

- **Customer App (Flutter):** `D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0\lib`
- **Laravel Backend:** `D:\dokaan updated\admin\app` and `D:\dokaan updated\admin\database\migrations`
- **Database Dump (baseline config):** `D:\dokaan updated\dokaan (9).sql`
- **Next.js Storefront:** `D:\dokaan updated\web\src`

---

## 4. Rush Delivery Selection Workflow

1. User taps **Rush Delivery** in `DeliveryTypeWidget` (`delivery_type_widget.dart:57-65`).
2. `onDeliveryTypeChanged(DeliveryType.rush)` fires in `cart_page.dart:697-704`.
3. Local state updates: `selectedDeliveryType = DeliveryType.rush`.
4. `_updateCartWithDeliveryType(type)` (`cart_page.dart:945-952`) dispatches `FetchUserCart(addressId: ..., rushDelivery: type == DeliveryType.rush, useWallet: ..., promoCode: ...)`.
5. `cart_repository.dart:55-56` sends query param `rush_delivery=true` (or `false`).
6. `CartApiController.php:127` parses `$isRushDelivery = filter_var($request->input('rush_delivery', false), FILTER_VALIDATE_BOOLEAN);`.
7. `CartService::getCart()` → `CartService::getPaymentSummary()` computes the summary and returns `is_rush_delivery: true`, `is_rush_delivery_available: true`, `total_delivery_charges: 0`, `payable_amount: 360`.
8. `BillSummaryWidget` renders:
   - `Delivery charge: FREE` because `deliveryChargeOriginal <= 0` (`bill_summary_widget.dart:97-99`).
   - `Rush Delivery Active [ON]` badge because `isRushDelivery == true` (`bill_summary_widget.dart:104-156`).
   - `Grand total: ₹360.00` using `billSummaryData.payableAmount` (`cart_page.dart:789-791`, `bill_summary_widget.dart:401-402`).

---

## 5. Origin of the Displayed `+₹50` Charge

The `+₹50` value **does not come from Laravel, Admin Settings, the database, or the Delivery Zone API**. It is strictly hardcoded in the Flutter cart page:

- `D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0\lib\screens\cart_page\view\cart_page.dart:693`
  ```dart
  DeliveryTypeWidget(
    selectedDeliveryType: selectedDeliveryType,
    rushDeliveryCharge: 50.0,
    isRushDeliveryDisabled: billSummaryData?.isRushDeliveryAvailable == false,
    ...
  )
  ```
- `D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0\lib\screens\cart_page\widgets\delivery_type_widget.dart:192-200`
  ```dart
  if (extraCharge != null && extraCharge > 0)
    Text(
      '+₹${extraCharge.toStringAsFixed(0)}',
      ...
    ),
  ```

Meanwhile, the authoritative backend source of rush delivery pricing is `delivery_zones.rush_delivery_charges` (configured via Admin Panel → Delivery Zones → `DeliveryZoneController.php:191,318`).

---

## 6. Customer App State Management Analysis

- `selectedDeliveryType` is local widget state in `cart_page.dart:82`, defaulting to `DeliveryType.regular`.
- All cart mutation calls (`FetchUserCart`, `_refreshCart`, `_handleQuantityChanged`, `_handleRemoveItem`, promo apply/remove, `CreateOrderRequest`) consistently pass `rushDelivery: selectedDeliveryType == DeliveryType.rush`.
- There is **no lost-state bug** in `copyWith` or cart refresh: `GetUserCartLoaded` carries `PaymentSummary.fromJson()`, which parses `is_rush_delivery`, `is_rush_delivery_available`, `delivery_charges`, `total_delivery_charges`, and `payable_amount` (`get_cart_model.dart:414-436`).
- **Safety note:** `DeliveryTypeWidget:29-33` auto-switches back to `DeliveryType.regular` only if `isRushDeliveryDisabled == true` (`isRushDeliveryAvailable == false`). Because the backend returns `is_rush_delivery_available: true`, the Rush selection remains active.

---

## 7. Current vs Expected Grand Total Formula

### Backend Formula (`CartService.php:702-718`)
```php
$deliveryCharges = $isRushDelivery
    ? $zone['rush_delivery_charges']
    : $zone['regular_delivery_charges'];

$totalDeliveryCharges = ($itemsTotal >= $zone['free_delivery_amount'] && !$isRushDelivery)
    ? 0
    : ($deliveryCharges + $deliveryDistanceCharges);

$payableAmount = $itemsTotal + $handlingCharges + $totalDeliveryCharges + $perStoreDropOffFee;
```

### Billing Matrix (Code-Derived from `dokaan (9).sql` Zone 1)

| Field | Current (Zone 1 `rush_delivery_charges = 0`) | If Zone 1 `rush_delivery_charges = 50` |
|---|---:|---:|
| `items_total` | `360.00` | `360.00` |
| `is_rush_delivery` | `true` | `true` |
| `delivery_charges` | `0.00` | `50.00` |
| `delivery_distance_charges` | `0.00` | `0.00` |
| `total_delivery_charges` | `0.00` (displayed `FREE`) | `50.00` (displayed `₹50.00`) |
| `per_store_drop_off_fee` | `0.00` (displayed `FREE`) | `0.00` (displayed `FREE`) |
| `handling_charges` | `0.00` (displayed `FREE`) | `0.00` (displayed `FREE`) |
| **`payable_amount` / Grand total** | **`360.00`** | **`410.00`** |

*(Values above are code-derived from `CartService.php` and `dokaan (9).sql`. Live DB/API verification is currently blocked — see Section 19.)*

---

## 8. Free Delivery Rule Interaction

In `CartService.php:712-715`:
```php
// For rush delivery, free delivery is not allowed
$totalDeliveryCharges = ($itemsTotal >= $zone['free_delivery_amount'] && !$isRushDelivery)
    ? 0
    : ($deliveryCharges + $deliveryDistanceCharges);
```

- **For Rush Delivery:** Free delivery does **NOT** override the rush charge. The `!$isRushDelivery` guard correctly bypasses the free-delivery waiver.
- **For Regular Delivery (secondary observation):** Zone `1` has `regular_delivery_charges = 20` and `free_delivery_amount = 0`. Because `$itemsTotal >= 0` is always true for any positive cart, **Regular Delivery is also always `FREE`** (`0`) unless `free_delivery_amount` is set above `0` (or checked with `$zone['free_delivery_amount'] > 0`).

---

## 9. API Request / Response Field Mapping

| Concept | Flutter Request | Laravel Controller / Resource | Flutter Model (`get_cart_model.dart`) |
|---|---|---|---|
| Selected mode | Query `rush_delivery=true/false` (`cart_repository.dart:56`) | `CartApiController.php:127` | N/A (local enum `DeliveryType`) |
| Active mode flag | — | `is_rush_delivery` (`PaymentSummaryResource.php:20`) | `isRushDelivery` (line `418`) |
| Availability flag | — | `is_rush_delivery_available` (`PaymentSummaryResource.php:21`) | `isRushDeliveryAvailable` (line `419`) |
| Active base fee | — | `delivery_charges` (`PaymentSummaryResource.php:22`) | `deliveryCharges` (line `420`) |
| Zone rush fee (always) | — | **NOT EXPOSED** in `PaymentSummaryResource` | **MISSING** (hardcoded `50.0`) |
| Total delivery fee | — | `total_delivery_charges` (`PaymentSummaryResource.php:27`) | `totalDeliveryCharges` (line `425`) |
| Grand total | — | `payable_amount` (`PaymentSummaryResource.php:36`) | `payableAmount` (line `434`) |

---

## 10. Laravel Backend Calculation Trace

1. `CartApiController.php:127,151-159` → passes `$isRushDelivery` to `CartService::getCart()`.
2. `CartService::getPaymentSummary()` (`CartService.php:674-786`):
   - Fetches zone via `DeliveryZoneService::getZonesAtPoint($latitude, $longitude)` (`DeliveryZoneService.php:112-139`).
   - Checks availability via `isRushDeliveryAvailable($zone)` (`CartService.php:1182-1188`).
   - Validates required fields via `validateZoneData()` (`CartService.php:795-813`).
   - Selects `$deliveryCharges = $isRushDelivery ? $zone['rush_delivery_charges'] : $zone['regular_delivery_charges']` (`CartService.php:702-704`).
   - Computes `$totalDeliveryCharges` (`CartService.php:713-715`).
   - Computes `$payableAmount = $itemsTotal + $handlingCharges + $totalDeliveryCharges + $perStoreDropOffFee` (`CartService.php:718`).
   - Applies promo discount (instant) and wallet deduction (`CartService.php:725-756`).
3. Returns summary transformed by `PaymentSummaryResource.php:17-37`.

---

## 11. Checkout & Payment Initiation Amounts

- **Customer App checkout:** `cart_page.dart:1177,1208` passes `rushDelivery: selectedDeliveryType == DeliveryType.rush` in `CreateOrderRequest`. `order_repo.dart:48` sends `MapEntry('rush_delivery', rushDelivery ? '1' : '0')`.
- **Laravel order creation:** `OrderService::createOrderFromCart()` (`OrderService.php:447`) recalculates `paymentSummary` server-side using `$cartService->getPaymentSummary(...)`.
- Because both the cart screen and `createOrderFromCart()` use `CartService::getPaymentSummary()`, **there is no cart-vs-order discrepancy on the backend**: both calculate `₹360.00` (with `rush_delivery_charges = 0`). The mismatch is strictly between the hardcoded `+₹50` label shown on the Customer App cart screen and the actual `₹0` backend charge.

---

## 12. Database Persistence

In `OrderService::createOrderFromCart()` (`OrderService.php:465,475-480`):
- `orders.is_rush_order` ← `(bool)$data['rush_delivery'] ?? false` (`1` / `true`)
- `orders.delivery_charge` ← `$paymentSummary['total_delivery_charges'] ?? 0` (`0.00`)
- `orders.handling_charges` ← `$paymentSummary['handling_charges'] ?? 0` (`0.00`)
- `orders.per_store_drop_off_fee` ← `$paymentSummary['per_store_drop_off_fee'] ?? 0` (`0.00`)
- `orders.subtotal` ← `$paymentSummary['items_total']` (`360.00`)
- `orders.total_payable` ← `$paymentSummary['payable_amount']` (`360.00`)
- `orders.final_total` ← `$paymentSummary['order_total']` (`360.00`)

---

## 13. Multi-Seller Behavior

- `per_store_drop_off_fee` scales per store: `$zone['per_store_drop_off_fee'] * $totalStores` (`CartService.php:698`).
- `rush_delivery_charges` is applied **once per checkout order**, not multiplied per seller or per item (`CartService.php:702-704`).

---

## 14. Customer App vs Next.js Storefront Comparison

| Aspect | Flutter Customer App | Next.js Storefront (`web`) |
|---|---|---|
| Rush charge shown on selector | Hardcoded `+₹50` (`cart_page.dart:693`, `delivery_type_widget.dart:194`) | Does **not** display a hardcoded `+₹50` (`ExpressDelivery.tsx:68-74` shows only title & description) |
| Rush active indicator in bill | Shows `Rush Delivery Active [ON]` (`bill_summary_widget.dart:104-156`) | Shows orange `Rush Delivery` row (`CheckoutSection.tsx:382-392`) |
| Delivery charge shown | `payment_summary.total_delivery_charges` (`FREE` when `0`) | `payment_summary.total_delivery_charges` (`₹0` when `0`) |
| Sends `rush_delivery` on order create | Yes (`order_repo.dart:48`) | Yes (`functionalHelpers.ts:364`) |

---

## 15. Financial Impact

- **Under the current zone config (`rush_delivery_charges = 0`):** Customers who select Rush Delivery are promised prioritized delivery while paying **`₹0`**, even though the Customer App displays `+₹50`. If the business intends to charge `₹50` for Rush Delivery, every Rush order currently loses `₹50` in delivery revenue.
- **No accidental overcharging:** Customers are not charged `₹50` when the bill shows `₹360.00`. Both cart preview, payment, and persisted `orders` row agree on `₹360.00`.

---

## 16. Recommended Minimal Fix

1. **Database / Admin Panel (business decision):**  
   Update Zone `1` (`Bhubaneswar`) `rush_delivery_charges` from `0` to the intended rush fee (e.g., `50`) in Admin Panel → Delivery Zones (or confirm `0` is intentional). Also verify `free_delivery_amount` (currently `0`, which makes Regular Delivery free for all orders).
2. **Laravel API (`PaymentSummaryResource.php` + `CartService.php`):**  
   Add `'rush_delivery_charges' => (float)($zone['rush_delivery_charges'] ?? 0)` to `getPaymentSummary()` return array and `PaymentSummaryResource::toArray()` so clients always know the zone's actual rush delivery fee even while Regular Delivery is selected.
3. **Flutter Customer App (`get_cart_model.dart`, `cart_page.dart`, `delivery_type_widget.dart`):**
   - Parse `rush_delivery_charges` in `PaymentSummary`.
   - Replace hardcoded `rushDeliveryCharge: 50.0` in `cart_page.dart:693` with `billSummaryData?.rushDeliveryCharges?.toDouble()`.
   - Replace hardcoded `'+₹...'` in `delivery_type_widget.dart:194` with `'+${AppHelpers.currency}${extraCharge.toStringAsFixed(0)}'`.
   - If `rushDeliveryCharge == null || rushDeliveryCharge <= 0`, hide the `+₹50` badge or display `FREE` instead of showing a misleading fee.
4. **Optional (`CartService.php:1182-1188`):**  
   Confirm whether `rush_delivery_charges = 0` should be allowed (free rush delivery) or if `isRushDeliveryAvailable()` should require `(float)$zone['rush_delivery_charges'] >= 0`.

---

## 17. Exact Files to Modify (When Approved)

1. `D:\dokaan updated\admin\app\Services\CartService.php` (expose `rush_delivery_charges` in `getPaymentSummary()` and `createDefaultPaymentSummary()`)
2. `D:\dokaan updated\admin\app\Http\Resources\User\PaymentSummaryResource.php` (include `rush_delivery_charges`)
3. `D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0\lib\screens\cart_page\model\get_cart_model.dart` (add `rushDeliveryCharges` field)
4. `D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0\lib\screens\cart_page\view\cart_page.dart` (remove hardcoded `50.0` on line `693`)
5. `D:\dokaan updated\customer app\hyperLocal-multivendor-eCommerce-customer-app-v1.2.0\customer-app-v1.2.0\lib\screens\cart_page\widgets\delivery_type_widget.dart` (use `AppHelpers.currency` on line `194`)
6. Admin Panel Delivery Zone `1` (`Bhubaneswar`) setting — set `rush_delivery_charges` to intended value (e.g., `50`).

---

## 18. Verification & Regression Test Plan

1. **Zone charge = `0`:** Verify Customer App does NOT display `+₹50`, shows `FREE` consistently, and `Grand total` equals `items_total`.
2. **Zone charge = `50`:** Verify Customer App displays `+₹50` on Rush selector, switching Regular → Rush changes `Delivery charge` from `FREE` to `₹50.00`, `Grand total` becomes `₹410.00`, and created order persists `is_rush_order = 1`, `delivery_charge = 50.00`, `total_payable = 410.00`.
3. **Free delivery threshold:** Verify when `items_total >= free_delivery_amount` (> 0), Regular Delivery is `FREE` while Rush Delivery still charges `rush_delivery_charges`.
4. **Multi-seller cart:** Verify `rush_delivery_charges` is charged once per order while `per_store_drop_off_fee` scales per store.
5. **Switching Rush → Regular:** Verify delivery charge and Grand Total immediately revert without stale state.

---

## 19. Blocked Live Runtime Checks

- As of `2026-12-24`, `curl.exe -s -m 5 http://localhost:8090/api/settings` timed out (`HTTP 000 TIME=5.008722s`) because Docker Desktop / WSL2 is still unresponsive.
- Zone `1` values above are cited directly from `D:\dokaan updated\dokaan (9).sql`. Once Docker Desktop is restarted, run a read-only `SELECT id, name, rush_delivery_enabled, rush_delivery_charges, regular_delivery_charges, free_delivery_amount, distance_based_delivery_charges, per_store_drop_off_fee, handling_charges FROM delivery_zones;` to confirm the live local Docker DB matches the dump.

---

## 20. Final Verdict

**CONFIRMED — DUAL ROOT CAUSE (UI HARDCODE + ZERO ZONE CHARGE)**

- The Customer App **correctly displays** the backend `payable_amount` (`₹360.00`).
- The Customer App **incorrectly hardcodes** `rushDeliveryCharge: 50.0` (`cart_page.dart:693`), creating the misleading `+₹50` label.
- The Delivery Zone `1` (`Bhubaneswar`) configuration in `dokaan (9).sql` sets `rush_delivery_enabled = 1` with **`rush_delivery_charges = 0`**, causing the backend to charge `₹0` for Rush Delivery.
