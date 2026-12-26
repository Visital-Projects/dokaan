<?php

namespace App\Broadcasting;

use App\Services\FirebaseService;
use Illuminate\Notifications\Notification;

class FirebaseChannel
{
    protected $firebase;

    public function __construct(FirebaseService $firebase)
    {
        $this->firebase = $firebase;
    }

    /**
     * Send the given notification.
     */
    public function send($notifiable, Notification $notification)
    {
        if (!method_exists($notifiable, 'routeNotificationForFirebase')) {
            return;
        }

        $tokens = $notifiable->routeNotificationForFirebase();

        if (empty($tokens)) {
            return;
        }

        $message = $notification->toFirebase($notifiable);

        // Data-only high-priority messages (for native background ringtone & cancellation)
        if (!empty($message['data_only'])) {
            $tokenList = is_array($tokens) ? $tokens : [$tokens];
            $payload = array_merge(
                is_array($message['data'] ?? null) ? $message['data'] : [],
                array_filter([
                    'title' => $message['title'] ?? null,
                    'body' => $message['body'] ?? null,
                    'image' => $message['image'] ?? null,
                ], fn ($v) => $v !== null && $v !== '')
            );

            return $this->firebase->sendDataOnlyMessage(
                tokens: $tokenList,
                data: $payload
            );
        }

        // Supports both single and multiple tokens
        if (is_array($tokens)) {
            return $this->firebase->sendBulkNotification(
                tokens: $tokens,
                title: $message['title'],
                body: $message['body'],
                image: $message['image'] ?? null,
                data: $message['data'] ?? [],
                android: $message['android'] ?? [],
                apns: $message['apns'] ?? []
            );
        } else {
            return $this->firebase->sendNotification(
                token: $tokens,
                title: $message['title'],
                body: $message['body'],
                image: $message['image'] ?? null,
                data: $message['data'] ?? [],
                android: $message['android'] ?? [],
                apns: $message['apns'] ?? []
            );
        }
    }
}
