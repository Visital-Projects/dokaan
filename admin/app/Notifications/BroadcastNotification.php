<?php

namespace App\Notifications;

use App\Broadcasting\FirebaseChannel;
use App\Enums\NotificationTypeEnum;
use Illuminate\Bus\Queueable;
use Illuminate\Contracts\Queue\ShouldQueue;
use Illuminate\Notifications\Notification;

class BroadcastNotification extends Notification implements ShouldQueue
{
    use Queueable;

    /**
     * Create a new notification instance.
     */
    public function __construct(
        protected string $title,
        protected string $body,
        protected ?string $image = null,
        protected string $audience = 'all',
        protected ?string $type = null,
        protected array $customData = []
    ) {}

    /**
     * Get the notification's delivery channels.
     *
     * @return array<int, string>
     */
    public function via(object $notifiable): array
    {
        return ['database', FirebaseChannel::class];
    }

    /**
     * Get the firebase representation of the notification.
     */
    public function toFirebase(object $notifiable): array
    {
        return [
            'title' => $this->title,
            'body'  => $this->body,
            'image' => $this->image,
            'data'  => array_merge($this->customData, [
                'type' => $this->type ?? NotificationTypeEnum::PROMOTION->value,
            ]),
        ];
    }

    /**
     * Get the array representation of the notification.
     *
     * @return array<string, mixed>
     */
    public function toArray(object $notifiable): array
    {
        return $this->toDatabase($notifiable);
    }

    /**
     * Get the database representation of the notification.
     */
    public function toDatabase(object $notifiable): array
    {
        return [
            'title'   => $this->title,
            'message' => $this->body,
            'type'    => $this->type ?? NotificationTypeEnum::PROMOTION->value,
            'sent_to' => $this->audience,
            'user_id' => $notifiable->id,
            'metadata' => array_merge($this->customData, [
                'image' => $this->image,
            ]),
        ];
    }
}
