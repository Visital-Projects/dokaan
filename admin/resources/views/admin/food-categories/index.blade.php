@php use App\Models\Setting; @endphp
@extends('layouts.admin.app', ['page' => $menuAdmin['categories']['active'] ?? "", 'sub_page' => 'food-categories'])

@section('title', 'Food Categories')

@section('header_data')
    @php
        $page_title = 'Food Categories';
        $page_pretitle = __('labels.list');
    @endphp
@endsection

@php
    $breadcrumbs = [
        ['title' => __('labels.home'), 'url' => route('admin.dashboard')],
        ['title' => 'Food Categories', 'url' => null],
    ];
@endphp

@section('admin-content')
    <div class="row row-cards">
        <div class="col-12">
            <div class="card">
                <div class="card-header">
                    <div>
                        <h3 class="card-title">Food Categories</h3>
                        <x-breadcrumb :items="$breadcrumbs"/>
                    </div>
                    <div class="card-actions">
                        <div class="row g-2">
                            <div class="col-auto">
                                @if($createPermission ?? false)
                                    <div class="col text-end">
                                        <a href="#" class="btn btn-6 btn-outline-primary" data-bs-toggle="modal"
                                           data-bs-target="#food-category-modal">
                                            <svg
                                                xmlns="http://www.w3.org/2000/svg"
                                                width="24"
                                                height="24"
                                                viewBox="0 0 24 24"
                                                fill="none"
                                                stroke="currentColor"
                                                stroke-width="2"
                                                stroke-linecap="round"
                                                stroke-linejoin="round"
                                                class="icon icon-2"
                                            >
                                                <path d="M12 5l0 14"/>
                                                <path d="M5 12l14 0"/>
                                            </svg>
                                            {{ __('labels.add_category') }}
                                        </a>
                                    </div>
                                @endif
                            </div>
                            @if($createPermission ?? false)
                                <div class="col-auto">
                                    <a href="{{ route('admin.food-category.bulk-upload.page') }}"
                                       class="btn btn-outline-success">
                                        <svg xmlns="http://www.w3.org/2000/svg" class="icon" width="24" height="24"
                                             viewBox="0 0 24 24" stroke-width="2" stroke="currentColor" fill="none"
                                             stroke-linecap="round" stroke-linejoin="round">
                                            <path stroke="none" d="M0 0h24v24H0z" fill="none"/>
                                            <path d="M4 17v2a2 2 0 0 0 2 2h12a2 2 0 0 0 2 -2v-2"/>
                                            <path d="M7 9l5 -5l5 5"/>
                                            <path d="M12 4l0 12"/>
                                        </svg>
                                        {{ __('labels.bulk_upload') }}
                                    </a>
                                </div>
                            @endif
                            <div class="col-auto">
                                <a href="{{ route('admin.food-category.sort') }}" class="btn btn-outline-info">
                                    <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"
                                         fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"
                                         stroke-linejoin="round"
                                         class="icon icon-tabler icons-tabler-outline icon-tabler-arrows-sort">
                                        <path stroke="none" d="M0 0h24v24H0z" fill="none"/>
                                        <path d="M4 6l7 0"/>
                                        <path d="M4 12l7 0"/>
                                        <path d="M4 18l9 0"/>
                                        <path d="M15 9l3 -3l3 3"/>
                                        <path d="M18 6l0 12"/>
                                    </svg>
                                    {{ __('labels.sort') }}
                                </a>
                            </div>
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
                <div class="card-table">
                    <div class="row w-full p-3">
                        <x-datatable id="food-categories-table" :columns="$columns"
                                     route="{{ route('admin.food-category.datatable') }}"
                                     :options="['order' => [[0, 'desc']],'pageLength' => 10,]"/>
                    </div>
                </div>
            </div>
        </div>
    </div>

    @if(($createPermission ?? false) || ($editPermission ?? false))
        <div
            class="modal modal-blur fade"
            id="food-category-modal"
            tabindex="-1"
            role="dialog"
            aria-hidden="true"
            data-bs-backdrop="static"
        >
            <div class="modal-dialog modal-lg modal-dialog-centered" role="document">
                <div class="modal-content">
                    <form class="form-submit" action="{{route('admin.food-category.store')}}" method="POST"
                          enctype="multipart/form-data">
                        @csrf
                        <input type="hidden" name="id" id="food-category-id" value=""/>
                        <div class="modal-header">
                            <h5 class="modal-title">{{ __('labels.create_category') }}</h5>
                            <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
                        </div>
                        <div class="modal-body">
                            <div class="mb-3">
                                <label class="form-label required">{{ __('labels.category_name') }}</label>
                                <input type="text" class="form-control" name="title"
                                       placeholder="{{ __('labels.enter_category_name') }}"
                                />
                            </div>

                            <div class="mb-3">
                                <label class="form-label">{{ __('labels.description') }}</label>
                                <textarea class="form-control" name="description" rows="3"
                                          placeholder="{{ __('labels.enter_description') }}"></textarea>
                            </div>

                            <div class="mb-3">
                                <label class="form-label">{{ __('labels.parent_category') }}</label>
                                <select type="text" class="form-select" id="select-parent-food-category" name="parent_id">
                                    <!-- Options will be dynamically loaded -->
                                </select>
                            </div>

                            <div class="mb-3">
                                <label class="form-label required">{{ __('labels.image') }}</label>
                                <input type="file" class="form-control" id="image-upload" name="image"
                                       data-image-url=""/>
                            </div>

                            <div class="mb-3">
                                <label class="form-label">{{ __('labels.banner') }}</label>
                                <input type="file" class="form-control" id="banner-upload" name="banner"
                                       data-image-url=""/>
                            </div>

                            <div class="mb-3">
                                <label class="form-label">{{ __('labels.icon') }}</label>
                                <input type="file" class="form-control" id="icon-upload" name="icon"
                                       data-image-url=""/>
                            </div>

                            <div class="mb-3">
                                <label class="form-label">{{ __('labels.active_icon') }}</label>
                                <input type="file" class="form-control" id="active-icon-upload" name="active_icon"
                                       data-image-url=""/>
                            </div>

                            <div class="mb-3">
                                <label class="form-label">{{ __('labels.background_type') }}</label>
                                <select class="form-select" name="background_type" id="background-type-select">
                                    <option value="">{{ __('labels.select_background_type') }}</option>
                                    <option value="color">{{ __('labels.color') }}</option>
                                    <option value="image">{{ __('labels.image') }}</option>
                                </select>
                            </div>

                            <div class="mb-3" id="background-color-field" style="display: none;">
                                <label class="form-label required">{{ __('labels.background_color') }}</label>
                                <input type="color" class="form-control form-control-color w-100"
                                       name="background_color" id="background-color-input"/>
                            </div>
                            <div class="mb-3" id="background-image-field" style="display: none;">
                                <label class="form-label required">{{ __('labels.background_image') }}</label>
                                <input type="file" class="form-control" id="background-image-upload"
                                       name="background_image"
                                       data-image-url=""/>
                            </div>

                            <div class="mb-3">
                                <label class="form-label">{{ __('labels.font_color') }}</label>
                                <input type="color" class="form-control form-control-color w-100" name="font_color"
                                       id="font-color-input"/>
                            </div>

                            <div class="mb-3">
                                <label class="form-label">{{ __('labels.commission') }}</label>
                                <input type="number" class="form-control" name="commission" id="commission"
                                       placeholder="{{ __('labels.commission_placeholder') }}" step="0.01" min="0"
                                       max="100" value="0"/>
                                <small class="form-text text-muted">Enter commission percentage (0-100)</small>
                            </div>

                            <div class="row">
                                <div class="col-md-6">
                                    <div class="mb-3 form-check form-switch">
                                        <input class="form-check-input" type="checkbox" name="status" id="status-switch"
                                               value="active" checked>
                                        <label class="form-check-label"
                                               for="status-switch">{{ __('labels.status') }}</label>
                                    </div>
                                </div>
                                <div class="col-md-6">
                                    <div class="mb-3 form-check form-switch">
                                        <input class="form-check-input" type="checkbox" name="requires_approval"
                                               id="approval-switch" value="1" checked>
                                        <label class="form-check-label"
                                               for="approval-switch">{{ __('labels.requires_approval') }}</label>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <div class="modal-footer">
                            <a href="#" class="btn"
                               data-bs-dismiss="modal">{{ __('labels.cancel') }}</a>
                            <button type="submit" class="btn btn-primary">
                                {{ __('labels.create_new_category') }}
                            </button>
                        </div>
                    </form>
                </div>
            </div>
        </div>
    @endif

    <div class="offcanvas offcanvas-end" tabindex="-1" id="view-food-category-offcanvas" aria-labelledby="offcanvasEndLabel">
        <div class="offcanvas-header">
            <h2 class="offcanvas-title" id="offcanvasEndLabel">Category Details</h2>
            <button type="button" class="btn-close text-reset" data-bs-dismiss="offcanvas" aria-label="Close"></button>
        </div>
        <div class="offcanvas-body">
            <div class="card card-sm border-0">
                <label class="fw-medium pb-1">Banner</label>
                <div class="img-box-200px-h card-img">
                    <img id="banner-image" src=""/>
                </div>
                <label class="fw-medium pb-1 pt-3">Image</label>
                <div class="img-box-200px-h card-img">
                    <img id="card-image" src=""/>
                </div>
                <label class="fw-medium pb-1 pt-3">Icon</label>
                <div class="img-box-200px-h card-img">
                    <img id="icon-image" src=""/>
                </div>
                <label class="fw-medium pb-1 pt-3">Active Icon</label>
                <div class="img-box-200px-h card-img">
                    <img id="active-icon-image" src=""/>
                </div>
                <label class="fw-medium pb-1 pt-3">Background</label>
                <div id="background-display">
                    <p class="col-md-8 d-flex justify-content-between">Type: <span id="background-type"
                                                                                   class="fw-medium"></span></p>
                    <div id="background-color-display" style="display: none;">
                        <p class="col-md-8 d-flex justify-content-between">Color: <span id="background-color-value"
                                                                                        class="fw-medium"></span></p>
                        <div class="color-preview" id="background-color-preview"
                             style="width: 50px; height: 50px; border: 1px solid #ccc; border-radius: 4px;"></div>
                    </div>
                    <div id="background-image-display" style="display: none;">
                        <div class="img-box-200px-h card-img">
                            <img id="background-image-preview" src=""/>
                        </div>
                    </div>
                </div>
                <label class="fw-medium pb-1 pt-3">Font Color</label>
                <div id="font-color-display">
                    <p class="col-md-8 d-flex justify-content-between">Color: <span id="font-color-value"
                                                                                    class="fw-medium"></span></p>
                    <div class="color-preview form-control form-control-color w-100" id="font-color-preview"></div>
                </div>
                <div class="card-body px-0">
                    <div>
                        <h4 id="category-name" class="fs-3"></h4>
                        <p id="category-description" class="fs-4"></p>
                        <p class="col-md-8 d-flex justify-content-between">Status: <span id="category-status"
                                                                                         class="badge bg-green-lt text-uppercase fw-medium"></span>
                        </p>
                        <p class="col-md-8 d-flex justify-content-between">Parent Category: <span id="parent-category"
                                                                                                  class="fw-medium"></span>
                        </p>
                        <p class="col-md-8 d-flex justify-content-between">Commission: <span class="fw-medium"></span>%
                        </p>
                    </div>
                </div>
            </div>
        </div>
    </div>
