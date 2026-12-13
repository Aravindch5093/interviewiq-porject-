import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:async';
import '../config/api_config.dart';
import '../services/auth_service.dart';

class QuestionScreen extends StatefulWidget {
  final String company;
  final String role;
  final String type;
  final int count;

  const QuestionScreen({
    super.key,
    required this.company,
    required this.role,
    required this.type,
    required this.count,
  });

  @override
  State<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends State<QuestionScreen> {
  int currentIndex = 0;
  List<String> questions = [];
  bool loading = true;
  String? errorMessage;

  FlutterTts tts = FlutterTts();
  bool speakEnabled = true;

  FlutterSoundRecorder recorder = FlutterSoundRecorder();
  bool isRecording = false;
  String? audioPath;

  List<int> scores = [];
  int totalFillers = 0;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      recorder.openRecorder();
    }
    fetchQuestions();
    initTTS();
  }

  Future<void> initTTS() async {
    await tts.setLanguage("en-US");
    await tts.setPitch(1.0);
    await tts.setSpeechRate(0.45);
  }

  Future<void> fetchQuestions() async {
    try {
      final headers = await AuthService.getAuthHeaders();
      final response = await http
          .post(
            Uri.parse("${ApiConfig.baseUrl}/generate"),
            headers: headers,
            body: jsonEncode({
              "company": widget.company,
              "role": widget.role,
              "type": widget.type,
              "count": widget.count,
            }),
          )
          .timeout(const Duration(seconds: 120));

      if (response.statusCode != 200) {
        throw Exception(
          "Server error ${response.statusCode}: ${response.body}",
        );
      }

      final data = jsonDecode(response.body);

      final loadedQuestions = List<String>.from(data["questions"] ?? []);

      if (loadedQuestions.isEmpty) {
        throw Exception("No questions were generated. Try again.");
      }

      if (!mounted) return;

      setState(() {
        questions = loadedQuestions;
        loading = false;
      });

      if (speakEnabled && loadedQuestions.isNotEmpty) {
        tts.speak("Question 1. ${loadedQuestions[0]}");
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        errorMessage = e.toString();
        loading = false;
      });
    }
  }

  Future<bool> requestMicrophonePermission() async {
    final status = await Permission.microphone.request();

    return status.isGranted;
  }

  Future<void> startRecording() async {
    if (kIsWeb) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Voice recording analysis runs natively on Android/Mobile. Use Next to continue or run on Android Emulator.',
          ),
        ),
      );
      return;
    }

    final granted = await requestMicrophonePermission();

    if (!granted) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Microphone permission is required to record your answer.',
          ),
        ),
      );

      return;
    }

    final dir = await getTemporaryDirectory();

    audioPath = "${dir.path}/audio.aac";

    await recorder.startRecorder(toFile: audioPath);

    if (!mounted) return;

    setState(() {
      isRecording = true;
    });
  }

  Future<void> stopRecording() async {
    await recorder.stopRecorder();

    if (!mounted) return;

    setState(() {
      isRecording = false;
    });

    await sendAudio();
  }

  Future<void> sendAudio() async {
    if (audioPath == null) return;

    try {
      var request = http.MultipartRequest(
        'POST',
        Uri.parse("${ApiConfig.baseUrl}/analyze-audio"),
      );

      final authHeaders = await AuthService.getAuthHeaders(jsonContent: false);
      request.headers.addAll(authHeaders);

      request.files.add(await http.MultipartFile.fromPath('file', audioPath!));

      var response = await request.send();

      var res = await response.stream.bytesToString();

      if (response.statusCode != 200) {
        throw Exception("Audio analysis failed: ${response.statusCode}");
      }

      final data = jsonDecode(res);

      if (data["error"] != null) {
        throw Exception(data["error"]);
      }

      if (!mounted) return;

      final confidence = (data["confidence_score"] as num?)?.toInt() ?? 0;

      final fillerWords = (data["filler_words"] as num?)?.toInt() ?? 0;

      scores.add(confidence);

      totalFillers += fillerWords;

      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text("AI Feedback"),
          content: SingleChildScrollView(
            child: Text(data["ai_feedback"] ?? "No feedback available."),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Audio analysis failed: $e")));
    }
  }

  // ============================================================
  // SAVE INTERVIEW HISTORY
  // ============================================================

  Future<void> showReport() async {
    double avgScore = scores.isEmpty
        ? 0
        : scores.reduce((a, b) => a + b) / scores.length;

    int hireability = avgScore > 80
        ? 90
        : avgScore > 60
        ? 75
        : 50;

    try {
      final prefs = await SharedPreferences.getInstance();

      final userEmail = prefs.getString("email");

      if (userEmail == null || userEmail.trim().isEmpty) {
        debugPrint("Cannot save interview history: user email not found.");
      } else {
        final headers = await AuthService.getAuthHeaders();
        final response = await http.post(
          Uri.parse("${ApiConfig.baseUrl}/save-history"),
          headers: headers,
          body: jsonEncode({
            "user_email": userEmail.trim().toLowerCase(),
            "company": widget.company,
            "role": widget.role,
            "confidence": avgScore.toInt(),
            "fillers": totalFillers,
            "hireability": hireability,
            "date": DateTime.now().toString(),
          }),
        );

        if (response.statusCode != 200) {
          debugPrint(
            "Failed to save interview history: "
            "${response.statusCode} ${response.body}",
          );
        }
      }
    } catch (e) {
      debugPrint("Failed to save interview history: $e");
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Final Report"),
        content: Text("Avg Score: ${avgScore.toStringAsFixed(1)}"),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
            ),
          ),
          child: const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(color: Colors.white),

                SizedBox(height: 20),

                Text(
                  "Generating questions with AI...",
                  style: TextStyle(color: Colors.white, fontSize: 18),
                ),

                SizedBox(height: 10),

                Text(
                  "This may take up to one minute",
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (errorMessage != null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Question Generation Error")),

        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
            ),
          ),

          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: 64,
                    color: Colors.redAccent,
                  ),

                  const SizedBox(height: 20),

                  Text(
                    errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),

                  const SizedBox(height: 24),

                  ElevatedButton(
                    onPressed: () {
                      setState(() {
                        loading = true;
                        errorMessage = null;
                      });

                      fetchQuestions();
                    },
                    child: const Text("Try Again"),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    String _ = questions[currentIndex];

    return Scaffold(
      appBar: AppBar(
        title: Text("Q ${currentIndex + 1}/${questions.length}"),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),

      extendBodyBehindAppBar: true,

      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
          ),
        ),

        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 100, 16, 16),

          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    "🔊 Read Question",
                    style: TextStyle(color: Colors.white),
                  ),

                  Switch(
                    value: speakEnabled,
                    onChanged: (val) {
                      setState(() {
                        speakEnabled = val;
                      });

                      if (val) {
                        tts.speak(questions[currentIndex]);
                      } else {
                        tts.stop();
                      }
                    },
                  ),
                ],
              ),

              const SizedBox(height: 20),

              ClipRRect(
                borderRadius: BorderRadius.circular(20),

                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),

                  child: Container(
                    padding: const EdgeInsets.all(20),

                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),

                      borderRadius: BorderRadius.circular(20),

                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                      ),
                    ),

                    child: Text(
                      questions[currentIndex],
                      style: const TextStyle(color: Colors.white, fontSize: 18),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 30),

              GestureDetector(
                onTap: () {
                  isRecording ? stopRecording() : startRecording();
                },

                child: CircleAvatar(
                  radius: 45,

                  backgroundColor: isRecording ? Colors.red : Colors.indigo,

                  child: Icon(
                    isRecording ? Icons.stop : Icons.mic,

                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),

              const Spacer(),

              ElevatedButton(
                onPressed: () {
                  if (currentIndex < questions.length - 1) {
                    setState(() {
                      currentIndex++;
                    });

                    if (speakEnabled) {
                      tts.stop();

                      tts.speak(
                        "Question ${currentIndex + 1}. "
                        "${questions[currentIndex]}",
                      );
                    }
                  } else {
                    if (speakEnabled) {
                      tts.stop();
                    }

                    showReport();
                  }
                },

                child: const Text("Next"),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (!kIsWeb) {
      recorder.closeRecorder();
    }
    tts.stop();
    super.dispose();
  }
}
