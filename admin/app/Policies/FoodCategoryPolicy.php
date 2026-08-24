<?php

namespace App\Policies;

use App\Enums\AdminPermissionEnum;
use App\Enums\DefaultSystemRolesEnum;
use App\Enums\SellerPermissionEnum;
use App\Models\FoodCategory;
use App\Models\User;
use App\Traits\ChecksPermissions;

class FoodCategoryPolicy
{
    use ChecksPermissions;

    /**
     * Determine whether the user can view any models.
     */
    public function viewAny(User $user): bool
    {
        // If accessing admin panel, use admin permissions
        if ($this->getPanel() === 'admin') {
            return $this->hasPermission(AdminPermissionEnum::FOOD_CATEGORY_VIEW());
        }

        // Grocery seller cannot access food categories:
        $seller = $user->seller();
        if ($seller !== null) {
            if (!$seller->isFood()) {
                return false; // Grocery seller cannot view food categories
            }
            return $user->hasRole(DefaultSystemRolesEnum::SELLER()) ||
                $this->hasPermission(SellerPermissionEnum::CATEGORY_VIEW());
        }

        return false;
    }

    /**
     * Determine whether the user can view the model.
     */
    public function view(User $user, FoodCategory $category): bool
    {
        return false;
    }

    /**
     * Determine whether the user can create models.
     */
    public function create(User $user): bool
    {
        if ($this->getPanel() === 'admin') {
            return $this->hasPermission(AdminPermissionEnum::FOOD_CATEGORY_CREATE());
        }

        // Grocery seller cannot access
        $seller = $user->seller();
        if ($seller !== null) {
            if (!$seller->isFood()) {
                return false;
            }
            return $user->hasRole(DefaultSystemRolesEnum::SELLER());
        }

        return false;
    }

    /**
     * Determine whether the user can update the model.
     */
    public function update(User $user, FoodCategory $category): bool
    {
        if ($this->getPanel() === 'admin') {
            return $this->hasPermission(AdminPermissionEnum::FOOD_CATEGORY_EDIT());
        }

        $seller = $user->seller();
        if ($seller !== null) {
            if (!$seller->isFood()) {
                return false;
            }
            return $user->hasRole(DefaultSystemRolesEnum::SELLER());
        }

        return false;
    }

    /**
     * Determine whether the user can delete the model.
     */
    public function delete(User $user, FoodCategory $category): bool
    {
        if ($this->getPanel() === 'admin') {
            return $this->hasPermission(AdminPermissionEnum::FOOD_CATEGORY_DELETE());
        }

        $seller = $user->seller();
        if ($seller !== null) {
            if (!$seller->isFood()) {
                return false;
            }
            return $user->hasRole(DefaultSystemRolesEnum::SELLER());
        }

        return false;
    }
}
