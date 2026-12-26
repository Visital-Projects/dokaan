import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:heroicons_flutter/heroicons_flutter.dart';
import 'package:hyper_local/config/theme.dart';
import 'package:hyper_local/model/sorting_model/sorting_model.dart';
import 'package:hyper_local/screens/near_by_stores/bloc/store_detail/store_detail_bloc.dart';
import 'package:hyper_local/screens/near_by_stores/model/near_by_store_model.dart';
import 'package:hyper_local/screens/product_detail_page/model/product_detail_model.dart';
import 'package:hyper_local/screens/product_listing_page/bloc/filter/filter_bloc.dart';
import 'package:hyper_local/screens/product_listing_page/bloc/filter/filter_event.dart';
import 'package:hyper_local/screens/product_listing_page/bloc/product_listing/product_listing_bloc.dart';
import 'package:hyper_local/screens/product_listing_page/model/filter_product_model.dart';
import 'package:hyper_local/screens/product_listing_page/model/product_listing_type.dart';
import 'package:hyper_local/screens/product_listing_page/widgets/custom_filter_sort_btn_widget.dart';
import 'package:hyper_local/utils/widgets/custom_circular_progress_indicator.dart';
import 'package:hyper_local/utils/widgets/custom_image_container.dart';
import 'package:hyper_local/utils/widgets/custom_product_card.dart';
import 'package:hyper_local/utils/widgets/custom_refresh_indicator.dart';
import 'package:hyper_local/utils/widgets/custom_scaffold.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hyper_local/utils/widgets/custom_shimmer.dart';
import 'package:hyper_local/utils/widgets/custom_sorting_bottom_sheet.dart';
import 'package:hyper_local/utils/widgets/custom_textfield.dart';
import 'package:hyper_local/utils/widgets/empty_states_page.dart';
import 'package:remixicon/remixicon.dart';
import '../../../bloc/user_cart_bloc/user_cart_bloc.dart';
import '../../../bloc/user_cart_bloc/user_cart_event.dart';
import '../../../config/helper.dart';
import '../../../model/user_cart_model/cart_sync_action.dart';
import '../../../model/user_cart_model/user_cart.dart';
import '../../../utils/widgets/custom_filter_bottom_sheet.dart';
import '../../../utils/widgets/custom_variant_selector_bottom_sheet.dart';

class NearbyStoreDetails extends StatelessWidget {
  final String storeSlug;
  final String storeName;

  const NearbyStoreDetails({
    super.key,
    required this.storeSlug,
    required this.storeName,
  });

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              StoreDetailBloc()..add(FetchStoreDetail(storeSlug: storeSlug)),
        ),
        BlocProvider(
          create: (_) => ProductListingBloc(),
        ),
      ],
      child: _NearbyStoreDetailsView(
        storeSlug: storeSlug,
        storeName: storeName,
      ),
    );
  }
}

class _NearbyStoreDetailsView extends StatefulWidget {
  final String storeSlug;
  final String storeName;

  const _NearbyStoreDetailsView({
    required this.storeSlug,
    required this.storeName,
  });

  @override
  State<_NearbyStoreDetailsView> createState() => _NearbyStoreDetailsState();
}

