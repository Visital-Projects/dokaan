<?php

namespace App\Observers;

use App\Enums\Order\OrderStatusEnum;
use App\Enums\DeliveryBoy\DeliveryBoyVerificationStatusEnum;
use App\Models\DeliveryBoy;
use App\Models\Order;
use App\Notifications\Delivery\OrderReadyForPickupNotification;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

class OrderObserver
{
    /**
     * Handle the Order "updated" event.
     */
    public function updated(Order $order): void
    {
        try {
            if (
                $order->wasChanged('status') &&
                $order->status === OrderStatusEnum::READY_FOR_PICKUP() &&
                empty($order->delivery_boy_id)
            ) {
                $zoneId = $order->delivery_zone_id;
                if (!$zoneId) {
                    return; // Cannot target by zone
                }

                // Prevent duplicate offer broadcasts if Order::updated() fires multiple times
                $cacheKey = "order_offer_dispatched:{$order->id}";
                if (!Cache::add($cacheKey, true, now()->addMinutes(30))) {
                    Log::debug('OrderObserver skipped duplicate READY_FOR_PICKUP dispatch', [
                        'order_id' => $order->id,
                    ]);
                    return;
                }

                // Dispatch only after the surrounding DB transaction commits
                $orderId = $order->id;
                DB::afterCommit(function () use ($orderId, $zoneId) {
                    try {
                        $freshOrder = Order::with('items.product', 'items.store')->find($orderId);
                        if (
                            !$freshOrder ||
                            !empty($freshOrder->delivery_boy_id) ||
                            $freshOrder->status !== OrderStatusEnum::READY_FOR_PICKUP()
                        ) {
                            return;
                        }

                        $deliveryBoys = DeliveryBoy::where('delivery_zone_id', $zoneId)
                            ->where('status', 'active')
                            ->where('verification_status', DeliveryBoyVerificationStatusEnum::VERIFIED())
                            ->with('user')
                            ->get();

                        $notifiedUserIds = [];
                        foreach ($deliveryBoys as $db) {
                            $user = $db->user;
                            if (!$user || in_array($user->id, $notifiedUserIds, true)) {
                                continue;
                            }
                            $notifiedUserIds[] = $user->id;

                            Log::debug('OrderObserver READY_FOR_PICKUP offer dispatched (afterCommit)', [
                                'order_id' => $freshOrder->id,
                                'delivery_boy_id' => $db->id,
                                'user_id' => $user->id,
                            ]);

                            $user->notify(new OrderReadyForPickupNotification($freshOrder));
                        }
                    } catch (\Throwable $e) {
                        Log::warning('OrderObserver post-commit notification failed: ' . $e->getMessage(), [
                            'order_id' => $orderId,
                        ]);
                    }
                });
            }
        } catch (\Throwable $e) {
            Log::warning('OrderObserver READY_FOR_PICKUP notification failed: ' . $e->getMessage(), [
                'order_id' => $order->id ?? null,
            ]);
        }
    }
}
