import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  final Function(bool)? onThemeChange;

  const ProfileScreen({super.key, this.onThemeChange});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String name = "User";
  String email = "";
  String careerGoal = "Not set";
  String interviewLevel = "Not set";
  String practiceStreak = "0 days";

  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  // ============================================================
  // LOAD USER PROFILE
  // ============================================================

  Future<void> loadProfile() async {
    final prefs = await SharedPreferences.getInstance();

    String localName = prefs.getString("name") ?? "User";
    String localEmail =
        prefs.getString("email") ?? prefs.getString("savedEmail") ?? "";
    String localGoal = prefs.getString("careerGoal") ?? "Not set";
    String localLevel = prefs.getString("interviewLevel") ?? "Not set";
    String localStreak = prefs.getString("practiceStreak") ?? "0 days";

    try {
      final response = await ApiService.get("/profile");
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        localName = data["name"]?.toString() ?? localName;
        localEmail = data["email"]?.toString() ?? localEmail;
        localGoal = data["career_goal"]?.toString() ?? localGoal;
        localLevel = data["interview_level"]?.toString() ?? localLevel;
        final streakDays = (data["practice_streak"] as num?)?.toInt() ?? 0;
        localStreak = "$streakDays days";

        await AuthService.saveProfileDetails(
          name: localName,
          careerGoal: localGoal,
          interviewLevel: localLevel,
          practiceStreak: streakDays,
        );
      }
    } catch (_) {
      // Keep locally cached profile values when offline.
    }

    if (!mounted) return;

    setState(() {
      name = localName;
      email = localEmail;
      careerGoal = localGoal;
      interviewLevel = localLevel;
      practiceStreak = localStreak;
      loading = false;
    });
  }

  Future<void> editProfile() async {
    final nameCtrl = TextEditingController(text: name);
    final goalCtrl = TextEditingController(
      text: careerGoal == "Not set" ? "" : careerGoal,
    );
    String selectedLevel = const [
      "Beginner",
      "Intermediate",
      "Advanced",
      "Not set",
    ].contains(interviewLevel)
        ? interviewLevel
        : "Not set";

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1F2937),
              title: const Text(
                "Edit Interview Profile",
                style: TextStyle(color: Colors.white),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: "Name",
                        labelStyle: TextStyle(color: Colors.white70),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: goalCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: "Career Goal (e.g. Backend Engineer)",
                        labelStyle: TextStyle(color: Colors.white70),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedLevel,
                      dropdownColor: const Color(0xFF1F2937),
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: "Interview Level",
                        labelStyle: TextStyle(color: Colors.white70),
                      ),
                      items: const [
                        "Not set",
                        "Beginner",
                        "Intermediate",
                        "Advanced",
                      ]
                          .map((lvl) => DropdownMenuItem(
                                value: lvl,
                                child: Text(lvl),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedLevel = val);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text("Cancel"),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text("Save"),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved != true) {
      nameCtrl.dispose();
      goalCtrl.dispose();
      return;
    }

    final updatedName = nameCtrl.text.trim().isEmpty ? name : nameCtrl.text.trim();
    final updatedGoal =
        goalCtrl.text.trim().isEmpty ? "Not set" : goalCtrl.text.trim();

    nameCtrl.dispose();
    goalCtrl.dispose();

    try {
      final response = await ApiService.put("/profile", {
        "name": updatedName,
        "career_goal": updatedGoal,
        "interview_level": selectedLevel,
      });

      if (response.statusCode == 200) {
        await loadProfile();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Profile updated.")),
        );
        return;
      }
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString("name", updatedName);
    await prefs.setString("careerGoal", updatedGoal);
    await prefs.setString("interviewLevel", selectedLevel);
    await loadProfile();
  }

  // ============================================================
  // PROFILE ROW
  // ============================================================

  Widget profileInfoRow(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFF00D4FF).withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: const Color(0xFF00D4FF), size: 20),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),

                const SizedBox(height: 4),

                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SETTINGS BUTTON
  // ============================================================

  Future<void> openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          onThemeChange: widget.onThemeChange ??
              (bool value) {
                AuthService.darkModeNotifier.value = value;
              },
        ),
      ),
    );

    // Reload profile when returning.
    loadProfile();
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),

      appBar: AppBar(
        title: const Text(
          "Profile",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,

        actions: [
          IconButton(
            tooltip: "Edit Profile",
            icon: const Icon(Icons.edit_outlined, color: Colors.white70),
            onPressed: editProfile,
          ),
          IconButton(
            tooltip: "Settings",
            icon: const Icon(Icons.settings_outlined, color: Colors.white70),
            onPressed: openSettings,
          ),
        ],
      ),

      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF00D4FF)),
            )
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ==================================================
                    // PROFILE HEADER
                    // ==================================================
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF0066FF), Color(0xFF00D4FF)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 86,
                            height: 86,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.20),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.30),
                                width: 2,
                              ),
                            ),
                            child: const Icon(
                              Icons.person,
                              size: 48,
                              color: Colors.white,
                            ),
                          ),

                          const SizedBox(height: 15),

                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 6),

                          Text(
                            email.isEmpty ? "No email available" : email,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),

                    // ==================================================
                    // ACCOUNT INFORMATION
                    // ==================================================
                    const Text(
                      "Account Information",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    profileInfoRow("Name", name, Icons.person_outline),

                    const SizedBox(height: 10),

                    profileInfoRow(
                      "Email",
                      email.isEmpty ? "Not available" : email,
                      Icons.email_outlined,
                    ),

                    const SizedBox(height: 24),

                    // ==================================================
                    // INTERVIEW PROFILE
                    // ==================================================
                    const Text(
                      "Interview Profile",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 12),

                    profileInfoRow(
                      "Career Goal",
                      careerGoal,
                      Icons.work_outline,
                    ),

                    const SizedBox(height: 10),

                    profileInfoRow(
                      "Interview Level",
                      interviewLevel,
                      Icons.trending_up,
                    ),

                    const SizedBox(height: 10),

                    profileInfoRow(
                      "Practice Streak",
                      practiceStreak,
                      Icons.local_fire_department_outlined,
                    ),

                    const SizedBox(height: 25),

                    // ==================================================
                    // SECURITY
                    // ==================================================
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.security_outlined,
                                color: Color(0xFF00D4FF),
                                size: 22,
                              ),
                              SizedBox(width: 10),
                              Text(
                                "Account Security",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 8),

                          const Text(
                            "Manage your password and account security settings.",
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                              height: 1.5,
                            ),
                          ),

                          const SizedBox(height: 15),

                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: openSettings,
                              icon: const Icon(Icons.lock_outline),
                              label: const Text("Change Password"),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white24),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
    );
  }
}
