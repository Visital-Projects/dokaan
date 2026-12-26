<?php

namespace Tests\Feature;

use App\Broadcasting\FirebaseChannel;
use App\Events\Order\OrderPlaced;
use App\Listeners\Order\NewOrderNotification as NewOrderNotificationListener;
use App\Models\Order;
use App\Models\User;
use App\Notifications\NewOrderNotification;
use App\Services\FirebaseService;
use Mockery;
use Tests\TestCase;

class SellerNewOrderSerializationTest extends TestCase
{
    public function test_seller_payload_survives_event_and_notification_serialization(): void
    {
        $order = Order::with(['items', 'sellerOrders'])->firstOrFail();
        $sellerUser = User::findOrFail(2);

        $event = new OrderPlaced($order);
        $listener = new NewOrderNotificationListener();
        $payload = $listener->firebaseNotification(
            event: $event,
            sendTo: 'seller',
            sellerOrderId: 999,
            storeId: 2,
            storeName: 'THE LITTLE MART'
        );
        $event->firebaseNotification = $payload;

        $notification = new NewOrderNotification($event, $payload);

        // Simulate ShouldQueue serialization/deserialization
        $unserialized = unserialize(serialize($notification));
        $result = $unserialized->toFirebase($sellerUser);

        $this->assertTrue($result['data_only'] ?? false);
        $this->assertSame('seller_new_order', $result['data']['type'] ?? null);
        $this->assertSame((string)$order->id, $result['data']['order_id'] ?? null);
        $this->assertSame('seller_new_order_ringtone_channel', $result['data']['channel_id'] ?? null);
        $this->assertSame('new_order_audio', $result['data']['sound'] ?? null);
        $this->assertSame('60', $result['data']['max_ring_seconds'] ?? null);
        $this->assertSame('high', $result['android']['priority'] ?? null);
    }

    public function test_firebase_channel_calls_send_data_only_message_for_serialized_seller_notification(): void
    {
        $order = Order::with(['items', 'sellerOrders'])->firstOrFail();
        $sellerUser = User::findOrFail(2);

        $event = new OrderPlaced($order);
        $listener = new NewOrderNotificationListener();
        $payload = $listener->firebaseNotification(
            event: $event,
            sendTo: 'seller',
            sellerOrderId: 999,
            storeId: 2,
            storeName: 'THE LITTLE MART'
        );

        $unserialized = unserialize(serialize(new NewOrderNotification($event, $payload)));

        $mockFirebase = Mockery::mock(FirebaseService::class);
        $mockFirebase->shouldReceive('sendDataOnlyMessage')
            ->once()
            ->withArgs(function (array $tokens, array $data) use ($order) {
                return ($data['type'] ?? null) === 'seller_new_order'
                    && ($data['order_id'] ?? null) === (string)$order->id
                    && ($data['channel_id'] ?? null) === 'seller_new_order_ringtone_channel'
                    && ($data['sound'] ?? null) === 'new_order_audio'
                    && ($data['max_ring_seconds'] ?? null) === '60';
            })
            ->andReturn(['success' => 1, 'failure' => 0, 'blocked' => 0]);
        $mockFirebase->shouldNotReceive('sendBulkNotification');

        $channel = new FirebaseChannel($mockFirebase);
        $res = $channel->send($sellerUser, $unserialized);

        $this->assertSame(1, $res['success']);
    }

    public function test_seller_fallback_without_explicit_payload_still_sends_data_only(): void
    {
        $order = Order::with(['items', 'sellerOrders'])->firstOrFail();
        $sellerUser = User::findOrFail(2);

        $event = new OrderPlaced($order);
        $unserialized = unserialize(serialize(new NewOrderNotification($event, null)));
        $result = $unserialized->toFirebase($sellerUser);

        $this->assertTrue($result['data_only'] ?? false);
        $this->assertSame('seller_new_order', $result['data']['type'] ?? null);
        $this->assertSame('seller_new_order_ringtone_channel', $result['data']['channel_id'] ?? null);
    }

    public function test_customer_notification_remains_standard_non_data_only(): void
    {
        $order = Order::with(['items', 'sellerOrders'])->firstOrFail();
        $customer = User::findOrFail(5);

        $event = new OrderPlaced($order);
        $listener = new NewOrderNotificationListener();
        $payload = $listener->firebaseNotification(event: $event, sendTo: 'customer');

        $unserialized = unserialize(serialize(new NewOrderNotification($event, $payload)));
        $result = $unserialized->toFirebase($customer);

        $this->assertEmpty($result['data_only'] ?? false);
        $this->assertSame('Order Placed Successfully 🎉', $result['title'] ?? null);
    }
}
