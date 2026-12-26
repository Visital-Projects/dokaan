import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import '../../../config/helper.dart';
import '../../../config/theme.dart';
import '../../../utils/widgets/custom_toast.dart';

class DeliveryVerificationOtpCard extends StatelessWidget {
  final String otp;
  final EdgeInsets? margin;

  const DeliveryVerificationOtpCard({
    super.key,
    required this.otp,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    if (otp.trim().isEmpty) return const SizedBox.shrink();

    final dark = isDarkMode(context);

    return Container(
      margin: margin ?? EdgeInsets.only(bottom: 12.h),
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: dark ? AppTheme.primarySoftDark : AppTheme.primarySoft,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryColor.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: EdgeInsets.all(8.r),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  TablerIcons.shield_check,
                  size: 22.sp,
                  color: AppTheme.primaryColor,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Delivery Verification OTP',
                      style: TextStyle(
                        fontSize: isTablet(context) ? 18 : 14.sp,
                        fontWeight: FontWeight.w700,
                        fontFamily: AppTheme.fontFamily,
                        color: dark ? Colors.white : AppTheme.primaryDark,
                      ),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      'Share with delivery partner at doorstep',
                      style: TextStyle(
                        fontSize: isTablet(context) ? 14 : 11.sp,
                        fontWeight: FontWeight.w400,
                        fontFamily: AppTheme.fontFamily,
                        color: dark ? Colors.white70 : Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: otp));
              ToastManager.show(
                context: context,
                message: 'OTP copied to clipboard',
                type: ToastType.success,
              );
            },
            borderRadius: BorderRadius.circular(10.r),
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 16.w),
              decoration: BoxDecoration(
                color:
                    dark ? Theme.of(context).colorScheme.surface : Colors.white,
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(
                  color: AppTheme.primaryColor.withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    otp.split('').join('  '),
                    style: TextStyle(
                      fontSize: isTablet(context) ? 26 : 22.sp,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 4.w,
                      color: AppTheme.primaryColor,
                      fontFamily: AppTheme.fontFamily,
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Icon(
                    TablerIcons.copy,
                    size: 16.sp,
                    color: Colors.grey.shade500,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
