<?php

namespace App\Http\Controllers\Api\DeliveryBoy;

use App\Enums\DeliveryBoy\DeliveryBoyAssignmentStatusEnum;
use App\Enums\DeliveryBoy\DeliveryBoyVerificationStatusEnum;
use App\Enums\Order\OrderItemStatusEnum;
use App\Enums\Order\OrderStatusEnum;
use App\Events\Order\OrderStatusUpdated;
use App\Http\Controllers\Controller;
use App\Http\Requests\DeliveryBoy\UpdateOrderItemStatusRequest;
use App\Http\Resources\DeliveryBoy\DeliveryBoyOrderResource;
use App\Models\DeliveryBoy;
use App\Models\DeliveryBoyAssignment;
use App\Models\Order;
use App\Models\OrderItem;
use App\Models\UserFcmToken;
use App\Services\DeliveryZoneService;
use App\Services\FirebaseService;
use App\Services\OrderService;
use App\Types\Api\ApiResponseType;
use Dedoc\Scramble\Attributes\Group;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;
use Illuminate\Validation\ValidationException;

#[Group('DeliveryBoy Orders')]
class DeliveryBoyOrderApiController extends Controller
{
    protected OrderService $orderService;

    public function __construct(OrderService $orderService)
    {
        $this->orderService = $orderService;
    }

