// ignore_for_file: deprecated_member_use, strict_top_level_inference

import 'dart:ui';
import 'package:flutter/material.dart';
import 'question_screen.dart';

class InterviewSetupScreen extends StatefulWidget {
  const InterviewSetupScreen({super.key});

  @override
  State<InterviewSetupScreen> createState() =>
      _InterviewSetupScreenState();
}

class _InterviewSetupScreenState extends State<InterviewSetupScreen> {
  final companyController = TextEditingController();
  final roleController = TextEditingController();

  String interviewType = "HR";
  int questionCount = 10;

  Widget glassInput(controller, label) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.1),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget glassBox({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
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
      appBar: AppBar(title: const Text("Interview Setup")),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF1A1A2E),
              Color(0xFF16213E),
              Color(0xFF0F3460),
            ],
          ),
        ),
        child: Center(
          child: glassBox(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                glassInput(companyController, "Company"),
                const SizedBox(height: 15),
                glassInput(roleController, "Role"),
                const SizedBox(height: 15),

                DropdownButtonFormField<String>(
                  value: interviewType,
                  dropdownColor: Colors.black,
                  style: const TextStyle(color: Colors.white),
                  items: ["HR", "Technical", "Mixed", "Behavioral"]
                      .map((e) =>
                          DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) =>
                      setState(() => interviewType = v!),
                ),

                const SizedBox(height: 15),

                DropdownButtonFormField<int>(
                  value: questionCount,
                  dropdownColor: Colors.black,
                  style: const TextStyle(color: Colors.white),
                  items: [5, 10, 15, 20]
                      .map((e) => DropdownMenuItem(
                          value: e, child: Text("$e Questions")))
                      .toList(),
                  onChanged: (v) =>
                      setState(() => questionCount = v!),
                ),

                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      final company = companyController.text.trim();
                      final role = roleController.text.trim();
                      if (company.isEmpty || role.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              "Please enter both company and target role.",
                            ),
                          ),
                        );
                        return;
                      }
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => QuestionScreen(
                            company: company,
                            role: role,
                            type: interviewType,
                            count: questionCount,
                          ),
                        ),
                      );
                    },
                    child: const Text("Start Interview"),
                  ),
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    companyController.dispose();
    roleController.dispose();
    super.dispose();
  }
}