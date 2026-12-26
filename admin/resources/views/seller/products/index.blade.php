@extends('layouts.seller.app', ['page' => $menuSeller['products']['active'] ?? "", 'sub_page' => $menuSeller['products']['route']['products']['sub_active']])

@section('title', __('labels.products'))

@section('header_data')
    @php
        $page_title = __('labels.products');
        $page_pretitle = __('labels.seller') . " " . __('labels.products');
    @endphp
@endsection

@php
    $breadcrumbs = [
        ['title' => __('labels.home'), 'url' => route('seller.dashboard')],
        ['title' => __('labels.products'), 'url' => '']
    ];
@endphp

@section('seller-content')
    <style>
        .delivery-otp-control {
            display: inline-flex;
            align-items: center;
            gap: 8px;
            height: var(--tblr-btn-height, 36px);
            min-height: 36px;
            padding: 0 12px;
            margin: 0;
            border: 1px solid var(--tblr-border-color, #d6d9df);
            border-radius: var(--tblr-btn-border-radius, var(--tblr-border-radius, 4px));
            background-color: var(--tblr-bg-surface, #ffffff);
            color: var(--tblr-body-color, #1e293b);
            font-size: var(--tblr-btn-font-size, 0.875rem);
            font-weight: 500;
            line-height: 1;
            white-space: nowrap;
            cursor: pointer;
            user-select: none;
            transition: border-color 180ms ease, background-color 180ms ease, box-shadow 180ms ease;
        }

        .delivery-otp-control:hover {
            border-color: var(--tblr-border-color-translucent, #94a3b8);
        }

        .delivery-otp-control.is-on {
            border-color: #16a34a;
            background-color: rgba(22, 163, 74, 0.06);
        }

        [data-bs-theme="dark"] .delivery-otp-control {
            background-color: var(--tblr-bg-surface, #1f2937);
            border-color: var(--tblr-border-color, #374151);
            color: var(--tblr-body-color, #e5e7eb);
        }

        [data-bs-theme="dark"] .delivery-otp-control.is-on {
            border-color: #22c55e;
            background-color: rgba(34, 197, 94, 0.14);
        }

        .delivery-otp-input {
            position: absolute;
            width: 1px;
            height: 1px;
            padding: 0;
            margin: -1px;
            overflow: hidden;
            clip: rect(0, 0, 0, 0);
            white-space: nowrap;
            border: 0;
        }

        .delivery-otp-control:focus-within {
            box-shadow: 0 0 0 0.2rem rgba(22, 163, 74, 0.25);
        }

        .delivery-otp-control.is-off:focus-within {
            box-shadow: 0 0 0 0.2rem rgba(100, 116, 139, 0.25);
        }

        .delivery-otp-icon {
            flex-shrink: 0;
            color: #64748b;
            transition: color 180ms ease;
        }

        .delivery-otp-control.is-on .delivery-otp-icon {
            color: #16a34a;
        }

        [data-bs-theme="dark"] .delivery-otp-control.is-on .delivery-otp-icon {
            color: #4ade80;
        }

        .delivery-otp-label {
            font-weight: 500;
            color: var(--tblr-body-color, #1e293b);
        }

        .delivery-otp-track {
            position: relative;
            display: inline-block;
            width: 42px;
            height: 24px;
            flex-shrink: 0;
            border-radius: 999px;
            background-color: #94a3b8;
            transition: background-color 180ms ease;
        }

        [data-bs-theme="dark"] .delivery-otp-track {
            background-color: #4b5563;
        }

        .delivery-otp-control.is-on .delivery-otp-track {
            background-color: #16a34a;
        }

        .delivery-otp-thumb {
            position: absolute;
            top: 3px;
            left: 3px;
            width: 18px;
            height: 18px;
            border-radius: 50%;
            background-color: #ffffff;
            box-shadow: 0 1px 2px rgba(0, 0, 0, 0.22);
            transition: transform 180ms ease;
        }

        .delivery-otp-control.is-on .delivery-otp-thumb {
            transform: translateX(18px);
        }

        .delivery-otp-state {
            display: inline-block;
            min-width: 28px;
            text-align: center;
            font-size: 0.75rem;
            font-weight: 700;
            letter-spacing: 0.03em;
            color: #64748b;
            transition: color 180ms ease;
        }

        .delivery-otp-control.is-on .delivery-otp-state {
            color: #16a34a;
        }

        [data-bs-theme="dark"] .delivery-otp-control.is-on .delivery-otp-state {
            color: #4ade80;
        }

        .delivery-otp-spinner {
            width: 14px;
            height: 14px;
            border-width: 2px;
            flex-shrink: 0;
            color: #16a34a;
        }

        .delivery-otp-control.is-loading {
            cursor: wait;
        }

        @media (max-width: 575.98px) {
            .delivery-otp-control {
                height: 36px;
                padding: 0 10px;
                gap: 6px;
                font-size: 0.8125rem;
            }
        }
    </style>
    <div class="page-wrapper">

        <div class="page-body">
            <div class="row row-cards">
                <div class="col-12">
                    <div class="card">
                        <div class="card-header">
                            <div>
                                <h3 class="card-title">{{ __('labels.products') }}</h3>
                                <x-breadcrumb :items="$breadcrumbs"/>
                            </div>
                            <div class="card-actions">
                                <div class="row g-2 align-items-center">
                                    <div class="col-auto">
                                        <label class="delivery-otp-control {{ !empty($deliveryOtpEnabled) ? 'is-on' : 'is-off' }}"
                                               for="sellerDeliveryOtpToggle"
                                               id="delivery-otp-toggle-wrapper"
                                               title="Require a single Delivery OTP on future checkout orders">
                                            <input class="delivery-otp-input"
                                                   type="checkbox"
                                                   role="switch"
                                                   id="sellerDeliveryOtpToggle"
                                                   aria-checked="{{ !empty($deliveryOtpEnabled) ? 'true' : 'false' }}"
                                                   data-url="{{ route('seller.products.delivery-otp-toggle') }}"
                                                   data-csrf="{{ csrf_token() }}"
                                                   {{ !empty($deliveryOtpEnabled) ? 'checked' : '' }}>
                                            <svg xmlns="http://www.w3.org/2000/svg"
                                                 class="delivery-otp-icon"
                                                 width="18" height="18" viewBox="0 0 24 24"
                                                 fill="none" stroke="currentColor" stroke-width="2"
                                                 stroke-linecap="round" stroke-linejoin="round"
                                                 aria-hidden="true">
                                                <path stroke="none" d="M0 0h24v24H0z" fill="none"/>
                                                <path d="M11.46 20.846a12 12 0 0 1 -7.96 -14.846a12 12 0 0 0 8.5 -3a12 12 0 0 0 8.5 3a12 12 0 0 1 -.09 7.06"/>
                                                <path d="M15 19l2 2l4 -4"/>
                                            </svg>
                                            <span class="delivery-otp-label">Delivery OTP</span>
                                            <span class="delivery-otp-track" aria-hidden="true">
                                                <span class="delivery-otp-thumb"></span>
                                            </span>
                                            <span class="delivery-otp-state" id="sellerDeliveryOtpState">{{ !empty($deliveryOtpEnabled) ? 'ON' : 'OFF' }}</span>
                                            <span class="spinner-border spinner-border-sm delivery-otp-spinner d-none" id="sellerDeliveryOtpSpinner" role="status" aria-hidden="true"></span>
                                        </label>
                                    </div>
                                    @if($createPermission ?? false)
                                        <div class="col-auto">
                                            @if($productCreateLimitReached ?? false)
                                                <button type="button"
                                                        class="btn btn-outline-primary d-none d-sm-inline-block"
                                                        disabled>
                                                    <svg xmlns="http://www.w3.org/2000/svg" class="icon" width="24"
                                                         height="24"
                                                         viewBox="0 0 24 24" stroke-width="2" stroke="currentColor"
                                                         fill="none"
                                                         stroke-linecap="round" stroke-linejoin="round">
                                                        <path stroke="none" d="M0 0h24v24H0z" fill="none"/>
                                                        <path d="M12 5l0 14"/>
                                                        <path d="M5 12l14 0"/>
                                                    </svg>
                                                    {{ __('labels.bulk_upload') }}
                                                </button>
                                            @else
                                                <a href="{{ route('seller.products.bulk-upload') }}"
                                                   class="btn btn-outline-primary d-none d-sm-inline-block">
                                                    <svg xmlns="http://www.w3.org/2000/svg" class="icon" width="24"
                                                         height="24"
                                                         viewBox="0 0 24 24" stroke-width="2" stroke="currentColor"
                                                         fill="none"
                                                         stroke-linecap="round" stroke-linejoin="round">
                                                        <path stroke="none" d="M0 0h24v24H0z" fill="none"/>
                                                        <path d="M12 5l0 14"/>
                                                        <path d="M5 12l14 0"/>
                                                    </svg>
                                                    {{ __('labels.bulk_upload') }}
                                                </a>
                                            @endif
                                        </div>
                                        <div class="col-auto">
                                            @if($productCreateLimitReached ?? false)
                                                <button type="button" class="btn btn-primary d-none d-sm-inline-block"
                                                        disabled>
                                                    <svg xmlns="http://www.w3.org/2000/svg" class="icon" width="24"
                                                         height="24"
                                                         viewBox="0 0 24 24" stroke-width="2" stroke="currentColor"
                                                         fill="none"
                                                         stroke-linecap="round" stroke-linejoin="round">
                                                        <path stroke="none" d="M0 0h24v24H0z" fill="none"/>
                                                        <path d="M12 5l0 14"/>
                                                        <path d="M5 12l14 0"/>
                                                    </svg>
                                                    {{ __('labels.add_new_product') }}
                                                </button>
                                            @else
                                                <a href="{{ route('seller.products.create') }}"
                                                   class="btn btn-primary d-none d-sm-inline-block">
                                                    <svg xmlns="http://www.w3.org/2000/svg" class="icon" width="24"
                                                         height="24"
                                                         viewBox="0 0 24 24" stroke-width="2" stroke="currentColor"
                                                         fill="none"
                                                         stroke-linecap="round" stroke-linejoin="round">
                                                        <path stroke="none" d="M0 0h24v24H0z" fill="none"/>
                                                        <path d="M12 5l0 14"/>
                                                        <path d="M5 12l14 0"/>
                                                    </svg>
                                                    {{ __('labels.add_new_product') }}
                                                </a>
                                            @endif
                                        </div>
                                    @endif
                                    <div class="col-auto">
                                        <button class="btn btn-outline-primary" id="refresh">
                                            <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"
                                                 viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"
                                                 stroke-linecap="round" stroke-linejoin="round"
                                                 class="icon icon-tabler icons-tabler-outline icon-tabler-refresh">
                                                <path stroke="none" d="M0 0h24v24H0z" fill="none"/>
                                                <path d="M20 11a8.1 8.1 0 0 0 -15.5 -2m-.5 -4v4h4"/>
                                                <path d="M4 13a8.1 8.1 0 0 0 15.5 2m.5 4v-4h-4"/>
                                            </svg>
                                            {{ __('labels.refresh') }}
                                        </button>
                                    </div>
                                </div>
                            </div>
                        </div>
                        @if($productCreateLimitReached ?? false)
                            <div class="card-body border-top py-3">
                                <div class="alert alert-warning mb-0 mx-3" role="alert">
                                    {{ $productCreateLimitMessage }}
                                </div>
                            </div>
                        @endif
                        <div class="card-table">
                            <div class="card-actions mt-3 ms-2">
                                <div class="row g-2">
                                    <div class="col-auto">
                                        <select class="form-select" id="productTypeFilter">
                                            <option value="">{{ __('labels.product_type') }}</option>
                                            @foreach(\App\Enums\Product\ProductTypeEnum::values() as $type)
                                                <option value="{{ $type }}">{{ ucfirst($type) }}</option>
                                            @endforeach
                                        </select>
                                    </div>
                                    <div class="col-auto">
                                        <select class="form-select" id="productStatusFilter">
                                            <option value="">{{ __('labels.product_status') }}</option>
                                            @foreach(\App\Enums\Product\ProductStatusEnum::values() as $type)
                                                <option value="{{ $type }}">{{ ucfirst($type) }}</option>
                                            @endforeach
                                        </select>
                                    </div>
                                    <div class="col-auto">
                                        <select class="form-select" id="productVerificationStatusFilter">
                                            <option value="">{{ __('labels.verification_status') }}</option>
                                            @foreach(\App\Enums\Product\ProductVarificationStatusEnum::values() as $type)
                                                <option
                                                    value="{{ $type }}">{{ ucfirst(\Illuminate\Support\Str::replace("_", " ",$type)) }}</option>
                                            @endforeach
                                        </select>
                                    </div>
                                    <div class="col-auto">
                                        <select class="form-select" id="productFilter">
                                            <option value="">{{ __('labels.product_filter') }}</option>
                                            @foreach(\App\Enums\Product\ProductFilterEnum::values() as $filter)
                                                <option
                                                    value="{{ $filter }}">{{ ucfirst(\Illuminate\Support\Str::replace("_", " ",$filter)) }}</option>
                                            @endforeach
                                        </select>
                                    </div>
                                    <div class="col-auto">
                                        <select class="form-select" id="productCategoryFilter"
                                                placeholder="{{ __('labels.category') }}">
                                        </select>
                                    </div>
                                </div>
                            </div>
                            <div class="row w-full p-3">
                                <x-datatable id="products-table" :columns="$columns"
                                             route="{{ route('seller.products.datatable') }}"
                                             :options="['order' => [[0, 'desc']],'pageLength' => 10,]"/>
                            </div>
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </div>

    <div class="offcanvas offcanvas-end" tabindex="-1" id="view-product-offcanvas" aria-labelledby="offcanvasEndLabel">
        <div class="offcanvas-header">
            <h2 class="offcanvas-title" id="offcanvasEndLabel">Product Details</h2>
            <button type="button" class="btn-close text-reset" data-bs-dismiss="offcanvas" aria-label="Close"></button>
        </div>
        <div class="offcanvas-body">
            <div class="card card-sm border-0">
                <label class="fw-medium pb-1">Image</label>
                <div class="img-box-200px-h card-img">
                    <img id="product-image" src=""/>
                </div>
                <div class="card-body px-0">
                    <div>
                        <h4 id="product-name" class="fs-3"></h4>
                        <p id="product-description" class="fs-4"></p>
                        <p class="col-md-8 d-flex justify-content-between">Status: <span id="product-status"
                                                                                         class="badge bg-green-lt text-uppercase fw-medium"></span>
                        </p>
                        <p class="col-md-8 d-flex justify-content-between">Category: <span id="product-category"
                                                                                           class="fw-medium"></span>
                        </p>
                    </div>
                </div>
            </div>
        </div>
    </div>
@endsection
@push('scripts')
    <script src="{{hyperAsset('assets/js/product.js')}}" defer></script>
    <script>
        document.addEventListener('DOMContentLoaded', function () {
            const toggle = document.getElementById('sellerDeliveryOtpToggle');
            const wrapper = document.getElementById('delivery-otp-toggle-wrapper');
            const stateLabel = document.getElementById('sellerDeliveryOtpState');
            const spinner = document.getElementById('sellerDeliveryOtpSpinner');
            if (!toggle || !wrapper) return;

            let inFlight = false;

            const showToast = (message, isSuccess) => {
                if (typeof Toast !== 'undefined' && Toast.fire) {
                    Toast.fire({ icon: isSuccess ? 'success' : 'error', title: message });
                } else {
                    const existing = document.getElementById('deliveryOtpToast');
                    if (existing) existing.remove();
                    const el = document.createElement('div');
                    el.id = 'deliveryOtpToast';
                    el.className = 'alert ' + (isSuccess ? 'alert-success' : 'alert-danger') + ' position-fixed bottom-0 end-0 m-3 shadow';
                    el.style.zIndex = '1080';
                    el.textContent = message;
                    document.body.appendChild(el);
                    setTimeout(() => el.remove(), 3500);
                }
            };

            const applyState = (enabled) => {
                toggle.checked = enabled;
                toggle.setAttribute('aria-checked', enabled ? 'true' : 'false');
                wrapper.classList.toggle('is-on', enabled);
                wrapper.classList.toggle('is-off', !enabled);
                if (stateLabel) {
                    stateLabel.textContent = enabled ? 'ON' : 'OFF';
                }
            };

            toggle.addEventListener('change', async function () {
                if (inFlight) {
                    toggle.checked = !toggle.checked;
                    return;
                }
                const desired = toggle.checked;
                const previous = !desired;
                inFlight = true;
                toggle.disabled = true;
                wrapper.classList.add('is-loading');
                wrapper.setAttribute('aria-busy', 'true');
                if (spinner) spinner.classList.remove('d-none');
                applyState(desired);

                try {
                    const res = await fetch(toggle.dataset.url, {
                        method: 'POST',
                        headers: {
                            'Content-Type': 'application/json',
                            'Accept': 'application/json',
                            'X-CSRF-TOKEN': toggle.dataset.csrf,
                        },
                        body: JSON.stringify({ enabled: desired }),
                    });
                    const payload = await res.json();
                    if (!res.ok || !payload.success) {
                        throw new Error(payload.message || 'Failed to update Delivery OTP setting.');
                    }
                    const saved = Boolean(payload.data?.delivery_otp_enabled ?? desired);
                    applyState(saved);
                    showToast(payload.message || 'Delivery OTP setting updated.', true);
                } catch (err) {
                    applyState(previous);
                    showToast(err.message || 'Could not update Delivery OTP setting.', false);
                } finally {
                    inFlight = false;
                    toggle.disabled = false;
                    wrapper.classList.remove('is-loading');
                    wrapper.removeAttribute('aria-busy');
                    if (spinner) spinner.classList.add('d-none');
                }
            });
        });
    </script>
@endpush
