import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hyper_local/config/helper.dart';
import 'package:hyper_local/config/theme.dart';
import 'package:hyper_local/utils/widgets/custom_image_container.dart';

class CustomBrandsCard extends StatelessWidget {
  final String brandName;
  final String brandImage;
  const CustomBrandsCard(
      {super.key, required this.brandName, required this.brandImage});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: isTablet(context) ? 65.w : 100.w,
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border.all(
              color: Colors.grey.withValues(alpha: 0.2),
              width: 1,
              style: BorderStyle.solid),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
                color: Theme.of(context)
                    .colorScheme
                    .tertiary
                    .withValues(alpha: 0.1),
                blurRadius: 0.5,
                spreadRadius: 0)
          ]),
      padding: EdgeInsets.all(8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: brandImage.isNotEmpty
                ? CustomImageContainer(
                    imagePath: brandImage,
                    fit: BoxFit.contain,
                    errorWidget: Icon(Icons.store,
                        color: AppTheme.primaryColor, size: 32),
                  )
                : Icon(Icons.store, color: AppTheme.primaryColor, size: 32),
          ),
          SizedBox(height: 4.h),
          Text(
            brandName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.sp,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
