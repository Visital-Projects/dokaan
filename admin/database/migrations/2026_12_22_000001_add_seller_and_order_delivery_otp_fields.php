<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('sellers') && !Schema::hasColumn('sellers', 'delivery_otp_enabled')) {
            Schema::table('sellers', function (Blueprint $table) {
                $table->boolean('delivery_otp_enabled')->default(false)->after('visibility_status');
            });
        }

        if (Schema::hasTable('orders')) {
            Schema::table('orders', function (Blueprint $table) {
                if (!Schema::hasColumn('orders', 'delivery_otp_required')) {
                    $table->boolean('delivery_otp_required')->default(false)->after('status');
                }
                if (!Schema::hasColumn('orders', 'delivery_otp_encrypted')) {
                    $table->text('delivery_otp_encrypted')->nullable()->after('delivery_otp_required');
                }
                if (!Schema::hasColumn('orders', 'delivery_otp_hash')) {
                    $table->string('delivery_otp_hash', 64)->nullable()->after('delivery_otp_encrypted');
                }
                if (!Schema::hasColumn('orders', 'delivery_otp_verified_at')) {
                    $table->timestamp('delivery_otp_verified_at')->nullable()->after('delivery_otp_hash');
                }
                if (!Schema::hasColumn('orders', 'delivery_otp_expires_at')) {
                    $table->timestamp('delivery_otp_expires_at')->nullable()->after('delivery_otp_verified_at');
                }
                if (!Schema::hasColumn('orders', 'delivery_otp_attempts')) {
                    $table->unsignedTinyInteger('delivery_otp_attempts')->default(0)->after('delivery_otp_expires_at');
                }
            });
        }
    }

    public function down(): void
    {
        if (Schema::hasTable('orders')) {
            $columns = array_filter([
                Schema::hasColumn('orders', 'delivery_otp_required') ? 'delivery_otp_required' : null,
                Schema::hasColumn('orders', 'delivery_otp_encrypted') ? 'delivery_otp_encrypted' : null,
                Schema::hasColumn('orders', 'delivery_otp_hash') ? 'delivery_otp_hash' : null,
                Schema::hasColumn('orders', 'delivery_otp_verified_at') ? 'delivery_otp_verified_at' : null,
                Schema::hasColumn('orders', 'delivery_otp_expires_at') ? 'delivery_otp_expires_at' : null,
                Schema::hasColumn('orders', 'delivery_otp_attempts') ? 'delivery_otp_attempts' : null,
            ]);
            if (!empty($columns)) {
                Schema::table('orders', function (Blueprint $table) use ($columns) {
                    $table->dropColumn($columns);
                });
            }
        }

        if (Schema::hasTable('sellers') && Schema::hasColumn('sellers', 'delivery_otp_enabled')) {
            Schema::table('sellers', function (Blueprint $table) {
                $table->dropColumn('delivery_otp_enabled');
            });
        }
    }
};
