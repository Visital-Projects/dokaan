<?php

namespace Tests\Feature;

use App\Enums\DeliveryBoy\DeliveryBoyAssignmentStatusEnum;
use App\Enums\Order\OrderItemStatusEnum;
use App\Enums\Order\OrderStatusEnum;
use App\Models\DeliveryBoyAssignment;
use App\Models\DeliveryBoyCashTransaction;
use App\Models\Order;
use App\Services\OrderService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Str;
use Tests\TestCase;

class OrderLevelDeliveryTest extends TestCase
{
    use DatabaseTransactions;

    protected function setUp(): void
    {
        parent::setUp();
        putenv('FIREBASE_PUSH_ENABLED=false');
        $_ENV['FIREBASE_PUSH_ENABLED'] = 'false';
        $_SERVER['FIREBASE_PUSH_ENABLED'] = 'false';
        putenv('FIREBASE_LOCAL_ALLOWLIST_ONLY=true');
        $_ENV['FIREBASE_LOCAL_ALLOWLIST_ONLY'] = 'true';
        $_SERVER['FIREBASE_LOCAL_ALLOWLIST_ONLY'] = 'true';
        putenv('FIREBASE_TEST_DEVICE_TOKENS=');
        $_ENV['FIREBASE_TEST_DEVICE_TOKENS'] = '';
        $_SERVER['FIREBASE_TEST_DEVICE_TOKENS'] = '';
    }

    private function createOrderWithItems(
        bool $otpRequired,
        string $plainOtp = '482913',
        string $orderStatus = 'assigned',
        int $deliveryBoyId = 8,
        bool $includeCancelledItem = false,
        bool $expired = false,
        int $attempts = 0,
        string $paymentMethod = 'cod'
    ): Order {
        $template = Order::where('delivery_zone_id', 1)
            ->whereHas('user')
            ->whereHas('items.store.seller')
            ->firstOrFail();

        $order = $template->replicate(['uuid', 'slug', 'delivery_boy_id', 'delivery_otp_verified_at']);
        $order->uuid = (string) Str::uuid();
        $order->slug = 'test-order-deliver-' . uniqid();
        $order->delivery_boy_id = $deliveryBoyId;
        $order->status = $orderStatus;
        $order->payment_method = $paymentMethod;
        $order->payment_status = $paymentMethod === 'cod' ? 'pending' : 'completed';
        $order->delivery_otp_required = $otpRequired;
        $order->delivery_otp_attempts = $attempts;
        $order->delivery_otp_verified_at = null;
        $order->delivery_otp_expires_at = $expired ? now()->subHour() : now()->addDays(7);
        $order->save();

        if ($otpRequired) {
            $service = app(OrderService::class);
            $order->delivery_otp_hash = $service->hashDeliveryOtp($plainOtp, (int) $order->id);
            $order->save();
        } else {
            $order->delivery_otp_hash = null;
            $order->save();
        }

        $origItem = $template->items()->firstOrFail();
        for ($i = 0; $i < 2; $i++) {
            $item = $origItem->replicate();
            $item->order_id = $order->id;
            $item->status = OrderItemStatusEnum::COLLECTED();
            $item->otp = null;
            $item->otp_verified = false;
            $item->save();
        }

        if ($includeCancelledItem) {
            $cancelled = $origItem->replicate();
            $cancelled->order_id = $order->id;
            $cancelled->status = OrderItemStatusEnum::CANCELLED();
            $cancelled->otp = null;
            $cancelled->otp_verified = false;
            $cancelled->save();
        }

        DeliveryBoyAssignment::create([
            'order_id' => $order->id,
            'delivery_boy_id' => $deliveryBoyId,
            'assignment_type' => 'delivery',
            'assigned_at' => now(),
            'status' => DeliveryBoyAssignmentStatusEnum::ASSIGNED(),
            'total_earnings' => 25.00,
        ]);

        return $order->fresh(['items']);
    }

