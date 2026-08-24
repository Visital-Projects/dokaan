@extends('layouts.admin.app', ['page' => $menuAdmin['notifications']['active'] ?? ""])

@section('title', __('labels.broadcast_notification') ?? 'Broadcast Notification')

@section('header_data')
    @php
        $page_title = __('labels.broadcast_notification') ?? 'Broadcast Notification';
        $page_pretitle = __('labels.create') ?? 'Create';
    @endphp
@endsection

@php
    $breadcrumbs = [
        ['title' => __('labels.home'), 'url' => route('admin.dashboard')],
        ['title' => __('labels.notifications'), 'url' => route('admin.notifications.index')],
        ['title' => __('labels.broadcast') ?? 'Broadcast', 'url' => null],
    ];
@endphp

@section('admin-content')
    <div class="page-header d-print-none">
        <div class="row g-2 align-items-center">
            <div class="col">
                <h2 class="page-title">{{ __('labels.broadcast_notification') ?? 'Broadcast Notification' }}</h2>
                <x-breadcrumb :items="$breadcrumbs"/>
            </div>
        </div>
    </div>

    <div class="page-body">
        <div class="container-xl">
            <div class="row g-4">
                <!-- Form Column -->
                <div class="col-md-7">
                    <form id="broadcast-form" action="{{ route('admin.notifications.broadcast') }}" method="POST" enctype="multipart/form-data">
                        @csrf
                        <div class="card shadow-sm">
                            <div class="card-header">
                                <h3 class="card-title">{{ __('labels.compose_notification') ?? 'Compose Notification' }}</h3>
                            </div>
                            <div class="card-body">
                                <!-- Target Audience Selection -->
                                <div class="mb-3">
                                    <label class="form-label required">{{ __('labels.target_audience') ?? 'Target Audience' }}</label>
                                    <select class="form-select" name="audience" id="audience-select" required>
                                        <option value="all" selected>{{ __('labels.all_users') ?? 'All Users (Everyone)' }}</option>
                                        <option value="customers">{{ __('labels.customers') ?? 'Customers Only' }}</option>
                                        <option value="sellers">{{ __('labels.sellers') ?? 'Sellers Only' }}</option>
                                        <option value="delivery_boys">{{ __('labels.delivery_boys') ?? 'Delivery Boys Only' }}</option>
                                    </select>
                                    <small class="form-hint">{{ __('labels.audience_help') ?? 'Select the group of users that will receive this notification.' }}</small>
                                </div>

                                <!-- Title Input -->
                                <div class="mb-3">
                                    <label class="form-label required">{{ __('labels.title') }}</label>
                                    <input type="text" class="form-control" name="title" id="title-input" 
                                           placeholder="e.g. Special Offer: 20% OFF! 🚀" required maxlength="100">
                                </div>

                                <!-- Body Message Input -->
                                <div class="mb-3">
                                    <label class="form-label required">{{ __('labels.message') }}</label>
                                    <textarea class="form-control" name="message" id="message-input" rows="4" 
                                              placeholder="Write your promotional description or announcement here..." required maxlength="250"></textarea>
                                </div>

                                <!-- Banner Image Input -->
                                <div class="mb-3">
                                    <label class="form-label">{{ __('labels.banner_image') ?? 'Banner Image' }} (Optional)</label>
                                    <input type="file" class="form-control" name="image" id="image-input" accept="image/*">
                                    <small class="form-hint">{{ __('labels.banner_help') ?? 'Upload a gorgeous marketing banner image. Recommended ratio 2:1.' }}</small>
                                </div>
                            </div>
                            <div class="card-footer text-end">
                                <a href="{{ route('admin.notifications.index') }}" class="btn btn-link link-secondary me-auto">{{ __('labels.cancel') }}</a>
                                <button type="submit" class="btn btn-primary" id="submit-btn">
                                    <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="icon me-2">
                                        <path d="M10 14l11 -11" />
                                        <path d="M21 3l-6.5 18a.55 .55 0 0 1 -1 0l-3.5 -7l-7 -3.5a.55 .55 0 0 1 0 -1l18 -6.5" />
                                    </svg>
                                    {{ __('labels.send_broadcast') ?? 'Send Broadcast' }}
                                </button>
                            </div>
                        </div>
                    </form>
                </div>

                <!-- Live Preview Column -->
                <div class="col-md-5">
                    <div class="sticky-top" style="top: 20px;">
                        <h3 class="mb-3 text-muted">{{ __('labels.live_preview') ?? 'Live Push Notification Preview' }}</h3>
                        
                        <!-- Premium Smartphone Push Mockup -->
                        <div class="preview-phone shadow" style="background: #11141c; border-radius: 40px; padding: 25px 15px 15px 15px; border: 12px solid #2e3542; max-width: 360px; margin: 0 auto; min-height: 480px; position: relative;">
                            <!-- Speaker / Camera Notch -->
                            <div style="width: 110px; height: 18px; background: #2e3542; border-radius: 20px; position: absolute; top: 4px; left: 50%; transform: translateX(-50%); z-index: 10;"></div>
                            
                            <!-- Phone Internal Content -->
                            <div style="background: url('/assets/images/background.jpg') center/cover; background-color: #0b0f19; border-radius: 25px; height: 100%; min-height: 430px; padding: 15px; display: flex; flex-direction: column; justify-content: flex-start; align-items: center; position: relative; overflow: hidden;">
                                
                                <!-- Clock & StatusBar -->
                                <div class="w-100 d-flex justify-content-between text-white fs-6 px-2 mb-4" style="opacity: 0.8; font-family: sans-serif;">
                                    <span>11:35</span>
                                    <div>
                                        <i class="ti ti-wifi me-1"></i>
                                        <i class="ti ti-battery-4"></i>
                                    </div>
                                </div>
                                
                                <!-- Push Banner Card -->
                                <div class="w-100 bg-blur border border-white-10" style="background: rgba(255, 255, 255, 0.08); backdrop-filter: blur(20px); -webkit-backdrop-filter: blur(20px); border-radius: 20px; padding: 12px; box-shadow: 0 8px 32px 0 rgba(0, 0, 0, 0.37); font-family: system-ui, -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;">
                                    
                                    <!-- App header inside card -->
                                    <div class="d-flex align-items-center justify-content-between mb-2">
                                        <div class="d-flex align-items-center">
                                            <!-- Brand Logo Placeholder -->
                                            <div class="d-flex align-items-center justify-content-center text-white" style="width: 22px; height: 22px; background: linear-gradient(135deg, #ff9900, #ff5500); border-radius: 5px; font-size: 11px; font-weight: bold; margin-right: 8px; box-shadow: 0 2px 4px rgba(0,0,0,0.2);">
                                                D
                                            </div>
                                            <span class="text-white fw-semibold" style="font-size: 13px; opacity: 0.9;">Dokaan</span>
                                        </div>
                                        <span class="text-white-50" style="font-size: 11px;">just now</span>
                                    </div>

                                    <!-- Content -->
                                    <div class="text-white">
                                        <h4 class="m-0 fw-bold mb-1" id="preview-title" style="font-size: 14px; line-height: 1.3;">Notification Title</h4>
                                        <p class="m-0 text-white-50" id="preview-body" style="font-size: 12px; line-height: 1.4; display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; overflow: hidden;">This is where your message description will appear once you start typing in the form field on the left.</p>
                                    </div>

                                    <!-- Large Banner Image Mockup -->
                                    <div id="preview-image-container" class="mt-2 d-none" style="border-radius: 12px; overflow: hidden; width: 100%; height: 130px; background: #222; box-shadow: inset 0 0 10px rgba(0,0,0,0.5);">
                                        <img id="preview-image" src="" alt="Banner Preview" style="width: 100%; height: 100%; object-fit: cover;">
                                    </div>
                                </div>
                                
                            </div>
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </div>
@endsection

