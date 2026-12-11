import 'dart:ui';
import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import '../config/api_config.dart';
import '../services/auth_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'job_match_screen.dart';

class ResumeAnalyzerScreen extends StatefulWidget {
  const ResumeAnalyzerScreen({super.key});

  @override
  State<ResumeAnalyzerScreen> createState() => _ResumeAnalyzerScreenState();
}

class _ResumeAnalyzerScreenState extends State<ResumeAnalyzerScreen> {
  String result = "";
  String? fileName;
  bool loading = false;

  String resumeText = "";

  int? atsScore;

  Map<String, dynamic>? atsBreakdown;

  List<dynamic> detectedSkills = [];

  List<dynamic> recommendations = [];

  // ============================================================
  // UPLOAD + ANALYZE
  // ============================================================

  Future<void> pickAndUpload() async {
    final file = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'docx',
        'odt',
        'rtf',
        'json',
        'txt',
        'jpg',
        'jpeg',
        'png',
      ],
    );

    if (file == null) return;

    final picked = file.files.single;

    setState(() {
      loading = true;
      fileName = picked.name;
      result = "";
      resumeText = "";
      atsScore = null;
      atsBreakdown = null;
      detectedSkills = [];
      recommendations = [];
    });

    var request = http.MultipartRequest(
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
      setState(() {
        loading = false;
        result = "Error: Unable to read selected file.";
      });
      return;
    }

    try {
      var response = await request.send().timeout(
        const Duration(seconds: 120),
        onTimeout: () {
          throw TimeoutException('Resume analysis took too long');
        },
      );

      var res = await response.stream.bytesToString();

      final jsonResponse = jsonDecode(res);

      setState(() {
        if (jsonResponse.containsKey('error')) {
          result = "Error: ${jsonResponse['error']}";

          atsScore = null;
          atsBreakdown = null;
          detectedSkills = [];
          recommendations = [];
        } else {
          atsScore = jsonResponse['ats_score'];

          atsBreakdown = jsonResponse['ats_breakdown'] != null
              ? Map<String, dynamic>.from(jsonResponse['ats_breakdown'])
              : null;

          detectedSkills = jsonResponse['detected_skills'] ?? [];

          recommendations = jsonResponse['recommendations'] ?? [];

          result = jsonResponse['analysis'] ?? "";

          resumeText = jsonResponse['resume_text'] ?? "";
        }

        loading = false;
      });

      if (!jsonResponse.containsKey('error')) {
        final prefs = await SharedPreferences.getInstance();

        await prefs.setString('saved_resume_text', resumeText);

        await prefs.setString('saved_resume_filename', fileName ?? '');
      }
    } catch (e) {
      setState(() {
        if (e is TimeoutException) {
          result =
              "⏱️ Request Timeout: The analysis took too long. Please try again with a smaller file or check your backend server.";
        } else if (e.toString().contains('Connection refused')) {
          result =
              "❌ Connection Error: Cannot reach the backend server. Make sure it's running on ${ApiConfig.baseUrl}";
        } else {
          result = "❌ Error: ${e.toString()}";
        }

        loading = false;
      });
    }
  }

  // ============================================================
  // GLASS CARD
  // ============================================================

  Widget glassBox({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(20),
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
          ),
          child: child,
        ),
      ),
    );
  }

  // ============================================================
  // SCORE COLOR
  // ============================================================

  Color scoreColor() {
    if (atsScore == null) {
      return const Color(0xFF00D4FF);
    }

    if (atsScore! >= 80) {
      return Colors.greenAccent;
    }

    if (atsScore! >= 65) {
      return Colors.lightBlueAccent;
    }

    if (atsScore! >= 50) {
      return Colors.orangeAccent;
    }

    return Colors.redAccent;
  }

  String scoreMessage() {
    if (atsScore == null) {
      return "";
    }

    if (atsScore! >= 80) {
      return "Excellent ATS compatibility";
    }

    if (atsScore! >= 65) {
      return "Good ATS compatibility";
    }

    if (atsScore! >= 50) {
      return "Needs improvement";
    }

    return "Major improvements recommended";
  }

  // ============================================================
  // SCORE CIRCLE
  // ============================================================

  Widget scoreCircle() {
    final score = atsScore ?? 0;

    return SizedBox(
      width: 175,
      height: 175,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 175,
            height: 175,
            child: CircularProgressIndicator(
              value: score / 100,
              strokeWidth: 12,
              backgroundColor: Colors.white.withValues(alpha: 0.10),
              valueColor: AlwaysStoppedAnimation<Color>(scoreColor()),
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                "$score",
                style: TextStyle(
                  color: scoreColor(),
                  fontSize: 44,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                "/ 100",
                style: TextStyle(color: Colors.white60, fontSize: 14),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // ATS SCORE CARD
  // ============================================================

  Widget atsScoreCard() {
    return glassBox(
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scoreColor().withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.analytics_outlined,
                  color: scoreColor(),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "ATS Resume Score",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      "Resume compatibility analysis",
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 25),

          scoreCircle(),

          const SizedBox(height: 18),

          Text(
            scoreMessage(),
            style: TextStyle(
              color: scoreColor(),
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),

          const SizedBox(height: 8),

          const Text(
            "Based on resume structure, skills, content and ATS-friendly elements.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BREAKDOWN
  // ============================================================

  double maxScoreFor(String key) {
    switch (key) {
      case "Resume Sections":
        return 20;

      case "Skills & Keywords":
        return 15;

      case "Action Verbs":
        return 10;

      case "Quantified Achievements":
        return 10;

      case "Experience & Projects":
        return 10;

      case "Education":
        return 5;

      case "Contact Information":
        return 10;

      case "ATS-Friendly Structure":
        return 10;

      default:
        return 10;
    }
  }

  Widget breakdownCard() {
    if (atsBreakdown == null || atsBreakdown!.isEmpty) {
      return const SizedBox();
    }

    return glassBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Score Breakdown",
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 6),

          const Text(
            "See how your resume performed in each category.",
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),

          const SizedBox(height: 20),

          ...atsBreakdown!.entries.map((entry) {
            final value = (entry.value as num).toDouble();

            final maximum = maxScoreFor(entry.key);

            final progress = (value / maximum).clamp(0.0, 1.0);

            return Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Text(
                        "${entry.value}/${maximum.toInt()}",
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                      valueColor: AlwaysStoppedAnimation<Color>(scoreColor()),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ============================================================
  // SKILLS
  // ============================================================

  Widget skillsCard() {
    if (detectedSkills.isEmpty) {
      return const SizedBox();
    }

    return glassBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.code, color: Color(0xFF00D4FF), size: 22),
              SizedBox(width: 10),
              Text(
                "Detected Skills",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          const Text(
            "Technical skills detected from your resume.",
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),

          const SizedBox(height: 16),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: detectedSkills.map((skill) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF00D4FF).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFF00D4FF).withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  skill.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // RECOMMENDATIONS
  // ============================================================

  Widget recommendationsCard() {
    if (recommendations.isEmpty) {
      return const SizedBox();
    }

    return glassBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.lightbulb_outline,
                color: Colors.orangeAccent,
                size: 22,
              ),
              SizedBox(width: 10),
              Text(
                "Recommended Improvements",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          ...recommendations.asMap().entries.map((entry) {
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 25,
                    height: 25,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.orangeAccent.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      "${entry.key + 1}",
                      style: const TextStyle(
                        color: Colors.orangeAccent,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      entry.value.toString(),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ============================================================
  // AI ANALYSIS
  // ============================================================

  Widget aiAnalysisCard() {
    if (result.isEmpty) {
      return const SizedBox();
    }

    return glassBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.auto_awesome, color: Color(0xFF00D4FF), size: 22),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  "AI Resume Analysis",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          const Text(
            "Detailed feedback generated by Mistral AI.",
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),

          const SizedBox(height: 18),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Text(
              result,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                height: 1.7,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY STATE
  // ============================================================

  Widget emptyState() {
    return Center(
      child: glassBox(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: const Color(0xFF00D4FF).withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.description_outlined,
                color: Color(0xFF00D4FF),
                size: 42,
              ),
            ),

            const SizedBox(height: 20),

            const Text(
              "Analyze Your Resume",
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 10),

            const Text(
              "Upload your resume to receive an ATS score, skill detection, recommendations and AI-powered feedback.",
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white54,
                fontSize: 13,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // MAIN UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Resume Analyzer",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),

      extendBodyBehindAppBar: true,

      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),

        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,

              children: [
                const SizedBox(height: 10),

                const Text(
                  "Resume Analyzer",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 6),

                const Text(
                  "Evaluate your resume and improve your ATS compatibility.",
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),

                const SizedBox(height: 22),

                // ------------------------------------------------
                // UPLOAD BUTTON
                // ------------------------------------------------
                Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF00D4FF), Color(0xFF0099FF)],
                    ),

                    borderRadius: BorderRadius.circular(16),

                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF00D4FF).withValues(alpha: 0.25),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),

                  child: Material(
                    color: Colors.transparent,

                    child: InkWell(
                      onTap: loading ? null : pickAndUpload,

                      borderRadius: BorderRadius.circular(16),

                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 20,
                        ),

                        child: loading
                            ? const Center(
                                child: SizedBox(
                                  height: 24,
                                  width: 24,
                                  child: CircularProgressIndicator(
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white,
                                    ),
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              )
                            : Row(
                                children: [
                                  const Icon(
                                    Icons.cloud_upload_outlined,
                                    color: Colors.white,
                                    size: 25,
                                  ),

                                  const SizedBox(width: 12),

                                  Expanded(
                                    child: Text(
                                      fileName ?? "Upload Resume",
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),

                                  const Icon(
                                    Icons.arrow_forward_ios,
                                    color: Colors.white70,
                                    size: 15,
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // ------------------------------------------------
                // LOADING
                // ------------------------------------------------
                if (loading)
                  glassBox(
                    padding: const EdgeInsets.all(18),
                    child: const Row(
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Color(0xFF00D4FF),
                            ),
                          ),
                        ),

                        SizedBox(width: 14),

                        Expanded(
                          child: Text(
                            "Analyzing your resume with AI...",
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 12),

                // ------------------------------------------------
                // RESULTS
                // ------------------------------------------------
                Expanded(
                  child: result.isEmpty && !loading
                      ? emptyState()
                      : SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),

                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,

                            children: [
                              // FILE
                              if (fileName != null)
                                glassBox(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.check_circle,
                                        color: Colors.greenAccent,
                                        size: 20,
                                      ),

                                      const SizedBox(width: 10),

                                      Expanded(
                                        child: Text(
                                          fileName!,
                                          style: const TextStyle(
                                            color: Colors.greenAccent,
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                              if (fileName != null) const SizedBox(height: 14),

                              // ATS
                              if (atsScore != null) atsScoreCard(),

                              if (atsScore != null) const SizedBox(height: 14),

                              // BREAKDOWN
                              breakdownCard(),

                              const SizedBox(height: 14),

                              // SKILLS
                              skillsCard(),

                              const SizedBox(height: 14),

                              // RECOMMENDATIONS
                              recommendationsCard(),

                              const SizedBox(height: 14),

                              // AI ANALYSIS
                              aiAnalysisCard(),

                              if (!loading && resumeText.isNotEmpty)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF00D4FF),
                                        Color(0xFF0066FF),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(
                                          0xFF00D4FF,
                                        ).withValues(alpha: 0.20),
                                        blurRadius: 15,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: ElevatedButton.icon(
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => JobMatchScreen(
                                            resumeText: resumeText,
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.work_outline),
                                    label: const Text(
                                      "Match Resume With Job Description",
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 15,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                ),

                              const SizedBox(height: 30),

                              // ANALYZE ANOTHER
                              if (!loading)
                                OutlinedButton.icon(
                                  onPressed: pickAndUpload,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text("Analyze Another Resume"),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(
                                      color: Colors.white24,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                ),

                              const SizedBox(height: 20),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
