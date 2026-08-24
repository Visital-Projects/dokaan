<?php

namespace App\Http\Controllers\Api;

use App\Enums\CategoryStatusEnum;
use App\Enums\Product\ProductStatusEnum;
use App\Enums\Product\ProductVarificationStatusEnum;
use App\Http\Controllers\Controller;
use App\Http\Resources\CategoryResource;
use App\Models\FoodCategory;
use App\Models\Product;
use App\Services\DeliveryZoneService;
use App\Enums\Category\CategorySubCategoryFilterEnum;
use Illuminate\Http\Request;
use App\Types\Api\ApiResponseType;
use Illuminate\Http\JsonResponse;
use Illuminate\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;

class FoodCategoryApiController extends Controller
{
    /**
     * Get food categories base api.
     * If slug is not provided, returns root categories.
     */
    public function index(Request $request): JsonResponse
    {
        $request->validate([
            'page' => 'sometimes|integer|min:1',
            'per_page' => 'sometimes|integer|min:1|max:100',
            'latitude' => 'nullable|numeric|between:-90,90',
            'longitude' => 'nullable|numeric|between:-180,180',
            'slug' => 'sometimes|string',
            'search' => 'sometimes|string',
            'home' => 'nullable',
        ]);

        $perPage = (int)$request->input('per_page', 15);
        $includeNoProduct = $request->input('include_no_product', false);

        $query = FoodCategory::query()->with('parent')->where('status', CategoryStatusEnum::ACTIVE());
        if ($request->has('search')) {
            $query->where('title', 'like', '%' . $request->input('search') . '%');
        }
        $homeOnly = filter_var($request->input('home', false), FILTER_VALIDATE_BOOLEAN);

        if ($homeOnly) {
            $query->whereNull('parent_id')
                ->where('is_home_category', true);
        } elseif ($request->has('slug')) {
            $parentCategory = FoodCategory::where('slug', $request->input('slug'))
                ->where('status', CategoryStatusEnum::ACTIVE())
                ->first();
            if (!$parentCategory) {
                return ApiResponseType::sendJsonResponse(true, 'labels.category_fetched_successfully', $this->emptyResponse($perPage));
            }
            $query->where('parent_id', $parentCategory->id);
        } else {
            $query->whereNull('parent_id');
        }

        [$useZoneFilter, $storeIds] = $this->zoneContext(
            $request->input('latitude'),
            $request->input('longitude')
        );
        $this->applyProductsCount($query, $storeIds);

        if ($homeOnly) {
            $allCategories = $query->ordered()->get();
        } else {
            $allCategories = $query->orderBy('title')->get();
        }

        $predicate = $request->has('slug')
            ? function (FoodCategory $cat) { return true; }
            : function (FoodCategory $cat) { return is_null($cat->parent_id); };

        $processed = $this->aggregateImmediateChildrenProducts($allCategories, $predicate, $useZoneFilter, $storeIds);

        if (!$includeNoProduct) {
            $processed = $this->filterNonZeroProducts($processed);
        }

        $paginator = $this->paginateCollection($processed, (int)$request->input('page', 1), $perPage, $request);
        $response = ApiResponseType::responseFromPaginator($paginator);
        return ApiResponseType::sendJsonResponse(true, 'labels.category_fetched_successfully', $response);
    }

    /**
     * Get sub-categories.
     */
    public function subCategories(Request $request): JsonResponse
    {
        $request->validate([
            'page' => 'sometimes|integer|min:1',
            'per_page' => 'sometimes|integer|min:1|max:100',
            'latitude' => 'nullable|numeric|between:-90,90',
            'longitude' => 'nullable|numeric|between:-180,180',
            'filter' => 'nullable|string',
        ]);

        $perPage = (int)$request->input('per_page', 15);
        $filter = $request->input('filter');

        $query = FoodCategory::query()
            ->with('parent')
            ->whereNotNull('parent_id')
            ->where('status', CategoryStatusEnum::ACTIVE());

        if ($filter === CategorySubCategoryFilterEnum::TOP_CATEGORY()) {
            $topCategory = FoodCategory::query()
                ->whereNull('parent_id')
                ->where('status', CategoryStatusEnum::ACTIVE())
                ->first();
            if (!$topCategory) {
                return ApiResponseType::sendJsonResponse(true, 'labels.category_fetched_successfully', $this->emptyResponse($perPage, ['filter' => $filter]));
            }
            $query->where('parent_id', $topCategory->id);
        }

        [$useZoneFilter, $storeIds] = $this->zoneContext(
            $request->input('latitude'),
            $request->input('longitude')
        );
        $this->applyProductsCount($query, $storeIds);

        $filter === CategorySubCategoryFilterEnum::RANDOM()
            ? $query->inRandomOrder()
            : $query->orderBy('title');

        $allCategories = $query->get();

        $processed = $this->aggregateImmediateChildrenProducts($allCategories, function (FoodCategory $cat) {
            return ($cat->children_count ?? 0) > 0;
        }, $useZoneFilter, $storeIds);

        $filtered = $this->filterNonZeroProducts($processed);

        $paginator = $this->paginateCollection($filtered, (int)$request->input('page', 1), $perPage, $request);
        $response = array_merge(ApiResponseType::responseFromPaginator($paginator), ['filter' => $filter]);
        return ApiResponseType::sendJsonResponse(true, 'labels.category_fetched_successfully', $response);
    }

