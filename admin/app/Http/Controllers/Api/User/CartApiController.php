<?php

namespace App\Http\Controllers\Api\User;

use App\Http\Controllers\Controller;
use App\Http\Requests\User\Cart\AddToCartRequest;
use App\Http\Requests\User\Cart\CartSyncRequest;
use App\Http\Requests\User\Cart\UpdateCartItemQuantityRequest;
use App\Http\Resources\User\CartResource;
use App\Models\Address;
use App\Models\Cart;
use App\Services\CartService;
use App\Types\Api\ApiResponseType;
use Dedoc\Scramble\Attributes\Group;
use Dedoc\Scramble\Attributes\QueryParameter;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

#[Group('Cart')]
class CartApiController extends Controller
{
    protected CartService $cartService;

    public function __construct(CartService $cartService)
    {
        $this->cartService = $cartService;
    }

    /**
     * Add item to cart
     */
    public function addToCart(AddToCartRequest $request): JsonResponse
    {
        $user = Auth::user();

        if (!$user) {
            return ApiResponseType::sendJsonResponse(
                false,
                __('labels.user_not_authenticated'),
                []
            );
        }

        $result = $this->cartService->addToCart($user, $request->validated());

        return ApiResponseType::sendJsonResponse(
            $result['success'],
            $result['message'],
            $result['success'] ? new CartResource($result['data']) : $result['data']
        );
    }

    /**
     * Sync cart items from multiple stores
     */

    public function syncCart(CartSyncRequest $request): JsonResponse
    {
        $user = Auth::user();

        if (!$user) {
            return ApiResponseType::sendJsonResponse(
                false,
                __('labels.user_not_authenticated'),
                []
            );
        }

        $result = $this->cartService->syncMultiStoreCart($user, $request->validated());

        return ApiResponseType::sendJsonResponse(
            $result['success'],
            $result['message'],
            $result['success']
                ? [
                'cart' => new CartResource($result['data']['cart']),
                'synced_items' => $result['data']['synced_items'],
                'failed_items' => $result['data']['failed_items'],
            ]
                : []
        );
    }

    /**
     * Get user's cart
     *
     * Uses the user's most recent address for location data if available.
     * The promo_code is stored in the cart record — once applied via /promos/validate,
     * it persists automatically across address changes and cart refreshes.
     */
    #[QueryParameter('address_id', description: 'Address Id.', type: 'float', example: 1)]
    #[QueryParameter('rush_delivery', description: 'Whether to use rush delivery.', type: 'boolean', example: true)]
    #[QueryParameter('use_wallet', description: 'Whether to use wallet balance for payment.', type: 'boolean', example: true)]
    #[QueryParameter('promo_code', description: 'Promo code to apply discount. Send empty string "" to remove promo.', type: 'string', example: 'SAVE20')]
    #[QueryParameter('latitude', description: 'Latitude of the user location for zone-wise product counts', type: 'float', example: 23.11684540)]
    #[QueryParameter('longitude', description: 'Longitude of the user location for zone-wise product counts', type: 'float', example: 70.02805670)]
    public function getCart(Request $request): JsonResponse
    {
        $user = Auth::user();

        if (!$user) {
            return ApiResponseType::sendJsonResponse(
                false,
                __('labels.user_not_authenticated'),
                []
            );
        }

        // Get latitude and longitude from user's most recent address
        $addressId = $request->input('address_id');

        if (!empty($addressId)) {
            $address = Address::where(['user_id' => $user->id, 'id' => $addressId])->latest()
                ->first();
            if (empty($address) && $addressId != 0) {
                return ApiResponseType::sendJsonResponse(success: false, message: __('labels.address_not_found'), data: []);
            }
            $latitude = $address->latitude ?? null;
            $longitude = $address->longitude ?? null;
        } else {
            $latitude = $request->input('latitude');
            $longitude = $request->input('longitude');
        }

        // Check if rush delivery is requested
        $isRushDelivery = filter_var($request->input('rush_delivery', false), FILTER_VALIDATE_BOOLEAN);

        // Check if wallet payment is requested
        $useWallet = filter_var($request->input('use_wallet', false), FILTER_VALIDATE_BOOLEAN);

        // Resolve promo code from DB cart record (persistent across address changes)
        $userCart = Cart::firstOrCreate(
            ['user_id' => $user->id],
            ['uuid' => \Illuminate\Support\Str::uuid()->toString()]
        );

        if ($request->has('promo_code')) {
            $promoCode = $request->input('promo_code');
            if (empty($promoCode)) {
                $promoCode = null;
            }
            if ($userCart) {
                $userCart->update(['promo' => $promoCode]);
            }
        } else {
            // Not in request - use the saved promo from the cart record
            $promoCode = $userCart?->promo ?? null;
        }

        $result = $this->cartService->getCart(
            user: $user,
            latitude: $latitude,
            longitude: $longitude,
            isRushDelivery: $isRushDelivery,
            useWallet: $useWallet,
            promoCode: $promoCode,
            addressId: $addressId ?? null
        );

        return ApiResponseType::sendJsonResponse(
            success: $result['success'],
            message: $result['message'],
            data: $result['success'] && $result['data'] ? new CartResource($result['data']) : []
        );
    }

