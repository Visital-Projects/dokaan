import 'dart:developer';
import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hyper_local/screens/product_detail_page/model/product_detail_model.dart';
//
import '../../../../model/sorting_model/sorting_model.dart';
import '../../repo/category_product_repo.dart';
import '../../model/product_listing_type.dart';

part 'product_listing_event.dart';
part 'product_listing_state.dart';

class ProductListingBloc
    extends Bloc<ProductListingEvent, ProductListingState> {
  ProductListingBloc() : super(ProductListingInitial()) {
    on<FetchListingProducts>(_onFetchListingProducts);
    on<FetchMoreListingProducts>(_onFetchMoreListingProducts);
    on<FetchSortedListingProducts>(_onFetchSortedListingProducts);
    on<ResetSearchKeywords>(_onResetSearchKeywords);
    on<FetchFilteredListingProducts>(_onFetchFilteredListingProducts);
    on<ApplyFiltersAndSort>(_onApplyFiltersAndSort);
    on<ClearProductFilters>(_onClearProductFilters);
  }

  int currentPage = 1;
  int perPage = 15;
  int? lastPage;
  bool hasReachedMax = false;
  bool isLoadingMore = false;
  final CategoryProductRepository repository = CategoryProductRepository();
  SortType currentSortType = SortType.relevance;
  int totalProducts = 0;
  ProductListingType type = ProductListingType.search;
  String selectedSortingType = '';

  List<String> appliedCategorySlugs = [];
  List<String> appliedBrandSlugs = [];
  List<int> appliedAttributeIds = [];

  int _discountScanSession = 0;
  final Map<int, ProductData> _scannedDiscountProducts = {};

  List<ProductData> _extractProducts(Map<String, dynamic> response) {
    try {
      final data = response['data'];
      if (data == null) return [];
      final list = (data is Map) ? data['data'] : data;
      if (list == null || list is! List) return [];
      return List<ProductData>.from(list.map((d) => ProductData.fromJson(d)));
    } catch (_) {
      return [];
    }
  }

  bool _isVariantQualifying(ProductVariants v) {
    final mrp = v.price;
    final sellingPrice = v.specialPrice;
    if (mrp > 0 && sellingPrice > 0 && sellingPrice < mrp) {
      final discountPercent = ((mrp - sellingPrice) / mrp) * 100.0;
      if (discountPercent >= 49.9) return true;
    }
    for (final key in [
      'discount',
      'discount_percentage',
      'discountPercentage',
      'off'
    ]) {
      if (v.attributes.containsKey(key)) {
        final val = double.tryParse(v.attributes[key].toString());
        if (val != null && val >= 49.9) return true;
      }
    }
    return false;
  }

  bool _qualifiesForFiftyPercent(ProductData p) {
    if (p.variants.isEmpty) return false;
    return p.variants.any(_isVariantQualifying);
  }

  double _getMaxDiscount(ProductData p) {
    double maxDiscount = 0.0;
    for (final v in p.variants) {
      final mrp = v.price;
      final sellingPrice = v.specialPrice;
      if (mrp > 0 && sellingPrice > 0 && sellingPrice < mrp) {
        final d = ((mrp - sellingPrice) / mrp) * 100.0;
        if (d > maxDiscount) maxDiscount = d;
      }
      for (final key in [
        'discount',
        'discount_percentage',
        'discountPercentage',
        'off'
      ]) {
        if (v.attributes.containsKey(key)) {
          final val = double.tryParse(v.attributes[key].toString());
          if (val != null && val > maxDiscount) maxDiscount = val;
        }
      }
    }
    return maxDiscount;
  }

  double _getQualifyingPrice(ProductData p) {
    ProductVariants? bestVariant;
    double maxDiscount = -1.0;
    for (final v in p.variants) {
      if (v.price > 0 && v.specialPrice > 0 && v.specialPrice < v.price) {
        final d = ((v.price - v.specialPrice) / v.price) * 100.0;
        if (d >= 49.9 && d > maxDiscount) {
          maxDiscount = d;
          bestVariant = v;
        }
      }
    }
    if (bestVariant != null) {
      return bestVariant.specialPrice;
    }
    for (final v in p.variants) {
      if (v.specialPrice > 0) return v.specialPrice;
      if (v.price > 0) return v.price;
    }
    return 0.0;
  }

  List<ProductData> _sortProducts(List<ProductData> list, String sortType) {
    final sorted = List<ProductData>.from(list);
    switch (sortType) {
      case 'price_asc':
        sorted.sort((a, b) =>
            _getQualifyingPrice(a).compareTo(_getQualifyingPrice(b)));
        break;
      case 'price_desc':
        sorted.sort((a, b) =>
            _getQualifyingPrice(b).compareTo(_getQualifyingPrice(a)));
        break;
      case 'avg_rated':
        sorted.sort((a, b) => b.ratings.compareTo(a.ratings));
        break;
      case 'best_seller':
        sorted.sort((a, b) => b.ratingCount.compareTo(a.ratingCount));
        break;
      case 'featured':
        sorted.sort((a, b) {
          final aFeat =
              (a.featured == '1' || a.featured.toLowerCase() == 'true')
                  ? 1
                  : 0;
          final bFeat =
              (b.featured == '1' || b.featured.toLowerCase() == 'true')
                  ? 1
                  : 0;
          return bFeat.compareTo(aFeat);
        });
        break;
      case 'relevance':
      case 'default':
      default:
        // Prioritize highest discount first, then featured items
        sorted.sort((a, b) {
          final discCompare =
              _getMaxDiscount(b).compareTo(_getMaxDiscount(a));
          if (discCompare != 0) return discCompare;
          final aFeat =
              (a.featured == '1' || a.featured.toLowerCase() == 'true')
                  ? 1
                  : 0;
          final bFeat =
              (b.featured == '1' || b.featured.toLowerCase() == 'true')
                  ? 1
                  : 0;
          return bFeat.compareTo(aFeat);
        });
        break;
    }
    return sorted;
  }

  List<ProductData> _getFilteredDiscountProducts() {
    if (appliedCategorySlugs.isEmpty && appliedBrandSlugs.isEmpty) {
      return _scannedDiscountProducts.values.toList();
    }
    return _scannedDiscountProducts.values.where((p) {
      if (appliedCategorySlugs.isNotEmpty &&
          !appliedCategorySlugs.contains(p.category)) {
        return false;
      }
      if (appliedBrandSlugs.isNotEmpty &&
          !appliedBrandSlugs.contains(p.brand)) {
        return false;
      }
      return true;
    }).toList();
  }

  bool qualifiesForFiftyPercent(ProductData p) => _qualifiesForFiftyPercent(p);

  List<ProductData> sortProducts(List<ProductData> list, String sortType) =>
      _sortProducts(list, sortType);

  int _safeInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    return int.tryParse(value.toString()) ?? fallback;
  }

  Future<void> _scanDiscountCatalog(
    Emitter<ProductListingState> emit, {
    required ProductListingType listingType,
    required String identifier,
    String? storeSlug,
    String? sortType,
    bool? isSearchInStore,
    String? includeChildCategories,
  }) async {
    final session = ++_discountScanSession;
    _scannedDiscountProducts.clear();
    currentPage = 1;
    hasReachedMax = true;
    isLoadingMore = false;
    type = listingType;
    totalProducts = 0;
    selectedSortingType = sortType ?? 'default';
    currentSortType =
        SortOption.getSortOptionByApiValue(selectedSortingType).type;

    emit(ProductListingLoading());

    final Set<int> allCategoryIds = {};
    final Set<int> allBrandIds = {};
    int serverLastPage = 1;

    // STEP 1: Fast Page 1 fetch (per_page = 100)
    try {
      final response = await repository.fetchProductsByType(
        type: listingType,
        identifier: identifier,
        sortType: selectedSortingType,
        currentPage: 1,
        perPage: 100,
        isSearchInStore: isSearchInStore ?? false,
        storeSlug: storeSlug ?? '',
        includeChildCategories: includeChildCategories,
        categorySlugs: appliedCategorySlugs,
        brandSlugs: appliedBrandSlugs,
        attributeIds: appliedAttributeIds,
      );

      if (isClosed || session != _discountScanSession) return;

      final rawProducts = _extractProducts(response);
      final data = response['data'];

      if (data != null && data is Map) {
        serverLastPage = _safeInt(data['last_page'], fallback: 1);
        if (data['category_ids'] is List) {
          allCategoryIds.addAll(List<int>.from(data['category_ids']));
        }
        if (data['brand_ids'] is List) {
          allBrandIds.addAll(List<int>.from(data['brand_ids']));
        }
      }

      for (final p in rawProducts) {
        if (_qualifiesForFiftyPercent(p)) {
          _scannedDiscountProducts[p.id] = p;
          if (p.categoryId > 0) allCategoryIds.add(p.categoryId);
          if (p.brandId > 0) allBrandIds.add(p.brandId);
        }
      }

      final filtered = _getFilteredDiscountProducts();
      final sortedList = _sortProducts(filtered, selectedSortingType);
      totalProducts = sortedList.length;

      // Immediately render Page 1 items in < 1 second
      emit(ProductListingLoaded(
        message: response['message'] ?? '',
        productList: sortedList,
        hasReachedMax: true,
        isFilterLoading: false,
        isLoading: false,
        currentSortType: currentSortType,
        totalProducts: totalProducts,
        keywords: const [],
        categoryIds: allCategoryIds.toList(),
        brandIds: allBrandIds.toList(),
      ));
    } catch (e, err) {
      log('Error fetching page 1 of discount catalog: $err');
      emit(ProductListingFailed(error: e.toString()));
      return;
    }

    // STEP 2: Concurrently fetch remaining pages (page 2..last_page, capped at 15)
    final maxScanPage = math.min(serverLastPage, 15);
    if (maxScanPage <= 1) return;

    final List<int> remainingPages = [
      for (int p = 2; p <= maxScanPage; p++) p
    ];

    const int batchSize = 5;
    for (int i = 0; i < remainingPages.length; i += batchSize) {
      if (isClosed || session != _discountScanSession) return;

      final batch = remainingPages.sublist(
        i,
        math.min(i + batchSize, remainingPages.length),
      );

      try {
        final responses = await Future.wait(
          batch.map((page) => repository.fetchProductsByType(
                type: listingType,
                identifier: identifier,
                sortType: selectedSortingType,
                currentPage: page,
                perPage: 100,
                isSearchInStore: isSearchInStore ?? false,
                storeSlug: storeSlug ?? '',
                includeChildCategories: includeChildCategories,
                categorySlugs: appliedCategorySlugs,
                brandSlugs: appliedBrandSlugs,
                attributeIds: appliedAttributeIds,
              )),
        );

        if (isClosed || session != _discountScanSession) return;

        bool newItemsAdded = false;

        for (final resp in responses) {
          final pageProducts = _extractProducts(resp);
          final pData = resp['data'];
          if (pData != null && pData is Map) {
            if (pData['category_ids'] is List) {
              allCategoryIds.addAll(List<int>.from(pData['category_ids']));
            }
            if (pData['brand_ids'] is List) {
              allBrandIds.addAll(List<int>.from(pData['brand_ids']));
            }
          }

          for (final p in pageProducts) {
            if (_qualifiesForFiftyPercent(p)) {
              if (!_scannedDiscountProducts.containsKey(p.id)) {
                _scannedDiscountProducts[p.id] = p;
                newItemsAdded = true;
              }
              if (p.categoryId > 0) allCategoryIds.add(p.categoryId);
              if (p.brandId > 0) allBrandIds.add(p.brandId);
            }
          }
        }

        if (newItemsAdded) {
          final filtered = _getFilteredDiscountProducts();
          final sortedList = _sortProducts(filtered, selectedSortingType);
          totalProducts = sortedList.length;

          emit(ProductListingLoaded(
            message: '',
            productList: sortedList,
            hasReachedMax: true,
            isFilterLoading: false,
            isLoading: false,
            currentSortType: currentSortType,
            totalProducts: totalProducts,
            keywords: const [],
            categoryIds: allCategoryIds.toList(),
            brandIds: allBrandIds.toList(),
          ));
        }
      } catch (e, err) {
        log('Error scanning batch $batch in discount catalog: $err');
      }
    }
  }

  Future<void> _onFetchListingProducts(
    FetchListingProducts event,
    Emitter<ProductListingState> emit,
  ) async {
    if (event.type == ProductListingType.discount) {
      appliedCategorySlugs.clear();
      appliedBrandSlugs.clear();
      appliedAttributeIds.clear();
      await _scanDiscountCatalog(
        emit,
        listingType: event.type,
        identifier: event.identifier,
        storeSlug: event.storeSlug,
        sortType: event.sortType,
        isSearchInStore: event.isSearchInStore,
        includeChildCategories: event.includeChildCategories,
      );
      return;
    }

    emit(ProductListingLoading());
    try {
      appliedCategorySlugs.clear();
      appliedBrandSlugs.clear();
      appliedAttributeIds.clear();
      currentPage = 1;
      hasReachedMax = false;
      isLoadingMore = false;
      currentSortType = SortType.relevance;
      List<dynamic> keywords = [];
      List<int> categoryIds = [];
      List<int> brandIds = [];
      type = event.type;
      totalProducts = 0;
      selectedSortingType = event.sortType ?? 'default';
      final fetchPerPage = perPage;

      final response = await repository.fetchProductsByType(
        type: event.type,
        identifier: event.identifier,
        sortType: selectedSortingType,
        currentPage: currentPage,
        perPage: fetchPerPage,
        isSearchInStore: event.isSearchInStore ?? false,
        storeSlug: event.storeSlug ?? '',
        includeChildCategories: event.includeChildCategories,
        categorySlugs: appliedCategorySlugs,
        brandSlugs: appliedBrandSlugs,
        attributeIds: appliedAttributeIds,
      );

      List<ProductData> products = _extractProducts(response);
      final data = response['data'];

      if (data != null && data is Map) {
        totalProducts = _safeInt(data['total']);
        final currentTotal = _safeInt(data['current_page'], fallback: 1);
        final lastPageNum = _safeInt(data['last_page'], fallback: 1);
        categoryIds = List<int>.from(data['category_ids'] ?? []);
        brandIds = List<int>.from(data['brand_ids'] ?? []);
        if (event.type == ProductListingType.search) {
          keywords = data['keywords'] as List<dynamic>? ?? [];
        }
        hasReachedMax =
            currentTotal >= lastPageNum || products.length < perPage;
      } else {
        hasReachedMax = products.length < perPage;
      }

      log('Category and Brands Filter $categoryIds $brandIds');

      emit(ProductListingLoaded(
        message: response['message'] ?? '',
        productList: products,
        hasReachedMax: hasReachedMax,
        isFilterLoading: false,
        isLoading: false,
        currentSortType: currentSortType,
        totalProducts: totalProducts,
        keywords: keywords,
        categoryIds: categoryIds,
        brandIds: brandIds,
      ));
    } catch (e, err) {
      log('Hello from Product list  ${err.toString()}');
      emit(ProductListingFailed(error: e.toString()));
    }
  }

  Future<void> _onFetchMoreListingProducts(
    FetchMoreListingProducts event,
    Emitter<ProductListingState> emit,
  ) async {
    if (type == ProductListingType.discount) {
      // Catalog scanning handles all available pages automatically
      return;
    }
    if (hasReachedMax || isLoadingMore) return;

    final currentState = state;
    if (currentState is ProductListingLoaded) {
      isLoadingMore = true;
      try {
        currentPage += 1;
        List<dynamic> keywords = [];
        List<int> categoryIds = [];
        List<int> brandIds = [];

        final response = await repository.fetchProductsByType(
          type: type,
          identifier: event.identifier,
          sortType: selectedSortingType,
          currentPage: currentPage,
          perPage: perPage,
          isSearchInStore: event.isSearchInStore ?? false,
          storeSlug: event.storeSlug ?? '',
          categorySlugs: appliedCategorySlugs,
          brandSlugs: appliedBrandSlugs,
          attributeIds: appliedAttributeIds,
        );

        List<ProductData> newProducts = _extractProducts(response);
        final data = response['data'];

        if (data != null && data is Map) {
          if (event.type == ProductListingType.search) {
            keywords = data['keywords'] as List<dynamic>? ?? [];
          }
          final currentTotal = _safeInt(data['current_page'], fallback: 1);
          final lastPageNum = _safeInt(data['last_page'], fallback: 1);
          hasReachedMax =
              currentTotal >= lastPageNum || newProducts.length < perPage;
          categoryIds = List<int>.from(data['category_ids'] ?? []);
          brandIds = List<int>.from(data['brand_ids'] ?? []);
        } else {
          hasReachedMax = newProducts.length < perPage;
        }

        final updatedProductList =
            List<ProductData>.from(currentState.productList);
        for (final p in newProducts) {
          if (!updatedProductList.any((e) => e.id == p.id)) {
            updatedProductList.add(p);
          }
        }

        emit(ProductListingLoaded(
          message: response['message'] ?? '',
          productList: updatedProductList,
          hasReachedMax: hasReachedMax,
          isFilterLoading: false,
          isLoading: false,
          currentSortType: currentSortType,
          totalProducts: totalProducts,
          keywords: keywords,
          categoryIds: categoryIds,
          brandIds: brandIds,
        ));
      } catch (e) {
        currentPage -= 1;
        emit(ProductListingFailed(error: e.toString()));
      } finally {
        isLoadingMore = false;
      }
    }
  }

  Future<void> _onFetchSortedListingProducts(
    FetchSortedListingProducts event,
    Emitter<ProductListingState> emit,
  ) async {
    selectedSortingType = event.sortType;
    currentSortType =
        SortOption.getSortOptionByApiValue(event.sortType).type;

    if (type == ProductListingType.discount) {
      if (_scannedDiscountProducts.isNotEmpty) {
        final filtered = _getFilteredDiscountProducts();
        final sortedList = _sortProducts(filtered, selectedSortingType);
        totalProducts = sortedList.length;

        emit(ProductListingLoaded(
          message: '',
          productList: sortedList,
          hasReachedMax: hasReachedMax,
          isFilterLoading: false,
          isLoading: false,
          currentSortType: currentSortType,
          totalProducts: totalProducts,
          keywords: const [],
          categoryIds: state is ProductListingLoaded
              ? (state as ProductListingLoaded).categoryIds
              : null,
          brandIds: state is ProductListingLoaded
              ? (state as ProductListingLoaded).brandIds
              : null,
        ));
        return;
      }

      await _scanDiscountCatalog(
        emit,
        listingType: event.type,
        identifier: event.identifier,
        storeSlug: event.storeSlug,
        sortType: event.sortType,
        isSearchInStore: event.isSearchInStore,
      );
      return;
    }

    final currentState = state;
    if (currentState is ProductListingLoaded) {
      emit(ProductListingLoaded(
        message: currentState.message,
        productList: [],
        hasReachedMax: false,
        isFilterLoading: true,
        isLoading: false,
        currentSortType: currentState.currentSortType,
        totalProducts: 0,
      ));
    }

    try {
      currentPage = 1;
      hasReachedMax = false;
      isLoadingMore = false;
      List<dynamic> keywords = [];
      List<int> categoryIds = [];
      List<int> brandIds = [];

      final response = await repository.fetchProductsByType(
        type: type,
        identifier: event.identifier,
        sortType: event.sortType,
        currentPage: currentPage,
        perPage: perPage,
        isSearchInStore: event.isSearchInStore ?? false,
        storeSlug: event.storeSlug ?? '',
        categorySlugs: appliedCategorySlugs,
        brandSlugs: appliedBrandSlugs,
        attributeIds: appliedAttributeIds,
      );

      List<ProductData> products = _extractProducts(response);
      final data = response['data'];

      if (data != null && data is Map) {
        final currentTotal = _safeInt(data['current_page'], fallback: 1);
        final lastPageNum = _safeInt(data['last_page'], fallback: 1);
        hasReachedMax =
            currentTotal >= lastPageNum || products.length < perPage;
        categoryIds = List<int>.from(data['category_ids'] ?? []);
        brandIds = List<int>.from(data['brand_ids'] ?? []);
        if (event.type == ProductListingType.search) {
          keywords = data['keywords'] as List<dynamic>? ?? [];
        }
      } else {
        hasReachedMax = products.length < perPage;
      }

      emit(ProductListingLoaded(
        message: response['message'] ?? '',
        productList: products,
        hasReachedMax: hasReachedMax,
        isFilterLoading: false,
        isLoading: false,
        currentSortType: currentSortType,
        totalProducts: totalProducts,
        keywords: keywords,
        categoryIds: categoryIds,
        brandIds: brandIds,
      ));
    } catch (e) {
      emit(ProductListingFailed(error: e.toString()));
    }
  }

  Future<void> _onResetSearchKeywords(
    ResetSearchKeywords event,
    Emitter<ProductListingState> emit,
  ) async {
    emit(ProductListingInitial());
  }

  Future<void> _onFetchFilteredListingProducts(
    FetchFilteredListingProducts event,
    Emitter<ProductListingState> emit,
  ) async {
    type = event.type;
    appliedCategorySlugs = event.categorySlugs;
    appliedBrandSlugs = event.brandSlugs;
    appliedAttributeIds = event.attributeIds;

    if (event.type == ProductListingType.discount) {
      if (_scannedDiscountProducts.isNotEmpty) {
        final filtered = _getFilteredDiscountProducts();
        final sortedList = _sortProducts(filtered, selectedSortingType);
        totalProducts = sortedList.length;
        currentSortType =
            SortOption.getSortOptionByApiValue(selectedSortingType).type;

        emit(ProductListingLoaded(
          message: '',
          productList: sortedList,
          hasReachedMax: hasReachedMax,
          isFilterLoading: false,
          isLoading: false,
          currentSortType: currentSortType,
          totalProducts: totalProducts,
          keywords: const [],
          categoryIds: state is ProductListingLoaded
              ? (state as ProductListingLoaded).categoryIds
              : null,
          brandIds: state is ProductListingLoaded
              ? (state as ProductListingLoaded).brandIds
              : null,
        ));
        return;
      }

      await _scanDiscountCatalog(
        emit,
        listingType: event.type,
        identifier: event.identifier,
        storeSlug: event.storeSlug,
        sortType: selectedSortingType,
        isSearchInStore: event.isSearchInStore,
      );
      return;
    }

    final currentState = state;

    if (currentState is ProductListingLoaded) {
      emit(ProductListingLoaded(
        message: currentState.message,
        productList: currentState.productList,
        hasReachedMax: false,
        isFilterLoading: true,
        isLoading: false,
        currentSortType: currentState.currentSortType,
        totalProducts: currentState.totalProducts,
        keywords: currentState.keywords,
        categoryIds: currentState.categoryIds,
        brandIds: currentState.brandIds,
      ));
    } else {
      emit(ProductListingLoading());
    }

    try {
      currentPage = 1;
      hasReachedMax = false;
      isLoadingMore = false;
      List<dynamic> keywords = [];
      List<int> categoryIds = [];
      List<int> brandIds = [];

      final response = await repository.fetchProductsByType(
        type: event.type,
        identifier: event.identifier,
        sortType: selectedSortingType,
        currentPage: currentPage,
        perPage: perPage,
        isSearchInStore: event.isSearchInStore ?? false,
        storeSlug: event.storeSlug ?? '',
        categorySlugs: appliedCategorySlugs,
        brandSlugs: appliedBrandSlugs,
        attributeIds: appliedAttributeIds,
      );

      List<ProductData> products = _extractProducts(response);
      final data = response['data'];

      if (data != null && data is Map) {
        totalProducts = _safeInt(data['total']);
        final currentTotal = _safeInt(data['current_page'], fallback: 1);
        final lastPageNum = _safeInt(data['last_page'], fallback: 1);
        categoryIds = List<int>.from(data['category_ids'] ?? []);
        brandIds = List<int>.from(data['brand_ids'] ?? []);
        if (event.type == ProductListingType.search) {
          keywords = data['keywords'] as List<dynamic>? ?? [];
        }
        hasReachedMax =
            currentTotal >= lastPageNum || products.length < perPage;
        currentSortType =
            SortOption.getSortOptionByApiValue(selectedSortingType).type;
      } else {
        hasReachedMax = products.length < perPage;
      }

      emit(ProductListingLoaded(
        message: response['message'] ?? '',
        productList: products,
        hasReachedMax: hasReachedMax,
        isFilterLoading: false,
        isLoading: false,
        currentSortType: currentSortType,
        totalProducts: totalProducts,
        keywords: keywords,
        categoryIds: categoryIds,
        brandIds: brandIds,
      ));
    } catch (e) {
      emit(ProductListingFailed(error: e.toString()));
    }
  }

  Future<void> _onApplyFiltersAndSort(
    ApplyFiltersAndSort event,
    Emitter<ProductListingState> emit,
  ) async {
    add(FetchFilteredListingProducts(
      type: event.type,
      identifier: event.identifier,
      storeSlug: event.storeSlug,
      isSearchInStore: event.isSearchInStore,
      categorySlugs: event.categorySlugs,
      brandSlugs: event.brandSlugs,
      attributeIds: event.attributeIds,
    ));
  }

  Future<void> _onClearProductFilters(
    ClearProductFilters event,
    Emitter<ProductListingState> emit,
  ) async {
    appliedCategorySlugs.clear();
    appliedBrandSlugs.clear();
    appliedAttributeIds.clear();

    if (event.type == ProductListingType.discount &&
        _scannedDiscountProducts.isNotEmpty) {
      final sortedList = _sortProducts(
        _scannedDiscountProducts.values.toList(),
        selectedSortingType,
      );
      totalProducts = sortedList.length;
      currentSortType =
          SortOption.getSortOptionByApiValue(selectedSortingType).type;

      emit(ProductListingLoaded(
        message: '',
        productList: sortedList,
        hasReachedMax: hasReachedMax,
        isFilterLoading: false,
        isLoading: false,
        currentSortType: currentSortType,
        totalProducts: totalProducts,
        keywords: const [],
        categoryIds: state is ProductListingLoaded
            ? (state as ProductListingLoaded).categoryIds
            : null,
        brandIds: state is ProductListingLoaded
            ? (state as ProductListingLoaded).brandIds
            : null,
      ));
      return;
    }

    add(FetchListingProducts(
      type: event.type,
      identifier: event.identifier,
      storeSlug: event.storeSlug,
      sortType: selectedSortingType,
      isSearchInStore: event.isSearchInStore,
    ));
  }
}
