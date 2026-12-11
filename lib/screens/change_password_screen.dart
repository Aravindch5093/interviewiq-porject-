// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import '../config/api_config.dart';
import '../services/auth_service.dart';

class ChangePasswordScreen extends StatefulWidget {
  final String email;

  const ChangePasswordScreen({super.key, required this.email});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final currentPasswordController = TextEditingController();

  final newPasswordController = TextEditingController();

  final confirmPasswordController = TextEditingController();

  bool isLoading = false;

  bool obscureCurrent = true;
  bool obscureNew = true;
  bool obscureConfirm = true;

  bool get hasMinLength => newPasswordController.text.length >= 8;

  bool get hasUppercase =>
      RegExp(r'[A-Z]').hasMatch(newPasswordController.text);

  bool get hasLowercase =>
      RegExp(r'[a-z]').hasMatch(newPasswordController.text);

  bool get hasNumber => RegExp(r'[0-9]').hasMatch(newPasswordController.text);

  bool get hasSpecial =>
      RegExp(r'[^A-Za-z0-9]').hasMatch(newPasswordController.text);

  bool get isStrongPassword =>
      hasMinLength && hasUppercase && hasLowercase && hasNumber && hasSpecial;

  bool get passwordsMatch =>
      newPasswordController.text == confirmPasswordController.text &&
      confirmPasswordController.text.isNotEmpty;

  int get passwordStrength {
    int score = 0;

    if (hasMinLength) score++;
    if (hasUppercase) score++;
    if (hasLowercase) score++;
    if (hasNumber) score++;
    if (hasSpecial) score++;

    return score;
  }

  String get strengthText {
    switch (passwordStrength) {
      case 0:
      case 1:
        return "Very Weak";
      case 2:
        return "Weak";
      case 3:
        return "Medium";
      case 4:
        return "Strong";
      case 5:
        return "Very Strong";
      default:
        return "";
    }
  }

  Future<void> changePassword() async {
    final current = currentPasswordController.text;

    final newPassword = newPasswordController.text;

    final confirm = confirmPasswordController.text;

    if (current.isEmpty) {
      showMessage("Please enter your current password.");
      return;
    }

    if (!isStrongPassword) {
      showMessage("Please create a strong new password.");
      return;
    }

    if (newPassword != confirm) {
      showMessage("New passwords do not match.");
      return;
    }

    if (current == newPassword) {
      showMessage("New password must be different from your current password.");
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final headers = await AuthService.getAuthHeaders();
      final response = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/change-password"),
        headers: headers,
        body: jsonEncode({
          "email": widget.email,
          "current_password": current,
          "new_password": newPassword,
        }),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        await showSuccessDialog();
      } else {
        String message = "Could not change password.";

        try {
          final data = jsonDecode(response.body);

          if (data["detail"] != null) {
            message = data["detail"].toString();
          }
        } catch (_) {}

        showMessage(message);
      }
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

  Future<void> showSuccessDialog() async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF16213E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          icon: const Icon(
            Icons.check_circle,
            color: Colors.greenAccent,
            size: 55,
          ),
          title: const Text(
            "Password Changed",
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            "Your password has been changed successfully.",
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
                child: const Text("Done"),
              ),
            ),
          ],
        );
      },
    );
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Widget requirement(String text, bool valid) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            valid ? Icons.check_circle : Icons.circle_outlined,
            size: 15,
            color: valid ? Colors.greenAccent : Colors.white54,
          ),
          const SizedBox(width: 7),
          Text(
            text,
            style: TextStyle(
              color: valid ? Colors.greenAccent : Colors.white70,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget passwordStrengthWidget() {
    if (newPasswordController.text.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                "Password strength",
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              Text(
                strengthText,
                style: TextStyle(
                  color: isStrongPassword
                      ? Colors.greenAccent
                      : Colors.orangeAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),

          const SizedBox(height: 7),

          Row(
            children: List.generate(5, (index) {
              return Expanded(
                child: Container(
                  height: 5,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: index < passwordStrength
                        ? Colors.greenAccent
                        : Colors.white24,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              );
            }),
          ),

          const SizedBox(height: 8),

          requirement("8+ characters", hasMinLength),
          requirement("Uppercase letter", hasUppercase),
          requirement("Lowercase letter", hasLowercase),
          requirement("Number", hasNumber),
          requirement("Special character", hasSpecial),
        ],
      ),
    );
  }

  Widget input(
    TextEditingController controller,
    String label, {
    bool obscure = false,
    VoidCallback? onToggle,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        filled: true,
        fillColor: Colors.white.withOpacity(0.10),
        suffixIcon: onToggle == null
            ? null
            : IconButton(
                onPressed: onToggle,
                icon: Icon(
                  obscure ? Icons.visibility_off : Icons.visibility,
                  color: Colors.white70,
                ),
              ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.25)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white70),
        ),
      ),
    );
  }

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
                    width: 370,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(25),
                      border: Border.all(color: Colors.white.withOpacity(0.30)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.lock_outline,
                          color: Colors.white,
                          size: 50,
                        ),

                        const SizedBox(height: 10),

                        const Text(
                          "Change Password",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 6),

                        Text(
                          widget.email,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),

                        const SizedBox(height: 22),

                        input(
                          currentPasswordController,
                          "Current Password",
                          obscure: obscureCurrent,
                          onToggle: () {
                            setState(() {
                              obscureCurrent = !obscureCurrent;
                            });
                          },
                        ),

                        const SizedBox(height: 15),

                        input(
                          newPasswordController,
                          "New Password",
                          obscure: obscureNew,
                          onToggle: () {
                            setState(() {
                              obscureNew = !obscureNew;
                            });
                          },
                        ),

                        passwordStrengthWidget(),

                        const SizedBox(height: 15),

                        TextField(
                          controller: confirmPasswordController,
                          obscureText: obscureConfirm,
                          onChanged: (_) {
                            setState(() {});
                          },
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            labelText: "Confirm New Password",
                            labelStyle: const TextStyle(color: Colors.white70),
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.10),
                            suffixIcon: IconButton(
                              onPressed: () {
                                setState(() {
                                  obscureConfirm = !obscureConfirm;
                                });
                              },
                              icon: Icon(
                                obscureConfirm
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                                color: Colors.white70,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: Colors.white.withOpacity(0.25),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),

                        if (confirmPasswordController.text.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                passwordsMatch
                                    ? "✓ Passwords match"
                                    : "Passwords do not match",
                                style: TextStyle(
                                  color: passwordsMatch
                                      ? Colors.greenAccent
                                      : Colors.orangeAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),

                        const SizedBox(height: 22),

                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : changePassword,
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
                                    "Change Password",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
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
    currentPasswordController.dispose();
    newPasswordController.dispose();
    confirmPasswordController.dispose();
    super.dispose();
  }
}