@endsection

@push('scripts')
<script>
document.addEventListener("DOMContentLoaded", function () {
    // Refresh table
    const refreshBtn = document.getElementById('refresh');
    if (refreshBtn) {
        refreshBtn.addEventListener('click', function () {
            window.LarabergDataTables?.reload?.('food-categories-table') || window.location.reload();
        });
    }

    // Initialize TomSelect for parent category
    let tomSelectInstance;
    let el = document.getElementById("select-parent-food-category");
    if (el && window.TomSelect) {
        tomSelectInstance = new TomSelect(el, {
            copyClassesToDropdown: false,
            dropdownParent: "body",
            controlInput: "<input>",
            valueField: "value",
            labelField: "text",
            searchField: "text",
            placeholder: "Search Category",
            load: function (query, callback) {
                if (!query.length) return callback();
                let categoryInput = document.querySelector('#food-category-id');
                let exceptId = categoryInput ? categoryInput.value : '';

                fetch(`${base_url}/admin/food-categories/search?q=${encodeURIComponent(query)}&exceptId=${encodeURIComponent(exceptId)}`)
                    .then(response => response.json())
                    .then(json => {
                        callback(json);
                    })
                    .catch(() => {
                        callback();
                    });
            },
            render: {
                item: function (data, escape) {
                    return "<div>" + escape(data.text) + "</div>";
                },
                option: function (data, escape) {
                    return "<div>" + escape(data.text) + "</div>";
                }
            }
        });
    }

    // Modal show event (Create or Edit)
    document.addEventListener('show.bs.modal', function (event) {
        if (event.target.id === 'food-category-modal') {
            const triggerButton = event.relatedTarget;
            const categoryId = triggerButton.getAttribute('data-id');
            const form = event.target.querySelector('.form-submit');
            const modalTitle = event.target.querySelector('.modal-title');
            const submitButton = event.target.querySelector('button[type="submit"]');

            // Reset form
            form.reset();
            form.querySelector('input[id="food-category-id"]').value = '';
            if (tomSelectInstance) tomSelectInstance.clear();

            if (categoryId) {
                // Edit mode
                let url = base_url + '/admin/food-categories/' + categoryId + '/edit';
                fetch(url, {method: 'GET'})
                    .then(response => response.json())
                    .then(async responseData => {
                        const data = responseData.data;
                        form.querySelector('input[name="title"]').value = data.title || '';
                        form.querySelector('input[id="food-category-id"]').value = categoryId;
                        form.querySelector('textarea[name="description"]').value = data.description || '';
                        form.querySelector('input[name="status"]').checked = data.status === 'active';
                        form.querySelector('input[name="requires_approval"]').checked = !!data.requires_approval;
                        form.querySelector('input[name="commission"]').value = data.commission || 0;

                        if (data.parent) {
                            tomSelectInstance.addOption({value: data.parent.id, text: data.parent.title});
                            tomSelectInstance.setValue(data.parent.id);
                        }

                        form.setAttribute('action', base_url + `/admin/food-categories/${categoryId}`);
                        modalTitle.textContent = 'Edit Food Category';
                        submitButton.textContent = 'Update Food Category';
                    });
            } else {
                // Create mode
                form.setAttribute('action', base_url + `/admin/food-categories`);
                modalTitle.textContent = 'Create Food Category';
                submitButton.textContent = 'Create New Category';
            }
        }
    });

    // View Details offcanvas
    window.show_food_category = function (id) {
        fetch(base_url + '/admin/food-categories/' + id)
            .then(res => res.json())
            .then(res => {
                const data = res.data;
                document.getElementById('category-name').textContent = data.title;
                document.getElementById('category-description').textContent = data.description || 'No description';
                document.getElementById('category-status').textContent = data.status;
                document.getElementById('parent-category').textContent = data.parent ? data.parent.title : 'N/A';
                document.getElementById('banner-image').src = data.banner || '';
                document.getElementById('card-image').src = data.image || '';
                document.getElementById('icon-image').src = data.icon || '';
                document.getElementById('active-icon-image').src = data.active_icon || '';

                const offcanvas = new bootstrap.Offcanvas(document.getElementById('view-food-category-offcanvas'));
                offcanvas.show();
            });
    };

    // Global click listener for viewing
    document.addEventListener('click', function(e) {
        const target = e.target.closest('[data-mode="model_view"]');
        if (target && target.getAttribute('data-model') === 'food-category') {
            e.preventDefault();
            const id = target.getAttribute('data-id');
            window.show_food_category(id);
        }
    });
});
</script>
@endpush
