// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../config/api_config.dart';
import 'login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class VerifyEmailScreen extends StatefulWidget {
  final String email;
  final String? password;
  final bool fromSignup;
  final String? initialDevOtp;

  const VerifyEmailScreen({
    super.key,
    required this.email,
    this.password,
    this.fromSignup = true,
    this.initialDevOtp,
  });

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final otpController = TextEditingController();
  final FlutterSecureStorage secureStorage = const FlutterSecureStorage();

  bool isLoading = false;
  int secondsRemaining = 60;
  Timer? timer;
  String? devOtpHint;

  @override
  void initState() {
    super.initState();
    if (widget.initialDevOtp != null && widget.initialDevOtp!.isNotEmpty) {
      devOtpHint = widget.initialDevOtp;
      otpController.text = widget.initialDevOtp!;
    }
    startTimer();
  }

  void startTimer() {
    timer?.cancel();

    setState(() {
      secondsRemaining = 60;
    });

    timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;

      if (secondsRemaining > 0) {
        setState(() {
          secondsRemaining--;
        });
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> verifyOTP() async {
    final otp = otpController.text.trim();

    if (otp.length != 6) {
      showMessage("Please enter the 6-digit OTP.");
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final response = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/verify-email"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"email": widget.email, "otp": otp}),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        showMessage("Email verified successfully!");

        await Future.delayed(const Duration(milliseconds: 500));

        if (!mounted) return;

        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      } else {
        String message = "Verification failed.";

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

  Future<void> resendOTP() async {
    if (secondsRemaining > 0) {
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final response = await http.post(
        Uri.parse("${ApiConfig.baseUrl}/resend-otp"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"email": widget.email}),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        otpController.clear();
        String? nextDevOtp;
        try {
          final data = jsonDecode(response.body);
          if (data["dev_otp"] != null) {
            nextDevOtp = data["dev_otp"].toString();
          }
        } catch (_) {}

        setState(() {
          devOtpHint = nextDevOtp;
          if (nextDevOtp != null && nextDevOtp.isNotEmpty) {
            otpController.text = nextDevOtp;
          }
        });

        startTimer();

        showMessage(
          nextDevOtp != null
              ? "OTP ready (SMTP offline fallback): $nextDevOtp"
              : "A new OTP has been sent.",
        );
      } else {
        String message = "Could not resend OTP.";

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

  Future<void> showSaveLoginDialog() async {
    final shouldSave = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF16213E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            "Save Login Details?",
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            "Save your login details securely on this device so you don't have to type them again next time.",
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text(
                "Don't Save",
                style: TextStyle(color: Colors.white70),
              ),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text("Save"),
            ),
          ],
        );
      },
    );

    final prefs = await SharedPreferences.getInstance();

    if (shouldSave == true && widget.password != null) {
      // Save email
      await prefs.setBool("rememberLogin", true);
      await prefs.setString("savedEmail", widget.email);

      // Save password securely
      await secureStorage.write(key: "savedPassword", value: widget.password!);

      debugPrint("LOGIN DETAILS SAVED");
      debugPrint("Email: ${widget.email}");
    } else {
      await prefs.setBool("rememberLogin", false);

      await prefs.remove("savedEmail");

      await secureStorage.delete(key: "savedPassword");

      debugPrint("LOGIN DETAILS NOT SAVED");
    }

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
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
                          Icons.mark_email_read_rounded,
                          color: Colors.white,
                          size: 55,
                        ),

                        const SizedBox(height: 15),

                        const Text(
                          "Verify Your Email",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 10),

                        const Text(
                          "We've sent a 6-digit verification code to",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),

                        const SizedBox(height: 6),

                        Text(
                          widget.email,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        if (devOtpHint != null && devOtpHint!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00C6FF).withOpacity(0.18),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF00C6FF).withOpacity(0.5),
                              ),
                            ),
                            child: Text(
                              "Verification OTP: $devOtpHint (auto-filled)",
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 25),

                        TextField(
                          controller: otpController,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            letterSpacing: 8,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            counterText: "",
                            hintText: "••••••",
                            hintStyle: const TextStyle(
                              color: Colors.white38,
                              letterSpacing: 8,
                            ),
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.10),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                color: Colors.white.withOpacity(0.25),
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 20),

                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : verifyOTP,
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
                                    "Verify Email",
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 15),

                        if (secondsRemaining > 0)
                          Text(
                            "Resend OTP in ${secondsRemaining}s",
                            style: const TextStyle(color: Colors.white60),
                          )
                        else
                          TextButton(
                            onPressed: isLoading ? null : resendOTP,
                            child: const Text(
                              "Resend OTP",
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                        const SizedBox(height: 10),

                        const Text(
                          "Didn't receive the OTP? Please check your Spam or Junk folder.",
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white60, fontSize: 12),
                        ),

                        const SizedBox(height: 5),

                        TextButton(
                          onPressed: () {
                            Navigator.pop(context);
                          },
                          child: const Text(
                            "Back to Sign Up",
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
    timer?.cancel();
    otpController.dispose();
    super.dispose();
  }
}
