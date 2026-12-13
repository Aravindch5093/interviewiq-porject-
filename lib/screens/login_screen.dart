// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/api_config.dart';
import '../services/auth_service.dart';
import 'signup_screen.dart';
import 'dashboard_screen.dart';
import 'verify_email_screen.dart';
import 'forgot_password_screen.dart';

class LoginScreen extends StatefulWidget {
  final Function(bool)? onThemeChange;

  const LoginScreen({super.key, this.onThemeChange});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  final FlutterSecureStorage secureStorage = const FlutterSecureStorage();

  bool isLoading = false;
  bool obscurePassword = true;

  @override
  void initState() {
    super.initState();
    loadSavedLogin();
  }

  // ============================================================
  // LOAD SAVED LOGIN
  // ============================================================

  Future<void> loadSavedLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final rememberLogin = prefs.getBool("rememberLogin") ?? false;

      if (!rememberLogin) {
        return;
      }

      final savedEmail = prefs.getString("savedEmail");

      final savedPassword = await secureStorage.read(key: "savedPassword");

      if (!mounted) return;

      if (savedEmail != null && savedEmail.isNotEmpty) {
        emailController.text = savedEmail;
      }

      if (savedPassword != null && savedPassword.isNotEmpty) {
        passwordController.text = savedPassword;
      }

      setState(() {});
    } catch (_) {
      // Ignore storage errors and allow normal login.
    }
  }

  Future<void> _completeLoginAndOpenDashboard(
    Map<String, dynamic> data,
    String email,
    String password,
  ) async {
    await AuthService.saveLoginSession(
      email: email,
      password: password,
      name: data["name"]?.toString() ?? "User",
      accessToken: data["access_token"]?.toString() ?? "",
      careerGoal: data["career_goal"]?.toString() ?? "Not set",
      interviewLevel: data["interview_level"]?.toString() ?? "Not set",
      practiceStreak: (data["practice_streak"] as num?)?.toInt() ?? 0,
    );

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => DashboardScreen(
          onThemeChange: widget.onThemeChange ??
              (bool value) {
                AuthService.darkModeNotifier.value = value;
              },
        ),
      ),
    );
  }

  Future<void> demoLogin() async {
    FocusScope.of(context).unfocus();
    setState(() {
      isLoading = true;
    });

    try {
      final response = await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/demo-login"),
            headers: {"Content-Type": "application/json"},
          )
          .timeout(const Duration(seconds: 6));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        await _completeLoginAndOpenDashboard(
          data,
          data["email"]?.toString() ?? "demo@interviewiq.com",
          "DemoUser@123",
        );
        return;
      }
    } catch (_) {
      // Allow static web demo fallback when backend is unreachable.
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }

    await _completeLoginAndOpenDashboard(
      {
        "name": "Demo Candidate",
        "access_token": "demo-local-session",
        "career_goal": "Software Engineer",
        "interview_level": "Intermediate",
        "practice_streak": 5,
      },
      "demo@interviewiq.com",
      "DemoUser@123",
    );
  }

  // ============================================================
  // LOGIN
  // ============================================================

  Future<void> login() async {
    FocusScope.of(context).unfocus();

    final email = emailController.text.trim().toLowerCase();

    final password = passwordController.text;

    if (email.isEmpty) {
      showMessage("Please enter your email.");
      return;
    }

    if (password.isEmpty) {
      showMessage("Please enter your password.");
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final response = await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/login"),
            headers: {"Content-Type": "application/json"},
            body: jsonEncode({"email": email, "password": password}),
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;

      // ========================================================
      // LOGIN SUCCESS
      // ========================================================

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        await _completeLoginAndOpenDashboard(data, email, password);
        return;
      }

      // ========================================================
      // EMAIL NOT VERIFIED
      // ========================================================

      if (response.statusCode == 403) {
        showMessage("Please verify your email first.");

        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VerifyEmailScreen(
              email: email,
              password: password,
              fromSignup: false,
            ),
          ),
        );

        return;
      }

      // ========================================================
      // OTHER ERRORS
      // ========================================================

      String message = "Login failed.";

      try {
        final data = jsonDecode(response.body);

        if (data["detail"] != null) {
          message = data["detail"].toString();
        }
      } catch (_) {}

      showMessage(message);
    } catch (e) {
      if (!mounted) return;

      showMessage("Unable to connect to the server.");
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // MESSAGE
  // ============================================================

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  // ============================================================
  // INPUT DECORATION
  // ============================================================

  InputDecoration inputDecoration({
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70),
      prefixIcon: Icon(icon, color: Colors.white70),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white.withOpacity(0.10),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.white.withOpacity(0.25)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.white70),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(25),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    width: 360,
                    padding: const EdgeInsets.all(25),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(color: Colors.white.withOpacity(0.30)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.psychology_alt_rounded,
                          color: Colors.white,
                          size: 50,
                        ),

                        const SizedBox(height: 10),

                        const Text(
                          "InterviewIQ",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 27,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 6),

                        const Text(
                          "AI-powered interview preparation",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),

                        const SizedBox(height: 25),

                        // EMAIL
                        TextField(
                          controller: emailController,
                          keyboardType: TextInputType.emailAddress,
                          style: const TextStyle(color: Colors.white),
                          decoration: inputDecoration(
                            label: "Email",
                            icon: Icons.email_outlined,
                          ),
                        ),

                        const SizedBox(height: 15),

                        // PASSWORD
                        TextField(
                          controller: passwordController,
                          obscureText: obscurePassword,
                          style: const TextStyle(color: Colors.white),
                          decoration: inputDecoration(
                            label: "Password",
                            icon: Icons.lock_outline,
                            suffixIcon: IconButton(
                              icon: Icon(
                                obscurePassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                                color: Colors.white70,
                              ),
                              onPressed: () {
                                setState(() {
                                  obscurePassword = !obscurePassword;
                                });
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 22),

                        // LOGIN BUTTON
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : login,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color.fromARGB(
                                255,
                                146,
                                150,
                                177,
                              ),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    "Login",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        // ONE-CLICK DEMO ACCOUNT (NO OTP)
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: isLoading ? null : demoLogin,
                            icon: const Icon(Icons.flash_on, size: 18),
                            label: const Text(
                              "Demo Account (Instant Login)",
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF00C6FF),
                              side: const BorderSide(color: Color(0xFF00C6FF)),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 8),

                        // FORGOT PASSWORD
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ForgotPasswordScreen(),
                                ),
                              );
                            },
                            child: const Text(
                              "Forgot Password?",
                              style: TextStyle(color: Colors.white70),
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        // SIGN UP
                        TextButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const SignupScreen(),
                              ),
                            );
                          },
                          child: const Text(
                            "Don't have an account? Sign Up",
                            style: TextStyle(color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }
}
