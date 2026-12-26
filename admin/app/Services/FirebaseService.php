<?php

namespace App\Services;

use App\Models\UserFcmToken;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\Log;
use Kreait\Firebase\Contract\Messaging;
use Kreait\Firebase\Factory;
use Kreait\Firebase\Messaging\AndroidConfig;
use Kreait\Firebase\Messaging\ApnsConfig;
use Kreait\Firebase\Messaging\CloudMessage;
use Kreait\Firebase\Messaging\Notification;

class FirebaseService
{
    protected ?Messaging $messaging = null;

    protected bool $pushEnabled;

    protected bool $localAllowlistOnly;

    /** @var array<int, string> */
    protected array $testDeviceTokens = [];

    protected string $appEnv;

    public function __construct()
    {
        $this->initFromEnvironment();
    }

    /**
     * Create an instance with an explicit Messaging implementation (for unit tests).
     */
    public static function withMessaging(Messaging $messaging): self
    {
        $instance = new self();
        $instance->messaging = $messaging;

        return $instance;
    }

    private function initFromEnvironment(): void
    {
        $this->pushEnabled = filter_var(env('FIREBASE_PUSH_ENABLED', true), FILTER_VALIDATE_BOOLEAN);
        $this->localAllowlistOnly = filter_var(env('FIREBASE_LOCAL_ALLOWLIST_ONLY', false), FILTER_VALIDATE_BOOLEAN);
        $this->appEnv = strtolower(trim((string) config('app.env', env('APP_ENV', ''))));
        $this->testDeviceTokens = $this->parseAllowlist((string) env('FIREBASE_TEST_DEVICE_TOKENS', ''));

        if (!$this->pushEnabled) {
            Log::info('Firebase push notifications suppressed by FIREBASE_PUSH_ENABLED=false');
            return;
        }

        if ($this->localAllowlistOnly && !$this->isVerifiedLocalEnvironment()) {
            Log::warning('Firebase push blocked: FIREBASE_LOCAL_ALLOWLIST_ONLY is active but APP_ENV is not verified local/testing');
            return;
        }

        if ($this->localAllowlistOnly && empty($this->testDeviceTokens)) {
            Log::info('Firebase push blocked (fail-closed): local allowlist mode active with empty FIREBASE_TEST_DEVICE_TOKENS');
            return;
        }

        $path = env('FIREBASE_CREDENTIALS_PATH') ?: storage_path('app/private/settings/service-account-file.json');

        if (!file_exists($path)) {
            Log::warning('Firebase service account file not found', [
                'path' => $path,
            ]);
            return;
        }

        try {
            $json = json_decode(file_get_contents($path), true);

            if (json_last_error() !== JSON_ERROR_NONE) {
                throw new \Exception('Invalid Firebase service account JSON');
            }

            foreach (['type', 'project_id', 'client_email', 'private_key'] as $key) {
                if (empty($json[$key])) {
                    throw new \Exception("Firebase service account missing key: {$key}");
                }
            }

            $firebase = (new Factory)->withServiceAccount($json);
            $this->messaging = $firebase->createMessaging();
        } catch (\Throwable $e) {
            Log::error('Firebase initialization failed', [
                'error' => $e->getMessage(),
            ]);

            $this->messaging = null;
        }
    }

    /**
     * Send single notification (guarded by fail-closed local allowlist when enabled).
     */
    public function sendNotification(
        string $token,
        string $title,
        string $body,
        ?string $image = '',
        array $data = [],
        array $android = [],
        array $apns = []
    ): array {
        if (!$this->pushEnabled) {
            return [
                'success' => false,
                'blocked' => true,
                'error' => 'Firebase push notifications are disabled',
            ];
        }

        if (!$this->isTokenAllowed($token)) {
            Log::warning('Firebase sendNotification blocked by local allowlist guard', [
                'token_ref' => $this->maskToken($token),
                'allowlist_count' => count($this->testDeviceTokens),
            ]);

            return [
                'success' => false,
                'blocked' => true,
                'error' => 'Token blocked by local FCM allowlist guard',
            ];
        }

        if ($this->messaging === null) {
            return [
                'success' => false,
                'error' => 'Firebase is not configured',
            ];
        }

        try {
            $notification = Notification::create(
                title: $title,
                body: $body,
                imageUrl: $image ?: null
            );

            $message = CloudMessage::new()
                ->withNotification($notification)
                ->withData($this->normalizeData($data))
                ->toToken($token);

            $message = $this->applyPlatformConfig($message, $android, $apns);

            $this->messaging->send($message);

            return ['success' => true];
        } catch (\Throwable $e) {
            Log::error('Firebase sendNotification failed', [
                'error' => $e->getMessage(),
                'token_ref' => $this->maskToken($token),
            ]);

            return [
                'success' => false,
                'error' => $e->getMessage(),
            ];
        }
    }

