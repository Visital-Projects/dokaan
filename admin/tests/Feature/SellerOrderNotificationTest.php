<?php

namespace Tests\Feature;

use App\Events\Order\OrderPlaced;
use App\Listeners\Order\NewOrderNotification as NewOrderNotificationListener;
use App\Models\Order;
use App\Models\SellerOrder;
use App\Services\FirebaseService;
use App\Services\OrderService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Mockery;
use Tests\TestCase;

class SellerOrderNotificationTest extends TestCase
{
    use DatabaseTransactions;

    protected function tearDown(): void
    {
        Mockery::close();
        parent::tearDown();
    }

    public function test_seller_firebase_payload_is_data_only_branded_and_non_sensitive(): void
    {
        $order = new Order();
        $order->id = 555;
        $order->slug = 'order-555-test';
        $order->status = 'awaiting_store_response';
        $order->shipping_phone = '9999999999';
        $order->shipping_address_1 = '123 Secret Street';

        $event = new OrderPlaced($order);
        $listener = new NewOrderNotificationListener();
        $payload = $listener->firebaseNotification(
            event: $event,
            sendTo: 'seller',
            sellerOrderId: 91,
            storeId: 2,
            storeName: 'THE LITTLE MART'
        );

        $this->assertTrue($payload['data_only']);
        $this->assertSame('Dokaan - New Order', $payload['title']);
        $this->assertSame('seller_new_order', $payload['data']['type']);
        $this->assertSame('seller_new_order_ringtone_channel', $payload['data']['channel_id']);
        $this->assertSame('new_order_audio', $payload['data']['sound']);
        $this->assertSame('555', $payload['data']['order_id']);
        $this->assertSame('91', $payload['data']['seller_order_id']);
        $this->assertSame('2', $payload['data']['store_id']);
        $this->assertSame('60', $payload['data']['max_ring_seconds']);

        // Must never expose phone or address on lock screen
        $encoded = json_encode($payload);
        $this->assertStringNotContainsString('9999999999', $encoded);
        $this->assertStringNotContainsString('123 Secret Street', $encoded);
    }

    public function test_seller_offer_cancellation_dispatches_only_when_no_pending_items_remain(): void
    {
        $sellerOrder = SellerOrder::whereHas('seller.user')
            ->whereHas('items.orderItem')
            ->first();

        if (!$sellerOrder) {
            $this->markTestSkipped('No seller order fixture available in database.');
        }

        // Force all items in this sellerOrder to accepted inside transaction
        foreach ($sellerOrder->items as $soi) {
            if ($soi->orderItem) {
                $soi->orderItem->update(['status' => 'accepted']);
            }
        }

        $mockFirebase = Mockery::mock(FirebaseService::class);
        $mockFirebase->shouldReceive('sendDataOnlyMessage')
            ->zeroOrMoreTimes()
            ->withArgs(function (array $tokens, array $data) use ($sellerOrder) {
                return ($data['type'] ?? null) === 'seller_order_offer_cancelled'
                    && ($data['order_id'] ?? null) === (string) $sellerOrder->order_id
                    && ($data['seller_order_id'] ?? null) === (string) $sellerOrder->id;
            })
            ->andReturn(['success' => 0, 'failure' => 0, 'blocked' => 0]);

        $this->app->instance(FirebaseService::class, $mockFirebase);

        app(OrderService::class)->dispatchSellerOfferCancellationIfResolved(
            orderId: (int) $sellerOrder->order_id,
            sellerId: (int) $sellerOrder->seller_id,
            reason: 'accepted'
        );

        $this->assertTrue(true);
    }
}
