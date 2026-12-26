<?php

namespace Tests\Feature;

use App\Http\Requests\DeliveryZone\UpdateDeliveryZoneRequest;
use App\Http\Resources\User\PaymentSummaryResource;
use App\Models\Cart;
use App\Models\CartItem;
use App\Models\DeliveryZone;
use App\Models\Order;
use App\Models\Product;
use App\Models\ProductVariant;
use App\Models\Store;
use App\Models\StoreProductVariant;
use App\Models\User;
use App\Services\CartService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Validator;
use Tests\TestCase;

class RushDeliveryPricingTest extends TestCase
{
    use DatabaseTransactions;

    private function getSampleCartAndZone(): array
    {
        $zone = DeliveryZone::where('status', 'active')->firstOrFail();
        $user = User::firstOrFail();
        $spv = StoreProductVariant::where('price', '>', 0)->firstOrFail();
        $store = Store::findOrFail($spv->store_id);

        $cart = Cart::firstOrCreate(
            ['user_id' => $user->id],
            ['uuid' => (string)\Illuminate\Support\Str::uuid()]
        );
        $cart->items()->delete();

        $variant = ProductVariant::findOrFail($spv->product_variant_id);
        $product = Product::findOrFail($variant->product_id);

        CartItem::create([
            'cart_id' => $cart->id,
            'product_id' => $product->id,
            'product_variant_id' => $variant->id,
            'store_id' => $store->id,
            'quantity' => 1,
        ]);

        $cart->load(['items.product', 'items.variant.storeProductVariants', 'items.store', 'user']);

        $unitPrice = (float)($spv->special_price > 0 ? $spv->special_price : $spv->price);

        return [$zone, $cart, $unitPrice];
    }

    public function test_regular_delivery_exposes_configured_rush_charge_without_applying_it(): void
    {
        [$zone, $cart, $unitPrice] = $this->getSampleCartAndZone();

        $zone->update([
            'rush_delivery_enabled' => true,
            'rush_delivery_time_per_km' => 40,
            'rush_delivery_charges' => 50,
            'regular_delivery_charges' => 20,
            'free_delivery_amount' => 0,
            'distance_based_delivery_charges' => 0,
            'per_store_drop_off_fee' => 0,
            'handling_charges' => 0,
        ]);

        $summary = app(CartService::class)->getPaymentSummary(
            cart: $cart,
            latitude: (float)$zone->center_latitude,
            longitude: (float)$zone->center_longitude,
            isRushDelivery: false,
        );

        $this->assertFalse($summary['is_rush_delivery']);
        $this->assertTrue($summary['is_rush_delivery_available']);
        $this->assertEquals(50.0, $summary['rush_delivery_charges']);
        $this->assertEquals(0.0, $summary['applied_rush_delivery_charges']);
        $this->assertEquals(0.0, $summary['base_delivery_charges']);
        $this->assertEquals(0.0, $summary['total_delivery_charges']);
        $this->assertEquals($unitPrice, $summary['payable_amount']);

        $resource = (new PaymentSummaryResource($summary))->toArray(Request::create('/'));
        $this->assertEquals(50.0, $resource['rush_delivery_charges']);
        $this->assertEquals(0.0, $resource['applied_rush_delivery_charges']);
        $this->assertEquals(0.0, $resource['base_delivery_charges']);
    }

    public function test_rush_delivery_adds_configured_surcharge_even_when_regular_delivery_is_free(): void
    {
        [$zone, $cart, $unitPrice] = $this->getSampleCartAndZone();

        $zone->update([
            'rush_delivery_enabled' => true,
            'rush_delivery_time_per_km' => 40,
            'rush_delivery_charges' => 50,
            'regular_delivery_charges' => 20,
            'free_delivery_amount' => 0,
            'distance_based_delivery_charges' => 0,
            'per_store_drop_off_fee' => 0,
            'handling_charges' => 0,
        ]);

        $summary = app(CartService::class)->getPaymentSummary(
            cart: $cart,
            latitude: (float)$zone->center_latitude,
            longitude: (float)$zone->center_longitude,
            isRushDelivery: true,
        );

        $this->assertTrue($summary['is_rush_delivery']);
        $this->assertEquals(50.0, $summary['rush_delivery_charges']);
        $this->assertEquals(50.0, $summary['applied_rush_delivery_charges']);
        $this->assertEquals(0.0, $summary['base_delivery_charges']);
        $this->assertEquals(50.0, $summary['total_delivery_charges']);
        $this->assertEquals($unitPrice + 50.0, $summary['payable_amount']);
    }

