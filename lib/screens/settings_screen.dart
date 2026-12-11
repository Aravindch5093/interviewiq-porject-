// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import 'change_password_screen.dart';

class SettingsScreen extends StatefulWidget {
  final Function(bool) onThemeChange;

  const SettingsScreen({super.key, required this.onThemeChange});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool isDark = true;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    loadTheme();
  }

  // ============================================================
  // LOAD THEME
  // ============================================================

  Future<void> loadTheme() async {
    final prefs = await SharedPreferences.getInstance();

    final savedTheme = prefs.getBool("darkMode") ?? true;

    if (!mounted) return;

    setState(() {
      isDark = savedTheme;
      loading = false;
    });
  }

  // ============================================================
  // TOGGLE THEME
  // ============================================================

  Future<void> toggleTheme(bool value) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool("darkMode", value);
    AuthService.darkModeNotifier.value = value;

    if (!mounted) return;

    setState(() {
      isDark = value;
    });

    widget.onThemeChange(value);
  }

  // ============================================================
  // CHANGE PASSWORD
  // ============================================================

  Future<void> openChangePassword() async {
    final prefs = await SharedPreferences.getInstance();

    final email = prefs.getString("email");

    if (!mounted) return;

    if (email == null || email.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Please login again.")));

      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChangePasswordScreen(email: email)),
    );
  }

  // ============================================================
  // SETTING TILE
  // ============================================================

  Widget settingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),

      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xFF00D4FF).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: const Color(0xFF00D4FF), size: 21),
      ),

      title: Text(
        title,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),

      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Text(
          subtitle,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
      ),

      trailing:
          trailing ?? const Icon(Icons.chevron_right, color: Colors.white70),

      onTap: onTap,
    );
  }

  // ============================================================
  // SECTION TITLE
  // ============================================================

  Widget sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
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
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111827),

      // ========================================================
      // APP BAR
      // ========================================================
      appBar: AppBar(
        title: const Text(
          "Settings",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),

      // ========================================================
      // BODY
      // ========================================================
      body: SafeArea(
        child: loading
            ? const Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF00D4FF)),
                ),
              )
            : ListView(
                padding: EdgeInsets.zero,
                children: [
                  // ==================================================
                  // ACCOUNT
                  // ==================================================
                  sectionTitle("Account"),

                  settingTile(
                    icon: Icons.lock_outline,
                    title: "Change Password",
                    subtitle: "Update your account password",
                    onTap: openChangePassword,
                  ),

                  const Divider(
                    color: Colors.white12,
                    height: 1,
                    indent: 20,
                    endIndent: 20,
                  ),

                  // ==================================================
                  // APPEARANCE
                  // ==================================================
                  sectionTitle("Appearance"),

                  settingTile(
                    icon: isDark
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                    title: "Dark Mode",
                    subtitle: isDark
                        ? "Dark theme is enabled"
                        : "Light theme is enabled",
                    onTap: () {
                      toggleTheme(!isDark);
                    },
                    trailing: Switch(
                      value: isDark,
                      onChanged: toggleTheme,
                      activeThumbColor: const Color(0xFF00D4FF),
                    ),
                  ),

                  const Divider(
                    color: Colors.white12,
                    height: 1,
                    indent: 20,
                    endIndent: 20,
                  ),

                  // ==================================================
                  // APP INFORMATION
                  // ==================================================
                  sectionTitle("Application"),

                  settingTile(
                    icon: Icons.info_outline,
                    title: "About InterviewIQ",
                    subtitle: "AI-powered interview preparation",
                    onTap: () {
                      showAboutDialog(
                        context: context,
                        applicationName: "InterviewIQ",
                        applicationVersion: "1.0.0",
                        applicationLegalese:
                            "AI-powered interview preparation platform.",
                      );
                    },
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: Colors.white70,
                    ),
                  ),

                  const SizedBox(height: 30),

                  // ==================================================
                  // VERSION
                  // ==================================================
                  const Center(
                    child: Text(
                      "InterviewIQ • Version 1.0.0",
                      style: TextStyle(color: Colors.white30, fontSize: 11),
                    ),
                  ),

                  const SizedBox(height: 20),
                ],
              ),
      ),
    );
  }
}
