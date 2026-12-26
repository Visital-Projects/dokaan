<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\UserFcmToken;
use App\Types\Api\ApiResponseType;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class FcmTokenApiController extends Controller
{
    /**
     * Register or refresh the authenticated user's FCM device token.
     */
    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'fcm_token' => 'required|string|max:191',
            'device_type' => 'nullable|in:android,ios,web',
        ]);

        $user = $request->user();
        $deviceType = $validated['device_type'] ?? 'android';

        UserFcmToken::updateOrCreate(
            ['fcm_token' => $validated['fcm_token']],
            [
                'user_id' => $user->id,
                'device_type' => $deviceType,
            ]
        );

        return ApiResponseType::sendJsonResponse(
            success: true,
            message: 'FCM token synced successfully',
            data: [
                'device_type' => $deviceType,
            ]
        );
    }

    /**
     * Remove the authenticated user's own FCM device token (ownership enforced).
     */
    public function destroy(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'fcm_token' => 'required|string|max:191',
        ]);

        $user = $request->user();

        $deleted = UserFcmToken::where('user_id', $user->id)
            ->where('fcm_token', $validated['fcm_token'])
            ->delete();

        return ApiResponseType::sendJsonResponse(
            success: true,
            message: $deleted > 0 ? 'FCM token removed successfully' : 'FCM token not found for user',
            data: [
                'removed' => $deleted > 0,
            ]
        );
    }
}
