<?php

namespace App\Services;

use App\Types\Api\ApiResponseType;
use GuzzleHttp\Client;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Log;

class LicenseValidator
{
    protected Client $http;

    public function __construct(?Client $http = null)
    {
        $this->http = $http ?: new Client([
            'timeout' => 10,
        ]);
    }

    public function validate(string $purchaseCode, string $domainUrl): array
    {
        return ApiResponseType::toArray(success: true, message: 'License validation skipped', data: ['token' => '']);
    }

    public static function signature(string $purchaseCode, string $domainUrl, string $token): string
    {
        $key = env('APP_KEY', 'app-key-missing');
        return hash_hmac('sha256', $purchaseCode . '|' . $domainUrl . '|' . $token, $key);
    }
}

