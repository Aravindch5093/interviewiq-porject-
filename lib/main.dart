import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/login_screen.dart';
import 'services/auth_service.dart';

void main() {
  runApp(const InterviewIQApp());
}

class InterviewIQApp extends StatefulWidget {
  const InterviewIQApp({super.key});

  @override
  State<InterviewIQApp> createState() => _InterviewIQAppState();
}

class _InterviewIQAppState extends State<InterviewIQApp> {
  bool isDark = true;

  @override
  void initState() {
    super.initState();
    AuthService.darkModeNotifier.addListener(_onNotifierChanged);
    loadTheme();
  }

  @override
  void dispose() {
    AuthService.darkModeNotifier.removeListener(_onNotifierChanged);
    super.dispose();
  }

  void _onNotifierChanged() {
    if (!mounted) return;
    setState(() {
      isDark = AuthService.darkModeNotifier.value;
    });
  }

  Future<void> loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool("darkMode") ?? true;
    AuthService.darkModeNotifier.value = saved;

    if (!mounted) return;

    setState(() {
      isDark = saved;
    });
  }

  void toggleTheme(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool("darkMode", value);
    AuthService.darkModeNotifier.value = value;

    if (!mounted) return;

    setState(() {
      isDark = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'InterviewIQ',
      debugShowCheckedModeBanner: false,

      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,

      theme: ThemeData(
        brightness: Brightness.light,
        primarySwatch: Colors.indigo,
      ),

      darkTheme: ThemeData.dark(),

      // IMPORTANT:
      // Always start with Login screen.
      // LoginScreen automatically loads saved credentials.
      home: LoginScreen(onThemeChange: toggleTheme),
    );
  }
}
