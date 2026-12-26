import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:hyper_local/config/helper.dart';
import 'package:hyper_local/config/theme.dart';

class HomeHeaderQuickCards extends StatelessWidget {
  final VoidCallback? onPopularOrdersTap;
  final VoidCallback? onFiftyPercentOffTap;

  const HomeHeaderQuickCards({
    super.key,
    this.onPopularOrdersTap,
    this.onFiftyPercentOffTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 16.w),
      child: Row(
        children: [
          // Left Card: Popular Orders (60% width)
          Expanded(
            flex: 60,
            child: _buildPopularOrdersCard(context),
          ),
          SizedBox(width: 10.w),
          // Right Card: 50%+ OFF (40% width)
          Expanded(
            flex: 40,
            child: _buildFiftyPercentOffCard(context),
          ),
        ],
      ),
    );
  }

  Widget _buildPopularOrdersCard(BuildContext context) {
    final isDark = isDarkMode(context);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPopularOrdersTap,
        borderRadius: BorderRadius.circular(14.r),
        child: Container(
          height: 54.h,
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
          decoration: BoxDecoration(
            color: isDark ? AppTheme.darkProductCardColor : Colors.white,
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(
              color: isDark
                  ? AppTheme.darkOutlineVariant
                  : const Color(0xFFEADBFF),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Purple flame icon badge on left (28.r)
              Container(
                width: 28.r,
                height: 28.r,
                decoration: BoxDecoration(
                  color: const Color(0xFFF3ECFF),
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Center(
                  child: Icon(
                    TablerIcons.flame,
                    color: const Color(0xFF5F259F),
                    size: 16.sp,
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              // Content Column
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Popular Orders',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? Colors.white
                            : const Color(0xFF1F1F1F),
                      ),
                    ),
                    SizedBox(height: 1.5.h),
                    Text(
                      'Shop what everyone loves!',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5.sp,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? Colors.grey[400]
                            : const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              // Right chevron
              Icon(
                Icons.chevron_right,
                size: 16.sp,
                color: const Color(0xFF5F259F),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFiftyPercentOffCard(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onFiftyPercentOffTap,
        borderRadius: BorderRadius.circular(14.r),
        child: Container(
          height: 54.h,
          padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 6.h),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFF6CC), // warm pastel cream
                Color(0xFFFEF08A), // warm pastel yellow
              ],
            ),
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(
              color: const Color(0xFFFDE047),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Purple discount tag badge (26.r)
              Container(
                width: 26.r,
                height: 26.r,
                decoration: BoxDecoration(
                  color: const Color(0xFF5F259F).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7.r),
                ),
                child: Center(
                  child: Icon(
                    TablerIcons.discount_2,
                    size: 14.sp,
                    color: const Color(0xFF5F259F),
                  ),
                ),
              ),
              SizedBox(width: 6.w),
              // Content Column
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '50%+ OFF',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5.sp,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF5F259F),
                        letterSpacing: 0.2,
                      ),
                    ),
                    SizedBox(height: 1.5.h),
                    Text(
                      'Half Price & More',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5.sp,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF854D0E),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
