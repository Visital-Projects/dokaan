import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hyper_local/utils/widgets/custom_card.dart';
import '../../../../config/colors.dart';
import '../../../../utils/widgets/custom_text.dart';
import '../../../../utils/widgets/custom_button.dart';
import '../../model/available_orders.dart';
import '../../../../utils/currency_formatter.dart';
import '../../bloc/items_collected_bloc/items_collected_bloc.dart';
import '../../bloc/items_collected_bloc/items_collected_state.dart';
import '../../../../l10n/app_localizations.dart';

class ItemCard extends StatelessWidget {
  final Items item;
  final String? orderStatus;
  final bool from;
  final bool isCollected;
  final bool isDelivered;
  final bool isLoading;
  final bool isOtpVerified;
  final bool? orderRequiresOtp;
  final bool? orderOtpVerified;
  final VoidCallback? onCollect;
  final VoidCallback? onDelivered;
  final VoidCallback? onTap;
  final VoidCallback? onReachedDestination;

  const ItemCard({
    super.key,
    required this.item,
    required this.orderStatus,
    required this.from,
    required this.isCollected,
    required this.isDelivered,
    required this.isLoading,
    this.isOtpVerified = false,
    this.orderRequiresOtp,
    this.orderOtpVerified,
    this.onCollect,
    this.onDelivered,
    this.onTap,
    this.onReachedDestination,
  });

  @override
  Widget build(BuildContext context) {
    final bool canCollect =
        item.status?.toLowerCase() == 'preparing' ||
        item.status?.toLowerCase() == 'ready' ||
        orderStatus?.toLowerCase() == 'assigned';

    return BlocBuilder<ItemsCollectedBloc, ItemsCollectedState>(
      builder: (context, state) {
        return GestureDetector(
          onTap: onTap,
          child: CustomCard(
            padding: EdgeInsets.all(16.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 50.w,
                      height: 50.h,
                      decoration: BoxDecoration(
                        color: AppColors.primarySoft,
                        image: DecorationImage(
                          image: NetworkImage(item.product?.image ?? ''),
                        ),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      child:
                          item.product?.image == null
                              ? Center(
                                child: Icon(
                                  Icons.shopping_bag,
                                  color: AppColors.primaryColor,
                                  size: 20.sp,
                                ),
                              )
                              : const SizedBox(),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: CustomText(
                        text:
                            item.title ??
                            AppLocalizations.of(context)!.unknownItem,
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12.h),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CustomText(
                          text:
                              '${AppLocalizations.of(context)!.quantity}: ${item.quantity ?? 1}',
                          fontSize: 14.sp,
                          color: Colors.grey[600],
                        ),
                        SizedBox(height: 4.h),
                        CustomText(
                          text: CurrencyFormatter.formatAmount(
                            context,
                            item.price ?? '0',
                          ),
                          fontSize: 16.sp,
                          fontWeight: FontWeight.bold,
                          color: AppColors.secondaryColor,
                        ),
                      ],
                    ),

                    // Order delivery is now handled by the single order-level "Deliver Order" button
                    if (isLoading)
                      SizedBox(
                        width: 24.w,
                        height: 24.h,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            AppColors.primaryColor,
                          ),
                        ),
                      )
                    else if (isDelivered)
                      Column(
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: Colors.green,
                            size: 24.sp,
                          ),
                          SizedBox(height: 4.h),
                          CustomText(
                            text: AppLocalizations.of(context)!.delivered,
                            fontSize: 12.sp,
                            color: Colors.green,
                            fontWeight: FontWeight.w500,
                          ),
                        ],
                      )
                    else if (isCollected)
                      Column(
                        children: [
                          Icon(
                            Icons.check_circle,
                            color: AppColors.primaryColor,
                            size: 24.sp,
                          ),
                          SizedBox(height: 4.h),
                          CustomText(
                            text: AppLocalizations.of(context)!.collected,
                            fontSize: 12.sp,
                            color: AppColors.primaryColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ],
                      )
                    else if (orderStatus?.toLowerCase() == 'assigned')
                      CustomButton(
                        width: 100.w,
                        height: 40.h,
                        textSize: 15.sp,
                        text: AppLocalizations.of(context)!.collect,
                        onPressed: canCollect ? onCollect : null,
                        backgroundColor:
                            canCollect ? AppColors.primaryColor : Colors.grey,
                        textColor: Colors.white,
                        borderRadius: 8.r,
                        padding: EdgeInsets.symmetric(
                          horizontal: 16.w,
                          vertical: 8.h,
                        ),
                        textStyle: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else
                      CustomText(
                        text: (item.status ?? '').replaceAll('_', ' '),
                        fontSize: 12.sp,
                        color: Colors.grey[600],
                        fontWeight: FontWeight.w500,
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