    /**
     * Send bulk notifications (filters recipients strictly against local allowlist when enabled).
     */
    public function sendBulkNotification(
        array $tokens,
        string $title,
        string $body,
        ?string $image = null,
        array $data = [],
        int $chunkSize = 50,
        array $android = [],
        array $apns = []
    ): array {
        if (!$this->pushEnabled) {
            return [
                'success' => 0,
                'failure' => count($tokens),
                'blocked' => count($tokens),
                'removed_tokens' => [],
                'error' => 'Firebase push notifications are disabled',
            ];
        }

        $uniqueTokens = array_values(array_unique(array_filter(array_map('trim', $tokens), fn ($t) => $t !== '')));
        $allowedTokens = $this->filterAllowedTokens($uniqueTokens);
        $blockedCount = count($uniqueTokens) - count($allowedTokens);

        if ($blockedCount > 0) {
            Log::warning('Firebase sendBulkNotification blocked unapproved tokens by local allowlist guard', [
                'requested' => count($uniqueTokens),
                'allowed' => count($allowedTokens),
                'blocked' => $blockedCount,
            ]);
        }

        if (empty($allowedTokens)) {
            return [
                'success' => 0,
                'failure' => 0,
                'blocked' => $blockedCount,
                'removed_tokens' => [],
                'error' => $this->localAllowlistOnly
                    ? 'All recipients blocked by local FCM allowlist guard'
                    : 'No valid recipients',
            ];
        }

        if ($this->messaging === null) {
            Log::warning('Firebase bulk send skipped: not configured');

            return [
                'success' => 0,
                'failure' => count($allowedTokens),
                'blocked' => $blockedCount,
                'removed_tokens' => [],
                'error' => 'Firebase is not configured',
            ];
        }

        $results = [
            'success' => 0,
            'failure' => 0,
            'blocked' => $blockedCount,
            'removed_tokens' => [],
        ];

        $notification = Notification::create(
            title: $title,
            body: $body,
            imageUrl: $image ?: null
        );

        $normalizedData = $this->normalizeData($data);

        Collection::make($allowedTokens)->chunk($chunkSize)->each(function ($chunk) use (&$results, $notification, $normalizedData, $android, $apns) {
            try {
                $message = CloudMessage::new()
                    ->withNotification($notification)
                    ->withData($normalizedData);

                $message = $this->applyPlatformConfig($message, $android, $apns);

                $multicastResult = $this->messaging->sendMulticast(
                    $message,
                    $chunk->toArray()
                );

                $results['success'] += $multicastResult->successes()->count();
                $results['failure'] += $multicastResult->failures()->count();

                $invalidTokens = $multicastResult->invalidTokens();

                if (!empty($invalidTokens)) {
                    UserFcmToken::whereIn('fcm_token', $invalidTokens)->delete();
                    $results['removed_tokens'] = array_merge(
                        $results['removed_tokens'],
                        array_map(fn ($t) => $this->maskToken($t), $invalidTokens)
                    );
                }
            } catch (\Throwable $e) {
                Log::error('Firebase bulk send chunk failed', [
                    'error' => $e->getMessage(),
                ]);

                $results['failure'] += $chunk->count();
            }
        });

        return $results;
    }

    /**
     * Send data-only message (used for order-specific alert cancellation).
     */
    public function sendDataOnlyMessage(array $tokens, array $data = []): array
    {
        if (!$this->pushEnabled) {
            return [
                'success' => 0,
                'failure' => 0,
                'blocked' => count($tokens),
                'error' => 'Firebase push notifications are disabled',
            ];
        }

        $uniqueTokens = array_values(array_unique(array_filter(array_map('trim', $tokens), fn ($t) => $t !== '')));
        $allowedTokens = $this->filterAllowedTokens($uniqueTokens);
        $blockedCount = count($uniqueTokens) - count($allowedTokens);

        if (empty($allowedTokens)) {
            return [
                'success' => 0,
                'failure' => 0,
                'blocked' => $blockedCount,
                'error' => 'All recipients blocked by local FCM allowlist guard',
            ];
        }

        if ($this->messaging === null) {
            return [
                'success' => 0,
                'failure' => count($allowedTokens),
                'blocked' => $blockedCount,
                'error' => 'Firebase is not configured',
            ];
        }

        try {
            $message = CloudMessage::new()
                ->withData($this->normalizeData($data))
                ->withAndroidConfig(AndroidConfig::fromArray(['priority' => 'high']));

            $multicastResult = $this->messaging->sendMulticast($message, $allowedTokens);

            return [
                'success' => $multicastResult->successes()->count(),
                'failure' => $multicastResult->failures()->count(),
                'blocked' => $blockedCount,
            ];
        } catch (\Throwable $e) {
            Log::error('Firebase data-only send failed', [
                'error' => $e->getMessage(),
            ]);

            return [
                'success' => 0,
                'failure' => count($allowedTokens),
                'blocked' => $blockedCount,
                'error' => $e->getMessage(),
            ];
        }
    }

