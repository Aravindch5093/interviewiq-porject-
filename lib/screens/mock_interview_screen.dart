import 'dart:ui';
import 'package:flutter/material.dart';
import 'question_screen.dart';
import 'test_screen.dart';

class MockInterviewScreen extends StatefulWidget {
  const MockInterviewScreen({super.key});

  @override
  State<MockInterviewScreen> createState() => _MockInterviewScreenState();
}

class _MockInterviewScreenState extends State<MockInterviewScreen> {
  final roleController = TextEditingController();

  String interviewType = "Mixed";
  String testCategory = "Mixed";
  String testDifficulty = "Medium";
  int questionCount = 10;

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

  Widget modeCard({
    required IconData icon,
    required String title,
    required String description,
    required String buttonText,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return glassBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: color, size: 30),
          ),

          const SizedBox(height: 15),

          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            description,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 13,
              height: 1.5,
            ),
          ),

          const SizedBox(height: 18),

          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: onPressed,
              icon: Icon(
                title.contains("Interview") ? Icons.mic : Icons.play_arrow,
              ),
              label: Text(
                buttonText,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void startInterview() {
    final role = roleController.text.trim();

    if (role.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter your target role.")),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QuestionScreen(
          company: "Mock Interview",
          role: role,
          type: interviewType,
          count: questionCount,
        ),
      ),
    );
  }

  void startTest() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TestScreen(
          category: testCategory,
          difficulty: testDifficulty,
          questionCount: questionCount,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Mock Interview",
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),

                const Text(
                  "Practice Center",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 8),

                const Text(
                  "Choose how you want to prepare for your next interview.",
                  style: TextStyle(
                    color: Colors.white60,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),

                const SizedBox(height: 25),

                // =================================================
                // AI INTERVIEW
                // =================================================
                modeCard(
                  icon: Icons.record_voice_over,
                  title: "AI Mock Interview",
                  description:
                      "Practice a realistic interview with AI-generated questions, voice interaction, confidence analysis and filler-word detection.",

                  buttonText: "Start Mock Interview",

                  color: const Color(0xFF0099FF),

                  onPressed: startInterview,
                ),

                const SizedBox(height: 18),

                // =================================================
                // MCQ TEST
                // =================================================
                modeCard(
                  icon: Icons.quiz_outlined,
                  title: "Aptitude & Reasoning Test",
                  description:
                      "Test yourself with multiple-choice questions covering Mathematics, Quantitative Aptitude, Logical Reasoning and Problem Solving.",

                  buttonText: "Take MCQ Test",

                  color: Colors.deepPurpleAccent,

                  onPressed: startTest,
                ),

                const SizedBox(height: 22),

                // =================================================
                // INTERVIEW SETTINGS
                // =================================================
                glassBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.tune, color: Color(0xFF00D4FF)),
                          SizedBox(width: 10),
                          Text(
                            "Interview Settings",
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      const Text(
                        "Target Role",
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),

                      const SizedBox(height: 8),

                      TextField(
                        controller: roleController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: "e.g. Python Developer",
                          hintStyle: const TextStyle(color: Colors.white38),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),

                      const SizedBox(height: 18),

                      const Text(
                        "Interview Type",
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),

                      const SizedBox(height: 8),

                      DropdownButtonFormField<String>(
                        initialValue: interviewType,
                        dropdownColor: const Color(0xFF1A1A2E),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: const ["HR", "Technical", "Mixed", "Behavioral"]
                            .map((type) {
                              return DropdownMenuItem(
                                value: type,
                                child: Text(type),
                              );
                            })
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              interviewType = value;
                            });
                          }
                        },
                      ),

                      const SizedBox(height: 18),

                      const Text(
                        "Number of Questions",
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),

                      const SizedBox(height: 8),

                      DropdownButtonFormField<int>(
                        initialValue: questionCount,
                        dropdownColor: const Color(0xFF1A1A2E),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: const [5, 10, 15, 20].map((count) {
                          return DropdownMenuItem(
                            value: count,
                            child: Text("$count Questions"),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              questionCount = value;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // =================================================
                // TEST TOPICS
                // =================================================
                glassBox(
                  child: Column(
                    children: [
                      const Icon(
                        Icons.psychology_outlined,
                        color: Colors.deepPurpleAccent,
                        size: 32,
                      ),

                      const SizedBox(height: 10),

                      const Text(
                        "MCQ Test Topics",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 12),

                      DropdownButtonFormField<String>(
                        initialValue: testCategory,
                        dropdownColor: const Color(0xFF1A1A2E),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: "Test Category",
                          labelStyle: const TextStyle(color: Colors.white70),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items:
                            const [
                              "Mixed",
                              "Aptitude",
                              "Maths",
                              "Logical Reasoning",
                              "Verbal Ability",
                              "Technical",
                            ].map((category) {
                              return DropdownMenuItem(
                                value: category,
                                child: Text(category),
                              );
                            }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              testCategory = value;
                            });
                          }
                        },
                      ),

                      const SizedBox(height: 14),

                      DropdownButtonFormField<String>(
                        initialValue: testDifficulty,
                        dropdownColor: const Color(0xFF1A1A2E),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: "Difficulty",
                          labelStyle: const TextStyle(color: Colors.white70),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        items: const ["Easy", "Medium", "Hard"].map((
                          difficulty,
                        ) {
                          return DropdownMenuItem(
                            value: difficulty,
                            child: Text(difficulty),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              testDifficulty = value;
                            });
                          }
                        },
                      ),

                      const SizedBox(height: 14),

                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: const [
                          _TopicChip("Mathematics"),
                          _TopicChip("Aptitude"),
                          _TopicChip("Logical Reasoning"),
                          _TopicChip("Quantitative"),
                          _TopicChip("Problem Solving"),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    roleController.dispose();
    super.dispose();
  }
}

class _TopicChip extends StatelessWidget {
  final String title;

  const _TopicChip(this.title);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.deepPurpleAccent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.deepPurpleAccent.withValues(alpha: 0.30),
        ),
      ),
      child: Text(
        title,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
