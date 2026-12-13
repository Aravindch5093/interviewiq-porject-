import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/api_config.dart';
import '../services/auth_service.dart';

class TestScreen extends StatefulWidget {
  final String category;
  final String difficulty;
  final int questionCount;

  const TestScreen({
    super.key,
    required this.category,
    required this.difficulty,
    required this.questionCount,
  });

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class TestQuestion {
  final String category;
  final String question;
  final List<String> options;
  final int correctAnswer;
  final String explanation;

  const TestQuestion({
    required this.category,
    required this.question,
    required this.options,
    required this.correctAnswer,
    required this.explanation,
  });

  factory TestQuestion.fromJson(Map<String, dynamic> json) {
    return TestQuestion(
      category: json["category"]?.toString() ?? "",
      question: json["question"]?.toString() ?? "",
      options: List<String>.from(json["options"] ?? []),
      correctAnswer: (json["correct_answer"] as num?)?.toInt() ?? 0,
      explanation: json["explanation"]?.toString() ?? "",
    );
  }
}

class _TestScreenState extends State<TestScreen> {
  List<TestQuestion> questions = [];

  List<int?> selectedAnswers = [];

  int currentIndex = 0;

  int secondsRemaining = 0;

  Timer? timer;

  bool loading = true;

  bool submitted = false;

  String? errorMessage;

  bool generating = false;

  @override
  void initState() {
    super.initState();

    generateTest();
  }

  // ============================================================
  // GENERATE TEST
  // ============================================================

  Future<void> generateTest() async {
    if (generating) return;

    setState(() {
      loading = true;
      generating = true;
      errorMessage = null;
    });

    try {
      final headers = await AuthService.getAuthHeaders();
      final response = await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/generate-test"),
            headers: headers,
            body: jsonEncode({
              "category": widget.category,
              "difficulty": widget.difficulty,
              "count": widget.questionCount,
            }),
          )
          .timeout(const Duration(seconds: 180));

      if (response.statusCode != 200) {
        throw Exception(
          "Server error ${response.statusCode}: ${response.body}",
        );
      }

      final data = jsonDecode(response.body);

      final rawQuestions = data["questions"] as List? ?? [];

      final generatedQuestions = rawQuestions
          .map((item) => TestQuestion.fromJson(Map<String, dynamic>.from(item)))
          .where(
            (question) =>
                question.question.isNotEmpty && question.options.length == 4,
          )
          .toList();

      if (generatedQuestions.isEmpty) {
        throw Exception("No questions were generated. Please try again.");
      }

      if (!mounted) return;

      setState(() {
        questions = generatedQuestions;

        selectedAnswers = List<int?>.filled(questions.length, null);

        currentIndex = 0;

        submitted = false;

        loading = false;

        generating = false;

        // 2 minutes per question
        secondsRemaining = questions.length * 120;
      });

      startTimer();
    } catch (e) {
      debugPrint("Test generation error: $e");

      if (!mounted) return;

      setState(() {
        loading = false;
        generating = false;
        errorMessage = e.toString();
      });
    }
  }

  // ============================================================
  // TIMER
  // ============================================================

  void startTimer() {
    timer?.cancel();

    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || submitted) return;

      if (secondsRemaining <= 0) {
        timer?.cancel();

        submitTest();

        return;
      }

