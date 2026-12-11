import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static final ValueNotifier<bool> darkModeNotifier = ValueNotifier<bool>(true);
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  static const String _tokenKey = "accessToken";

  static Future<void> saveLoginSession({
    required String email,
    required String password,
    required String name,
    required String accessToken,
    String careerGoal = "Not set",
    String interviewLevel = "Not set",
    int practiceStreak = 0,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool("isLoggedIn", true);
    await prefs.setString("email", email);
    await prefs.setString("savedEmail", email);
    await prefs.setString("name", name);
    await prefs.setString("careerGoal", careerGoal);
    await prefs.setString("interviewLevel", interviewLevel);
    await prefs.setString("practiceStreak", "$practiceStreak days");
    await prefs.setBool("rememberLogin", true);

    await _secureStorage.write(key: "savedPassword", value: password);
    if (accessToken.isNotEmpty) {
      await _secureStorage.write(key: _tokenKey, value: accessToken);
      await prefs.setString(_tokenKey, accessToken);
    }
  }

  static Future<String?> getAccessToken() async {
    try {
      final secureToken = await _secureStorage.read(key: _tokenKey);
      if (secureToken != null && secureToken.isNotEmpty) {
        return secureToken;
      }
    } catch (_) {
      // Fallback to SharedPreferences on platforms without secure storage support.
    }
    final prefs = await SharedPreferences.getInstance();
    final prefToken = prefs.getString(_tokenKey);
    return (prefToken != null && prefToken.isNotEmpty) ? prefToken : null;
  }

  static Future<Map<String, String>> getAuthHeaders({
    bool jsonContent = true,
  }) async {
    final headers = <String, String>{};
    if (jsonContent) {
      headers["Content-Type"] = "application/json";
    }
    final token = await getAccessToken();
    if (token != null && token.isNotEmpty) {
      headers["Authorization"] = "Bearer $token";
    }
    return headers;
  }

  static Future<void> saveProfileDetails({
    required String name,
    required String careerGoal,
    required String interviewLevel,
    required int practiceStreak,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString("name", name);
    await prefs.setString("careerGoal", careerGoal);
    await prefs.setString("interviewLevel", interviewLevel);
    await prefs.setString("practiceStreak", "$practiceStreak days");
  }

  static Future<void> clearActiveSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove("isLoggedIn");
    await prefs.remove(_tokenKey);
    try {
      await _secureStorage.delete(key: _tokenKey);
    } catch (_) {}
  }
}
