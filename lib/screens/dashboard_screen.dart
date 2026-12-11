// ignore_for_file: use_build_context_synchronously

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:interviewiq/screens/history_screen.dart';
import 'interview_setup_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';
import 'login_screen.dart';
import 'resume_analyzer_screen.dart';
import 'job_match_screen.dart';
import 'mock_interview_screen.dart';
import 'test_setup_screen.dart';
import '../services/auth_service.dart';

class DashboardScreen extends StatelessWidget {
  final Function(bool) onThemeChange;

  const DashboardScreen({super.key, required this.onThemeChange});

  // ============================================================
  // GLASS CARD
  // ============================================================

  Widget glassCard(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    Widget screen,
  ) {
    return GestureDetector(
      onTap: () {
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFF00D4FF).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: const Color(0xFF00D4FF), size: 25),
                ),

                const SizedBox(width: 14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 4),

                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),

                const Icon(
                  Icons.arrow_forward_ios,
                  color: Colors.white38,
                  size: 14,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // LOGOUT
  // ============================================================

  Future<void> logout(BuildContext context) async {
    // Only remove the active login session and token.
    // Keep saved credentials so the Login screen can autofill them.
    await AuthService.clearActiveSession();

    if (!context.mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => LoginScreen(onThemeChange: onThemeChange),
      ),
      (route) => false,
    );
  }

  // ============================================================
  // DRAWER HEADER
  // ============================================================

  Widget drawerHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 45, 20, 24),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF0066FF), Color(0xFF00D4FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: Colors.white24,
            child: Icon(Icons.person, color: Colors.white, size: 32),
          ),

          SizedBox(height: 14),

          Text(
            "InterviewIQ",
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),

          SizedBox(height: 4),

          Text(
            "Your AI Interview Assistant",
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // DRAWER SECTION TITLE
  // ============================================================

  Widget drawerSection(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: Colors.white38,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.3,
        ),
      ),
    );
  }

  // ============================================================
  // DRAWER ITEM
  // ============================================================

  Widget drawerItem(
    BuildContext context, {
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool selected = false,
    Color? iconColor,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: selected
            ? const Color(0xFF00D4FF).withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        dense: true,
        leading: Icon(
          icon,
          color:
              iconColor ??
              (selected ? const Color(0xFF00D4FF) : Colors.white70),
          size: 21,
        ),
        title: Text(
          title,
          style: TextStyle(
            color: selected ? Colors.white : Colors.white70,
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // ============================================================
  // NAVIGATE AND CLOSE DRAWER
  // ============================================================

  void openScreen(BuildContext context, Widget screen) {
    Navigator.pop(context);

    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // --------------------------------------------------------
      // APP BAR
      // --------------------------------------------------------
      appBar: AppBar(
        title: const Text(
          "InterviewIQ",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),

      extendBodyBehindAppBar: true,

      // --------------------------------------------------------
      // BACKGROUND
      // --------------------------------------------------------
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
            padding: const EdgeInsets.fromLTRB(16, 25, 16, 25),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                // ------------------------------------------------
                // WELCOME
                // ------------------------------------------------
                const Text(
                  "Welcome back 👋",
                  style: TextStyle(color: Colors.white60, fontSize: 14),
                ),

                const SizedBox(height: 5),

                const Text(
                  "Ready to ace your interview?",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                const Text(
                  "Prepare smarter with AI-powered interview tools.",
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),

                const SizedBox(height: 25),

                // ------------------------------------------------
                // QUICK ACTIONS
                // ------------------------------------------------
                const Text(
                  "Career Tools",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 12),

                glassCard(
                  context,
                  "Resume Analyzer",
                  "ATS score & AI feedback",
                  Icons.description_outlined,
                  const ResumeAnalyzerScreen(),
                ),

                const SizedBox(height: 12),

                // ------------------------------------------------
                // JOB MATCH
                // ------------------------------------------------
                glassCard(
                  context,
                  "Job Match",
                  "Compare resume with a job",
                  Icons.work_outline,
                  const JobMatchScreen(resumeText: ""),
                ),

                const SizedBox(height: 22),

                // ------------------------------------------------
                // INTERVIEW
                // ------------------------------------------------
                const Text(
                  "Interview Preparation",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 12),

                glassCard(
                  context,
                  "Company Interview",
                  "Practice company-specific questions",
                  Icons.business_outlined,
                  const InterviewSetupScreen(),
                ),

                const SizedBox(height: 12),

                glassCard(
                  context,
                  "Mock Interview",
                  "Practice a complete AI interview",
                  Icons.record_voice_over_outlined,
                  const MockInterviewScreen(),
                ),

                const SizedBox(height: 12),

                glassCard(
                  context,
                  "Aptitude & Skills Test",
                  "Timed MCQ placement practice",
                  Icons.quiz_outlined,
                  const TestSetupScreen(),
                ),

                const SizedBox(height: 22),

                // ------------------------------------------------
                // INSIGHTS
                // ------------------------------------------------
                const Text(
                  "Your Progress",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 12),

                glassCard(
                  context,
                  "Interview History",
                  "Review your previous attempts",
                  Icons.history,
                  const HistoryScreen(),
                ),

                const SizedBox(height: 25),

                // ------------------------------------------------
                // TIP
                // ------------------------------------------------
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.lightbulb_outline,
                            color: Colors.orangeAccent,
                          ),

                          SizedBox(width: 12),

                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "Interview Tip",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),

                                SizedBox(height: 5),

                                Text(
                                  "Practice answering questions aloud to improve your confidence and communication.",
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),

      // ========================================================
      // DRAWER
      // ========================================================
      drawer: Drawer(
        backgroundColor: const Color(0xFF111827),

        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              drawerHeader(),

              // ------------------------------------------------
              // MAIN
              // ------------------------------------------------
              drawerSection("Main"),

              drawerItem(
                context,
                icon: Icons.dashboard_outlined,
                title: "Dashboard",
                selected: true,
                onTap: () {
                  Navigator.pop(context);
                },
              ),

              // ------------------------------------------------
              // CAREER
              // ------------------------------------------------
              drawerSection("Career Tools"),

              drawerItem(
                context,
                icon: Icons.description_outlined,
                title: "Resume Analyzer",
                onTap: () {
                  openScreen(context, const ResumeAnalyzerScreen());
                },
              ),

              drawerItem(
                context,
                icon: Icons.work_outline,
                title: "Job Match",
                onTap: () {
                  openScreen(context, const JobMatchScreen(resumeText: ""));
                },
              ),

              // ------------------------------------------------
              // INTERVIEW
              // ------------------------------------------------
              drawerSection("Interview"),

              drawerItem(
                context,
                icon: Icons.business_outlined,
                title: "Company Interview",
                onTap: () {
                  openScreen(context, const InterviewSetupScreen());
                },
              ),

              drawerItem(
                context,
                icon: Icons.record_voice_over_outlined,
                title: "Mock Interview",
                onTap: () {
                  openScreen(context, const MockInterviewScreen());
                },
              ),

              drawerItem(
                context,
                icon: Icons.quiz_outlined,
                title: "Aptitude & Skills Test",
                onTap: () {
                  openScreen(context, const TestSetupScreen());
                },
              ),

              // ------------------------------------------------
              // INSIGHTS
              // ------------------------------------------------
              drawerSection("Insights"),

              drawerItem(
                context,
                icon: Icons.bar_chart_outlined,
                title: "Progress",
                onTap: () {
                  openScreen(context, const HistoryScreen());
                },
              ),

              drawerItem(
                context,
                icon: Icons.history,
                title: "History",
                onTap: () {
                  openScreen(context, const HistoryScreen());
                },
              ),

              // ------------------------------------------------
              // ACCOUNT
              // ------------------------------------------------
              drawerSection("Account"),

              drawerItem(
                context,
                icon: Icons.person_outline,
                title: "Profile",
                onTap: () {
                  openScreen(
                    context,
                    ProfileScreen(onThemeChange: onThemeChange),
                  );
                },
              ),

              drawerItem(
                context,
                icon: Icons.settings_outlined,
                title: "Settings",
                onTap: () {
                  openScreen(
                    context,
                    SettingsScreen(onThemeChange: onThemeChange),
                  );
                },
              ),

              const Divider(
                color: Colors.white12,
                height: 30,
                indent: 20,
                endIndent: 20,
              ),

              drawerItem(
                context,
                icon: Icons.logout,
                title: "Logout",
                iconColor: Colors.redAccent,
                onTap: () {
                  logout(context);
                },
              ),

              const SizedBox(height: 15),
            ],
          ),
        ),
      ),
    );
  }
}
