import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import 'auth_service.dart';

class ResumeBackgroundState {
  final bool isAnalyzing;
  final String? fileName;
  final String result;
  final String resumeText;
  final int? atsScore;
  final Map<String, dynamic>? atsBreakdown;
  final List<dynamic> detectedSkills;
  final List<dynamic> recommendations;

  const ResumeBackgroundState({
    this.isAnalyzing = false,
    this.fileName,
    this.result = "",
    this.resumeText = "",
    this.atsScore,
    this.atsBreakdown,
    this.detectedSkills = const [],
    this.recommendations = const [],
  });
}

/// Persistent singleton that uploads and analyzes resumes independently of UI
/// navigation so users can leave ResumeAnalyzerScreen and check History later.
class ResumeAnalysisService {
  static final ValueNotifier<ResumeBackgroundState> state =
      ValueNotifier<ResumeBackgroundState>(const ResumeBackgroundState());

  static Future<void> startBackgroundAnalysis(PlatformFile picked) async {
    state.value = ResumeBackgroundState(
      isAnalyzing: true,
      fileName: picked.name,
    );

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse("${ApiConfig.baseUrl}/analyze-resume"),
      );

      final authHeaders = await AuthService.getAuthHeaders(jsonContent: false);
      request.headers.addAll(authHeaders);

      final prefs = await SharedPreferences.getInstance();
      final userEmail = prefs.getString('email');
      if (userEmail != null && userEmail.isNotEmpty) {
        request.fields['user_email'] = userEmail;
      }

      if (picked.bytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            picked.bytes!,
            filename: picked.name,
          ),
        );
      } else if (picked.path != null) {
        request.files.add(
          await http.MultipartFile.fromPath('file', picked.path!),
        );
      } else {
        state.value = ResumeBackgroundState(
          isAnalyzing: false,
          fileName: picked.name,
          result: "Error: Unable to read selected file.",
        );
        return;
      }

      final response = await request.send().timeout(
        const Duration(seconds: 180),
        onTimeout: () {
          throw TimeoutException('Resume analysis took too long');
        },
      );

      final res = await response.stream.bytesToString();
      final jsonResponse = jsonDecode(res) as Map<String, dynamic>;

      if (jsonResponse.containsKey('error')) {
        state.value = ResumeBackgroundState(
          isAnalyzing: false,
          fileName: picked.name,
          result: "Error: ${jsonResponse['error']}",
        );
        return;
      }

      final parsedResumeText = jsonResponse['resume_text']?.toString() ?? "";
      final breakdown = jsonResponse['ats_breakdown'] != null
          ? Map<String, dynamic>.from(jsonResponse['ats_breakdown'])
          : null;

      state.value = ResumeBackgroundState(
        isAnalyzing: false,
        fileName: picked.name,
        atsScore: (jsonResponse['ats_score'] as num?)?.toInt(),
        atsBreakdown: breakdown,
        detectedSkills: jsonResponse['detected_skills'] ?? [],
        recommendations: jsonResponse['recommendations'] ?? [],
        result: jsonResponse['analysis']?.toString() ?? "",
        resumeText: parsedResumeText,
      );

      await prefs.setString('saved_resume_text', parsedResumeText);
      await prefs.setString('saved_resume_filename', picked.name);
    } catch (e) {
      String errMsg;
      if (e is TimeoutException) {
        errMsg =
            "⏱️ Request Timeout: The analysis took too long. Please try again with a smaller file or check your backend server.";
      } else if (e.toString().contains('Connection refused')) {
        errMsg =
            "❌ Connection Error: Cannot reach the backend server. Make sure it's running on ${ApiConfig.baseUrl}";
      } else {
        errMsg = "❌ Error: ${e.toString()}";
      }

      state.value = ResumeBackgroundState(
        isAnalyzing: false,
        fileName: picked.name,
        result: errMsg,
      );
    }
  }
}
