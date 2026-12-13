import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final emailController = TextEditingController();
  final otpController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  bool otpSent = false;
  bool loading = false;
  bool obscurePassword = true;
  bool obscureConfirmPassword = true;

  Future<void> sendOtp() async {
    final email = emailController.text.trim();

    if (email.isEmpty || !email.contains("@")) {
      showMessage("Please enter a valid email address.");
      return;
    }

    setState(() => loading = true);

    try {
      final response = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/forgot-password"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"email": email}),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        final devOtp = data["dev_otp"]?.toString();
        setState(() {
          otpSent = true;
          if (devOtp != null && devOtp.isNotEmpty) {
            otpController.text = devOtp;
          }
        });
        showMessage(
          devOtp != null && devOtp.isNotEmpty
              ? "OTP ready: $devOtp (auto-filled — also sent to email)"
              : "OTP sent to your email. Please check your inbox and spam folder.",
        );
      } else {
        showMessage(data["detail"] ?? "Could not send OTP.");
      }
    } catch (e) {
      showMessage("Connection error: $e");
    } finally {
      setState(() => loading = false);
    }
  }

  Future<void> resetPassword() async {
    final email = emailController.text.trim();
    final otp = otpController.text.trim();
    final password = passwordController.text;
    final confirmPassword = confirmPasswordController.text;

    if (otp.length != 6) {
      showMessage("Please enter the 6-digit OTP.");
      return;
    }

    if (password != confirmPassword) {
      showMessage("Passwords do not match.");
      return;
    }

    if (password.length < 8 ||
        !password.contains(RegExp(r'[A-Z]')) ||
        !password.contains(RegExp(r'[a-z]')) ||
        !password.contains(RegExp(r'[0-9]')) ||
        !password.contains(RegExp(r'[^A-Za-z0-9]'))) {
      showMessage(
        "Password must contain 8+ characters, uppercase, lowercase, number and special character.",
      );
      return;
    }

    setState(() => loading = true);

    try {
      final response = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/reset-password"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "email": email,
          "otp": otp,
          "new_password": password,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        showMessage("Password reset successfully.");

        await Future.delayed(const Duration(milliseconds: 800));

        if (mounted) {
          Navigator.pop(context);
        }
      } else {
        showMessage(data["detail"] ?? "Could not reset password.");
      }
    } catch (e) {
      showMessage("Connection error: $e");
    } finally {
      setState(() => loading = false);
    }
  }

  void showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget input(
    TextEditingController controller,
    String label, {
    bool obscure = false,
    Widget? suffixIcon,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.08),
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget glassBox({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(25),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          width: 350,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(25),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Forgot Password"),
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
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: glassBox(
                child: Column(
                  children: [
                    const Icon(Icons.lock_reset, color: Colors.white, size: 55),

                    const SizedBox(height: 15),

                    const Text(
                      "Reset Your Password",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      otpSent
                          ? "Enter the OTP sent to your email and create a new password."
                          : "Enter your registered email to receive a password reset OTP.",
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),

                    const SizedBox(height: 25),

                    input(
                      emailController,
                      "Email",
                      keyboardType: TextInputType.emailAddress,
                    ),

                    const SizedBox(height: 15),

                    if (!otpSent)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: loading ? null : sendOtp,
                          child: loading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text("Send OTP"),
                        ),
                      ),

                    if (otpSent) ...[
                      input(
                        otpController,
                        "6-Digit OTP",
                        keyboardType: TextInputType.number,
                      ),

                      const SizedBox(height: 15),

                      input(
                        passwordController,
                        "New Password",
                        obscure: obscurePassword,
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

                      const SizedBox(height: 15),

                      input(
                        confirmPasswordController,
                        "Confirm New Password",
                        obscure: obscureConfirmPassword,
                        suffixIcon: IconButton(
                          icon: Icon(
                            obscureConfirmPassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                            color: Colors.white70,
                          ),
                          onPressed: () {
                            setState(() {
                              obscureConfirmPassword = !obscureConfirmPassword;
                            });
                          },
                        ),
                      ),

                      const SizedBox(height: 10),

                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          "Password must contain:\n"
                          "• At least 8 characters\n"
                          "• One uppercase letter\n"
                          "• One lowercase letter\n"
                          "• One number\n"
                          "• One special character",
                          style: TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                      ),

                      const SizedBox(height: 20),

                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: loading ? null : resetPassword,
                          child: loading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text("Reset Password"),
                        ),
                      ),

                      const SizedBox(height: 10),

                      TextButton(
                        onPressed: loading ? null : sendOtp,
                        child: const Text(
                          "Resend OTP",
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ],

                    const SizedBox(height: 5),

                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text(
                        "Back to Login",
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
    );
  }
}
