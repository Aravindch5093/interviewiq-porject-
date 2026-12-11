import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interviewiq/config/api_config.dart';
import 'package:interviewiq/main.dart';
import 'package:interviewiq/models/user_model.dart';
import 'package:interviewiq/widgets/custom_button.dart';
import 'package:interviewiq/widgets/glass_card.dart';

void main() {
  test('UserModel serializes and deserializes with defaults', () {
    final user = UserModel.fromJson({
      "name": "Alice",
      "email": "alice@example.com",
      "career_goal": "Backend Engineer",
      "interview_level": "Intermediate",
      "practice_streak": 4,
      "access_token": "tok123",
    });

    expect(user.name, "Alice");
    expect(user.email, "alice@example.com");
    expect(user.careerGoal, "Backend Engineer");
    expect(user.interviewLevel, "Intermediate");
    expect(user.practiceStreak, 4);
    expect(user.accessToken, "tok123");

    final fallback = UserModel.fromJson({});
    expect(fallback.name, "User");
    expect(fallback.careerGoal, "Not set");
    expect(fallback.practiceStreak, 0);
  });

  test('ApiConfig.baseUrl returns a valid HTTP URL', () {
    expect(ApiConfig.baseUrl.startsWith("http"), isTrue);
  });

  testWidgets('InterviewIQApp renders LoginScreen on launch', (tester) async {
    await tester.pumpWidget(const InterviewIQApp());
    await tester.pump();

    expect(find.text('InterviewIQ'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.text("Don't have an account? Sign Up"), findsOneWidget);
  });

  testWidgets('GlassCard and CustomButton render child and label', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlassCard(
            child: CustomButton(
              label: 'Continue',
              onPressed: () {
                tapped = true;
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('Continue'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    expect(tapped, isTrue);
  });
}
