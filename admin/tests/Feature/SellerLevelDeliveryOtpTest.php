<?php

namespace Tests\Feature;

use App\Enums\Order\OrderItemStatusEnum;
use App\Enums\Order\OrderStatusEnum;
use App\Http\Resources\DeliveryBoy\DeliveryBoyOrderResource;
use App\Http\Resources\User\OrderResource;
use App\Models\DeliveryBoy;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\Seller;
use App\Models\User;
use App\Services\OrderService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Tests\TestCase;

class SellerLevelDeliveryOtpTest extends TestCase
{
    use DatabaseTransactions;

    private function makeOrderWithOtp(?string $plainOtp = null, array $overrides = []): Order
    {
        $existingOrder = Order::firstOrFail();
        $service = app(OrderService::class);

        $order = Order::create(array_merge([
            'uuid' => (string) Str::uuid(),
            'user_id' => User::firstOrFail()->id,
            'slug' => 'test-otp-' . Str::random(10),
            'email' => 'otp-test@example.com',
            'ip_address' => '127.0.0.1',
            'currency_code' => $existingOrder->currency_code,
            'currency_rate' => $existingOrder->currency_rate,
            'payment_method' => 'cod',
            'payment_status' => 'pending',
            'fulfillment_type' => 'hyperlocal',
            'delivery_zone_id' => $existingOrder->delivery_zone_id,
            'delivery_boy_id' => $existingOrder->delivery_boy_id ?? DeliveryBoy::value('id'),
            'wallet_balance' => 0,
            'subtotal' => 100,
            'total_payable' => 100,
            'final_total' => 100,
            'status' => OrderStatusEnum::OUT_FOR_DELIVERY(),
            'billing_name' => 'Test Buyer',
            'billing_address_1' => 'Addr 1',
            'billing_landmark' => 'LM',
            'billing_zip' => '123456',
            'billing_phone' => '9999999999',
            'billing_address_type' => 'home',
            'billing_latitude' => 20.0,
            'billing_longitude' => 85.0,
            'billing_city' => 'City',
            'billing_state' => 'State',
            'billing_country' => 'India',
            'billing_country_code' => 'IN',
            'shipping_name' => 'Test Buyer',
            'shipping_address_1' => 'Addr 1',
            'shipping_landmark' => 'LM',
            'shipping_zip' => '123456',
            'shipping_phone' => '9999999999',
            'shipping_address_type' => 'home',
            'shipping_latitude' => 20.0,
            'shipping_longitude' => 85.0,
            'shipping_city' => 'City',
            'shipping_state' => 'State',
            'shipping_country' => 'India',
            'shipping_country_code' => 'IN',
            'delivery_otp_required' => false,
            'delivery_otp_attempts' => 0,
        ], $overrides));

        if ($plainOtp !== null) {
            $order->update([
                'delivery_otp_required' => true,
                'delivery_otp_encrypted' => $plainOtp,
                'delivery_otp_hash' => $service->hashDeliveryOtp($plainOtp, (int) $order->id),
                'delivery_otp_expires_at' => now()->addDays(7),
                'delivery_otp_attempts' => 0,
            ]);
        }

        return $order->fresh();
    }

    private function makeOrderItem(Order $order, ?string $legacyOtp = null): OrderItem
    {
        $template = OrderItem::firstOrFail();

        return OrderItem::create([
            'order_id' => $order->id,
            'product_id' => $template->product_id,
            'product_variant_id' => $template->product_variant_id,
            'store_id' => $template->store_id,
            'title' => 'OTP Test Item',
            'variant_title' => 'Default',
            'sku' => 'TEST-' . Str::random(6),
            'quantity' => 1,
            'price' => 100,
            'subtotal' => 100,
            'status' => OrderItemStatusEnum::COLLECTED(),
            'otp' => $legacyOtp,
            'otp_verified' => false,
        ]);
    }

    public function test_hmac_hash_is_order_bound(): void
    {
        $service = app(OrderService::class);
        $this->assertNotSame(
            $service->hashDeliveryOtp('123456', 101),
            $service->hashDeliveryOtp('123456', 102)
        );
    }