@push('scripts')
    <script>
        document.addEventListener('DOMContentLoaded', function () {
            const titleInput = document.getElementById('title-input');
            const messageInput = document.getElementById('message-input');
            const imageInput = document.getElementById('image-input');
            
            const previewTitle = document.getElementById('preview-title');
            const previewBody = document.getElementById('preview-body');
            const previewImage = document.getElementById('preview-image');
            const previewImageContainer = document.getElementById('preview-image-container');

            // Set initial defaults
            const defaultTitle = 'Nothing beats... 🍕';
            const defaultBody = '...winning snack time with your favorite bites at the Mega Savings Festival!';
            
            previewTitle.textContent = defaultTitle;
            previewBody.textContent = defaultBody;

            // Live text sync
            titleInput.addEventListener('input', function () {
                previewTitle.textContent = this.value.trim() !== '' ? this.value : defaultTitle;
            });

            messageInput.addEventListener('input', function () {
                previewBody.textContent = this.value.trim() !== '' ? this.value : defaultBody;
            });

            // Live image upload sync
            imageInput.addEventListener('change', function () {
                const file = this.files[0];
                if (file) {
                    const reader = new FileReader();
                    reader.onload = function (e) {
                        previewImage.src = e.target.result;
                        previewImageContainer.classList.remove('d-none');
                    };
                    reader.readAsDataURL(file);
                } else {
                    previewImageContainer.classList.add('d-none');
                    previewImage.src = '';
                }
            });

            // Handle AJAX form submission for exact Tabler feedback
            const form = document.getElementById('broadcast-form');
            const submitBtn = document.getElementById('submit-btn');

            form.addEventListener('submit', function (e) {
                e.preventDefault();
                
                // Double confirmation using sweetalert if available
                const confirmTitle = 'Are you sure?';
                const confirmText = 'This will broadcast the push notification to all targeted users immediately!';
                
                const executeSubmit = () => {
                    submitBtn.disabled = true;
                    submitBtn.innerHTML = '<span class="spinner-border spinner-border-sm me-2" role="status"></span> Broadcasting...';
                    
                    const formData = new FormData(form);
                    
                    axios.post(form.action, formData)
                        .then(response => {
                            if (response.data.success) {
                                Toast.fire({ icon: 'success', title: response.data.message || 'Notification broadcast successfully!' });
                                setTimeout(() => {
                                    window.location.href = "{{ route('admin.notifications.index') }}";
                                }, 1500);
                            } else {
                                Toast.fire({ icon: 'error', title: response.data.message || 'Broadcast failed.' });
                                submitBtn.disabled = false;
                                submitBtn.innerHTML = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="icon me-2"><path d="M10 14l11 -11" /><path d="M21 3l-6.5 18a.55 .55 0 0 1 -1 0l-3.5 -7l-7 -3.5a.55 .55 0 0 1 0 -1l18 -6.5" /></svg> Send Broadcast';
                            }
                        })
                        .catch(error => {
                            let msg = 'An error occurred during broadcasting.';
                            if (error.response && error.response.data && error.response.data.message) {
                                msg = error.response.data.message;
                            }
                            Toast.fire({ icon: 'error', title: msg });
                            submitBtn.disabled = false;
                            submitBtn.innerHTML = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="icon me-2"><path d="M10 14l11 -11" /><path d="M21 3l-6.5 18a.55 .55 0 0 1 -1 0l-3.5 -7l-7 -3.5a.55 .55 0 0 1 0 -1l18 -6.5" /></svg> Send Broadcast';
                        });
                };

                if (typeof Swal !== 'undefined') {
                    Swal.fire({
                        title: confirmTitle,
                        text: confirmText,
                        icon: 'warning',
                        showCancelButton: true,
                        confirmButtonColor: '#3085d6',
                        cancelButtonColor: '#d33',
                        confirmButtonText: 'Yes, Send Broadcast!'
                    }).then((result) => {
                        if (result.isConfirmed) {
                            executeSubmit();
                        }
                    });
                } else if (confirm(confirmText)) {
                    executeSubmit();
                }
            });
        });
    </script>
@endpush
