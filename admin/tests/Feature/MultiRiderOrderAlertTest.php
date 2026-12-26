<?php

namespace Tests\Feature;

use App\Enums\Order\OrderStatusEnum;
use App\Http\Controllers\Api\DeliveryBoy\DeliveryBoyOrderApiController;
use App\Models\DeliveryBoy;
use App\Models\DeliveryBoyAssignment;
use App\Models\Order;
use App\Models\User;
use App\Models\UserFcmToken;
use App\Notifications\Delivery\OrderReadyForPickupNotification;
use App\Services\FirebaseService;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Notification;
use Mockery;
use Tests\TestCase;

class MultiRiderOrderAlertTest extends TestCase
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

    protected function tearDown(): void
    {
        Mockery::close();
        parent::tearDown();
    }

    private function createTestOrderFromExisting(): Order
    {
        $template = Order::where('delivery_zone_id', 1)->whereHas('user')->whereHas('items.store.seller')->firstOrFail();
        $order = $template->replicate(['uuid', 'slug', 'delivery_boy_id', 'delivery_otp_verified_at']);
        $order->uuid = (string) \Illuminate\Support\Str::uuid();
        $order->slug = 'test-multi-rider-' . uniqid();
        $order->delivery_boy_id = null;
        $order->status = OrderStatusEnum::AWAITING_STORE_RESPONSE();
        $order->save();

        $origItem = $template->items()->firstOrFail();
        $item = $origItem->replicate();
        $item->order_id = $order->id;
        $item->status = 'preparing';
        $item->save();

        return $order->fresh(['items.store.seller.user', 'sellerOrders']);
    }

    public function test_observer_notifies_only_active_verified_riders_in_zone_once_per_checkout(): void
    {
        Notification::fake();

        $order = $this->createTestOrderFromExisting();
        $order->update(['status' => OrderStatusEnum::READY_FOR_PICKUP()]);

        $eligibleRiders = DeliveryBoy::where('delivery_zone_id', $order->delivery_zone_id)
            ->where('status', 'active')
            ->where('verification_status', 'verified')
            ->with('user')
            ->get()
            ->filter(fn ($db) => $db->user !== null)
            ->unique('user_id');

        $this->assertGreaterThan(0, $eligibleRiders->count());

        foreach ($eligibleRiders as $rider) {
            Notification::assertSentToTimes(
                $rider->user,
                OrderReadyForPickupNotification::class,
                1
            );
        }

        // Inactive or unverified riders must never receive offers
        $ineligibleRiders = DeliveryBoy::where(function ($q) {
            $q->where('status', '!=', 'active')
                ->orWhere('verification_status', '!=', 'verified');
        })->with('user')->get();

        foreach ($ineligibleRiders as $rider) {
            if ($rider->user) {
                Notification::assertNotSentTo($rider->user, OrderReadyForPickupNotification::class);
            }
        }
    }

    public function test_notification_payload_uses_dokaan_branding_and_ringtone_channel(): void
    {
        $order = $this->createTestOrderFromExisting();
        $order->loadMissing('items.product', 'items.store');
        $user = User::find(69) ?? User::firstOrFail();

        $notif = new OrderReadyForPickupNotification($order);
        $payload = $notif->toFirebase($user);

        $this->assertSame('New Order Available!', $payload['title']);
        $this->assertStringContainsString('Order #' . $order->id, $payload['body']);
        $this->assertSame('new_order_ringtone_channel', $payload['android']['channel_id']);
        $this->assertSame('new_order_ringtone', $payload['android']['sound']);
        $this->assertSame('ic_notification', $payload['android']['icon']);
        $this->assertSame('order_' . $order->id, $payload['android']['tag']);
        $this->assertSame('60', $payload['data']['max_ring_seconds']);
    }

    public function test_atomic_first_accept_wins_idempotent_winner_and_rejects_loser(): void
    {
        $order = $this->createTestOrderFromExisting();
        $order->update(['status' => OrderStatusEnum::READY_FOR_PICKUP()]);

        $riders = DeliveryBoy::where('delivery_zone_id', $order->delivery_zone_id)
            ->where('status', 'active')
            ->where('verification_status', 'verified')
            ->whereNotNull('user_id')
            ->with('user')
            ->get()
            ->filter(fn ($r) => $r->user !== null)
            ->values();

        $this->assertGreaterThanOrEqual(2, $riders->count());
        $winner = $riders[0];
        $loser = $riders[1];

        // Ensure mock FirebaseService verifies cancellation dispatch after commit
        $mockFirebase = Mockery::mock(FirebaseService::class);
        $mockFirebase->shouldReceive('sendDataOnlyMessage')
            ->once()
            ->withArgs(function (array $tokens, array $data) use ($order, $winner) {
                return ($data['type'] ?? null) === 'order_offer_cancelled'
                    && ($data['order_id'] ?? null) === (string) $order->id
                    && ($data['reason'] ?? null) === 'accepted'
                    && ($data['accepted_by_rider_id'] ?? null) === (string) $winner->id;
            })
            ->andReturn(['success' => 0, 'failure' => 0, 'blocked' => 0]);

        $this->app->instance(FirebaseService::class, $mockFirebase);

        $controller = app(DeliveryBoyOrderApiController::class);

        // 1. Winner accepts
        $reqWinner = Request::create("/api/delivery-boy/orders/{$order->id}/accept", 'POST');
        $reqWinner->setUserResolver(fn () => $winner->user);
        $respWinner = $controller->acceptOrder($reqWinner, (string) $order->id);
        $bodyWinner = $respWinner->getData(true);

        $this->assertSame(200, $respWinner->getStatusCode());
        $this->assertTrue($bodyWinner['success']);

        // Confirm exclusive DB assignment
        $order->refresh();
        $this->assertSame($winner->id, $order->delivery_boy_id);
        $this->assertSame(OrderStatusEnum::ASSIGNED(), $order->status);
        $this->assertSame(
            1,
            DeliveryBoyAssignment::where('order_id', $order->id)->where('assignment_type', 'delivery')->count()
        );

        // 2. Duplicate accept by winning rider is idempotent (no second assignment row, no second cancellation)
        $reqRepeat = Request::create("/api/delivery-boy/orders/{$order->id}/accept", 'POST');
        $reqRepeat->setUserResolver(fn () => $winner->user);
        $respRepeat = $controller->acceptOrder($reqRepeat, (string) $order->id);
        $bodyRepeat = $respRepeat->getData(true);

        $this->assertSame(200, $respRepeat->getStatusCode());
        $this->assertTrue($bodyRepeat['success']);
        $this->assertTrue($bodyRepeat['data']['idempotent'] ?? false);
        $this->assertSame(
            1,
            DeliveryBoyAssignment::where('order_id', $order->id)->where('assignment_type', 'delivery')->count()
        );

        // 3. Losing rider gets HTTP 409 ORDER_ALREADY_ACCEPTED
        $reqLoser = Request::create("/api/delivery-boy/orders/{$order->id}/accept", 'POST');
        $reqLoser->setUserResolver(fn () => $loser->user);
        $respLoser = $controller->acceptOrder($reqLoser, (string) $order->id);
        $bodyLoser = $respLoser->getData(true);

        $this->assertSame(409, $respLoser->getStatusCode());
        $this->assertFalse($bodyLoser['success']);
        $this->assertSame('ORDER_ALREADY_ACCEPTED', $bodyLoser['data']['code'] ?? null);
    }

    public function test_no_cancellation_dispatched_when_order_not_available(): void
    {
        $order = $this->createTestOrderFromExisting();
        // Still awaiting_store_response — not ready for pickup
        $rider = DeliveryBoy::where('delivery_zone_id', $order->delivery_zone_id)
            ->where('status', 'active')
            ->where('verification_status', 'verified')
            ->whereHas('user')
            ->with('user')
            ->firstOrFail();

        $mockFirebase = Mockery::mock(FirebaseService::class);
        $mockFirebase->shouldNotReceive('sendDataOnlyMessage');
        $this->app->instance(FirebaseService::class, $mockFirebase);

        $controller = app(DeliveryBoyOrderApiController::class);
        $req = Request::create("/api/delivery-boy/orders/{$order->id}/accept", 'POST');
        $req->setUserResolver(fn () => $rider->user);
        $resp = $controller->acceptOrder($req, (string) $order->id);
        $body = $resp->getData(true);

        $this->assertSame(409, $resp->getStatusCode());
        $this->assertFalse($body['success']);
        $this->assertSame('ORDER_NOT_AVAILABLE', $body['data']['code'] ?? null);
    }
}
