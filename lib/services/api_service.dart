import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import 'auth_service.dart';

class ApiService {
  static Uri endpoint(String path) => Uri.parse("${ApiConfig.baseUrl}$path");

  static Future<http.Response> get(
    String path, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final headers = await AuthService.getAuthHeaders(jsonContent: false);
    return http.get(endpoint(path), headers: headers).timeout(timeout);
  }

  static Future<http.Response> post(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 60),
    bool authenticated = true,
  }) async {
    final headers = authenticated
        ? await AuthService.getAuthHeaders()
        : {"Content-Type": "application/json"};
    return http
        .post(endpoint(path), headers: headers, body: jsonEncode(body))
        .timeout(timeout);
  }

  static Future<http.Response> put(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final headers = await AuthService.getAuthHeaders();
    return http
        .put(endpoint(path), headers: headers, body: jsonEncode(body))
        .timeout(timeout);
  }
}
