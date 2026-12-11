import 'dart:ui';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import '../services/auth_service.dart';

class JobMatchScreen extends StatefulWidget {
  final String resumeText;

  const JobMatchScreen({super.key, required this.resumeText});

  @override
  State<JobMatchScreen> createState() => _JobMatchScreenState();
}

class _JobMatchScreenState extends State<JobMatchScreen> {
  // ============================================================
  // CONTROLLERS
  // ============================================================

  final TextEditingController jobDescriptionController =
      TextEditingController();

  // ============================================================
  // RESUME DATA
  // ============================================================

  String savedResumeText = "";
  String savedResumeFilename = "";

  // ============================================================
  // LOADING
  // ============================================================

  bool loading = false;
  bool loadingResume = true;

  // ============================================================
  // RESULTS
  // ============================================================

  int? jobMatchScore;
  int? skillMatchPercentage;
  int? keywordMatchPercentage;

  List<dynamic> requiredSkills = [];
  List<dynamic> matchedSkills = [];
  List<dynamic> missingSkills = [];
  List<dynamic> recommendations = [];

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    loadSavedResume();
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    jobDescriptionController.dispose();

    super.dispose();
  }

  // ============================================================
  // LOAD SAVED RESUME
  // ============================================================

  Future<void> loadSavedResume() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final storedResumeText = prefs.getString('saved_resume_text') ?? "";

      final storedResumeFilename =
          prefs.getString('saved_resume_filename') ?? "";

      // ----------------------------------------------------------
      // If Resume Analyzer passed resume text directly,
      // prefer that and save it locally.
      // ----------------------------------------------------------

      if (widget.resumeText.trim().isNotEmpty) {
        savedResumeText = widget.resumeText.trim();

        if (storedResumeFilename.isNotEmpty) {
          savedResumeFilename = storedResumeFilename;
        }

        await prefs.setString('saved_resume_text', savedResumeText);
      }
      // ----------------------------------------------------------
      // Otherwise use the previously saved resume.
      // ----------------------------------------------------------
      else {
        savedResumeText = storedResumeText;

        savedResumeFilename = storedResumeFilename;
      }
    } catch (e) {
      debugPrint("Error loading saved resume: $e");

      // ----------------------------------------------------------
      // Fallback to constructor resume if available.
      // ----------------------------------------------------------

      if (widget.resumeText.trim().isNotEmpty) {
        savedResumeText = widget.resumeText.trim();
      }
    }

    if (!mounted) return;

    setState(() {
      loadingResume = false;
    });
  }

  // ============================================================
  // ANALYZE JOB MATCH
  // ============================================================

  Future<void> analyzeJobMatch() async {
    final jobDescription = jobDescriptionController.text.trim();

    // ----------------------------------------------------------
    // Validate job description
    // ----------------------------------------------------------

    if (jobDescription.isEmpty) {
      showMessage("Please enter the job description.");

      return;
    }

    // ----------------------------------------------------------
    // Determine which resume to use
    // ----------------------------------------------------------

    final resume = savedResumeText.trim();

    // ----------------------------------------------------------
    // Validate resume
    // ----------------------------------------------------------

    if (resume.isEmpty) {
      showMessage("Please upload/analyze your resume first.");

      return;
    }

    // ----------------------------------------------------------
    // Reset previous results
    // ----------------------------------------------------------

    setState(() {
      loading = true;

      jobMatchScore = null;
      skillMatchPercentage = null;
      keywordMatchPercentage = null;

      requiredSkills = [];
      matchedSkills = [];
      missingSkills = [];
      recommendations = [];
    });

    try {
      // --------------------------------------------------------
      // API REQUEST
      // --------------------------------------------------------

      final headers = await AuthService.getAuthHeaders();
      final response = await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/calculate-job-match"),
            headers: headers,
            body: jsonEncode({
              "resume_text": resume,
              "job_description": jobDescription,
            }),
          )
          .timeout(const Duration(seconds: 60));

      // --------------------------------------------------------
      // DECODE RESPONSE
      // --------------------------------------------------------

      final data = jsonDecode(response.body);

      // --------------------------------------------------------
      // SUCCESS
      // --------------------------------------------------------

      if (response.statusCode == 200) {
        if (!mounted) return;

        setState(() {
          jobMatchScore = data["job_match_score"];

          skillMatchPercentage = data["skill_match_percentage"];

          keywordMatchPercentage = data["keyword_match_percentage"];

          requiredSkills = data["job_required_skills"] ?? [];

          matchedSkills = data["matched_skills"] ?? [];

          missingSkills = data["missing_skills"] ?? [];

          recommendations = data["recommendations"] ?? [];

          loading = false;
        });
      }
      // --------------------------------------------------------
      // SERVER ERROR
      // --------------------------------------------------------
      else {
        final message =
            data["detail"] ?? data["error"] ?? "Job match analysis failed.";

        showMessage(message.toString());

        if (!mounted) return;

        setState(() {
          loading = false;
        });
      }
    }
    // ----------------------------------------------------------
    // ERROR
    // ----------------------------------------------------------
    catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      showMessage("Error: $e");
    }
  }

  // ============================================================
  // SNACKBAR
  // ============================================================

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // ============================================================
  // SCORE COLOR
  // ============================================================

  Color scoreColor(int score) {
    if (score >= 80) {
      return Colors.greenAccent;
    }

    if (score >= 60) {
      return Colors.orangeAccent;
    }

    return Colors.redAccent;
  }

  // ============================================================
  // SCORE LABEL
  // ============================================================

  String scoreLabel(int score) {
    if (score >= 80) {
      return "Excellent Match";
    }

    if (score >= 60) {
      return "Good Match";
    }

    if (score >= 40) {
      return "Moderate Match";
    }

    return "Low Match";
  }

  // ============================================================
  // GLASS BOX
  // ============================================================

  Widget glassBox({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: child,
        ),
      ),
    );
  }

  // ============================================================
  // PERCENTAGE CARD
  // ============================================================

  Widget percentageCard(String title, int value, IconData icon) {
    return Expanded(
      child: glassBox(
        child: Column(
          children: [
            Icon(icon, color: const Color(0xFF00D4FF), size: 28),

            const SizedBox(height: 10),

            Text(
              "$value%",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // SKILL CHIP
  // ============================================================

  Widget skillChip(String skill, bool matched) {
    return Container(
      margin: const EdgeInsets.only(right: 8, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: matched
            ? Colors.greenAccent.withValues(alpha: 0.12)
            : Colors.redAccent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: matched
              ? Colors.greenAccent.withValues(alpha: 0.35)
              : Colors.redAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        skill,
        style: TextStyle(
          color: matched ? Colors.greenAccent : Colors.redAccent,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  Widget sectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF00D4FF), size: 21),

        const SizedBox(width: 8),

        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // ========================================================
      // APP BAR
      // ========================================================
      appBar: AppBar(
        title: const Text("Job Match"),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),

      extendBodyBehindAppBar: true,

      // ========================================================
      // BACKGROUND
      // ========================================================
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),

        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,

              children: [
                const SizedBox(height: 10),

                // ==================================================
                // TITLE
                // ==================================================
                const Text(
                  "Resume & Job Match",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 7),

                const Text(
                  "Compare your resume with a job description and discover how well you match.",
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 22),

                // ==================================================
                // RESUME STATUS
                // ==================================================
                glassBox(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF00D4FF,
                          ).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.description_outlined,
                          color: Color(0xFF00D4FF),
                        ),
                      ),

                      const SizedBox(width: 14),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              "Resume",
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),

                            const SizedBox(height: 4),

                            if (loadingResume)
                              const Text(
                                "Loading saved resume...",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            else
                              Text(
                                savedResumeText.trim().isEmpty
                                    ? "No resume selected"
                                    : savedResumeFilename.trim().isNotEmpty
                                    ? savedResumeFilename
                                    : "Resume ready for analysis",
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),

                      if (loadingResume)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Color(0xFF00D4FF),
                            ),
                          ),
                        )
                      else
                        Icon(
                          savedResumeText.trim().isEmpty
                              ? Icons.warning_amber
                              : Icons.check_circle,
                          color: savedResumeText.trim().isEmpty
                              ? Colors.orangeAccent
                              : Colors.greenAccent,
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // ==================================================
                // JOB DESCRIPTION
                // ==================================================
                glassBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      sectionTitle("Job Description", Icons.work_outline),

                      const SizedBox(height: 15),

                      TextField(
                        controller: jobDescriptionController,
                        maxLines: 10,

                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                        ),

                        decoration: InputDecoration(
                          hintText:
                              "Paste the complete job description here...",

                          hintStyle: const TextStyle(color: Colors.white38),

                          filled: true,

                          fillColor: Colors.black12,

                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // ==================================================
                      // ANALYZE BUTTON
                      // ==================================================
                      SizedBox(
                        width: double.infinity,

                        child: ElevatedButton.icon(
                          onPressed: loading || loadingResume
                              ? null
                              : analyzeJobMatch,

                          icon: loading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.analytics_outlined),

                          label: Text(
                            loading ? "Analyzing..." : "Analyze Job Match",
                          ),

                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),

                            backgroundColor: const Color(0xFF0099FF),

                            foregroundColor: Colors.white,

                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ==================================================
                // RESULTS
                // ==================================================
                if (jobMatchScore != null) ...[
                  const SizedBox(height: 22),

                  // ==================================================
                  // MAIN SCORE
                  // ==================================================
                  glassBox(
                    child: Column(
                      children: [
                        const Text(
                          "JOB MATCH SCORE",
                          style: TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),

                        const SizedBox(height: 12),

                        Text(
                          "$jobMatchScore/100",
                          style: TextStyle(
                            color: scoreColor(jobMatchScore!),
                            fontSize: 46,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 5),

                        Text(
                          scoreLabel(jobMatchScore!),
                          style: TextStyle(
                            color: scoreColor(jobMatchScore!),
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),

                        const SizedBox(height: 18),

                        LinearProgressIndicator(
                          value: jobMatchScore! / 100,
                          minHeight: 8,
                          backgroundColor: Colors.white12,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 15),

                  // ==================================================
                  // PERCENTAGES
                  // ==================================================
                  Row(
                    children: [
                      percentageCard(
                        "Skill Match",
                        skillMatchPercentage ?? 0,
                        Icons.psychology_outlined,
                      ),

                      const SizedBox(width: 10),

                      percentageCard(
                        "Keyword Match",
                        keywordMatchPercentage ?? 0,
                        Icons.key_outlined,
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // ==================================================
                  // MATCHED SKILLS
                  // ==================================================
                  if (matchedSkills.isNotEmpty)
                    glassBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          sectionTitle(
                            "Matched Skills",
                            Icons.check_circle_outline,
                          ),

                          const SizedBox(height: 14),

                          Wrap(
                            children: matchedSkills
                                .map(
                                  (skill) => skillChip(skill.toString(), true),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    ),

                  const SizedBox(height: 15),

                  // ==================================================
                  // MISSING SKILLS
                  // ==================================================
                  if (missingSkills.isNotEmpty)
                    glassBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          sectionTitle(
                            "Missing Skills",
                            Icons.warning_amber_outlined,
                          ),

                          const SizedBox(height: 14),

                          Wrap(
                            children: missingSkills
                                .map(
                                  (skill) => skillChip(skill.toString(), false),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    ),

                  const SizedBox(height: 15),

                  // ==================================================
                  // RECOMMENDATIONS
                  // ==================================================
                  if (recommendations.isNotEmpty)
                    glassBox(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [
                          sectionTitle(
                            "Recommendations",
                            Icons.lightbulb_outline,
                          ),

                          const SizedBox(height: 12),

                          ...recommendations.map(
                            (recommendation) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),

                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,

                                children: [
                                  const Icon(
                                    Icons.arrow_forward_ios,
                                    color: Color(0xFF00D4FF),
                                    size: 14,
                                  ),

                                  const SizedBox(width: 10),

                                  Expanded(
                                    child: Text(
                                      recommendation.toString(),

                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 13,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],

                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
