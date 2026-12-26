<?php

namespace App\Listeners\Order;

use App\Broadcasting\FirebaseChannel;
use App\Enums\NotificationTypeEnum;
use App\Events\Order\OrderPlaced;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

class NewOrderNotification
    implements ShouldQueue

{

    /**
     * Handle the event.
     */
    public function handle(OrderPlaced $event): void
    {
        $customer = $event->order->user;
        if ($customer) {
            $this->sendNotification(user: $customer, event: $event, sendTo: "customer");
        }

        // Notify each participating seller once per checkout, strictly AFTER commit
        $orderId = (int) ($event->order->id ?? 0);
        $sellerOrders = collect($event->order['sellerOrders'] ?? [])
            ->filter(fn ($so) => !empty($so?->seller?->user))
            ->unique(fn ($so) => (int) ($so->seller_id ?? 0))
            ->values();

        if ($orderId <= 0 || $sellerOrders->isEmpty()) {
            return;
        }

        DB::afterCommit(function () use ($event, $orderId, $sellerOrders) {
            foreach ($sellerOrders as $sellerOrder) {
                $sellerId = (int) ($sellerOrder->seller_id ?? 0);
                $sellerUser = $sellerOrder->seller->user ?? null;
                if (!$sellerUser || $sellerId <= 0) {
                    continue;
                }

                // Durable per-(order, seller) deduplication so repeated events never double-ring
                $dedupeKey = "seller_new_order_dispatched:{$orderId}:{$sellerId}";
                if (!Cache::add($dedupeKey, true, now()->addMinutes(30))) {
                    Log::debug('Seller NewOrderNotification skipped duplicate dispatch', [
                        'order_id' => $orderId,
                        'seller_id' => $sellerId,
                    ]);
                    continue;
                }

                $store = $event->order->items
                    ?->first(fn ($item) => $item->store && (int) $item->store->seller_id === $sellerId)
                    ?->store;

                $sent = $this->sendNotification(
                    user: $sellerUser,
                    event: $event,
                    sendTo: 'seller',
                    sellerOrderId: (int) $sellerOrder->id,
                    storeId: $store ? (int) $store->id : null,
                    storeName: $store?->name
                );

                // Do not permanently suppress valid retries on unexpected exceptions
                if (!$sent) {
                    Cache::forget($dedupeKey);
                }
            }
        });
    }

    public function sendNotification(
        $user,
        $event,
        $sendTo,
        ?int $sellerOrderId = null,
        ?int $storeId = null,
        ?string $storeName = null
    ): bool {
        // Build firebase payload explicitly so it survives ShouldQueue serialization
        $firebasePayload = $this->firebaseNotification(
            event: $event,
            sendTo: $sendTo,
            sellerOrderId: $sellerOrderId,
            storeId: $storeId,
            storeName: $storeName
        );
        $event->firebaseNotification = $firebasePayload;

        // If user instance is missing, skip safely
        if (!$user) {
            Log::warning('NewOrderNotification skipped: notifiable user missing', [
                'send_to' => $sendTo,
                'order_id' => $event->order->id ?? null,
            ]);
            return false;
        }

        // Let the Notification decide channels via via() and handle queueing
        try {
            $user->notify(new \App\Notifications\NewOrderNotification($event, $firebasePayload));
            return true;
        } catch (\Throwable $e) {
            Log::error('NewOrderNotification failed to dispatch notification', [
                'message' => $e->getMessage(),
                'send_to' => $sendTo,
                'user_id' => $user->id ?? null,
                'order_id' => $event->order->id ?? null,
            ]);
            return false;
        }
    }

    public function firebaseNotification(
        $event,
        $sendTo,
        ?int $sellerOrderId = null,
        ?int $storeId = null,
        ?string $storeName = null
    ): array {
        if ($sendTo === "seller") {
            $orderId = (string) ($event->order->id ?? '');
            $body = "New order received (#{$orderId}). Open Dokaan Orders to respond.";

            return [
                'data_only' => true,
                'title' => 'Dokaan - New Order',
                'body'  => $body,
                'image' => null,
                'data'  => [
                    'title'            => 'Dokaan - New Order',
                    'body'             => $body,
                    'order_slug'       => (string) ($event->order->slug ?? ''),
                    'order_id'         => $orderId,
                    'seller_order_id'  => (string) ($sellerOrderId ?? ''),
                    'store_id'         => (string) ($storeId ?? ''),
                    'store_name'       => (string) ($storeName ?? ''),
                    'status'           => (string) ($event->order->status ?? ''),
                    'type'             => 'seller_new_order',
                    'channel_id'       => 'seller_new_order_ringtone_channel',
                    'sound'            => 'new_order_audio',
                    'max_ring_seconds' => '60',
                ],
                'android' => [
                    'priority'   => 'high',
                    'channel_id' => 'seller_new_order_ringtone_channel',
                    'sound'      => 'new_order_audio',
                    'icon'       => 'ic_notification',
                    'tag'        => 'seller_order_' . $orderId,
                ],
            ];
        }
        return [
            'title' => 'Order Placed Successfully 🎉',
            'body'  => 'Thank you for your order! Your order #' . $event->order->id . ' has been placed successfully. We’ll notify you once it’s confirmed by the seller.',
            'image' => $event->order->items->first()->product->main_image ?? null,
            'data'  => [
                'order_slug' => $event->order->slug,
                'order_id'   => $event->order->id,
                'status'     => $event->order->status,
                'type'       => NotificationTypeEnum::ORDER(),
            ],
        ];
    }
}
