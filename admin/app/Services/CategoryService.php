<?php

namespace App\Services;

use App\Enums\CategoryStatusEnum;
use App\Models\Category;

class CategoryService
{
    public static function getCategoriesWithParent(?array $allowedCategoryIds = null, bool $isFood = false)
    {
        $model = $isFood ? \App\Models\FoodCategory::class : Category::class;
        $query = $model::select('id', 'parent_id', 'title', 'requires_approval')
            ->where('status', CategoryStatusEnum::ACTIVE());

        if (!is_null($allowedCategoryIds)) {
            $query->whereIn('id', $allowedCategoryIds);
        }

        return $query->get()->map(function ($category) {
            return [
                'id' => (string) $category->id,
                'parent' => $category->parent_id ? (string) $category->parent_id : '#',
                'text' => $category->title . ($category->requires_approval ? ' <small class="text-azure">(Requires Admin Approval)</small>' : ''),
            ];
        });
    }

    public static function resolveAllowedCategoryIds(array $assignedIds, bool $isFood = false): array
    {
        $resolvedIds = [];
        foreach ($assignedIds as $id) {
            $resolvedIds[] = (int) $id;
            $resolvedIds = array_merge($resolvedIds, self::getDescendantCategoryIds((int) $id, $isFood));
            $resolvedIds = array_merge($resolvedIds, self::getAncestorCategoryIds((int) $id, $isFood));
        }
        return array_values(array_unique($resolvedIds));
    }

    private static function getDescendantCategoryIds(int $categoryId, bool $isFood = false): array
    {
        $model = $isFood ? \App\Models\FoodCategory::class : Category::class;
        $childIds = [];
        $children = $model::where('parent_id', $categoryId)->pluck('id')->toArray();
        foreach ($children as $childId) {
            $childIds[] = (int) $childId;
            $childIds = array_merge($childIds, self::getDescendantCategoryIds((int) $childId, $isFood));
        }
        return $childIds;
    }

    private static function getAncestorCategoryIds(int $categoryId, bool $isFood = false): array
    {
        $model = $isFood ? \App\Models\FoodCategory::class : Category::class;
        $parentIds = [];
        $cat = $model::find($categoryId);
        if ($cat && $cat->parent_id) {
            $parentIds[] = (int) $cat->parent_id;
            $parentIds = array_merge($parentIds, self::getAncestorCategoryIds((int) $cat->parent_id, $isFood));
        }
        return $parentIds;
    }
}
