import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../../config/colors.dart';

/// Centered floating dialog for order-level Delivery OTP verification
/// (or simple delivery confirmation when OTP is not required).
class DeliveryOtpDialog extends StatefulWidget {
  final int orderId;
  final bool requiresOtp;
  final Future<Map<String, dynamic>> Function(String? otp) onConfirm;
  final VoidCallback? onOtpRequiredDetected;

  const DeliveryOtpDialog({
    super.key,
    required this.orderId,
    required this.requiresOtp,
    required this.onConfirm,
    this.onOtpRequiredDetected,
  });

  static Future<Map<String, dynamic>?> show({
    required BuildContext context,
    required int orderId,
    required bool requiresOtp,
    required Future<Map<String, dynamic>> Function(String? otp) onConfirm,
    VoidCallback? onOtpRequiredDetected,
  }) {
    return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DeliveryOtpDialog(
        orderId: orderId,
        requiresOtp: requiresOtp,
        onConfirm: onConfirm,
        onOtpRequiredDetected: onOtpRequiredDetected,
      ),
    );
  }

  @override
  State<DeliveryOtpDialog> createState() => _DeliveryOtpDialogState();
}

class _DeliveryOtpDialogState extends State<DeliveryOtpDialog> {
  final TextEditingController _otpController = TextEditingController();
  late bool _requiresOtp;
  bool _isSubmitting = false;
  String? _errorMessage;

  bool get _canSubmit {
    if (_isSubmitting) return false;
    if (!_requiresOtp) return true;
    return _otpController.text.trim().length == 6;
  }

  @override
  void initState() {
    super.initState();
    _requiresOtp = widget.requiresOtp;
    _otpController.addListener(() {
      if (mounted) {
        setState(() {
          if (_errorMessage != null) {
            _errorMessage = null;
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final otp = _requiresOtp ? _otpController.text.trim() : null;
      final response = await widget.onConfirm(otp);

      if (!mounted) return;

      if (response['success'] == true) {
        Navigator.of(context).pop(response);
        return;
      }

      final message =
          response['message']?.toString().trim().isNotEmpty == true
              ? response['message'].toString()
              : 'Delivery verification failed. Please try again.';
      final code =
          response['data'] is Map
              ? response['data']['code']?.toString().toUpperCase()
              : null;

      // Immediately switch to OTP input mode if backend enforces OTP_REQUIRED
      final bool switchedToOtp =
          !_requiresOtp &&
          (code == 'OTP_REQUIRED' ||
              code == 'INVALID_OTP' ||
              message.toLowerCase().contains('otp'));

      if (switchedToOtp) {
        widget.onOtpRequiredDetected?.call();
      }

      setState(() {
        if (switchedToOtp) {
          _requiresOtp = true;
        }
        _isSubmitting = false;
        _errorMessage = message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Unable to reach server. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1F1F24) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF1A1A2E);
    final mutedColor = isDark ? Colors.grey[400]! : const Color(0xFF6B7280);

    return PopScope(
      canPop: !_isSubmitting,
      child: Dialog(
        backgroundColor: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.r),
        ),
        insetPadding: EdgeInsets.symmetric(horizontal: 24.w),
        child: Padding(
          padding: EdgeInsets.all(22.w),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Purple shield-check icon badge
              Container(
                width: 60.w,
                height: 60.w,
                decoration: BoxDecoration(
                  color: AppColors.primaryColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _requiresOtp
                      ? Icons.verified_user_rounded
                      : Icons.check_circle_outline_rounded,
                  color: AppColors.primaryColor,
                  size: 32.sp,
                ),
              ),
              SizedBox(height: 16.h),

              // Title
              Text(
                _requiresOtp ? 'Verify Delivery OTP' : 'Confirm Delivery',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 19.sp,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
              SizedBox(height: 6.h),

              // Order ID chip
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                decoration: BoxDecoration(
                  color: AppColors.primaryColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: Text(
                  'Order #${widget.orderId}',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryColor,
                  ),
                ),
              ),
              SizedBox(height: 12.h),

              // Description
              Text(
                _requiresOtp
                    ? 'Enter the 6-digit delivery OTP provided by the customer.'
                    : 'Confirm that you have handed over all items for this order to the customer.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5.sp,
                  color: mutedColor,
                  height: 1.4,
                ),
              ),

              if (_requiresOtp) ...[
                SizedBox(height: 18.h),
                TextField(
                  controller: _otpController,
                  enabled: !_isSubmitting,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  style: TextStyle(
                    fontSize: 24.sp,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 8,
                    color: textColor,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '••••••',
                    hintStyle: TextStyle(
                      fontSize: 24.sp,
                      letterSpacing: 8,
                      color: mutedColor.withValues(alpha: 0.5),
                    ),
                    filled: true,
                    fillColor:
                        isDark
                            ? const Color(0xFF2A2A32)
                            : const Color(0xFFF6F5FB),
                    contentPadding: EdgeInsets.symmetric(
                      vertical: 14.h,
                      horizontal: 16.w,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12.r),
                      borderSide: BorderSide(
                        color: AppColors.primaryColor.withValues(alpha: 0.25),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12.r),
                      borderSide: BorderSide(
                        color:
                            _errorMessage != null
                                ? Colors.red
                                : AppColors.primaryColor.withValues(
                                  alpha: 0.25,
                                ),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12.r),
                      borderSide: BorderSide(
                        color:
                            _errorMessage != null
                                ? Colors.red
                                : AppColors.primaryColor,
                        width: 1.8,
                      ),
                    ),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ],

              if (_errorMessage != null) ...[
                SizedBox(height: 12.h),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 8.h,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: Colors.red.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: Colors.red,
                        size: 18.sp,
                      ),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            fontSize: 12.5.sp,
                            color: Colors.red.shade700,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              SizedBox(height: 20.h),

              // Verify & Deliver / Confirm Delivery button
              SizedBox(
                width: double.infinity,
                height: 46.h,
                child: ElevatedButton(
                  onPressed: _canSubmit ? _submit : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryColor,
                    disabledBackgroundColor: AppColors.primaryColor.withValues(
                      alpha: 0.4,
                    ),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                  ),
                  child:
                      _isSubmitting
                          ? SizedBox(
                            width: 20.w,
                            height: 20.w,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                          : Text(
                            _requiresOtp
                                ? 'Verify & Deliver'
                                : 'Confirm Delivery',
                            style: TextStyle(
                              fontSize: 15.sp,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                ),
              ),
              SizedBox(height: 8.h),

              // Cancel button
              SizedBox(
                width: double.infinity,
                height: 40.h,
                child: TextButton(
                  onPressed:
                      _isSubmitting
                          ? null
                          : () => Navigator.of(context).pop(null),
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w500,
                      color: mutedColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
