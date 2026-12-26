class AppConstant {
  static String baseUrl = const String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://admin.dokaan.in/api/',
  );
  static String appName = const String.fromEnvironment(
    'APP_NAME',
    defaultValue: 'Dokaan',
  );
  static String packageName = 'com.dokaan.customer';
  static String androidMapKey = 'AIzaSyCQ2PplFk6A16QPzWAngh2r3BFUeXckadY';
  static String iosMapKey = 'AIzaSyCQ2PplFk6A16QPzWAngh2r3BFUeXckadY';
  static String serverClientId =
      '739136196193-ffc487cqgbk93a24tpn276jqcp997jpg.apps.googleusercontent.com';
}
