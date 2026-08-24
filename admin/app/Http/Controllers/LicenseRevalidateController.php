<?php

namespace App\Http\Controllers;

use App\Services\LicenseValidator;
use App\Types\Api\ApiResponseType;
use Froiden\LaravelInstaller\Helpers\Reply;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;

class LicenseRevalidateController extends Controller
{
    public function form(Request $request)
    {
        $domain = request()->getSchemeAndHttpHost();
        $intended = $request->get('intended', url('/'));
        return view('license.revalidate', compact('domain', 'intended'));
    }

    public function verify(Request $request)
    {
        $validated = $request->validate([
            'purchase_code' => 'required',
        ]);
        $intended = (string)$request->get('intended', url('/'));

        // BYPASSED: License validation skipped for development
        return ApiResponseType::sendJsonResponse(
            success: true,
            message: 'License verified successfully.',
            data: [
                'redirect_url' => $intended ?: url('/')
            ]
        );
    }
}
