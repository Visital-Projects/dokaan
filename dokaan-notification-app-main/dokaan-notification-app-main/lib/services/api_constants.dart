class ApiConstants {
  // Centralized strict production API base URL
  static const String productionBaseUrl = 'https://admin.dokaan.in/api';

  // Raw base URL override via --dart-define=API_BASE_URL=...
  static const String _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: productionBaseUrl,
  );

  // Normalized active base URL (strips trailing slashes so endpoint paths join cleanly)
  static String get activeBaseUrl {
    final trimmed = _rawBaseUrl.trim();
    if (trimmed.isEmpty) {
      return productionBaseUrl;
    }
    return trimmed.replaceAll(RegExp(r'/+$'), '');
  }

  static bool get isLocalOverride => activeBaseUrl != productionBaseUrl;

  // Existing Seller Auth endpoints
  static const String sellerLogin = '/seller/login';
  static const String sellerLogout = '/seller/logout';
  static const String sellerFcmToken = '/seller/fcm-token';

  // Existing Stores endpoints
  static const String sellerStores = '/seller/stores';
  static String sellerStoreDetails(int storeId) => '/seller/stores/$storeId';
  static String sellerStoreStatus(int storeId) => '/seller/stores/$storeId/status';

  // Existing Seller Orders endpoints
  static const String sellerOrders = '/seller/orders';
  static String sellerOrderDetails(int sellerOrderId) => '/seller/orders/$sellerOrderId';
  
  // Existing Seller Order item decision: /seller/orders/{orderItemId}/{status}
  // status: 'accept', 'reject', 'preparing'
  static String sellerOrderItemDecision(int orderItemId, String status) =>
      '/seller/orders/$orderItemId/$status';
}
