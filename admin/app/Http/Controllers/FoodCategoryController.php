<?php

namespace App\Http\Controllers;

use App\Enums\AdminPermissionEnum;
use App\Enums\Category\CategoryBackgroundTypeEnum;
use App\Enums\CategoryStatusEnum;
use App\Enums\SpatieMediaCollectionName;
use App\Http\Requests\Category\StoreFoodCategoryRequest;
use App\Http\Requests\Category\UpdateFoodCategoryRequest;
use App\Models\FoodCategory;
use App\Traits\ChecksPermissions;
use App\Traits\PanelAware;
use App\Types\Api\ApiResponseType;
use Illuminate\Auth\Access\AuthorizationException;
use Illuminate\Database\Eloquent\ModelNotFoundException;
use Illuminate\Foundation\Auth\Access\AuthorizesRequests;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;
use Illuminate\View\View;

class FoodCategoryController extends Controller
{
    use ChecksPermissions, PanelAware, AuthorizesRequests;

    protected bool $editPermission = false;
    protected bool $deletePermission = false;
    protected bool $createPermission = false;

    private array $mediaCollections = [
        'image' => SpatieMediaCollectionName::CATEGORY_IMAGE,
        'banner' => SpatieMediaCollectionName::CATEGORY_BANNER,
        'icon' => SpatieMediaCollectionName::CATEGORY_ICON,
        'active_icon' => SpatieMediaCollectionName::CATEGORY_ACTIVE_ICON,
        'background_image' => SpatieMediaCollectionName::CATEGORY_BACKGROUND_IMAGE,
    ];

    public function __construct()
    {
        if ($this->getPanel() === 'admin') {
            $this->editPermission = $this->hasPermission(AdminPermissionEnum::FOOD_CATEGORY_EDIT());
            $this->deletePermission = $this->hasPermission(AdminPermissionEnum::FOOD_CATEGORY_DELETE());
            $this->createPermission = $this->hasPermission(AdminPermissionEnum::FOOD_CATEGORY_CREATE());
        } else {
            // For seller panel, allow edit/delete/create on their own category management
            $this->editPermission = true;
            $this->deletePermission = true;
            $this->createPermission = true;
        }
    }

    /**
     * Display a listing of the resource.
     */
    public function index(): View
    {
        $this->authorize('viewAny', FoodCategory::class);

        $columns = [
            ['data' => 'id', 'name' => 'id', 'title' => __('labels.id')],
            ['data' => 'title', 'name' => 'title', 'title' => __('labels.title')],
            ['data' => 'image', 'name' => 'image', 'title' => __('labels.image')],
            ['data' => 'parent', 'name' => 'parent', 'title' => __('labels.parent')],
            ['data' => 'commission', 'name' => 'commission', 'title' => __('labels.commission')],
            ['data' => 'status', 'name' => 'status', 'title' => __('labels.status')],
            ['data' => 'requires_approval', 'name' => 'requires_approval', 'title' => __('labels.requires_approval')],
            ['data' => 'created_at', 'name' => 'created_at', 'title' => __('labels.created_at')],
            ['data' => 'action', 'name' => 'action', 'title' => __('labels.action'), 'orderable' => false, 'searchable' => false],
        ];

        $editPermission = $this->editPermission;
        $createPermission = $this->createPermission;

        return view($this->panelView('food-categories.index'), compact('columns', 'editPermission', 'createPermission'));
    }

    /**
     * Display sorting page for parent categories.
     */
    public function sort(): View
    {
        $this->authorize('viewAny', FoodCategory::class);
        $parentCategories = FoodCategory::query()
            ->whereNull('parent_id')
            ->where('is_home_category', true)
            ->ordered()
            ->get();

        return view($this->panelView('food-categories.sort'), compact('parentCategories'));
    }

