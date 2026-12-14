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
import '../services/web_recorder.dart';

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
  bool _ttsReady = false;
  int _speakGen = 0;

  FlutterSoundRecorder recorder = FlutterSoundRecorder();
  bool isRecording = false;
  bool isAnalyzing = false;
  int recordSeconds = 0;
  String liveTranscript = "";
  Timer? _recordTimer;
  String? audioPath;

  List<int> scores = [];
  int totalFillers = 0;

  String _formatTimer(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return "$mins:$secs";
  }

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      recorder.openRecorder();
    }
    initTTS();
    fetchQuestions();
  }

  Future<void> initTTS() async {
    try {
      await tts.setLanguage("en-US");
      await tts.setVolume(1.0);
      await tts.setPitch(0.88);
      await tts.setSpeechRate(kIsWeb ? 1.0 : 0.54);
      final voices = await tts.getVoices;
      if (voices is List) {
        Map<String, String>? chosen;
        const preferred = [
          "Microsoft Guy",
          "Microsoft Andrew",
          "Microsoft Brian",
          "Microsoft Ryan",
          "Microsoft Mark",
          "Microsoft David",
          "Google UK English Male",
          "Google US English",
          "Daniel",
          "Alex",
        ];
        for (final pref in preferred) {
          for (final v in voices) {
            if (v is Map && (v["name"]?.toString() ?? "").contains(pref)) {
              chosen = {
                "name": v["name"].toString(),
                "locale": (v["locale"] ?? "en-US").toString(),
              };
              break;
            }
          }
          if (chosen != null) break;
        }
        if (chosen != null) {
          await tts.setVoice(chosen);
        }
      }
    } catch (_) {
      // Safe fallback on widget tests or engines without custom voice selection
    } finally {
      _ttsReady = true;
    }
  }

  String _cleanQuestionText(String raw) {
    var text = raw.trim();
    text = text.replaceFirst(RegExp(r'^\d+[\.\)]\s*'), '');
    text = text.replaceFirst(
      RegExp(r'^Question\s+\d+\s*(?:\([^)]*\))?\s*:\s*', caseSensitive: false),
      '',
    );
    return text.trim();
  }

  Future<void> _speakQuestionAt(int index) async {
    final gen = ++_speakGen;
    try {
      await tts.stop();
    } catch (_) {}
    if (!speakEnabled || !mounted || index < 0 || index >= questions.length) {
      return;
    }
    if (!_ttsReady) {
      await initTTS();
    }
    // Allow browser Web Speech API cancel() to clear any active utterance queue.
    await Future.delayed(const Duration(milliseconds: 90));
    if (!mounted || !speakEnabled || gen != _speakGen || currentIndex != index) {
      return;
    }
    final cleanText = _cleanQuestionText(questions[index]);
    if (cleanText.isEmpty) return;
    try {
      await tts.setVolume(1.0);
      await tts.setPitch(0.88);
      await tts.setSpeechRate(kIsWeb ? 1.0 : 0.54);
      await tts.speak("Question ${index + 1}. $cleanText");
    } catch (_) {}
  }

  Future<void> _selectQuestion(int index) async {
    if (index < 0 || index >= questions.length) return;
    setState(() {
      currentIndex = index;
    });
    if (speakEnabled) {
      await _speakQuestionAt(index);
    } else {
      _speakGen++;
      try {
        await tts.stop();
      } catch (_) {}
    }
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

      final loadedQuestions = List<String>.from(
        data["questions"] ?? [],
      ).map(_cleanQuestionText).where((q) => q.isNotEmpty).toList();

      if (loadedQuestions.isEmpty) {
        throw Exception("No questions were generated. Try again.");
      }

      if (!mounted) return;

      setState(() {
        questions = loadedQuestions;
        currentIndex = 0;
        loading = false;
      });

      if (speakEnabled && loadedQuestions.isNotEmpty) {
        _speakQuestionAt(0);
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

  void _startRecordTimer() {
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !isRecording) return;
      setState(() {
        recordSeconds++;
        if (kIsWeb) {
          final latest = WebAudioRecorder.getLiveTranscript();
          if (latest.isNotEmpty) {
            liveTranscript = latest;
          }
        }
      });
    });
  }

  Future<void> startRecording() async {
    if (isAnalyzing) return;
    _speakGen++;
    try {
      await tts.stop();
    } catch (_) {}

    if (kIsWeb) {
      final err = await WebAudioRecorder.start();
      if (!mounted) return;
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err)),
        );
        return;
      }
      setState(() {
        isRecording = true;
        recordSeconds = 0;
        liveTranscript = "";
      });
      _startRecordTimer();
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
      recordSeconds = 0;
      liveTranscript = "";
    });
    _startRecordTimer();
  }

  Future<void> stopRecording() async {
    _recordTimer?.cancel();
    final elapsedSeconds = recordSeconds;

    if (kIsWeb) {
      if (!mounted) return;
      setState(() {
        isRecording = false;
        isAnalyzing = true;
      });
      final recorded = await WebAudioRecorder.stop();
      if (!mounted) return;
      if (!recorded.ok || recorded.bytes == null || recorded.bytes!.isEmpty) {
        setState(() {
          isAnalyzing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(recorded.error ?? "No audio captured.")),
        );
        return;
      }
      await _uploadAudioForAnalysis(
        filePart: http.MultipartFile.fromBytes(
          'file',
          recorded.bytes!,
          filename: 'answer.${recorded.ext}',
        ),
        transcript: recorded.transcript,
        durationSeconds: recorded.durationSeconds > 0
            ? recorded.durationSeconds
            : elapsedSeconds.toDouble(),
      );
      return;
    }

    await recorder.stopRecorder();

    if (!mounted) return;

    setState(() {
      isRecording = false;
      isAnalyzing = true;
    });

    if (audioPath != null) {
      await _uploadAudioForAnalysis(
        filePart: await http.MultipartFile.fromPath('file', audioPath!),
        durationSeconds: elapsedSeconds.toDouble(),
      );
    } else if (mounted) {
      setState(() {
        isAnalyzing = false;
      });
    }
  }

  Future<void> _openTypeAnswerDialog() async {
    if (isRecording || isAnalyzing) return;
    final ctrl = TextEditingController();
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Type Your Answer"),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: "Write your interview response here...",
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text("Analyze Answer"),
          ),
        ],
      ),
    );

    if (submitted == null || submitted.isEmpty || !mounted) return;
    setState(() {
      isAnalyzing = true;
    });
    final words = submitted.split(RegExp(r'\s+')).length;
    await _uploadAudioForAnalysis(
      filePart: http.MultipartFile.fromBytes(
        'file',
        utf8.encode('RIFFtext'),
        filename: 'typed.txt',
      ),
      transcript: submitted,
      durationSeconds: (words * 0.45).clamp(4.0, 60.0),
    );
  }

  Future<void> _uploadAudioForAnalysis({
    required http.MultipartFile filePart,
    String transcript = "",
    double durationSeconds = 0,
  }) async {
    try {
      var request = http.MultipartRequest(
        'POST',
        Uri.parse("${ApiConfig.baseUrl}/analyze-audio"),
      );

      final authHeaders = await AuthService.getAuthHeaders(jsonContent: false);
      request.headers.addAll(authHeaders);

      request.files.add(filePart);
      if (transcript.trim().isNotEmpty) {
        request.fields['transcript'] = transcript.trim();
      }
      if (durationSeconds > 0) {
        request.fields['duration_seconds'] = durationSeconds.toStringAsFixed(1);
      }
      if (questions.isNotEmpty && currentIndex < questions.length) {
        request.fields['question'] = questions[currentIndex];
      }

      var response = await request.send().timeout(const Duration(seconds: 60));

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
      final recognizedText = (data["transcript"]?.toString() ?? "").trim();

      scores.add(confidence);
      totalFillers += fillerWords;

      setState(() {
        isAnalyzing = false;
      });

      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text("AI Feedback"),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Confidence: $confidence/100   •   Fillers: $fillerWords",
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (recognizedText.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    "Your Answer:",
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(recognizedText),
                ],
                const SizedBox(height: 10),
                Text(data["ai_feedback"] ?? "No feedback available."),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("OK"),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        isAnalyzing = false;
      });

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
                  Row(
                    children: [
                      IconButton(
                        tooltip: "Speak Current Question",
                        icon: const Icon(Icons.volume_up, color: Colors.white),
                        onPressed: () {
                          if (!speakEnabled) {
                            setState(() => speakEnabled = true);
                          }
                          _speakQuestionAt(currentIndex);
                        },
                      ),
                      Switch(
                        value: speakEnabled,
                        onChanged: (val) async {
                          setState(() {
                            speakEnabled = val;
                          });

                          if (val) {
                            await _speakQuestionAt(currentIndex);
                          } else {
                            _speakGen++;
                            await tts.stop();
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),

              const SizedBox(height: 8),

              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: questions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final selected = idx == currentIndex;
                    return ChoiceChip(
                      label: Text("Q${idx + 1}"),
                      selected: selected,
                      selectedColor: Colors.indigoAccent,
                      backgroundColor: Colors.white.withValues(alpha: 0.12),
                      labelStyle: TextStyle(
                        color: Colors.white,
                        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (_) => _selectQuestion(idx),
                    );
                  },
                ),
              ),

              const SizedBox(height: 16),

              ClipRRect(
                borderRadius: BorderRadius.circular(20),

                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),

                  child: Container(
                    width: double.infinity,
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
                onTap: isAnalyzing
                    ? null
                    : () {
                        isRecording ? stopRecording() : startRecording();
                      },

                child: CircleAvatar(
                  radius: 45,

                  backgroundColor: isRecording
                      ? Colors.red
                      : (isAnalyzing ? Colors.indigo.shade300 : Colors.indigo),

                  child: isAnalyzing
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Icon(
                          isRecording ? Icons.stop : Icons.mic,
                          color: Colors.white,
                          size: 32,
                        ),
                ),
              ),

              const SizedBox(height: 14),

              if (isRecording) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.redAccent),
                  ),
                  child: Text(
                    "● Recording ${_formatTimer(recordSeconds)} — Tap Stop when finished",
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (liveTranscript.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      liveTranscript,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ),
                ],
              ] else if (isAnalyzing) ...[
                const Text(
                  "Analyzing your answer...",
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ] else ...[
                const Text(
                  "Tap the mic to record your answer",
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: _openTypeAnswerDialog,
                  child: const Text(
                    "Or type your answer",
                    style: TextStyle(color: Colors.lightBlueAccent, fontSize: 13),
                  ),
                ),
              ],

              const Spacer(),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (currentIndex > 0) ...[
                    OutlinedButton(
                      onPressed: () => _selectQuestion(currentIndex - 1),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white38),
                      ),
                      child: const Text("Previous"),
                    ),
                    const SizedBox(width: 14),
                  ],
                  ElevatedButton(
                    onPressed: () async {
                      if (currentIndex < questions.length - 1) {
                        await _selectQuestion(currentIndex + 1);
                      } else {
                        _speakGen++;
                        await tts.stop();
                        showReport();
                      }
                    },
                    child: Text(
                      currentIndex < questions.length - 1 ? "Next" : "Finish",
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    if (kIsWeb) {
      WebAudioRecorder.cancel();
    } else {
      recorder.closeRecorder();
    }
    tts.stop();
    super.dispose();
  }
}
