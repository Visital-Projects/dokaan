const String appName = String.fromEnvironment(
  'APP_NAME',
  defaultValue: 'YOUR_APP_NAME',
);
const String packageName = 'YOUR_PACKAGE_NAME';
const String _apiDomainOverride = String.fromEnvironment('API_DOMAIN_URL');
const String _apiBaseOverride = String.fromEnvironment('API_BASE_URL');
const String domainBaseUrl = _apiDomainOverride != ''
    ? _apiDomainOverride
    : (_apiBaseOverride != '' ? _apiBaseOverride : 'https://admin.dokaan.in');
const String baseUrl = '$domainBaseUrl/api/delivery-boy/';
const String deliveryZoneUrl = '$domainBaseUrl/api/';
const String defaultTheme = 'light';