    /**
     * Remove item from cart
     */
    public function removeFromCart(int $cartItemId): JsonResponse
    {
        $user = Auth::user();

        if (!$user) {
            return ApiResponseType::sendJsonResponse(
                false,
                __('labels.user_not_authenticated'),
                []
            );
        }

        $result = $this->cartService->removeFromCart($user, $cartItemId);

        return ApiResponseType::sendJsonResponse(
            $result['success'],
            $result['message'],
            $result['success'] && $result['data'] ? new CartResource($result['data']) : []
        );
    }

    /**
     * Get items saved for later
     */
    #[QueryParameter('latitude', description: 'User latitude for location-based filtering.', type: 'float', example: '23.23232801')]
    #[QueryParameter('longitude', description: 'User longitude for location-based filtering.', type: 'float', example: '69.64359362')]
    public function getSaveForLaterItems(Request $request): JsonResponse
    {
        $user = Auth::user();

        if (!$user) {
            return ApiResponseType::sendJsonResponse(
                false,
                __('labels.user_not_authenticated'),
                []
            );
        }

        $saveForLaterItems = $this->cartService->getSaveForLaterCart($user);
        $saveForLaterItems->user_latitude = $request->input('latitude');
        $saveForLaterItems->user_longitude = $request->input('longitude');
        return ApiResponseType::sendJsonResponse(
            success: true,
            message: __('labels.save_for_later_items_fetched_successfully'),
            data: new CartResource($saveForLaterItems) ?? []
        );
    }

    /**
     * Save cart item for later
     */
    public function saveForLater(int $cartItemId): JsonResponse
    {
        $user = Auth::user();

        if (!$user) {
            return ApiResponseType::sendJsonResponse(
                false,
                __('labels.user_not_authenticated'),
                []
            );
        }

        $result = $this->cartService->addToSaveForLater($user, $cartItemId);
        return ApiResponseType::sendJsonResponse(
            $result['success'],
            $result['message'],
            $result['success'] && $result['data'] ? new CartResource($result['data']) : []
        );
    }

    /**
     * Update cart item quantity
     */
    public function updateCartItemQuantity(UpdateCartItemQuantityRequest $request, int $cartItemId): JsonResponse
    {
        $user = Auth::user();

        if (!$user) {
            return ApiResponseType::sendJsonResponse(
                false,
                __('labels.user_not_authenticated'),
                []
            );
        }

        $validated = $request->validated();
        $result = $this->cartService->updateCartItemQuantity($user, $cartItemId, $validated['quantity']);

        return ApiResponseType::sendJsonResponse(
            $result['success'],
            $result['message'],
            $result['success'] && $result['data'] ? new CartResource($result['data']) : $result['data']
        );
    }

    /**
     * Clear entire cart
     */
    public function clearCart(): JsonResponse
    {
        $user = Auth::user();

        if (!$user) {
            return ApiResponseType::sendJsonResponse(
                false,
                __('labels.user_not_authenticated'),
                []
            );
        }

        $result = $this->cartService->clearCart($user);

        // Clear saved promo code from cart when cart is cleared
        if ($result['success']) {
            Cart::where('user_id', $user->id)->update(['promo' => null]);
        }

        return ApiResponseType::sendJsonResponse(
            $result['success'],
            $result['message'],
            $result['data']
        );
    }

}
