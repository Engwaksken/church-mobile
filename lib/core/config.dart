/// App configuration.
///
/// Point the app at another server at build time, for example:
/// `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8767/api/member/`
class AppConfig {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://church.kemmytech.com/api/member/',
  );

  /// Used until the church name loads from the website's site settings.
  static const String appName = String.fromEnvironment('APP_NAME', defaultValue: 'St Paul Kyebando');
}