    public function test_rush_delivery_adds_on_top_of_base_delivery_charge(): void
    {
        [$zone, $cart, $unitPrice] = $this->getSampleCartAndZone();

        $zone->update([
            'rush_delivery_enabled' => true,
            'rush_delivery_time_per_km' => 40,
            'rush_delivery_charges' => 50,
            'regular_delivery_charges' => 30,
            'free_delivery_amount' => (int)ceil($unitPrice + 1000),
            'distance_based_delivery_charges' => 0,
            'per_store_drop_off_fee' => 0,
            'handling_charges' => 0,
        ]);

        $summary = app(CartService::class)->getPaymentSummary(
            cart: $cart,
            latitude: (float)$zone->center_latitude,
            longitude: (float)$zone->center_longitude,
            isRushDelivery: true,
        );

        $this->assertEquals(30.0, $summary['base_delivery_charges']);
        $this->assertEquals(50.0, $summary['applied_rush_delivery_charges']);
        $this->assertEquals(80.0, $summary['total_delivery_charges']);
        $this->assertEquals($unitPrice + 80.0, $summary['payable_amount']);
    }

    public function test_rush_delivery_zero_charge_is_valid_and_free(): void
    {
        [$zone, $cart, $unitPrice] = $this->getSampleCartAndZone();

        $zone->update([
            'rush_delivery_enabled' => true,
            'rush_delivery_time_per_km' => 40,
            'rush_delivery_charges' => 0,
            'free_delivery_amount' => 0,
            'distance_based_delivery_charges' => 0,
            'per_store_drop_off_fee' => 0,
            'handling_charges' => 0,
        ]);

        $summary = app(CartService::class)->getPaymentSummary(
            cart: $cart,
            latitude: (float)$zone->center_latitude,
            longitude: (float)$zone->center_longitude,
            isRushDelivery: true,
        );

        $this->assertTrue($summary['is_rush_delivery']);
        $this->assertTrue($summary['is_rush_delivery_available']);
        $this->assertEquals(0.0, $summary['rush_delivery_charges']);
        $this->assertEquals(0.0, $summary['applied_rush_delivery_charges']);
        $this->assertEquals($unitPrice, $summary['payable_amount']);
    }

    public function test_disabled_rush_delivery_is_not_selectable_or_charged(): void
    {
        [$zone, $cart, $unitPrice] = $this->getSampleCartAndZone();

        $zone->update([
            'rush_delivery_enabled' => false,
            'rush_delivery_charges' => 50,
            'free_delivery_amount' => 0,
            'distance_based_delivery_charges' => 0,
            'per_store_drop_off_fee' => 0,
            'handling_charges' => 0,
        ]);

        $summary = app(CartService::class)->getPaymentSummary(
            cart: $cart,
            latitude: (float)$zone->center_latitude,
            longitude: (float)$zone->center_longitude,
            isRushDelivery: true,
        );

        $this->assertFalse($summary['is_rush_delivery']);
        $this->assertFalse($summary['is_rush_delivery_available']);
        $this->assertEquals(0.0, $summary['rush_delivery_charges']);
        $this->assertEquals(0.0, $summary['applied_rush_delivery_charges']);
        $this->assertEquals($unitPrice, $summary['payable_amount']);
    }

    public function test_dynamic_admin_price_change_reflected_immediately(): void
    {
        [$zone, $cart, $unitPrice] = $this->getSampleCartAndZone();

        $zone->update([
            'rush_delivery_enabled' => true,
            'rush_delivery_time_per_km' => 40,
            'rush_delivery_charges' => 100,
            'free_delivery_amount' => 0,
            'distance_based_delivery_charges' => 0,
            'per_store_drop_off_fee' => 0,
            'handling_charges' => 0,
        ]);

        $summary = app(CartService::class)->getPaymentSummary(
            cart: $cart,
            latitude: (float)$zone->center_latitude,
            longitude: (float)$zone->center_longitude,
            isRushDelivery: true,
        );

        $this->assertEquals(100.0, $summary['rush_delivery_charges']);
        $this->assertEquals(100.0, $summary['applied_rush_delivery_charges']);
        $this->assertEquals($unitPrice + 100.0, $summary['payable_amount']);
    }

    public function test_update_delivery_zone_validation_rejects_negative_rush_charge(): void
    {
        $request = new UpdateDeliveryZoneRequest();
        $rules = $request->rules();

        $validator = Validator::make([
            'name' => 'Test Zone',
            'center_latitude' => 20.24,
            'center_longitude' => 85.72,
            'radius_km' => 5,
            'delivery_time_per_km' => 5,
            'buffer_time' => 0,
            'rush_delivery_enabled' => true,
            'rush_delivery_time_per_km' => 40,
            'rush_delivery_charges' => -10,
            'regular_delivery_charges' => 20,
        ], $rules);

        $this->assertTrue($validator->fails());
        $this->assertArrayHasKey('rush_delivery_charges', $validator->errors()->toArray());
    }

    public function test_historical_order_totals_remain_unchanged_after_zone_price_change(): void
    {
        $order = Order::firstOrFail();
        $originalTotal = (float)$order->total_payable;
        $originalDelivery = (float)$order->delivery_charge;

        $zone = DeliveryZone::where('status', 'active')->firstOrFail();
        $zone->update(['rush_delivery_charges' => 999]);

        $order->refresh();
        $this->assertEquals($originalTotal, (float)$order->total_payable);
        $this->assertEquals($originalDelivery, (float)$order->delivery_charge);
    }
}
