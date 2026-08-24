<?php

namespace App\Jobs;

use App\Models\User;
use App\Notifications\BroadcastNotification;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Foundation\Bus\Dispatchable;
use Illuminate\Queue\InteractsWithQueue;
use Illuminate\Queue\SerializesModels;
use Illuminate\Support\Facades\Notification as NotificationFacade;

class BroadcastNotificationJob implements ShouldQueue
{
    use Dispatchable, InteractsWithQueue, Queueable, SerializesModels;

    /**
     * Create a new job instance.
     */
    public function __construct(
        public string $title,
        public string $message,
        public ?string $image,
        public string $audience,
        public ?int $sellerId = null
    ) {
        $this->onQueue('default');
    }

    /**
     * Execute the job.
     */
    public function handle(): void
    {
        // 1. Fetch target audience
        if ($this->sellerId) {
            $users = User::whereIn('id', function ($q) {
                $q->select('user_id')
                    ->from('orders')
                    ->whereIn('id', function ($sub) {
                        $sub->select('order_id')
                            ->from('seller_orders')
                            ->where('seller_id', $this->sellerId);
                    });
            })->get();
        } else {
            $query = User::query();

            if ($this->audience === 'customers') {
                $query->where('access_panel', 'web');
            } elseif ($this->audience === 'sellers') {
                $query->where('access_panel', 'seller');
            } elseif ($this->audience === 'delivery_boys') {
                $query->whereHas('deliveryBoy');
            }

            $users = $query->get();
        }

        if ($users->isEmpty()) {
            return;
        }

        // 2. Dispatch notifications to all target users in the background
        NotificationFacade::send($users, new BroadcastNotification(
            title: $this->title,
            body: $this->message,
            image: $this->image,
            audience: $this->audience,
            customData: ['source' => 'manual_broadcast']
        ));
    }
}