    /**
     * Topic broadcasts are strictly blocked in local allowlist mode.
     */
    public function sendToTopic(string $topic, string $title, string $body, array $data = []): array
    {
        if (!$this->pushEnabled || $this->localAllowlistOnly) {
            Log::warning('Firebase sendToTopic blocked by safety guard', ['topic' => $topic]);

            return [
                'success' => false,
                'blocked' => true,
                'error' => 'Topic broadcasts are blocked in local/disabled FCM mode',
            ];
        }

        if ($this->messaging === null) {
            return ['success' => false, 'error' => 'Firebase is not configured'];
        }

        $message = CloudMessage::new()
            ->withNotification(Notification::create(title: $title, body: $body))
            ->withData($this->normalizeData($data))
            ->withDefaultSounds()
            ->toTopic($topic);

        $this->messaging->send($message);

        return ['success' => true];
    }

    /**
     * Condition broadcasts are strictly blocked in local allowlist mode.
     */
    public function sendToCondition(string $condition, string $title, string $body, array $data = []): array
    {
        if (!$this->pushEnabled || $this->localAllowlistOnly) {
            Log::warning('Firebase sendToCondition blocked by safety guard');

            return [
                'success' => false,
                'blocked' => true,
                'error' => 'Condition broadcasts are blocked in local/disabled FCM mode',
            ];
        }

        if ($this->messaging === null) {
            return ['success' => false, 'error' => 'Firebase is not configured'];
        }

        $message = CloudMessage::new()
            ->withNotification(Notification::create(title: $title, body: $body))
            ->withData($this->normalizeData($data))
            ->withDefaultSounds()
            ->toCondition($condition);

        $this->messaging->send($message);

        return ['success' => true];
    }

    public function isTokenAllowed(string $token): bool
    {
        $trimmed = trim($token);
        if ($trimmed === '') {
            return false;
        }

        if (!$this->localAllowlistOnly) {
            return true;
        }

        if (!$this->isVerifiedLocalEnvironment() || empty($this->testDeviceTokens)) {
            return false;
        }

        return in_array($trimmed, $this->testDeviceTokens, true);
    }

    /**
     * @param array<int, string> $tokens
     * @return array<int, string>
     */
    public function filterAllowedTokens(array $tokens): array
    {
        if (!$this->localAllowlistOnly) {
            return array_values($tokens);
        }

        if (!$this->isVerifiedLocalEnvironment() || empty($this->testDeviceTokens)) {
            return [];
        }

        return array_values(array_filter(
            $tokens,
            fn ($token) => is_string($token) && in_array(trim($token), $this->testDeviceTokens, true)
        ));
    }

    protected function isVerifiedLocalEnvironment(): bool
    {
        return in_array($this->appEnv, ['local', 'testing'], true);
    }

    /**
     * @return array<int, string>
     */
    protected function parseAllowlist(string $raw): array
    {
        if (trim($raw) === '') {
            return [];
        }

        return array_values(array_unique(array_filter(
            array_map('trim', explode(',', $raw)),
            fn ($t) => $t !== ''
        )));
    }

    /**
     * @param array<string, mixed> $data
     * @return array<string, string>
     */
    protected function normalizeData(array $data): array
    {
        $normalized = [];
        foreach ($data as $key => $value) {
            if ($value === null) {
                continue;
            }
            $normalized[(string) $key] = is_scalar($value) ? (string) $value : (string) json_encode($value);
        }

        return $normalized;
    }

    protected function applyPlatformConfig(CloudMessage $message, array $android, array $apns): CloudMessage
    {
        if (empty($android) && empty($apns)) {
            return $message->withDefaultSounds();
        }

        if (!empty($android)) {
            $androidPayload = [
                'priority' => $android['priority'] ?? 'high',
            ];
            $notif = array_filter([
                'channel_id' => $android['channel_id'] ?? null,
                'sound' => $android['sound'] ?? null,
                'tag' => $android['tag'] ?? null,
                'icon' => $android['icon'] ?? null,
                'color' => $android['color'] ?? null,
            ], fn ($v) => $v !== null && $v !== '');

            if (!empty($notif)) {
                $androidPayload['notification'] = $notif;
            }

            $message = $message->withAndroidConfig(AndroidConfig::fromArray($androidPayload));
        }

        if (!empty($apns)) {
            $aps = array_filter([
                'sound' => $apns['sound'] ?? 'default',
            ]);
            $message = $message->withApnsConfig(ApnsConfig::fromArray([
                'payload' => ['aps' => $aps],
            ]));
        }

        return $message;
    }

    protected function maskToken(string $token): string
    {
        $len = strlen($token);
        if ($len === 0) {
            return 'empty';
        }

        return 'sha256:' . substr(hash('sha256', $token), 0, 12) . " (len={$len})";
    }
}
