<?php

namespace App\Notifications\Delivery;

use App\Broadcasting\FirebaseChannel;
use App\Enums\NotificationTypeEnum;
use App\Models\Order;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Notifications\Messages\MailMessage;
use Illuminate\Notifications\Notification;

class OrderReadyForPickupNotification extends Notification implements ShouldQueue
{
    use Queueable;

    public function __construct(public Order $order)
    {
    }

    public function via(object $notifiable): array
    {
        return ['database', 'mail', FirebaseChannel::class];
    }

    public function toMail(object $notifiable): ?MailMessage
    {
        $order = $this->order;
        return (new MailMessage)
            ->subject('Order Ready For Pickup')
            ->greeting('Hello ' . ($notifiable->name ?? ''))
            ->line('A new order is ready for pickup in your zone.')
            ->line('Order #' . ($order->id ?? '-'))
            ->line('Drop-off: ' . (($order->shipping_city ?? '') . ', ' . ($order->shipping_state ?? '')));
    }

    public function toFirebase($notifiable): array
    {
        $order = $this->order;
        $order->loadMissing('items.product', 'items.store');

        // Use first item's product image if available
        $image = optional($order->items->first())->product->main_image ?? null;

        $storeNames = $order->items
            ->map(fn ($item) => $item->store->name ?? null)
            ->filter()
            ->unique()
            ->values();
        $pickupStore = $storeNames->isNotEmpty()
            ? $storeNames->implode(', ')
            : 'Dokaan Store';

        $body = 'Order #' . ($order->id ?? '-') . ' • Pickup: ' . $pickupStore;
        if (!empty($order->delivery_route['total_distance'])) {
            $body .= ' • ' . round((float) $order->delivery_route['total_distance'], 1) . ' km';
        } elseif (isset($order->distance) && is_numeric($order->distance)) {
            $body .= ' • ' . round((float) $order->distance, 1) . ' km';
        }

        return [
            'data_only' => true,
            'title' => 'New Order Available!',
            'body'  => $body,
            'image' => $image,
            'data'  => [
                'title' => 'New Order Available!',
                'body' => $body,
                'order_id' => (string) ($order->id ?? ''),
                'order_slug' => (string) ($order->slug ?? ''),
                'zone_id' => (string) ($order->delivery_zone_id ?? ''),
                'store_name' => (string) $pickupStore,
                'type' => (string) NotificationTypeEnum::ORDER_READY_FOR_PICKUP(),
                'sound' => 'new_order_ringtone',
                'channel_id' => 'new_order_ringtone_channel',
                'max_ring_seconds' => '60',
            ],
            'android' => [
                'priority' => 'high',
                'channel_id' => 'new_order_ringtone_channel',
                'sound' => 'new_order_ringtone',
                'icon' => 'ic_notification',
                'tag' => 'order_' . ($order->id ?? '0'),
            ],
            'apns' => [
                'sound' => 'new_order_ringtone.mp3',
            ],
        ];
    }

    public function toDatabase(object $notifiable): array
    {
        $order = $this->order;
        $order->loadMissing('items.store');
        $storeNames = $order->items
            ->map(fn ($item) => $item->store->name ?? null)
            ->filter()
            ->unique()
            ->values();
        $pickupStore = $storeNames->isNotEmpty() ? $storeNames->implode(', ') : 'Dokaan Store';

        return [
            'title' => 'New Order Available!',
            'message' => 'Order #' . ($order->id ?? '-') . ' • Pickup: ' . $pickupStore,
            'type' => NotificationTypeEnum::ORDER_READY_FOR_PICKUP(),
            'sent_to' => 'delivery_boy',
            'user_id' => $notifiable->id ?? null,
            'order_id' => $order->id ?? null,
            'metadata' => [
                'order_id' => $order->id ?? null,
                'order_slug' => $order->slug ?? null,
                'zone_id' => $order->delivery_zone_id ?? null,
                'store_name' => $pickupStore,
            ],
        ];
    }
}