      setState(() {
        secondsRemaining--;
      });
    });
  }

  String formatTime(int seconds) {
    final minutes = seconds ~/ 60;

    final secs = seconds % 60;

    return "${minutes.toString().padLeft(2, '0')}:"
        "${secs.toString().padLeft(2, '0')}";
  }

  // ============================================================
  // SCORE
  // ============================================================

  int calculateScore() {
    int score = 0;

    for (int i = 0; i < questions.length; i++) {
      if (selectedAnswers[i] == questions[i].correctAnswer) {
        score++;
      }
    }

    return score;
  }

  int calculatePercentage() {
    if (questions.isEmpty) {
      return 0;
    }

    return (calculateScore() / questions.length * 100).round();
  }

  // ============================================================
  // SUBMIT
  // ============================================================

  Future<void> submitTest() async {
    if (submitted) return;

    timer?.cancel();

    final score = calculateScore();

    final percentage = calculatePercentage();

    final wrongAnswers = questions.length - score;

    final hireability = percentage >= 80
        ? 90
        : percentage >= 60
        ? 75
        : percentage >= 40
        ? 60
        : 40;

    try {
      final prefs = await SharedPreferences.getInstance();

      final userEmail = prefs.getString("email");

      final headers = await AuthService.getAuthHeaders();
      await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/save-history"),
            headers: headers,
            body: jsonEncode({
              "user_email": userEmail,
              "company": "Aptitude & Skills Test",
              "role": widget.category,
              "confidence": percentage,
              "fillers": wrongAnswers,
              "hireability": hireability,
              "date": DateTime.now().toString(),
            }),
          )
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint("Failed to save test history: $e");
    }

    if (!mounted) return;

    setState(() {
      submitted = true;
    });
  }

  // ============================================================
  // GLASS CARD
  // ============================================================

  Widget glassBox({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(20),
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
        child: Container(
          padding: padding,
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

  // ============================================================
  // RESULT COLOR
  // ============================================================

  Color resultColor(int percentage) {
    if (percentage >= 80) {
      return Colors.greenAccent;
    }

    if (percentage >= 60) {
      return Colors.orangeAccent;
    }

    return Colors.redAccent;
  }

  String resultMessage(int percentage) {
    if (percentage >= 80) {
      return "Excellent Performance";
    }

    if (percentage >= 60) {
      return "Good Performance";
    }

    if (percentage >= 40) {
      return "Needs Improvement";
    }

    return "Keep Practicing";
  }

  // ============================================================
  // RESULT SCREEN
  // ============================================================

  Widget resultScreen() {
    final score = calculateScore();

    final percentage = calculatePercentage();

    final color = resultColor(percentage);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Test Result"),
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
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
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const SizedBox(height: 30),

                glassBox(
                  child: Column(
                    children: [
                      Icon(
                        percentage >= 60
                            ? Icons.emoji_events_outlined
                            : Icons.school_outlined,
                        color: color,
                        size: 60,
                      ),

                      const SizedBox(height: 18),

                      const Text(
                        "TEST COMPLETED",
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                          letterSpacing: 2,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        "$percentage%",
                        style: TextStyle(
                          color: color,
                          fontSize: 55,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      Text(
                        resultMessage(percentage),
                        style: TextStyle(
                          color: color,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      const SizedBox(height: 25),

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          resultStat("Correct", "$score", Colors.greenAccent),

                          resultStat(
                            "Wrong",
                            "${questions.length - score}",
                            Colors.redAccent,
                          ),

                          resultStat(
                            "Total",
                            "${questions.length}",
                            Colors.cyanAccent,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                glassBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Test Details",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 15),

                      detailRow("Category", widget.category),

                      detailRow("Difficulty", widget.difficulty),

                      detailRow("Questions", "${questions.length}"),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                glassBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Answer Review",
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 15),

                      ...List.generate(questions.length, (index) {
                        final question = questions[index];

                        final selected = selectedAnswers[index];

                        final correct = selected == question.correctAnswer;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color:
                                (correct
                                        ? Colors.greenAccent
                                        : Colors.redAccent)
                                    .withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color:
                                  (correct
                                          ? Colors.greenAccent
                                          : Colors.redAccent)
                                      .withValues(alpha: 0.20),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    correct ? Icons.check_circle : Icons.cancel,
                                    color: correct
                                        ? Colors.greenAccent
                                        : Colors.redAccent,
                                    size: 20,
                                  ),

                                  const SizedBox(width: 8),

                                  Text(
                                    "Question ${index + 1}",
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 10),

                              Text(
                                question.question,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),

                              const SizedBox(height: 8),

                              Text(
                                selected == null
                                    ? "Not answered"
                                    : "Your answer: ${question.options[selected]}",
                                style: TextStyle(
                                  color: selected == null
                                      ? Colors.orangeAccent
                                      : Colors.white60,
                                  fontSize: 12,
                                ),
                              ),

                              if (!correct) ...[
                                const SizedBox(height: 5),
                                Text(
                                  "Correct answer: ${question.options[question.correctAnswer]}",
                                  style: const TextStyle(
                                    color: Colors.greenAccent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],

                              const SizedBox(height: 8),

                              Text(
                                question.explanation,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 11,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.arrow_back),
                    label: const Text("Back"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0099FF),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // RESULT STAT
  // ============================================================

  Widget resultStat(String title, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 22,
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
  // DETAIL ROW
  // ============================================================

  Widget detailRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),

          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // QUESTION SCREEN
  // ============================================================

  Widget questionScreen() {
    final question = questions[currentIndex];

    final progress = (currentIndex + 1) / questions.length;

    final selected = selectedAnswers[currentIndex];

    return Scaffold(
      appBar: AppBar(
        title: Text("Question ${currentIndex + 1}/${questions.length}"),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 15),
            child: Center(
              child: Text(
                formatTime(secondsRemaining),
                style: TextStyle(
                  color: secondsRemaining <= 30
                      ? Colors.redAccent
                      : Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
        ],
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
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 25),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: Colors.white12,
                  borderRadius: BorderRadius.circular(10),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF00D4FF),
                  ),
                ),

                const SizedBox(height: 10),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.category,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),

                    Text(
                      "${selectedAnswers.where((e) => e != null).length}/${questions.length} answered",
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                glassBox(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF00D4FF,
                              ).withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              question.category,
                              style: const TextStyle(
                                color: Color(0xFF00D4FF),
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),

                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.purpleAccent.withValues(
                                alpha: 0.10,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              widget.difficulty,
                              style: const TextStyle(
                                color: Colors.purpleAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      Text(
                        question.question,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                ...List.generate(question.options.length, (index) {
                  final isSelected = selected == index;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          selectedAnswers[currentIndex] = index;
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF00D4FF).withValues(alpha: 0.13)
                              : Colors.white.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFF00D4FF)
                                : Colors.white.withValues(alpha: 0.12),
                            width: isSelected ? 1.5 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFF00D4FF)
                                    : Colors.white.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                String.fromCharCode(65 + index),
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.black
                                      : Colors.white70,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),

                            const SizedBox(width: 14),

                            Expanded(
                              child: Text(
                                question.options[index],
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white70,
                                  fontSize: 14,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ),

                            if (isSelected)
                              const Icon(
                                Icons.check_circle,
                                color: Color(0xFF00D4FF),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),

                const SizedBox(height: 10),

                Row(
                  children: [
                    if (currentIndex > 0)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            setState(() {
                              currentIndex--;
                            });
                          },
                          icon: const Icon(Icons.arrow_back),
                          label: const Text("Previous"),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),

                    if (currentIndex > 0) const SizedBox(width: 10),

                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          if (currentIndex < questions.length - 1) {
                            setState(() {
                              currentIndex++;
                            });
                          } else {
                            submitTest();
                          }
                        },
                        icon: Icon(
                          currentIndex == questions.length - 1
                              ? Icons.check
                              : Icons.arrow_forward,
                        ),
                        label: Text(
                          currentIndex == questions.length - 1
                              ? "Submit Test"
                              : "Next",
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0099FF),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 15),

                TextButton(
                  onPressed: submitTest,
                  child: const Text(
                    "Submit Test Now",
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // LOADING SCREEN
  // ============================================================

  Widget loadingScreen() {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 55,
                  height: 55,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 3,
                  ),
                ),

                const SizedBox(height: 25),

                const Text(
                  "Generating Your Test",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 12),

                Text(
                  "${widget.category} • ${widget.difficulty}",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),

                const SizedBox(height: 10),

                const Text(
                  "AI is creating fresh questions for you...",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 13),
                ),

                const SizedBox(height: 8),

                Text(
                  "Preparing ${widget.questionCount} questions — usually ready in 15–45 seconds.",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // ERROR SCREEN
  // ============================================================

  Widget errorScreen() {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Test Generation Error"),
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
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(25),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  color: Colors.redAccent,
                  size: 65,
                ),

                const SizedBox(height: 20),

                const Text(
                  "Unable to Generate Test",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 15),

                Text(
                  errorMessage ?? "Something went wrong.",
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),

                const SizedBox(height: 25),

                ElevatedButton.icon(
                  onPressed: generateTest,
                  icon: const Icon(Icons.refresh),
                  label: const Text("Generate New Test"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0099FF),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 25,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return loadingScreen();
    }

    if (errorMessage != null) {
      return errorScreen();
    }

    if (questions.isEmpty) {
      return errorScreen();
    }

    if (submitted) {
      return resultScreen();
    }

    return questionScreen();
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    timer?.cancel();

    super.dispose();
  }
}