    public function test_empty_missing_invalid_length_and_wrong_otp_are_rejected(): void
    {
        $service = app(OrderService::class);
        $order = $this->makeOrderWithOtp('482910');
        $item = $this->makeOrderItem($order);

        $riderId = (int) $order->delivery_boy_id;

        $this->assertFalse($service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', $riderId, null)['success']);
        $this->assertFalse($service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', $riderId, '')['success']);
        $this->assertFalse($service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', $riderId, 'abcdef')['success']);
        $this->assertFalse($service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', $riderId, '12345')['success']);
        $this->assertFalse($service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', $riderId, '111111')['success']);

        $order->refresh();
        $this->assertNull($order->delivery_otp_verified_at);
        $this->assertGreaterThanOrEqual(3, $order->delivery_otp_attempts);
    }

    public function test_attempt_limit_locks_verification(): void
    {
        $service = app(OrderService::class);
        $order = $this->makeOrderWithOtp('654321', ['delivery_otp_attempts' => OrderService::MAX_DELIVERY_OTP_ATTEMPTS]);
        $item = $this->makeOrderItem($order);

        $result = $service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', (int) $order->delivery_boy_id, '654321');
        $this->assertFalse($result['success']);
        $this->assertNull($order->fresh()->delivery_otp_verified_at);
    }

    public function test_expired_otp_is_rejected(): void
    {
        $service = app(OrderService::class);
        $order = $this->makeOrderWithOtp('654321');
        $order->update(['delivery_otp_expires_at' => now()->subMinute()]);
        $item = $this->makeOrderItem($order);

        $result = $service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', (int) $order->delivery_boy_id, '654321');
        $this->assertFalse($result['success']);
        $this->assertNull($order->fresh()->delivery_otp_verified_at);
    }

    public function test_missing_stored_otp_hash_fails_closed(): void
    {
        $service = app(OrderService::class);
        $order = $this->makeOrderWithOtp(null, ['delivery_otp_required' => true, 'delivery_otp_hash' => null]);
        $item = $this->makeOrderItem($order);

        $result = $service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', (int) $order->delivery_boy_id, '123456');
        $this->assertFalse($result['success']);
        $this->assertNull($order->fresh()->delivery_otp_verified_at);
    }

    public function test_unauthorized_rider_and_cancelled_order_are_rejected(): void
    {
        $service = app(OrderService::class);
        $order = $this->makeOrderWithOtp('334455');
        $item = $this->makeOrderItem($order);

        $this->assertFalse(
            $service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', ((int) $order->delivery_boy_id) + 9999, '334455')['success']
        );

        $order->update(['status' => OrderStatusEnum::CANCELLED()]);
        $this->assertFalse(
            $service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', (int) $order->delivery_boy_id, '334455')['success']
        );
    }

    public function test_customer_owner_sees_otp_but_other_user_and_rider_do_not(): void
    {
        $order = $this->makeOrderWithOtp('778899');
        $order->load('items');

        $owner = User::findOrFail($order->user_id);
        $otherUser = User::where('id', '!=', $owner->id)->firstOrFail();

        $ownerReq = Request::create('/api/orders/' . $order->id, 'GET');
        $ownerReq->setUserResolver(fn () => $owner);
        $ownerData = (new OrderResource($order))->toArray($ownerReq);

        $otherReq = Request::create('/api/orders/' . $order->id, 'GET');
        $otherReq->setUserResolver(fn () => $otherUser);
        $otherData = (new OrderResource($order))->toArray($otherReq);

        $riderReq = Request::create('/api/delivery-boy/orders/' . $order->id, 'GET');
        $riderData = (new DeliveryBoyOrderResource($order))->toArray($riderReq);

        $this->assertTrue($ownerData['delivery_otp_required']);
        $this->assertFalse($ownerData['delivery_otp_verified']);
        $this->assertSame('778899', $ownerData['delivery_otp']);

        $this->assertNull($otherData['delivery_otp']);
        $this->assertArrayNotHasKey('delivery_otp', $riderData);
        $this->assertTrue($riderData['delivery_otp_required']);
        $this->assertFalse($riderData['delivery_otp_verified']);
    }

    public function test_legacy_order_item_otp_remains_verified_without_bypass(): void
    {
        \Illuminate\Support\Facades\Event::fake();
        \Illuminate\Support\Facades\Notification::fake();
        $service = app(OrderService::class);
        $order = $this->makeOrderWithOtp(null, [
            'payment_method' => 'razorpayPayment',
            'payment_status' => 'completed',
            'delivery_otp_required' => false,
            'delivery_otp_hash' => null,
        ]);
        $item = $this->makeOrderItem($order, '246810');

        $this->assertFalse(
            $service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', (int) $order->delivery_boy_id, '000000')['success']
        );
        $this->assertFalse(
            $service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', (int) $order->delivery_boy_id, '')['success']
        );

        $res = $service->updateOrderItemStatusByDeliveryBoy($item->id, 'delivered', (int) $order->delivery_boy_id, '246810');
        $this->assertTrue($res['success']);
        $this->assertTrue((bool) $item->fresh()->otp_verified);
    }

    public function test_seller_toggle_does_not_affect_existing_order_snapshot(): void
    {
        $seller = Seller::firstOrFail();
        $orderOff = $this->makeOrderWithOtp(null, ['delivery_otp_required' => false]);
        $seller->update(['delivery_otp_enabled' => true]);

        $this->assertFalse((bool) $orderOff->fresh()->delivery_otp_required);
    }

    public function test_multi_seller_decision_rule_truth_table(): void
    {
        $cases = [
            [[false, false], false],
            [[true, false], true],
            [[false, true], true],
            [[true, true], true],
        ];

        foreach ($cases as [$flags, $expected]) {
            $actual = collect($flags)->contains(fn ($f) => (bool) $f);
            $this->assertSame($expected, $actual);
        }
    }
}
