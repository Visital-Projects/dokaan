import 'package:hyper_local/config/api_routes.dart';
import '../../../config/api_base_helper.dart';

class OrderDetailsRepo {
  Future<Map<String, dynamic>> getOrderDetails(int orderId) async {
    try {
      final response = await ApiBaseHelper.getApi(
        url: '$orderDetailsApi/$orderId',
        useAuthToken: true,
        params: {},
      );

      return response;
    } catch (error) {
      throw Exception('Error occurred while fetching order details');
    }
  }

  /// Atomically deliver all eligible items for this checkout order.
  /// Never logs or persists the entered OTP value.
  Future<Map<String, dynamic>> deliverOrder({
    required int orderId,
    String? otp,
  }) async {
    final Map<String, dynamic> body = {};
    if (otp != null && otp.trim().isNotEmpty) {
      body['otp'] = otp.trim();
    }

    return await ApiBaseHelper.formPost(
      url: '$orderDetailsApi/$orderId/deliver',
      body: body,
      useAuthToken: true,
    );
  }
}