    /**
     * Update sort order of parent categories.
     */
    public function updateSort(Request $request): JsonResponse
    {
        try {
            if (!$this->editPermission) {
                throw new AuthorizationException(__('labels.permission_denied'));
            }

            $request->validate([
                'categories' => 'required|array',
                'categories.*' => 'required|integer|exists:food_categories,id',
            ]);

            DB::beginTransaction();
            foreach ($request->categories as $index => $categoryId) {
                FoodCategory::where('id', $categoryId)->whereNull('parent_id')->update([
                    'sort_order' => $index + 1,
                ]);
            }
            DB::commit();

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: __('labels.sort_order_updated_successfully'),
                data: []
            );
        } catch (ValidationException $e) {
            DB::rollBack();
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.validation_failed'),
                data: $e->errors()
            );
        } catch (AuthorizationException $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.permission_denied'),
                data: []
            );
        } catch (\Exception $e) {
            DB::rollBack();
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.something_went_wrong'),
                data: []
            );
        }
    }

    /**
     * Update the list of parent categories marked as home categories.
     */
    public function updateHomeCategories(Request $request): JsonResponse
    {
        try {
            if (!$this->editPermission) {
                throw new AuthorizationException(__('labels.permission_denied'));
            }

            $validated = $request->validate([
                'home_category_ids' => 'array',
                'home_category_ids.*' => [
                    'integer',
                    'exists:food_categories,id',
                    function ($attribute, $value, $fail) {
                        $category = FoodCategory::find($value);
                        if ($category && !is_null($category->parent_id)) {
                            $fail(__('validation.home_category_must_be_root'));
                        }
                    }
                ],
            ]);

            $selectedIds = collect($validated['home_category_ids'] ?? [])->unique()->values();

            DB::beginTransaction();

            $parentIds = FoodCategory::query()->whereNull('parent_id')->pluck('id');

            FoodCategory::query()
                ->whereIn('id', $parentIds)
                ->update(['is_home_category' => false]);

            if ($selectedIds->isNotEmpty()) {
                FoodCategory::query()
                    ->whereIn('id', $parentIds->intersect($selectedIds))
                    ->update(['is_home_category' => true]);
            }

            DB::commit();

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: __('labels.updated_successfully'),
                data: [
                    'updated_ids' => $selectedIds,
                ]
            );
        } catch (ValidationException $e) {
            DB::rollBack();
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.validation_failed'),
                data: $e->errors()
            );
        } catch (AuthorizationException $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.permission_denied'),
                data: []
            );
        } catch (\Exception $e) {
            DB::rollBack();
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: __('labels.something_went_wrong'),
                data: []
            );
        }
    }

    /**
     * Store a newly created resource in storage.
     */
    public function store(StoreFoodCategoryRequest $request): JsonResponse
    {
        try {
            $this->authorize('create', FoodCategory::class);
            $validated = $request->validated();

            if (empty($request->status)) {
                $validated['status'] = CategoryStatusEnum::INACTIVE();
            }
            if (empty($request->requires_approval)) {
                $validated['requires_approval'] = false;
            }

            $category = FoodCategory::create($validated);

            $this->handleFileUploadsForStore($request, $category);

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: 'labels.category_created_successfully',
                data: $category,
                status: 201
            );
        } catch (ValidationException $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: 'labels.validation_failed',
                data: $e->errors(),
                status: 422
            );
        } catch (AuthorizationException) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: 'labels.permission_denied',
                data: [],
            );
        }
    }

    /**
     * Display the specified resource.
     */
    public function show($id): JsonResponse
    {
        try {
            $category = FoodCategory::findOrFail($id);
            return ApiResponseType::sendJsonResponse(
                success: true,
                message: 'labels.category_retrieved_successfully',
                data: $category->load('parent')
            );
        } catch (ModelNotFoundException) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: 'labels.category_not_found'
            );
        }
    }

    /**
     * Update the specified resource in storage.
     */
    public function update(UpdateFoodCategoryRequest $request, $id): JsonResponse
    {
        try {
            $category = FoodCategory::findOrFail($id);
            $this->authorize('update', $category);
            $validated = $request->validated();

            if (empty($request->status)) {
                $validated['status'] = CategoryStatusEnum::INACTIVE();
            }
            if (empty($request->requires_approval)) {
                $validated['requires_approval'] = false;
            }

            $this->handleBackgroundTypeLogic($validated, $category);

            $category->update($validated);

            $this->handleFileUploadsForUpdate($request, $category);

            return ApiResponseType::sendJsonResponse(
                success: true,
                message: 'labels.category_updated_successfully',
                data: $category
            );
        } catch (ModelNotFoundException) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: 'labels.category_not_found',
                data: [],
                status: 404
            );
        } catch (ValidationException $e) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: 'labels.validation_failed',
                data: $e->errors(),
                status: 422
            );
        } catch (AuthorizationException) {
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: 'labels.permission_denied',
                data: [],
            );
        }
    }

    /**
     * Remove the specified resource from storage.
     */
    public function destroy($id): JsonResponse
    {
        try {
            DB::beginTransaction();
            $category = FoodCategory::findOrFail($id);
            $this->authorize('delete', $category);

            if ($category->products()->exists()) {
                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: 'messages.category_cannot_be_deleted_with_products',
                );
            }
            if ($category->children()->whereHas('products')->exists()) {
                return ApiResponseType::sendJsonResponse(
                    success: false,
                    message: 'messages.category_cannot_be_deleted_with_products',
                );
            }

            $category->delete();
            $category->clearMediaCollection('category');
            $category->clearMediaCollection('banner');
            $category->clearMediaCollection('icon');
            $category->clearMediaCollection('active_icon');
            $category->clearMediaCollection('background_image');
            $category->children()->update(['parent_id' => null]);
            DB::commit();
            return ApiResponseType::sendJsonResponse(
                success: true,
                message: 'labels.category_deleted_successfully',
            );
        } catch (ModelNotFoundException) {
            DB::rollBack();
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: 'labels.category_not_found',
                status: 404
            );
        } catch (AuthorizationException) {
            DB::rollBack();
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: 'labels.permission_denied',
                data: [],
            );
        } catch (\Exception $e) {
            DB::rollBack();
            return ApiResponseType::sendJsonResponse(
                success: false,
                message: $e->getMessage(),
                data: ['error' => $e->getMessage()],
            );
        }
    }

    private function handleFileUploadsForStore(StoreFoodCategoryRequest $request, FoodCategory $category): void
    {
        foreach ($this->mediaCollections as $requestField => $collectionName) {
            if ($request->hasFile($requestField)) {
                $collectionValue = is_callable($collectionName) ? $collectionName() : $collectionName;
                $category->addMediaFromRequest($requestField)->toMediaCollection($collectionValue);
            }
        }
    }

    private function handleFileUploadsForUpdate(UpdateFoodCategoryRequest $request, FoodCategory $category): void
    {
        foreach ($this->mediaCollections as $requestField => $collectionName) {
            $collectionValue = is_callable($collectionName) ? $collectionName() : $collectionName;

            if ($request->hasFile($requestField)) {
                $this->handleSingleFileUpload($request, $category, $requestField, $collectionValue);
            } else {
                $this->removeMediaFromCollection($category, $collectionValue);
            }
        }
    }

    private function handleSingleFileUpload(UpdateFoodCategoryRequest $request, FoodCategory $category, string $requestField, string $collectionName): void
    {
        $newFile = $request->file($requestField);
        $existingMedia = $category->getFirstMedia($collectionName);
        $newFileName = $newFile->getClientOriginalName();

        if (!$existingMedia || $existingMedia->file_name !== $newFileName) {
            $category->addMedia($newFile)->toMediaCollection($collectionName);
        }
    }

    private function removeMediaFromCollection(FoodCategory $category, string $collectionName): void
    {
        $existingMedia = $category->getFirstMedia($collectionName);
        if ($existingMedia) {
            $existingMedia->delete();
        }
    }

    private function handleBackgroundTypeLogic(array &$validated, FoodCategory $category): void
    {
        if (isset($validated['background_type'])) {
            if ($validated['background_type'] === CategoryBackgroundTypeEnum::IMAGE()) {
                $validated['background_color'] = null;
            }
            if ($validated['background_type'] === CategoryBackgroundTypeEnum::COLOR()) {
                $this->removeMediaFromCollection($category, SpatieMediaCollectionName::CATEGORY_BACKGROUND_IMAGE());
            }
        }
    }

    public function getCategories(Request $request): JsonResponse
    {
        $this->authorize('viewAny', FoodCategory::class);

        $draw = $request->get('draw');
        $start = $request->get('start');
        $length = $request->get('length');
        $searchValue = $request->get('search')['value'] ?? '';

        $orderColumnIndex = $request->get('order')[0]['column'] ?? 0;
        $orderDirection = $request->get('order')[0]['dir'] ?? 'asc';

        $columns = ['id', 'title', 'description', 'status', 'created_at'];
        $orderColumn = $columns[$orderColumnIndex] ?? 'id';

        $query = FoodCategory::with('parent');

        $totalRecords = FoodCategory::count();
        $filteredRecords = $totalRecords;

        if (!empty($searchValue)) {
            $query->where(function ($q) use ($searchValue) {
                $q->where('title', 'like', "%{$searchValue}%")
                    ->orWhere('description', 'like', "%{$searchValue}%")
                    ->orWhereHas('parent', function ($q) use ($searchValue) {
                        $q->where('title', 'like', "%{$searchValue}%");
                    });
            });
            $filteredRecords = $query->count();
        }

        $data = $query
            ->orderBy($orderColumn, $orderDirection)
            ->skip($start)
            ->take($length)
            ->get()
            ->map(function ($category) {
                return [
                    'id' => $category->id,
                    'title' => $category->title,
                    'image' => view('partials.image', ['image' => (!empty($category->image) ? $category->image : asset('assets/images/category-placeholder.png')), 'title' => $category->title])->render(),
                    'status' => view('partials.status', ['status' => $category->status ?? ""])->render(),
                    'requires_approval' => '<span class="badge text-uppercase ' . ($category->requires_approval == 1 ? "bg-info-lt" : "bg-warning-lt") . '">' . ($category->requires_approval == 1 ? __('labels.required') : __('labels.not_required')) . '</span>',
                    'created_at' => $category->created_at->format('Y-m-d'),
                    'parent' => $category->parent ? $category->parent->title : 'N/A',
                    'commission' => (max($category->commission, 0)) . '%',
                    'action' => view('partials.actions', [
                        'modelName' => 'food-category', // model name for action links
                        'id' => $category->id,
                        'title' => $category->title,
                        'mode' => 'model_view',
                        'editPermission' => $this->editPermission,
                        'deletePermission' => $this->deletePermission
                    ])->render(),
                ];
            })
            ->toArray();

        return response()->json([
            'draw' => intval($draw),
            'recordsTotal' => $totalRecords,
            'recordsFiltered' => $filteredRecords,
            'data' => $data,
        ]);
    }

    public function search(Request $request): JsonResponse
    {
        $query = $request->input('search');
        $exceptId = $request->input('exceptId');
        $findId = $request->input('find_id');
        $type = $request->input('type');

        if ($findId) {
            $categories = FoodCategory::where('id', $findId)
                ->select('id', 'title')
                ->where('status', CategoryStatusEnum::ACTIVE())
                ->get();
        } else if (!empty($type) && $type == 'root') {
            $query = $request->input('q');
            $categories = FoodCategory::where('title', 'LIKE', '%' . $query . '%')
                ->select('id', 'title')
                ->where('parent_id', null)
                ->where('status', CategoryStatusEnum::ACTIVE())
                ->get();
        } else {
            $categories = FoodCategory::where('title', 'like', "%{$query}%")
                ->select('id', 'title')
                ->when($exceptId, function ($q) use ($exceptId) {
                    $q->where('id', '!=', $exceptId);
                })
                ->where('status', CategoryStatusEnum::ACTIVE())
                ->get();
        }

        $results = $categories->map(function ($category) {
            return [
                'id' => $category->id,
                'value' => $category->id,
                'text' => $category->title,
            ];
        });

        return response()->json($results);
    }
}
