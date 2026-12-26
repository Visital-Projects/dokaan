<?php

namespace Tests\Unit;

use App\Services\FirebaseService;
use Kreait\Firebase\Contract\Messaging;
use Kreait\Firebase\Messaging\MulticastSendReport;
use Mockery;
use Tests\TestCase;

class FirebaseServiceSafetyTest extends TestCase
{
    private array $originalEnv = [];
    private array $originalServer = [];
    private array $originalSuperEnv = [];

    protected function setUp(): void
    {
        parent::setUp();
        foreach (['FIREBASE_PUSH_ENABLED', 'FIREBASE_LOCAL_ALLOWLIST_ONLY', 'FIREBASE_TEST_DEVICE_TOKENS', 'APP_ENV'] as $key) {
            $this->originalEnv[$key] = getenv($key);
            $this->originalServer[$key] = array_key_exists($key, $_SERVER) ? $_SERVER[$key] : null;
            $this->originalSuperEnv[$key] = array_key_exists($key, $_ENV) ? $_ENV[$key] : null;
        }
    }

    protected function tearDown(): void
    {
        foreach ($this->originalEnv as $key => $value) {
            if ($value === false) {
                putenv($key);
            } else {
                putenv("{$key}={$value}");
            }
            if ($this->originalServer[$key] === null) {
                unset($_SERVER[$key]);
            } else {
                $_SERVER[$key] = $this->originalServer[$key];
            }
            if ($this->originalSuperEnv[$key] === null) {
                unset($_ENV[$key]);
            } else {
                $_ENV[$key] = $this->originalSuperEnv[$key];
            }
        }
        Mockery::close();
        parent::tearDown();
    }

    private function setEnv(string $key, string $value): void
    {
        putenv("{$key}={$value}");
        $_ENV[$key] = $value;
        $_SERVER[$key] = $value;
    }

    public function test_blocks_all_sends_when_push_disabled(): void
    {
        $this->setEnv('FIREBASE_PUSH_ENABLED', 'false');
        $this->setEnv('FIREBASE_LOCAL_ALLOWLIST_ONLY', 'true');
        $this->setEnv('FIREBASE_TEST_DEVICE_TOKENS', 'approved-token');
        config(['app.env' => 'local']);

        $messaging = Mockery::mock(Messaging::class);
        $messaging->shouldNotReceive('send');
        $messaging->shouldNotReceive('sendMulticast');

        $service = FirebaseService::withMessaging($messaging);

        $single = $service->sendNotification('approved-token', 'Test', 'Body');
        $bulk = $service->sendBulkNotification(['approved-token'], 'Test', 'Body');
        $data = $service->sendDataOnlyMessage(['approved-token'], ['type' => 'order_offer_cancelled']);
        $topic = $service->sendToTopic('riders', 'Test', 'Body');
        $condition = $service->sendToCondition("'riders' in topics", 'Test', 'Body');

        $this->assertFalse($single['success']);
        $this->assertTrue($single['blocked']);
        $this->assertSame(0, $bulk['success']);
        $this->assertSame(1, $bulk['blocked']);
        $this->assertSame(0, $data['success']);
        $this->assertSame(1, $data['blocked']);
        $this->assertTrue($topic['blocked']);
        $this->assertTrue($condition['blocked']);
    }

    public function test_fail_closed_when_allowlist_is_empty(): void
    {
        $this->setEnv('FIREBASE_PUSH_ENABLED', 'true');
        $this->setEnv('FIREBASE_LOCAL_ALLOWLIST_ONLY', 'true');
        $this->setEnv('FIREBASE_TEST_DEVICE_TOKENS', '');
        config(['app.env' => 'local']);

        $messaging = Mockery::mock(Messaging::class);
        $messaging->shouldNotReceive('send');
        $messaging->shouldNotReceive('sendMulticast');

        $service = FirebaseService::withMessaging($messaging);

        $single = $service->sendNotification('copied-prod-token', 'Test', 'Body');
        $bulk = $service->sendBulkNotification(['copied-prod-token-1', 'copied-prod-token-2'], 'Test', 'Body');
        $data = $service->sendDataOnlyMessage(['copied-prod-token'], ['order_id' => '100']);

        $this->assertFalse($single['success']);
        $this->assertTrue($single['blocked']);
        $this->assertSame(0, $bulk['success']);
        $this->assertSame(2, $bulk['blocked']);
        $this->assertSame(0, $data['success']);
        $this->assertSame(1, $data['blocked']);
    }

