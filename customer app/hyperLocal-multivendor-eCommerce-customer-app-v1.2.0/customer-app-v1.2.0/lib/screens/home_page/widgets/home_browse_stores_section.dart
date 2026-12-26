import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:hyper_local/config/helper.dart';
import 'package:hyper_local/config/theme.dart';
import 'package:hyper_local/l10n/app_localizations.dart';
import 'package:hyper_local/router/app_routes.dart';
import 'package:hyper_local/screens/near_by_stores/bloc/near_by_store/near_by_store_bloc.dart';
import 'package:hyper_local/screens/near_by_stores/model/near_by_store_model.dart';
import 'package:hyper_local/utils/widgets/custom_image_container.dart';
import 'package:hyper_local/utils/widgets/custom_shimmer.dart';

class HomeBrowseStoresSection extends StatelessWidget {
  const HomeBrowseStoresSection({super.key});

  @override
  Widget build(BuildContext context) {
    if (AppHelpers.systemVendorTypeIsSingle) {
      return const SizedBox.shrink();
    }

    return BlocBuilder<NearByStoreBloc, NearByStoreState>(
      builder: (context, state) {
        if (state is NearByStoreLoading) {
          return _buildShimmer(context);
        }

        if (state is NearByStoreLoaded) {
          final stores = state.stores.stores;
          if (stores.isEmpty) {
            return const SizedBox.shrink();
          }

          return Container(
            margin: EdgeInsets.only(top: 8.h, bottom: 12.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildHeader(context),
                SizedBox(height: 10.h),
                _buildStoresList(context, stores),
              ],
            ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 36.r,
                  height: 36.r,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF5F259F), Color(0xFF7B2FF7)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.storefront_rounded,
                      size: 20.r,
                      color: Colors.white,
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Browse Stores',
                        style: TextStyle(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF1F1F1F),
                          letterSpacing: 0.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        'Explore trusted local vendors near you',
                        style: TextStyle(
                          fontSize: 11.5.sp,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.65)
                              : Colors.grey.shade600,
                          fontWeight: FontWeight.w400,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          InkWell(
            borderRadius: BorderRadius.circular(8.r),
            onTap: () {
              try {
                final navigationShell = StatefulNavigationShell.of(context);
                navigationShell.goBranch(2, initialLocation: false);
              } catch (_) {
                GoRouter.of(context).push(AppRoutes.nearbyStores);
              }
            },
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 4.h),
              child: Text(
                l10n?.seeAll ?? 'See All',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.tertiary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5.sp,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoresList(BuildContext context, List<StoreData> stores) {
    final cardWidth = (MediaQuery.of(context).size.width - 44.w) / 2;
    return SizedBox(
      height: 165.h,
      child: ListView.separated(
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: stores.length,
        separatorBuilder: (context, index) => SizedBox(width: 12.w),
        itemBuilder: (context, index) {
          final store = stores[index];
          return _buildStoreCard(context, store, cardWidth);
        },
      ),
    );
  }

  Widget _buildStoreCard(BuildContext context, StoreData store, double cardWidth) {
    final double rating = double.tryParse(store.avgStoreRating ?? '0.0') ?? 0.0;
    final int feedbackCount = store.totalStoreFeedback ?? 0;
    final double distance = store.distance ?? 0.0;
    final bool isOpen = store.status?.isOpen ?? true;

    final String distanceLabel = distance < 1.0
        ? '${(distance * 1000).round()} m'
        : '${distance.toStringAsFixed(1)} km';

    return GestureDetector(
      onTap: () {
        GoRouter.of(context).push(
          AppRoutes.nearbyStoreDetails,
          extra: {
            'store-slug': store.slug,
            'store-name': store.name,
          },
        );
      },
      child: Container(
        width: cardWidth,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.12),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Section: Banner + Logo + Rating + Open Status
            SizedBox(
              height: 98.h,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Banner Image
                  ClipRRect(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(13.r)),
                    child: Container(
                      height: 82.h,
                      width: double.infinity,
                      color: Colors.grey.shade200,
                      child: store.banner?.isNotEmpty == true
                          ? CustomImageContainer(
                              imagePath: store.banner!,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Color(0xFF5F259F), Color(0xFF8E44AD)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.storefront_rounded,
                                  color: Colors.white60,
                                  size: 32,
                                ),
                              ),
                            ),
                    ),
                  ),

                  // Rating Badge (Top-Right)
                  Positioned(
                    top: 6.h,
                    right: 6.w,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 2.h),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(10.r),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.12),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            AppTheme.ratingStarIconFilled,
                            size: 11.sp,
                            color: AppTheme.ratingStarColor,
                          ),
                          SizedBox(width: 2.5.w),
                          Text(
                            '${rating.toStringAsFixed(1)}/5 ($feedbackCount)',
                            style: TextStyle(
                              fontSize: 9.5.sp,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Closed chip if store is currently closed
                  if (!isOpen)
                    Positioned(
                      top: 6.h,
                      left: 6.w,
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: Colors.red.shade600,
                          borderRadius: BorderRadius.circular(5.r),
                        ),
                        child: Text(
                          'Closed',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 8.5.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                  // Store Logo Avatar (overlapping bottom-left of banner)
                  Positioned(
                    bottom: 0,
                    left: 10.w,
                    child: Stack(
                      children: [
                        Container(
                          width: 40.r,
                          height: 40.r,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            border: Border.all(
                              color: Colors.white,
                              width: 2.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.15),
                                blurRadius: 5,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: store.logo?.isNotEmpty == true
                                ? CustomImageContainer(
                                    imagePath: store.logo!,
                                    fit: BoxFit.cover,
                                  )
                                : Container(
                                    color: AppTheme.primarySoft,
                                    child: Icon(
                                      Icons.storefront_rounded,
                                      size: 18.r,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                          ),
                        ),
                        // Online / Status Dot
                        Positioned(
                          bottom: 2.r,
                          right: 2.r,
                          child: Container(
                            width: 10.r,
                            height: 10.r,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isOpen ? Colors.green.shade500 : Colors.red.shade400,
                              border: Border.all(
                                color: Colors.white,
                                width: 1.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Store Info Details
            Padding(
              padding: EdgeInsets.fromLTRB(10.w, 4.h, 10.w, 8.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    store.name ?? 'Store',
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.tertiary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 4.h),
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 12.sp,
                        color: Colors.grey.shade600,
                      ),
                      SizedBox(width: 2.w),
                      Expanded(
                        child: Text(
                          store.address?.isNotEmpty == true
                              ? store.address!
                              : 'Trusted Local Vendor',
                          style: TextStyle(
                            fontSize: 10.sp,
                            color: Colors.grey.shade600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(5.r),
                        ),
                        child: Text(
                          distanceLabel,
                          style: TextStyle(
                            fontSize: 9.5.sp,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmer(BuildContext context) {
    final cardWidth = (MediaQuery.of(context).size.width - 44.w) / 2;
    return Container(
      margin: EdgeInsets.only(top: 8.h, bottom: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context),
          SizedBox(height: 10.h),
          SizedBox(
            height: 165.h,
            child: ListView.separated(
              padding: EdgeInsets.symmetric(horizontal: 16.w),
              scrollDirection: Axis.horizontal,
              itemCount: 3,
              separatorBuilder: (context, index) => SizedBox(width: 12.w),
              itemBuilder: (context, index) {
                return ShimmerWidget.rectangular(
                  width: cardWidth,
                  height: 165.h,
                  isBorder: true,
                  borderRadius: 14.r,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