    public function test_correct_otp_delivers_all_eligible_items_and_is_idempotent(): void
    {
        Event::fake();
        $order = $this->createOrderWithItems(otpRequired: true, plainOtp: '482913', includeCancelledItem: true);
        $service = app(OrderService::class);

        $res = $service->deliverOrderByDeliveryBoy((int) $order->id, 8, '482913');
        $this->assertTrue($res['success']);
        $this->assertSame(200, $res['status']);
        $this->assertCount(2, $res['data']['delivered_item_ids']);

        $order->refresh();
        $this->assertSame(OrderStatusEnum::DELIVERED(), $order->status);
        $this->assertSame('completed', $order->payment_status);
        $this->assertNotNull($order->delivery_otp_verified_at);

        // Cancelled item preserved!
        $cancelled = $order->items()->where('status', 'cancelled')->count();
        $delivered = $order->items()->where('status', 'delivered')->count();
        $this->assertSame(1, $cancelled);
        $this->assertSame(2, $delivered);

        // Exactly 1 COD cash transaction
        $this->assertSame(
            1,
            DeliveryBoyCashTransaction::where('order_id', $order->id)->where('transaction_type', 'collected')->count()
        );

        // Repeat call is idempotent (no duplicate cash tx)
        $repeat = $service->deliverOrderByDeliveryBoy((int) $order->id, 8, '482913');
        $this->assertTrue($repeat['success']);
        $this->assertTrue($repeat['data']['idempotent'] ?? false);
        $this->assertSame(
            1,
            DeliveryBoyCashTransaction::where('order_id', $order->id)->where('transaction_type', 'collected')->count()
        );
    }

    public function test_missing_incorrect_expired_and_locked_otp_block_delivery(): void
    {
        $service = app(OrderService::class);

        // Missing OTP
        $o1 = $this->createOrderWithItems(otpRequired: true, plainOtp: '123456');
        $r1 = $service->deliverOrderByDeliveryBoy((int) $o1->id, 8, null);
        $this->assertFalse($r1['success']);
        $this->assertSame('OTP_REQUIRED', $r1['data']['code']);
        $this->assertSame(0, $o1->fresh()->delivery_otp_attempts);

        // Incorrect OTP increments attempt count
        $r2 = $service->deliverOrderByDeliveryBoy((int) $o1->id, 8, '999999');
        $this->assertFalse($r2['success']);
        $this->assertSame('INVALID_OTP', $r2['data']['code']);
        $this->assertSame(1, $o1->fresh()->delivery_otp_attempts);
        $this->assertSame(4, $r2['data']['attempts_remaining']);
        $this->assertSame('assigned', $o1->fresh()->status);

        // Expired OTP
        $oExp = $this->createOrderWithItems(otpRequired: true, plainOtp: '123456', expired: true);
        $rExp = $service->deliverOrderByDeliveryBoy((int) $oExp->id, 8, '123456');
        $this->assertFalse($rExp['success']);
        $this->assertSame('OTP_EXPIRED', $rExp['data']['code']);

        // Locked after 5 attempts
        $oLock = $this->createOrderWithItems(otpRequired: true, plainOtp: '123456', attempts: 5);
        $rLock = $service->deliverOrderByDeliveryBoy((int) $oLock->id, 8, '123456');
        $this->assertFalse($rLock['success']);
        $this->assertSame(429, $rLock['status']);
        $this->assertSame('OTP_LOCKED', $rLock['data']['code']);
    }

    public function test_otp_off_order_delivers_without_otp(): void
    {
        Event::fake();
        $order = $this->createOrderWithItems(otpRequired: false);
        $service = app(OrderService::class);

        $res = $service->deliverOrderByDeliveryBoy((int) $order->id, 8, null);
        $this->assertTrue($res['success']);
        $this->assertSame(OrderStatusEnum::DELIVERED(), $order->fresh()->status);
        $this->assertSame(2, $order->items()->where('status', 'delivered')->count());
    }

    public function test_unauthorized_rider_and_invalid_status_rejected(): void
    {
        $service = app(OrderService::class);

        $order = $this->createOrderWithItems(otpRequired: false, deliveryBoyId: 8);
        $rUnauth = $service->deliverOrderByDeliveryBoy((int) $order->id, 5, null);
        $this->assertFalse($rUnauth['success']);
        $this->assertSame(403, $rUnauth['status']);
        $this->assertSame('UNAUTHORIZED_RIDER', $rUnauth['data']['code']);

        $oInvalid = $this->createOrderWithItems(otpRequired: false, orderStatus: 'awaiting_store_response');
        $rInvalid = $service->deliverOrderByDeliveryBoy((int) $oInvalid->id, 8, null);
        $this->assertFalse($rInvalid['success']);
        $this->assertSame(409, $rInvalid['status']);
        $this->assertSame('INVALID_DELIVERY_STATUS', $rInvalid['data']['code']);
    }
}
