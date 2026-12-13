import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl;
    }
    if (kIsWeb) {
      final apiOverride = Uri.base.queryParameters['api'];
      if (apiOverride != null && apiOverride.isNotEmpty) {
        return apiOverride.replaceAll(RegExp(r'/$'), '');
      }
      final host = Uri.base.host;
      if (host == '127.0.0.1' || host == 'localhost' || host.isEmpty) {
        return "http://127.0.0.1:8000";
      }
      if (host.endsWith('github.io')) {
        return "https://interviewiq-backend-production.up.railway.app";
      }
      // When opened from a phone over LAN IP or HTTPS tunnel, route API calls
      // through the unified reverse proxy under /api on the same origin.
      return "${Uri.base.origin}/api";
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return "http://10.0.2.2:8000";
    }
    return "http://127.0.0.1:8000";
  }
}