    /**
     * Get orders available for the delivery boy
     *
     * @param Request $request
     * @return JsonResponse
     */
    public function getAvailableOrders(Request $request): JsonResponse
    {
        try {
            $user = $request->user();
            $deliveryBoy = $user->deliveryBoy;

            // Get page size from request or use default
            $perPage = $request->input('per_page', 10);

            // Get orders that are in the delivery boy's zone and are available for delivery
            $orders = Order::where('delivery_zone_id', $deliveryBoy->delivery_zone_id)
                ->whereNull('delivery_boy_id')
                ->where('status', OrderStatusEnum::READY_FOR_PICKUP())
                ->withDeliveryBoyEarnings() // Use the scope to load relationships for earnings calculation
                ->with([
                    'items' => function ($query) {
                        $query->whereNot('status', OrderItemStatusEnum::REJECTED());
                    }
                ])->orderBy('created_at', 'desc')
                ->paginate($perPage);

            // Calculate the delivery route for each order
            foreach ($orders->items() as $order) {
                // Get store IDs from order items
                $storeIds = $order->items->pluck('store_id')->unique()->toArray();

                // Calculate delivery route
                $deliveryRoute = DeliveryZoneService::calculateDeliveryRoute(
                    $order->shipping_latitude,
                    $order->shipping_longitude,
                    $storeIds,
                    $order
                );

                // Add delivery route to order
                $order->delivery_route = $deliveryRoute;
            }

            // Create a resource collection
            $resourceCollection = DeliveryBoyOrderResource::collection($orders);

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: __('labels.orders_fetched_successfully'),
                data: [
                    'current_page' => $orders->currentPage(),
                    'last_page' => $orders->lastPage(),
                    'per_page' => $orders->perPage(),
                    'total' => $orders->total(),
                    'from' => $orders->firstItem(),
                    'to' => $orders->lastItem(),
                    'orders' => $resourceCollection,
                ]
            );
        } catch (\Exception $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.something_went_wrong'),
                data: ['error' => $e->getMessage()]
            );
        }
    }

    /**
     * Accept an order
     *
     * @param Request $request
     * @param string $orderId
     * @return JsonResponse
     */
    public function acceptOrder(Request $request, string $orderId): JsonResponse
    {
        try {
            $user = $request->user();
            $deliveryBoy = $user?->deliveryBoy;

            if (!$deliveryBoy) {
                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: __('labels.not_a_delivery_boy'),
                    data: ['code' => 'RIDER_NOT_ELIGIBLE'],
                    status: 403
                );
            }

            $zoneId = null;
            $acceptedOrder = null;
            $eventOrderItem = null;
            $oldStatus = null;
            $wasAlreadyAcceptedBySameRider = false;

            DB::beginTransaction();

            // Revalidate rider eligibility inside the transaction
            $freshRider = DeliveryBoy::where('id', $deliveryBoy->id)
                ->lockForUpdate()
                ->first();

            $riderStatus = is_object($freshRider?->status) ? $freshRider->status->value : ($freshRider?->status ?? '');
            $riderVerification = is_object($freshRider?->verification_status)
                ? $freshRider->verification_status->value
                : ($freshRider?->verification_status ?? '');

            if (
                !$freshRider ||
                $riderStatus !== 'active' ||
                $riderVerification !== DeliveryBoyVerificationStatusEnum::VERIFIED()
            ) {
                DB::rollBack();

                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: 'Rider account is not eligible to accept orders.',
                    data: ['code' => 'RIDER_NOT_ELIGIBLE'],
                    status: 403
                );
            }

            // Atomic row-level lock on the checkout order
            $order = Order::where('id', $orderId)
                ->with([
                    'items' => function ($query) {
                        $query->whereNot('status', OrderItemStatusEnum::REJECTED());
                    },
                    'items.store.seller.user',
                    'sellerOrders',
                    'sellerOrders.seller.user',
                    'user',
                ])
                ->lockForUpdate()
                ->first();

            if (!$order) {
                DB::rollBack();

                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: __('labels.order_not_found_or_not_available'),
                    data: ['code' => 'ORDER_NOT_FOUND'],
                    status: 404
                );
            }

            // Wrong delivery zone
            if ((int) $order->delivery_zone_id !== (int) $freshRider->delivery_zone_id) {
                DB::rollBack();

                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: __('labels.order_not_found_or_not_available'),
                    data: ['code' => 'ORDER_WRONG_ZONE'],
                    status: 403
                );
            }

            // Idempotent repeat accept by the winning rider
            if ((int) $order->delivery_boy_id === (int) $freshRider->id) {
                $wasAlreadyAcceptedBySameRider = true;
                $order->load('deliveryZone');
                $storeIds = $order->items->pluck('store_id')->unique()->toArray();
                $order->delivery_route = DeliveryZoneService::calculateDeliveryRoute(
                    $order->shipping_latitude,
                    $order->shipping_longitude,
                    $storeIds,
                    $order
                );
                DB::commit();

                return ApiResponseType::sendJsonResponse(
                    success: true,
                    message: __('labels.order_accepted_successfully'),
                    data: [
                        'idempotent' => true,
                        'order' => new DeliveryBoyOrderResource($order),
                    ]
                );
            }

            // Already accepted by another rider (First-Accept-Wins loss)
            if ($order->delivery_boy_id !== null) {
                DB::rollBack();

                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: 'This order has already been accepted by another rider.',
                    data: ['code' => 'ORDER_ALREADY_ACCEPTED'],
                    status: 409
                );
            }

            // Order must still be in READY_FOR_PICKUP state
            $currentOrderStatus = is_object($order->status) ? $order->status->value : (string) $order->status;
            if ($currentOrderStatus !== OrderStatusEnum::READY_FOR_PICKUP()) {
                DB::rollBack();

                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: __('labels.order_not_found_or_not_available'),
                    data: [
                        'code' => 'ORDER_NOT_AVAILABLE',
                        'status' => $currentOrderStatus,
                    ],
                    status: 409
                );
            }

            $orderItem = $order->items->first();
            if (
                !$orderItem ||
                !$orderItem->store ||
                !$orderItem->store->seller
            ) {
                DB::rollBack();

                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: __('labels.seller_not_found'),
                    data: []
                );
            }

            // Atomically assign the order exclusively to the winning rider
            $oldStatus = $currentOrderStatus;
            $updatedRows = Order::where('id', $order->id)
                ->whereNull('delivery_boy_id')
                ->where('status', OrderStatusEnum::READY_FOR_PICKUP())
                ->update([
                    'delivery_boy_id' => $freshRider->id,
                    'status' => OrderStatusEnum::ASSIGNED(),
                    'updated_at' => now(),
                ]);

            if ($updatedRows !== 1) {
                DB::rollBack();

                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: 'This order has already been accepted by another rider.',
                    data: ['code' => 'ORDER_ALREADY_ACCEPTED'],
                    status: 409
                );
            }

            $order->refresh();
            $order->load([
                'deliveryZone',
                'items' => function ($query) {
                    $query->whereNot('status', OrderItemStatusEnum::REJECTED());
                },
                'items.store.seller.user',
                'sellerOrders',
                'sellerOrders.seller.user',
                'user',
            ]);

            // Calculate delivery route and earnings
            $storeIds = $order->items->pluck('store_id')->unique()->toArray();
            $order->delivery_route = DeliveryZoneService::calculateDeliveryRoute(
                $order->shipping_latitude,
                $order->shipping_longitude,
                $storeIds,
                $order
            );
            $earnings = $order->delivery_boy_earnings;

            // Prevent duplicate delivery assignment records for this order
            $existingAssignment = DeliveryBoyAssignment::where('order_id', $order->id)
                ->where('assignment_type', 'delivery')
                ->exists();

            if (!$existingAssignment) {
                DeliveryBoyAssignment::create([
                    'order_id' => $order->id,
                    'delivery_boy_id' => $freshRider->id,
                    'assignment_type' => 'delivery',
                    'assigned_at' => now(),
                    'status' => DeliveryBoyAssignmentStatusEnum::ASSIGNED(),
                    'base_fee' => $earnings['breakdown']['base_fee'] ?? 0,
                    'per_store_pickup_fee' => $earnings['breakdown']['per_store_pickup_fee'] ?? 0,
                    'distance_based_fee' => $earnings['breakdown']['distance_based_fee'] ?? 0,
                    'per_order_incentive' => $earnings['breakdown']['per_order_incentive'] ?? 0,
                    'total_earnings' => $earnings['total'] ?? 0,
                ]);
            }

            $zoneId = (int) $order->delivery_zone_id;
            $acceptedOrder = $order;
            $eventOrderItem = $order->items->first();
            $eventOrderItem->sellerOrder = $order->sellerOrders;

            DB::commit();

            // Post-commit side effects ONLY (never fire on rollback)
            if ($eventOrderItem && !$wasAlreadyAcceptedBySameRider) {
                try {
                    event(new OrderStatusUpdated(
                        orderItem: $eventOrderItem,
                        oldStatus: $oldStatus,
                        newStatus: DeliveryBoyAssignmentStatusEnum::ASSIGNED()
                    ));
                } catch (\Throwable $e) {
                    Log::warning('OrderStatusUpdated post-commit dispatch failed on acceptOrder', [
                        'order_id' => $acceptedOrder->id,
                        'error' => $e->getMessage(),
                    ]);
                }

                $this->dispatchOfferCancellation($acceptedOrder->id, $zoneId, $freshRider->id);
            }

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: __('labels.order_accepted_successfully'),
                data: [
                    'order' => new DeliveryBoyOrderResource($acceptedOrder),
                ]
            );
        } catch (ValidationException $e) {
            if (DB::transactionLevel() > 0) {
                DB::rollBack();
            }
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.validation_error') . ": " . $e->getMessage(),
                data: []
            );
        } catch (\Throwable $e) {
            if (DB::transactionLevel() > 0) {
                DB::rollBack();
            }
            Log::error('acceptOrder failed', [
                'order_id' => $orderId,
                'error' => $e->getMessage(),
            ]);
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.something_went_wrong'),
                data: ['error' => $e->getMessage()],
                status: 500
            );
        }
    }

    /**
     * Send data-only offer cancellation FCM message to all eligible riders in the zone
     * (including the winning rider) after order acceptance commits.
     */
    protected function dispatchOfferCancellation(int $orderId, int $zoneId, int $acceptedByRiderId): void
    {
        try {
            $eligibleUserIds = DeliveryBoy::where('delivery_zone_id', $zoneId)
                ->where('status', 'active')
                ->where('verification_status', DeliveryBoyVerificationStatusEnum::VERIFIED())
                ->pluck('user_id')
                ->filter()
                ->unique()
                ->values()
                ->all();

            if (empty($eligibleUserIds)) {
                return;
            }

            $tokens = UserFcmToken::whereIn('user_id', $eligibleUserIds)
                ->pluck('fcm_token')
                ->filter()
                ->unique()
                ->values()
                ->all();

            if (empty($tokens)) {
                return;
            }

            $firebase = app(FirebaseService::class);
            $result = $firebase->sendDataOnlyMessage($tokens, [
                'type' => 'order_offer_cancelled',
                'order_id' => (string) $orderId,
                'reason' => 'accepted',
                'accepted_by_rider_id' => (string) $acceptedByRiderId,
            ]);

            Log::info('order_offer_cancelled dispatch completed', [
                'order_id' => $orderId,
                'zone_id' => $zoneId,
                'token_count' => count($tokens),
                'success' => $result['success'] ?? 0,
                'failure' => $result['failure'] ?? 0,
                'blocked' => $result['blocked'] ?? 0,
            ]);
        } catch (\Throwable $e) {
            Log::warning('order_offer_cancelled dispatch failed', [
                'order_id' => $orderId,
                'error' => $e->getMessage(),
            ]);
        }
    }

    /**
     * Atomically verify shared Delivery OTP (if required) and complete delivery
     * for all eligible items belonging to this checkout order.
     */
    public function deliverOrder(Request $request, string $orderId): JsonResponse
    {
        try {
            $user = $request->user();
            $deliveryBoy = $user?->deliveryBoy;

            if (!$deliveryBoy) {
                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: __('labels.not_a_delivery_boy'),
                    data: ['code' => 'RIDER_NOT_ELIGIBLE'],
                    status: 403
                );
            }

            $otp = $request->input('otp');
            if ($otp !== null && !is_string($otp) && !is_numeric($otp)) {
                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: 'Invalid delivery OTP format.',
                    data: ['code' => 'INVALID_OTP'],
                    status: 422
                );
            }

            $result = $this->orderService->deliverOrderByDeliveryBoy(
                orderId: (int) $orderId,
                deliveryBoyId: (int) $deliveryBoy->id,
                otp: $otp !== null ? (string) $otp : null
            );

            $status = (int) ($result['status'] ?? ($result['success'] ? 200 : 422));
            $data = $result['data'] ?? [];

            if (!empty($result['success']) && isset($data['order'])) {
                $order = $data['order'];
                $storeIds = $order->items->pluck('store_id')->unique()->toArray();
                $order->delivery_route = DeliveryZoneService::calculateDeliveryRoute(
                    $order->shipping_latitude,
                    $order->shipping_longitude,
                    $storeIds,
                    $order
                );
                $data['order'] = new DeliveryBoyOrderResource($order);
            }

            return ApiResponseType::sendJsonResponse(
                success: (bool) $result['success'],
                message: $result['message'] ?? '',
                data: $data,
                status: $status
            );
        } catch (\Throwable $e) {
            Log::error('deliverOrder failed', [
                'order_id' => $orderId,
                'error' => $e->getMessage(),
            ]);

            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.something_went_wrong'),
                data: ['error' => $e->getMessage()],
                status: 500
            );
        }
    }

    /**
     * Get Delivery Boy's Orders
     *
     * @param Request $request
     * @return JsonResponse
     */
    public function getMyOrders(Request $request): JsonResponse
    {
        try {
            $user = $request->user();
            $deliveryBoy = $user->deliveryBoy;

            // Get page size from request or use default
            $perPage = $request->input('per_page', 10);

            // Get status filter from request if provided
            $status = $request->input('status');

            // Validate status if provided
            if ($status && !in_array($status, DeliveryBoyAssignmentStatusEnum::values())) {
                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: __('labels.invalid_status_provided'),
                    data: ['valid_statuses' => DeliveryBoyAssignmentStatusEnum::values()]
                );
            }

            // Get orders assigned to the delivery boy using the delivery_boy_assignments pivot table
            $orders = Order::whereHas('deliveryBoyAssignments', function ($query) use ($deliveryBoy, $status) {
                $query->where('delivery_boy_id', $deliveryBoy->id);

                if ($status) {
                    $query->where('status', $status);
                }
            })
                ->withDeliveryBoyEarnings()
                ->with([
                    'deliveryBoyAssignments' => function ($query) use ($deliveryBoy) {
                        $query->where('delivery_boy_id', $deliveryBoy->id);
                    },
                    'items' => function ($query) {
                        $query->whereNot('status', OrderItemStatusEnum::REJECTED());
                    }
                ])
                ->orderBy('created_at', 'desc')
                ->paginate($perPage);
            // Calculate delivery route for each order
            foreach ($orders->items() as $order) {
                // Get store IDs from order items
                $storeIds = $order->items->pluck('store_id')->unique()->toArray();

                // Calculate delivery route
                $deliveryRoute = DeliveryZoneService::calculateDeliveryRoute(
                    $order->shipping_latitude,
                    $order->shipping_longitude,
                    $storeIds,
                    $order
                );

                // Add delivery route to order
                $order->delivery_route = $deliveryRoute;
            }

            // Create a resource collection
            $resourceCollection = DeliveryBoyOrderResource::collection($orders);

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: __('labels.orders_fetched_successfully'),
                data: [
                    'current_page' => $orders->currentPage(),
                    'last_page' => $orders->lastPage(),
                    'per_page' => $orders->perPage(),
                    'total' => $orders->total(),
                    'from' => $orders->firstItem(),
                    'to' => $orders->lastItem(),
                    'filters' => [
                        'status' => $status ?: 'all',
                        'available_statuses' => DeliveryBoyAssignmentStatusEnum::values()
                    ],
                    'orders' => $resourceCollection,
                ]
            );
        } catch (\Exception $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.something_went_wrong'),
                data: ['error' => $e->getMessage()]
            );
        }
    }

    /**
     * Get order details
     *
     * @param Request $request
     * @param int $orderId
     * @return JsonResponse
     */
    public function getOrderDetails(Request $request, int $orderId): JsonResponse
    {
        try {
            $user = $request->user();
            $deliveryBoy = $user->deliveryBoy;

            // Find the order
            $order = Order::where('id', $orderId)
                ->where('delivery_boy_id', $deliveryBoy->id)
                ->withDeliveryBoyEarnings()
                ->with(['deliveryBoyAssignments' => function ($query) use ($deliveryBoy) {
                    $query->where('delivery_boy_id', $deliveryBoy->id);
                }, 'items' => function ($query) {
                    $query->whereNot('status', OrderItemStatusEnum::REJECTED());
                }])->orderBy('created_at', 'desc')
                ->first();

            if (!$order) {
                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: __('labels.order_not_found_or_not_available'),
                    data: []
                );
            }

            // Calculate delivery route
            $storeIds = $order->items->pluck('store_id')->unique()->toArray();
            $deliveryRoute = DeliveryZoneService::calculateDeliveryRoute(
                $order->shipping_latitude,
                $order->shipping_longitude,
                $storeIds,
                $order
            );

            // Add delivery route to order
            $order->delivery_route = $deliveryRoute;

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: __('labels.order_fetched_successfully'),
                data: [
                    'order' => new DeliveryBoyOrderResource($order)
                ]
            );
        } catch (\Exception $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.something_went_wrong'),
                data: ['error' => $e->getMessage()]
            );
        }
    }

    /**
     * Update order item status
     *
     * @param UpdateOrderItemStatusRequest $request
     * @param int $orderItemId
     * @return JsonResponse
     */
    public function updateOrderItemStatus(UpdateOrderItemStatusRequest $request, int $orderItemId): JsonResponse
    {
        try {

            $user = $request->user();
            $deliveryBoy = $user->deliveryBoy;
            $status = $request->input('status');
            $otp = $request->input('otp');

            // Order-level Delivery OTP requirement & verification are enforced atomically in OrderService
            $result = $this->orderService->updateOrderItemStatusByDeliveryBoy(
                $orderItemId,
                $status,
                $deliveryBoy->id,
                $otp ?? null
            );

            if (!$result['success']) {
                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: $result['message'],
                    data: $result['data']
                );
            }

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: $result['message'],
                data: $result['data']
            );
        } catch (ValidationException $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.validation_error') . ":- " . $e->getMessage(),
                data: ['errors' => $e->errors()]
            );
        } catch (\Exception $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.something_went_wrong') . ":- " . $e->getMessage(),
                data: ['error' => $e->getMessage()]
            );
        }
    }
}