    public function test_blocks_unapproved_production_token(): void
    {
        $this->setEnv('FIREBASE_PUSH_ENABLED', 'true');
        $this->setEnv('FIREBASE_LOCAL_ALLOWLIST_ONLY', 'true');
        $this->setEnv('FIREBASE_TEST_DEVICE_TOKENS', 'dev-phone-token');
        config(['app.env' => 'local']);

        $messaging = Mockery::mock(Messaging::class);
        $messaging->shouldNotReceive('send');
        $messaging->shouldNotReceive('sendMulticast');

        $service = FirebaseService::withMessaging($messaging);

        $result = $service->sendNotification('real-prod-token', 'Test', 'Body');
        $this->assertFalse($result['success']);
        $this->assertTrue($result['blocked']);
    }

    public function test_blocks_topic_and_condition_broadcasts_in_local_allowlist_mode(): void
    {
        $this->setEnv('FIREBASE_PUSH_ENABLED', 'true');
        $this->setEnv('FIREBASE_LOCAL_ALLOWLIST_ONLY', 'true');
        $this->setEnv('FIREBASE_TEST_DEVICE_TOKENS', 'dev-phone-token');
        config(['app.env' => 'local']);

        $messaging = Mockery::mock(Messaging::class);
        $messaging->shouldNotReceive('send');

        $service = FirebaseService::withMessaging($messaging);

        $topic = $service->sendToTopic('all_riders', 'Test', 'Body');
        $condition = $service->sendToCondition("'all_riders' in topics", 'Test', 'Body');

        $this->assertFalse($topic['success']);
        $this->assertTrue($topic['blocked']);
        $this->assertFalse($condition['success']);
        $this->assertTrue($condition['blocked']);
    }

    public function test_blocks_when_environment_is_not_verified_local_or_testing(): void
    {
        $this->setEnv('FIREBASE_PUSH_ENABLED', 'true');
        $this->setEnv('FIREBASE_LOCAL_ALLOWLIST_ONLY', 'true');
        $this->setEnv('FIREBASE_TEST_DEVICE_TOKENS', 'dev-phone-token');
        config(['app.env' => 'staging']);

        $messaging = Mockery::mock(Messaging::class);
        $messaging->shouldNotReceive('send');

        $service = FirebaseService::withMessaging($messaging);

        $result = $service->sendNotification('dev-phone-token', 'Test', 'Body');
        $this->assertFalse($result['success']);
        $this->assertTrue($result['blocked']);
    }

    public function test_bulk_filters_out_unapproved_tokens_and_sends_only_to_allowlisted(): void
    {
        $this->setEnv('FIREBASE_PUSH_ENABLED', 'true');
        $this->setEnv('FIREBASE_LOCAL_ALLOWLIST_ONLY', 'true');
        $this->setEnv('FIREBASE_TEST_DEVICE_TOKENS', 'dev-phone-token');
        config(['app.env' => 'testing']);

        $report = MulticastSendReport::withItems([]);
        $messaging = Mockery::mock(Messaging::class);
        $messaging->shouldReceive('sendMulticast')
            ->once()
            ->withArgs(function ($message, $tokens) {
                return $tokens === ['dev-phone-token'];
            })
            ->andReturn($report);

        $service = FirebaseService::withMessaging($messaging);

        $result = $service->sendBulkNotification(
            ['prod-token-1', 'dev-phone-token', 'prod-token-2'],
            'Order Ready',
            'Order #101 is ready'
        );

        $this->assertSame(2, $result['blocked']);
        $this->assertSame(0, $result['failure']);
    }

    public function test_production_mode_allows_tokens_when_allowlist_disabled(): void
    {
        $this->setEnv('FIREBASE_PUSH_ENABLED', 'true');
        $this->setEnv('FIREBASE_LOCAL_ALLOWLIST_ONLY', 'false');
        $this->setEnv('FIREBASE_TEST_DEVICE_TOKENS', '');
        config(['app.env' => 'production']);

        $messaging = Mockery::mock(Messaging::class);
        $messaging->shouldReceive('send')->once();

        $service = FirebaseService::withMessaging($messaging);

        $result = $service->sendNotification('prod-token', 'Test', 'Body');
        $this->assertTrue($result['success']);
    }

    public function test_container_resolves_firebase_service_and_channel_when_push_disabled(): void
    {
        $this->setEnv('FIREBASE_PUSH_ENABLED', 'false');
        $this->setEnv('FIREBASE_LOCAL_ALLOWLIST_ONLY', 'true');
        $this->setEnv('FIREBASE_TEST_DEVICE_TOKENS', '');
        config(['app.env' => 'local']);

        $service = app(FirebaseService::class);
        $channel = app(\App\Broadcasting\FirebaseChannel::class);

        $this->assertInstanceOf(FirebaseService::class, $service);
        $this->assertInstanceOf(\App\Broadcasting\FirebaseChannel::class, $channel);

        $result = $service->sendNotification('any-token', 'Test', 'Body');
        $this->assertFalse($result['success']);
        $this->assertTrue($result['blocked']);
    }
}