class _NearbyStoreDetailsState extends State<_NearbyStoreDetailsView> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool isSearchInStore = false;
  bool isSubmitted = false;

  FilterCategories? _selectedCategory;
  bool _isViewingAllProducts = false;
  bool _hasAutoFallbackTriggered = false;
  List<FilterCategories> _categories = [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);

    context.read<FilterBloc>().add(ClearAllFilters());
  }

  void _fetchAllStoreProducts() {
    if (!mounted) return;
    setState(() {
      _isViewingAllProducts = true;
      _selectedCategory = null;
    });
    context.read<ProductListingBloc>().add(
          FetchListingProducts(
            type: ProductListingType.store,
            storeSlug: widget.storeSlug,
            identifier: widget.storeSlug,
            isSearchInStore: false,
          ),
        );
  }

  void _fetchCategoryProducts(FilterCategories cat) {
    if (!mounted) return;
    setState(() {
      _selectedCategory = cat;
      _isViewingAllProducts = false;
    });
    context.read<ProductListingBloc>().add(
          FetchFilteredListingProducts(
            type: ProductListingType.store,
            identifier: widget.storeSlug,
            storeSlug: widget.storeSlug,
            isSearchInStore: false,
            categorySlugs: [if (cat.slug != null) cat.slug!],
            brandSlugs: const [],
            attributeIds: const [],
          ),
        );
  }

  bool _isInSubView() {
    return isSearchInStore ||
        _selectedCategory != null ||
        (_isViewingAllProducts && _categories.isNotEmpty);
  }

  void _handleBackNavigation() {
    if (isSearchInStore) {
      setState(() {
        _searchController.clear();
        isSearchInStore = false;
        isSubmitted = false;
      });
      FocusScope.of(context).unfocus();
      if (_selectedCategory != null) {
        _fetchCategoryProducts(_selectedCategory!);
      } else if (_isViewingAllProducts) {
        _fetchAllStoreProducts();
      }
      return;
    }

    if (_selectedCategory != null) {
      setState(() {
        _selectedCategory = null;
      });
      return;
    }

    if (_isViewingAllProducts && _categories.isNotEmpty) {
      setState(() {
        _isViewingAllProducts = false;
      });
      return;
    }

    Navigator.of(context).pop();
  }

  void _showFilterBottomSheet(
      {required List<int> categoryIds, required List<int> brandsIds}) {
    CustomFilterBottomSheet.show(
      context: context,
      listingType: ProductListingType.store,
      categoryIds: categoryIds,
      brandsIds: brandsIds,
      value: widget.storeSlug,
      onApplyFilters: (category, brands, attribute) {
        final categorySlugs = category.map((e) => e.slug ?? '').toList();
        final brandSlugs = brands.map((e) => e.slug ?? '').toList();
        final attributeIds = attribute.map((e) => e.id!).toList();

        if (_selectedCategory != null &&
            categorySlugs.isEmpty &&
            _selectedCategory!.slug != null) {
          categorySlugs.add(_selectedCategory!.slug!);
        }

        context.read<ProductListingBloc>().add(FetchFilteredListingProducts(
              type: ProductListingType.store,
              identifier: isSearchInStore
                  ? _searchController.text.trim()
                  : widget.storeSlug,
              storeSlug: widget.storeSlug,
              categorySlugs: categorySlugs,
              brandSlugs: brandSlugs,
              attributeIds: attributeIds,
              isSearchInStore: isSearchInStore,
            ));
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      final state = context.read<ProductListingBloc>().state;
      if (state is ProductListingLoaded && !state.hasReachedMax) {
        context.read<ProductListingBloc>().add(
              FetchMoreListingProducts(
                type: ProductListingType.store,
                storeSlug: widget.storeSlug,
                identifier: isSearchInStore
                    ? _searchController.text.trim()
                    : widget.storeSlug,
                isSearchInStore: isSearchInStore,
              ),
            );
      }
    }
  }

  void _applySorting(SortOption sortOption) {
    context.read<ProductListingBloc>().add(
          FetchSortedListingProducts(
            type: ProductListingType.store,
            storeSlug: widget.storeSlug,
            identifier: isSearchInStore
                ? _searchController.text.trim()
                : widget.storeSlug,
            sortType: sortOption.apiValue,
            isSearchInStore: isSearchInStore,
          ),
        );
  }

  void _performSearch() {
    final query = _searchController.text.trim();
    isSearchInStore = query.isNotEmpty;

    if (_selectedCategory != null) {
      context.read<ProductListingBloc>().add(
            FetchFilteredListingProducts(
              type: ProductListingType.store,
              identifier: query.isNotEmpty ? query : widget.storeSlug,
              storeSlug: widget.storeSlug,
              isSearchInStore: isSearchInStore,
              categorySlugs: [
                if (_selectedCategory!.slug != null) _selectedCategory!.slug!
              ],
              brandSlugs: const [],
              attributeIds: const [],
            ),
          );
    } else {
      context.read<ProductListingBloc>().add(
            FetchListingProducts(
              type: ProductListingType.store,
              storeSlug: widget.storeSlug,
              identifier: query.isNotEmpty ? query : widget.storeSlug,
              isSearchInStore: isSearchInStore,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isInSubView(),
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: CustomScaffold(
        appBar: AppBar(
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _handleBackNavigation,
          ),
          title: _buildSearchBar(),
          titleSpacing: 0,
          backgroundColor: Theme.of(context).colorScheme.surface,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(
                color: isDarkMode(context)
                    ? Colors.grey.shade800
                    : Colors.grey.shade300,
                height: 1),
          ),
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 45,
      margin: const EdgeInsetsGeometry.directional(end: 12),
      child: CustomTextFormField(
        controller: _searchController,
        hintText: 'Search in ${widget.storeName}',
        suffixIcon:
            _searchController.text.isNotEmpty ? Icons.close : Icons.search,
        onSuffixIconTap: () {
          setState(() {
            if (isSubmitted || isSearchInStore) {
              isSubmitted = false;
              isSearchInStore = false;
              _searchController.clear();
              if (_selectedCategory != null) {
                _fetchCategoryProducts(_selectedCategory!);
              } else if (_isViewingAllProducts) {
                _fetchAllStoreProducts();
              }
            } else if (_searchController.text.isNotEmpty) {
              isSearchInStore = true;
              isSubmitted = true;
              _performSearch();
            }
          });
          FocusScope.of(context).unfocus();
        },
        onFieldSubmitted: (_) {
          setState(() {
            isSearchInStore = _searchController.text.trim().isNotEmpty;
            isSubmitted = true;
          });
          _performSearch();
        },
      ),
    );
  }

  Widget _buildBody() {
    return BlocConsumer<StoreDetailBloc, StoreDetailState>(
      listener: (context, state) {},
      builder: (context, storeState) {
        if (storeState is StoreDetailLoading) {
          return const CustomCircularProgressIndicator();
        }
        if (storeState is StoreDetailFailed) {
          return NoProductPage(
            onRetry: () {
              context
                  .read<StoreDetailBloc>()
                  .add(FetchStoreDetail(storeSlug: widget.storeSlug));
            },
          );
        }
        if (storeState is StoreDetailLoaded) {
          return _buildScrollableContent(
            storeState.storeData,
            storeState.categories,
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  Widget _buildScrollableContent(
      StoreData store, List<FilterCategories> categories) {
    _categories = categories;

    // Auto-fallback if store has 0 categories
    if (categories.isEmpty && !_hasAutoFallbackTriggered) {
      _hasAutoFallbackTriggered = true;
      _isViewingAllProducts = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _fetchAllStoreProducts();
      });
    }

    final showCategoryGrid = _selectedCategory == null &&
        !_isViewingAllProducts &&
        !isSearchInStore &&
        categories.isNotEmpty;

    return CustomRefreshIndicator(
      onRefresh: () async {
        context
            .read<StoreDetailBloc>()
            .add(FetchStoreDetail(storeSlug: widget.storeSlug));
        if (_selectedCategory != null) {
          _fetchCategoryProducts(_selectedCategory!);
        } else if (_isViewingAllProducts || categories.isEmpty) {
          _fetchAllStoreProducts();
        }
      },
      child: SingleChildScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStoreHeader(
              store,
              store.distance ?? 0.0,
              store.avgStoreRating ?? '0.0',
              store.totalStoreFeedback ?? 0,
            ),
            const SizedBox(height: 68),
            _buildStoreInfo(store, store.distance ?? 0.0),
            Container(
              height: 5,
              color: Theme.of(context).colorScheme.surfaceContainer,
            ),
            const SizedBox(height: 10),
            if (showCategoryGrid)
              _buildStoreCategoriesSection(categories)
            else
              BlocBuilder<ProductListingBloc, ProductListingState>(
                builder: (context, state) => _buildProductsSection(state),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreHeader(
      StoreData store, double distance, String rating, int totalStoreFeedback) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          child: Container(
            height: isTablet(context) ? 280 : 170,
            width: double.infinity,
            color: Colors.grey[200],
            child: store.banner?.isNotEmpty == true
                ? CustomImageContainer(
                    imagePath: store.banner!, fit: BoxFit.cover)
                : Container(
                    decoration:
                        const BoxDecoration(color: AppTheme.primaryColor),
                    child: const Center(
                      child: Icon(Icons.store, size: 50, color: Colors.white70),
                    ),
                  ),
          ),
        ),
        PositionedDirectional(
          start: 16,
          bottom: -60,
          child: Container(
            width: isTablet(context) ? 120 : 90,
            height: isTablet(context) ? 120 : 90,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: ClipOval(
              child: store.logo?.isNotEmpty == true
                  ? CustomImageContainer(
                      imagePath: store.logo!, fit: BoxFit.cover)
                  : Container(
                      color: AppTheme.primarySoft,
                      child: const Icon(Icons.store,
                          size: 28, color: AppTheme.primaryColor),
                    ),
            ),
          ),
        ),
        PositionedDirectional(
          end: 12,
          bottom: -40,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onPrimary,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppTheme.ratingStarIconFilled,
                    size: 16, color: AppTheme.ratingStarColor),
                const SizedBox(width: 4),
                Text('$rating/5 ($totalStoreFeedback)',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStoreInfo(StoreData store, double distance) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(store.name ?? "Unknown Store",
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.location_on_outlined,
                  size: 16, color: Colors.grey[600]),
              const SizedBox(width: 4),
              Expanded(
                  child: Text(store.address ?? "No address",
                      style: TextStyle(fontSize: 13, color: Colors.grey[600]))),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12)),
                child: Text('${distance.toStringAsFixed(1)} km',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.green.shade700)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.access_time_rounded,
                  size: 16, color: Colors.grey[600]),
              const SizedBox(width: 4),
              Expanded(
                child: RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: store.status?.isOpen == true
                            ? 'Open Now'
                            : 'Closed',
                        style: TextStyle(
                            fontSize: 13,
                            color: store.status?.isOpen == true
                                ? Colors.green
                                : Colors.red),
                      ),
                      if (store.timing != null && store.timing!.isNotEmpty)
                        TextSpan(
                            text: ' · ${store.timing}',
                            style: TextStyle(
                                fontSize: 13, color: Colors.grey[600])),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildStoreCategoriesSection(List<FilterCategories> categories) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Store Categories',
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
              InkWell(
                onTap: _fetchAllStoreProducts,
                borderRadius: BorderRadius.circular(20.r),
                child: Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20.r),
                    border: Border.all(
                      color: AppTheme.primaryColor.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'View All Products',
                        style: TextStyle(
                          fontSize: 11.5.sp,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Icon(
                        Icons.arrow_forward_ios,
                        size: 11.sp,
                        color: AppTheme.primaryColor,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: isTablet(context) ? 4 : 3,
              crossAxisSpacing: 8.w,
              mainAxisSpacing: 8.h,
              childAspectRatio: 0.78,
            ),
            itemCount: categories.length,
            itemBuilder: (context, index) {
              final cat = categories[index];
              return _buildCategoryCard(cat);
            },
          ),
          SizedBox(height: 20.h),
        ],
      ),
    );
  }

  Widget _buildCategoryCard(FilterCategories cat) {
    return InkWell(
      onTap: () {
        if (cat.slug != null && cat.slug!.isNotEmpty) {
          _fetchCategoryProducts(cat);
        }
      },
      borderRadius: BorderRadius.circular(12.r),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
            color: isDarkMode(context)
                ? Colors.grey.shade800
                : Colors.grey.shade200,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 8.h),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8.r),
                child: cat.image != null && cat.image!.isNotEmpty
                    ? CustomImageContainer(
                        imagePath: cat.image!,
                        fit: BoxFit.contain,
                      )
                    : Container(
                        width: double.infinity,
                        color: AppTheme.primarySoft,
                        child: Icon(
                          Icons.category_outlined,
                          size: 32.sp,
                          color: AppTheme.primaryColor,
                        ),
                      ),
              ),
            ),
            SizedBox(height: 6.h),
            Text(
              cat.title ?? '',
              style: TextStyle(
                fontSize: 11.5.sp,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: 3.h),
            Text(
              '${cat.productCount ?? 0} Items',
              style: TextStyle(
                fontSize: 10.sp,
                color: isDarkMode(context)
                    ? Colors.grey.shade400
                    : Colors.grey.shade600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBreadcrumbHeader() {
    if (_selectedCategory == null) return const SizedBox.shrink();

    final count = _selectedCategory!.productCount;
    final countText = count != null ? ' ($count)' : '';

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
      child: Row(
        children: [
          InkWell(
            onTap: () {
              setState(() {
                _selectedCategory = null;
              });
            },
            borderRadius: BorderRadius.circular(16.r),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(
                  color: AppTheme.primaryColor.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.arrow_back,
                      size: 14.sp, color: AppTheme.primaryColor),
                  SizedBox(width: 4.w),
                  Text(
                    'All Categories',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(width: 8.w),
          Icon(Icons.chevron_right, size: 16.sp, color: Colors.grey),
          SizedBox(width: 4.w),
          Expanded(
            child: Text(
              '${_selectedCategory!.title ?? ''}$countText',
              style: TextStyle(
                fontSize: 13.5.sp,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductsSection(ProductListingState state) {
    if (state is ProductListingFailed) {
      return SizedBox(
        height: isTablet(context) ? 1000 : 500,
        child: Center(
          child: NoProductPage(
            onRetry: () {
              if (isSearchInStore) {
                _performSearch();
              } else if (_selectedCategory != null) {
                _fetchCategoryProducts(_selectedCategory!);
              } else {
                _fetchAllStoreProducts();
              }
            },
          ),
        ),
      );
    }

    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          const SizedBox(height: 6),
          _buildBreadcrumbHeader(),
          if (state is ProductListingLoaded)
            Padding(
              padding: const EdgeInsets.only(left: 12.0, right: 12.0),
              child: Row(
                children: [
                  CustomFilterSortBtnWidget(
                    onTap: () => _showFilterBottomSheet(
                      categoryIds: state.categoryIds ?? [],
                      brandsIds: state.brandIds ?? [],
                    ),
                    buttonName: 'Filter',
                    iconData: RemixIcons.equalizer_3_line,
                  ),
                  const SizedBox(width: 10),
                  CustomFilterSortBtnWidget(
                    onTap: _showSortBottomSheet,
                    buttonName: 'Sort',
                    iconData: HeroiconsOutline.arrowsUpDown,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          if (state is ProductListingLoading || state is ProductListingInitial)
            SizedBox(
              height: isTablet(context) ? 1000 : 500,
              child: const Center(child: CustomCircularProgressIndicator()),
            ),
          if (state is ProductListingLoaded)
            _buildProductContent(
              state.productList,
              state.isFilterLoading,
              state.hasReachedMax,
            ),
        ],
      ),
    );
  }

  Widget _buildProductContent(
      List<ProductData> productData, bool isFilterLoading, bool hasReachedMax) {
    if (isFilterLoading) {
      return SizedBox(
        height: isTablet(context) ? 1000 : 500,
        child: const Center(child: CustomCircularProgressIndicator()),
      );
    }
    if (productData.isEmpty) {
      return NoProductPage(
        onRetry: () {
          if (isSearchInStore) {
            _performSearch();
          } else if (_selectedCategory != null) {
            _fetchCategoryProducts(_selectedCategory!);
          } else {
            _fetchAllStoreProducts();
          }
        },
      );
    }
    return _buildProductGrid(productData, hasReachedMax);
  }

  Widget _buildProductGrid(List<ProductData> productData, bool hasReachedMax) {
    return Padding(
      padding: EdgeInsets.only(left: 14.w, right: 7.w, top: 8.h, bottom: 8.h),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: isTablet(context) ? 4 : 3,
          crossAxisSpacing: 8.w,
          mainAxisSpacing: 8.h,
          childAspectRatio: 0.75,
          mainAxisExtent: 212.h,
        ),
        itemCount: hasReachedMax ? productData.length : productData.length + 3,
        itemBuilder: (context, index) =>
            _buildGridItem(productData, index, hasReachedMax),
      ),
    );
  }

  Widget _buildGridItem(
      List<ProductData> productData, int index, bool hasReachedMax) {
    if (index >= productData.length) return productShimmer();
    final product = productData[index];
    final variant = product.variants.isNotEmpty
        ? product.variants.first
        : ProductVariants();

    return CustomProductCard(
      productId: product.id,
      productImage: product.mainImage,
      productName: product.title,
      productSlug: product.slug,
      productPrice: variant.price.toString(),
      specialPrice: variant.specialPrice.toString(),
      productTags: [],
      estimatedDeliveryTime: product.estimatedDeliveryTime,
      ratings: product.ratings.toDouble(),
      ratingCount: product.ratingCount,
      onAddToCart: () {
        if (product.variants.length > 1) {
          showVariantBottomSheet(
            variantsList: product.variants,
            productData: product,
            productImage: product.mainImage,
            quantityStepSize: product.quantityStepSize,
            context: context,
          );
        } else {
          final item = UserCart(
              productId: product.id.toString(),
              variantId: product.variants
                  .firstWhere((variant) => variant.isDefault)
                  .id
                  .toString(),
              variantName: product.variants
                  .firstWhere((variant) => variant.isDefault)
                  .title
                  .toString(),
              vendorId: product.variants
                  .firstWhere((variant) => variant.isDefault)
                  .storeId
                  .toString(),
              name: product.title,
              image: product.mainImage,
              price: product.variants
                  .firstWhere((variant) => variant.isDefault)
                  .specialPrice
                  .toDouble(),
              originalPrice: product.variants
                  .firstWhere((variant) => variant.isDefault)
                  .price
                  .toDouble(),
              quantity: product.quantityStepSize,
              serverCartItemId: null,
              syncAction: CartSyncAction.add,
              updatedAt: DateTime.now(),
              minQty: product.minimumOrderQuantity,
              maxQty: product.totalAllowedQuantity,
              isOutOfStock: product.variants
                      .firstWhere((variant) => variant.isDefault)
                      .stock <=
                  0,
              isSynced: false);
          context.read<CartBloc>().add(AddToCart(item: item, context: context));

          /*context.read<AddToCartBloc>().add(
            AddItemToCart(
              productVariantId: variant.id,
              storeId: variant.storeId,
              quantity: product.quantityStepSize,
            ),
          );*/
        }
      },
      variantCount: product.variants.length,
      onVariantSelectorRequested: product.variants.length > 1
          ? () => showVariantBottomSheet(
                variantsList: product.variants,
                productData: product,
                productImage: product.mainImage,
                quantityStepSize: product.quantityStepSize,
                context: context,
              )
          : null,
      isStoreOpen: product.storeStatus?.isOpen ?? true,
      isWishListed: product.favorite.isNotEmpty,
      productVariantId: variant.id,
      storeId: variant.storeId,
      wishlistItemId:
          product.favorite.isNotEmpty ? product.favorite.first.id ?? 0 : 0,
      totalStocks: variant.stock,
      imageFit: product.imageFit,
      quantityStepSize: product.quantityStepSize,
      minQty: product.minimumOrderQuantity,
      totalAllowedQuantity: product.totalAllowedQuantity,
    );
  }

  Widget productShimmer() {
    return Column(
      children: [
        ShimmerWidget.rectangular(
          height: 130,
          width: 130,
          borderRadius: 15,
          isBorder: true,
        ),
        SizedBox(height: 10),
        ShimmerWidget.rectangular(
            isBorder: false, height: 15, width: 130, borderRadius: 15),
      ],
    );
  }

  void _showSortBottomSheet() {
    final currentState = context.read<ProductListingBloc>().state;
    final currentSortType = currentState is ProductListingLoaded
        ? currentState.currentSortType
        : SortType.relevance;

    CustomSortBottomSheet.show(
        context: context,
        currentSortType: currentSortType,
        onSortSelected: _applySorting,
        isFromStore: true);
  }
}
