import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../config/api_config.dart';
import '../services/auth_service.dart';
import '../services/resume_analysis_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List history = [];
  bool loading = true;
  String selectedTab = "All";

  @override
  void initState() {
    super.initState();
    loadHistory();
    ResumeAnalysisService.state.addListener(_onBackgroundResumeUpdate);
  }

  @override
  void dispose() {
    ResumeAnalysisService.state.removeListener(_onBackgroundResumeUpdate);
    super.dispose();
  }

  void _onBackgroundResumeUpdate() {
    if (!mounted) return;
    setState(() {});
    if (!ResumeAnalysisService.state.value.isAnalyzing) {
      loadHistory();
    }
  }

  // ============================================================
  // LOAD USER-SPECIFIC HISTORY
  // ============================================================

  Future<void> loadHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final userEmail = prefs.getString("email");

      if (userEmail == null || userEmail.trim().isEmpty) {
        if (!mounted) return;

        setState(() {
          history = [];
          loading = false;
        });

        debugPrint("History error: logged-in email not found.");

        return;
      }

      final encodedEmail = Uri.encodeQueryComponent(
        userEmail.trim().toLowerCase(),
      );

      final headers = await AuthService.getAuthHeaders(jsonContent: false);
      final response = await http
          .get(
            Uri.parse("${ApiConfig.baseUrl}/history?user_email=$encodedEmail"),
            headers: headers,
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);

        if (!mounted) return;

        setState(() {
          history = decoded is List ? decoded : [];
          loading = false;
        });
      } else {
        debugPrint(
          "History server error: "
          "${response.statusCode} ${response.body}",
        );

        if (!mounted) return;

        setState(() {
          history = [];
          loading = false;
        });
      }
    } catch (e) {
      debugPrint("History error: $e");

      if (!mounted) return;

      setState(() {
        history = [];
        loading = false;
      });
    }
  }

  // ============================================================
  // COLORS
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
  // GLASS CARD
  // ============================================================

  Widget glassCard({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          margin: const EdgeInsets.only(bottom: 15),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: child,
        ),
      ),
    );
  }

  // ============================================================
  // TYPE INFORMATION
  // ============================================================

  IconData typeIcon(String type) {
    switch (type) {
      case "resume_analysis":
        return Icons.description_outlined;

      case "test":
        return Icons.quiz_outlined;

      case "mock_interview":
        return Icons.record_voice_over_outlined;

      case "company_interview":
        return Icons.business_outlined;

      default:
        return Icons.history;
    }
  }

  Color typeColor(String type) {
    switch (type) {
      case "resume_analysis":
        return Colors.cyanAccent;

      case "test":
        return Colors.orangeAccent;

      case "mock_interview":
        return Colors.purpleAccent;

      case "company_interview":
        return Colors.greenAccent;

      default:
        return Colors.white70;
    }
  }

  String typeTitle(String type) {
    switch (type) {
      case "resume_analysis":
        return "Resume Analysis";

      case "test":
        return "Aptitude & Skills Test";

      case "mock_interview":
        return "Mock Interview";

      case "company_interview":
        return "Company Interview";

      default:
        return "Activity";
    }
  }

  // ============================================================
  // RESUME CARD
  // ============================================================

  Widget resumeCard(Map h) {
    final score = ((h["ats_score"] ?? 0) as num).toInt();
    final color = scoreColor(score);

    return glassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.cyanAccent.withValues(alpha: 0.15),
                child: const Icon(
                  Icons.description_outlined,
                  color: Colors.cyanAccent,
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Resume Analysis",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      h["filename"] ?? "Resume",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              Text(
                "$score",
                style: TextStyle(
                  color: color,
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 15),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "ATS Score",
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),

              Text(
                "$score / 100",
                style: TextStyle(color: color, fontWeight: FontWeight.bold),
              ),
            ],
          ),

          const SizedBox(height: 8),

          LinearProgressIndicator(
            value: score / 100,
            minHeight: 7,
            backgroundColor: Colors.white12,
            borderRadius: BorderRadius.circular(10),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),

          const SizedBox(height: 12),

          Text(
            h["date"] ?? "",
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),

          if ((h["detected_skills"] is List) &&
              (h["detected_skills"] as List).isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: (h["detected_skills"] as List)
                  .take(8)
                  .map(
                    (s) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.cyanAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        s.toString(),
                        style: const TextStyle(
                          color: Colors.cyanAccent,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],

          if ((h["recommendations"] is List) &&
              (h["recommendations"] as List).isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              "Recommendations:",
              style: TextStyle(
                color: Colors.orangeAccent,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            ...(h["recommendations"] as List).map(
              (rec) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  "• ${rec.toString()}",
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ),
          ],

          if ((h["analysis"]?.toString().trim() ?? "").isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "AI Resume Feedback",
                    style: TextStyle(
                      color: Colors.cyanAccent,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    h["analysis"].toString(),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // TEST CARD
  // ============================================================

  Widget testCard(Map h) {
    final score = ((h["confidence"] ?? 0) as num).toInt();
    final wrong = ((h["fillers"] ?? 0) as num).toInt();

    final color = scoreColor(score);

    return glassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.orangeAccent.withValues(alpha: 0.15),
                child: const Icon(
                  Icons.quiz_outlined,
                  color: Colors.orangeAccent,
                ),
              ),

              const SizedBox(width: 12),

              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Aptitude & Skills Test",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    SizedBox(height: 3),

                    Text(
                      "MCQ Assessment",
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ],
                ),
              ),

              Text(
                "$score%",
                style: TextStyle(
                  color: color,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              historyStat("Score", "$score%", color),

              historyStat("Wrong", "$wrong", Colors.redAccent),

              historyStat(
                "Hireability",
                "${h["hireability"] ?? 0}%",
                Colors.cyanAccent,
              ),
            ],
          ),

          const SizedBox(height: 14),

          Text(
            "Category: ${h["role"] ?? "Mixed"}",
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),

          const SizedBox(height: 6),

          Text(
            h["date"] ?? "",
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // INTERVIEW CARD
  // ============================================================

  Widget interviewCard(Map h) {
    final confidence = ((h["confidence"] ?? 0) as num).toInt();
    final fillers = ((h["fillers"] ?? 0) as num).toInt();
    final hireability = ((h["hireability"] ?? 0) as num).toInt();

    final type = h["type"] ?? "company_interview";

    final color = typeColor(type);

    return glassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.15),
                child: Icon(typeIcon(type), color: color),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      typeTitle(type),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 3),

                    Text(
                      h["company"] ?? "",
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            h["role"] ?? "",
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),

          const SizedBox(height: 18),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              historyStat("Confidence", "$confidence%", scoreColor(confidence)),

              historyStat("Fillers", "$fillers", Colors.orangeAccent),

              historyStat("Hireability", "$hireability%", Colors.cyanAccent),
            ],
          ),

          const SizedBox(height: 14),

          Text(
            h["date"] ?? "",
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // STAT
  // ============================================================

  Widget historyStat(String title, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 4),

        Text(
          title,
          style: const TextStyle(color: Colors.white54, fontSize: 11),
        ),
      ],
    );
  }

  // ============================================================
  // ACTIVITY CARD
  // ============================================================

  Widget activityCard(Map h) {
    final type = h["type"] ?? "";

    switch (type) {
      case "resume_analysis":
        return resumeCard(h);

      case "test":
        return testCard(h);

      case "mock_interview":
      case "company_interview":
        return interviewCard(h);

      default:
        return glassCard(
          child: Text(
            "Unknown activity",
            style: const TextStyle(color: Colors.white),
          ),
        );
    }
  }

  // ============================================================
  // BUILD
  // ============================================================

  List get _filteredHistory {
    if (selectedTab == "Resume") {
      return history.where((h) => h["type"] == "resume_analysis").toList();
    }
    if (selectedTab == "Interviews & Tests") {
      return history.where((h) => h["type"] != "resume_analysis").toList();
    }
    return history;
  }

  @override
  Widget build(BuildContext context) {
    final visibleItems = _filteredHistory;
    final bgResume = ResumeAnalysisService.state.value;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Progress History",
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
          child: loading
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                )
              : RefreshIndicator(
                  onRefresh: loadHistory,
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 25),
                    itemCount: visibleItems.isEmpty
                        ? 2
                        : visibleItems.length + 1,
                    itemBuilder: (_, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                "Your Activity",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 25,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              const SizedBox(height: 6),

                              Text(
                                "${visibleItems.length} activities recorded",
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 13,
                                ),
                              ),

                              const SizedBox(height: 14),

                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final tab in [
                                    "All",
                                    "Interviews & Tests",
                                    "Resume",
                                  ])
                                    ChoiceChip(
                                      label: Text(tab),
                                      selected: selectedTab == tab,
                                      selectedColor: Colors.cyanAccent.withValues(
                                        alpha: 0.25,
                                      ),
                                      backgroundColor: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      labelStyle: TextStyle(
                                        color: selectedTab == tab
                                            ? Colors.cyanAccent
                                            : Colors.white70,
                                        fontWeight: selectedTab == tab
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                      onSelected: (_) {
                                        setState(() {
                                          selectedTab = tab;
                                        });
                                      },
                                    ),
                                ],
                              ),

                              if (bgResume.isAnalyzing) ...[
                                const SizedBox(height: 14),
                                glassCard(
                                  child: Row(
                                    children: [
                                      const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.cyanAccent,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          "Analyzing ${bgResume.fileName ?? 'resume'} in the background...",
                                          style: const TextStyle(
                                            color: Colors.cyanAccent,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }

                      if (visibleItems.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.only(top: 120),
                          child: Center(
                            child: Text(
                              "No activity history yet",
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 17,
                              ),
                            ),
                          ),
                        );
                      }

                      return activityCard(visibleItems[index - 1]);
                    },
                  ),
                ),
        ),
      ),
    );
  }
}