    /**
     * Get categories for sidebar filter.
     */
    public function getCategories(Request $request): JsonResponse
    {
        $idsInput = $request->input('ids');
        if (is_string($idsInput)) {
            $ids = array_filter(array_map('trim', explode(',', $idsInput)), fn($v) => $v !== '');
            $request->merge(['ids' => $ids]);
        }

        $validated = $request->validate([
            'ids' => 'sometimes|array',
            'ids.*' => 'integer|min:1',
            'page' => 'sometimes|integer|min:1',
            'per_page' => 'sometimes|integer|min:1|max:100',
            'latitude' => 'nullable|numeric|between:-90,90',
            'longitude' => 'nullable|numeric|between:-180,180',
        ]);

        $perPage = (int)$request->input('per_page', 15);
        $page = (int)$request->input('page', 1);

        [$useZoneFilter, $storeIds] = $this->zoneContext(
            $request->input('latitude'),
            $request->input('longitude')
        );

        $query = FoodCategory::query()->where('status', CategoryStatusEnum::ACTIVE());
        if (!empty($validated['ids'])) {
            $query->whereIn('id', $validated['ids']);
        }
        $this->applyProductsCount($query, $storeIds);

        $allCategories = $query->orderBy('title')->get();
        $filtered = $this->filterNonZeroProducts($allCategories);

        $paginator = $this->paginateCollection($filtered, $page, $perPage, $request);
        $response = ApiResponseType::responseFromPaginator($paginator);
        return ApiResponseType::sendJsonResponse(true, 'labels.category_fetched_successfully', $response);
    }

    private function zoneContext(?float $lat, ?float $lng): array
    {
        if (is_null($lat) || is_null($lng)) {
            return [false, []];
        }
        $zoneInfo = DeliveryZoneService::getZonesAtPoint($lat, $lng);
        $storeIds = Product::getStoreIdsInZone($zoneInfo);
        return [true, $storeIds];
    }

    private function emptyResponse(int $perPage, array $additional = []): array
    {
        return array_merge([
            'data' => [],
            'pagination' => [
                'current_page' => 1,
                'per_page' => $perPage,
                'total' => 0,
                'last_page' => 1,
            ]
        ], $additional);
    }

    private function applyProductsCount(Builder $query, array $storeIds): void
    {
        if (!empty($storeIds)) {
            $query->withCount([
                'children',
                'products' => function ($q) use ($storeIds) {
                    $q->where('verification_status', ProductVarificationStatusEnum::APPROVED())
                        ->where('status', ProductStatusEnum::ACTIVE())
                        ->whereHas('variants.storeProductVariants', function ($sq) use ($storeIds) {
                            $sq->whereIn('store_id', $storeIds);
                        });
                }
            ]);
            return;
        }
        $query->withCount(['children', 'products']);
    }

    private function aggregateImmediateChildrenProducts(Collection $categories, callable $predicate, bool $useZoneFilter, array $storeIds): Collection
    {
        return $categories->map(function (FoodCategory $cat) use ($predicate, $useZoneFilter, $storeIds) {
            if (!$predicate($cat)) {
                return $cat;
            }
            $subCategoryIds = FoodCategory::where('parent_id', $cat->id)
                ->where('status', CategoryStatusEnum::ACTIVE())
                ->pluck('id');
            if ($subCategoryIds->isEmpty()) {
                return $cat;
            }

            if ($useZoneFilter) {
                $additionalCount = Product::whereIn('category_id', $subCategoryIds)
                    ->where('verification_status', ProductVarificationStatusEnum::APPROVED())
                    ->where('status', ProductStatusEnum::ACTIVE())
                    ->whereHas('variants.storeProductVariants', function ($sq) use ($storeIds) {
                        $sq->whereIn('store_id', $storeIds);
                    })
                    ->count();
            } else {
                $additionalCount = Product::whereIn('category_id', $subCategoryIds)->count();
            }
            $cat->products_count = ($cat->products_count ?? 0) + $additionalCount;
            return $cat;
        });
    }

    private function filterNonZeroProducts(Collection $categories): Collection
    {
        return $categories->filter(function ($cat) {
            return ($cat->products_count ?? 0) > 0;
        })->values();
    }

    private function paginateCollection(Collection $categories, int $page, int $perPage, Request $request): LengthAwarePaginator
    {
        $total = $categories->count();
        $items = $categories->slice(($page - 1) * $perPage, $perPage)->values();
        $resourceItems = $items->map(fn($cat) => new CategoryResource($cat));

        $paginator = new LengthAwarePaginator(
            $resourceItems,
            $total,
            $perPage,
            $page,
            [
                'path' => $request->url(),
                'pageName' => 'page',
            ]
        );
        $paginator->appends($request->query());
        return $paginator;
    }
}
