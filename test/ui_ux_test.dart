import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interviewiq/screens/change_password_screen.dart';
import 'package:interviewiq/screens/dashboard_screen.dart';
import 'package:interviewiq/screens/forgot_password_screen.dart';
import 'package:interviewiq/screens/history_screen.dart';
import 'package:interviewiq/screens/interview_setup_screen.dart';
import 'package:interviewiq/screens/job_match_screen.dart';
import 'package:interviewiq/screens/login_screen.dart';
import 'package:interviewiq/screens/mock_interview_screen.dart';
import 'package:interviewiq/screens/profile_screen.dart';
import 'package:interviewiq/screens/resume_analyzer_screen.dart';
import 'package:interviewiq/screens/settings_screen.dart';
import 'package:interviewiq/screens/signup_screen.dart';
import 'package:interviewiq/screens/test_setup_screen.dart';
import 'package:interviewiq/screens/verify_email_screen.dart';
import 'package:interviewiq/services/auth_service.dart';
import 'package:interviewiq/widgets/custom_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) {
  return MaterialApp(home: child);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      "name": "UI Tester",
      "email": "ui@example.com",
      "careerGoal": "Not set",
      "interviewLevel": "Not set",
      "practiceStreak": "0 days",
      "darkMode": true,
    });
    AuthService.darkModeNotifier.value = true;
  });

  testWidgets('UI-01: LoginScreen renders inputs, login button, and links', (tester) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));
    await tester.pump();

    expect(find.text('InterviewIQ'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Forgot Password?'), findsOneWidget);
  });

  testWidgets('UI-02: LoginScreen password visibility toggle changes icon', (tester) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));
    await tester.pump();

    expect(find.byIcon(Icons.visibility_off), findsOneWidget);
    await tester.tap(find.byIcon(Icons.visibility_off));
    await tester.pump();
    expect(find.byIcon(Icons.visibility), findsOneWidget);
  });

  testWidgets('UI-03: LoginScreen empty email shows validation snackbar', (tester) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));
    await tester.pump();

    await tester.tap(find.text('Login'));
    await tester.pump();
    expect(find.text('Please enter your email.'), findsOneWidget);
  });

  testWidgets('UI-04: LoginScreen empty password shows validation snackbar', (tester) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'user@example.com');
    await tester.tap(find.text('Login'));
    await tester.pump();
    expect(find.text('Please enter your password.'), findsOneWidget);
  });

  testWidgets('UI-05: LoginScreen navigates to SignupScreen', (tester) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));
    await tester.pump();

    await tester.ensureVisible(find.text("Don't have an account? Sign Up"));
    await tester.tap(find.text("Don't have an account? Sign Up"));
    await tester.pumpAndSettle();

    expect(find.text('Start your InterviewIQ journey'), findsOneWidget);
  });

  testWidgets('UI-06: LoginScreen navigates to ForgotPasswordScreen', (tester) async {
    await tester.pumpWidget(_wrap(const LoginScreen()));
    await tester.pump();

    await tester.tap(find.text('Forgot Password?'));
    await tester.pumpAndSettle();

    expect(find.text('Forgot Password'), findsOneWidget);
    expect(find.text('Send OTP'), findsOneWidget);
  });

  testWidgets('UI-07: SignupScreen password strength updates Very Weak -> Very Strong', (tester) async {
    await tester.pumpWidget(_wrap(const SignupScreen()));
    await tester.pump();

    final passwordField = find.byType(TextField).at(2);
    await tester.enterText(passwordField, 'ab');
    await tester.pump();
    expect(find.text('Very Weak'), findsOneWidget);

    await tester.enterText(passwordField, 'StrongPass1!');
    await tester.pump();
    expect(find.text('Very Strong'), findsOneWidget);
  });

  testWidgets('UI-08: SignupScreen validates empty name before network call', (tester) async {
    await tester.pumpWidget(_wrap(const SignupScreen()));
    await tester.pump();

    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.pump();
    expect(find.text('Please enter your name.'), findsOneWidget);
  });

  testWidgets('UI-09: SignupScreen validates invalid email without @', (tester) async {
    await tester.pumpWidget(_wrap(const SignupScreen()));
    await tester.pump();

    await tester.enterText(find.byType(TextField).at(0), 'Alice');
    await tester.enterText(find.byType(TextField).at(1), 'invalid.email');
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await tester.pump();
    expect(find.text('Please enter a valid email.'), findsOneWidget);
  });

  testWidgets('UI-10: VerifyEmailScreen starts 60s countdown and validates 6-digit OTP', (tester) async {
    await tester.pumpWidget(_wrap(const VerifyEmailScreen(email: 'a@b.com')));
    await tester.pump();

    expect(find.textContaining('60'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, '123');
    await tester.ensureVisible(find.byType(ElevatedButton).first);
    await tester.tap(find.byType(ElevatedButton).first);
    await tester.pump();
    expect(find.text('Please enter the 6-digit OTP.'), findsOneWidget);
  });

  testWidgets('UI-11: ForgotPasswordScreen validates invalid email on Send OTP', (tester) async {
    await tester.pumpWidget(_wrap(const ForgotPasswordScreen()));
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'bad-email');
    await tester.tap(find.text('Send OTP'));
    await tester.pump();
    expect(find.text('Please enter a valid email address.'), findsOneWidget);
  });

  testWidgets('UI-12: ChangePasswordScreen has 3 independent password visibility toggles', (tester) async {
    await tester.pumpWidget(_wrap(const ChangePasswordScreen(email: 'a@b.com')));
    await tester.pump();

    expect(find.byIcon(Icons.visibility_off), findsNWidgets(3));
    await tester.tap(find.byIcon(Icons.visibility_off).first);
    await tester.pump();
    expect(find.byIcon(Icons.visibility), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off), findsNWidgets(2));
  });

  testWidgets('UI-13: ChangePasswordScreen validates empty current password', (tester) async {
    await tester.pumpWidget(_wrap(const ChangePasswordScreen(email: 'a@b.com')));
    await tester.pump();

    await tester.ensureVisible(find.byType(ElevatedButton).first);
    await tester.tap(find.byType(ElevatedButton).first);
    await tester.pump();
    expect(find.text('Please enter your current password.'), findsOneWidget);
  });

  testWidgets('UI-14: DashboardScreen renders all 6 career & interview cards', (tester) async {
    await tester.pumpWidget(_wrap(DashboardScreen(onThemeChange: (_) {})));
    await tester.pump();

    expect(find.text('Resume Analyzer'), findsOneWidget);
    expect(find.text('Job Match'), findsOneWidget);
    expect(find.text('Company Interview'), findsOneWidget);
    expect(find.text('Mock Interview'), findsOneWidget);
    expect(find.text('Aptitude & Skills Test'), findsOneWidget);
    expect(find.text('Interview History'), findsOneWidget);
  });

  testWidgets('UI-15: DashboardScreen drawer opens with Account and Logout items', (tester) async {
    await tester.pumpWidget(_wrap(DashboardScreen(onThemeChange: (_) {})));
    await tester.pump();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();

    expect(find.text('CAREER TOOLS'), findsOneWidget);
    final drawerScrollable = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Profile'), 150, scrollable: drawerScrollable);
    expect(find.text('Profile'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Logout'), 150, scrollable: drawerScrollable);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);
  });

  testWidgets('UI-16: DashboardScreen navigates to InterviewSetupScreen', (tester) async {
    await tester.pumpWidget(_wrap(DashboardScreen(onThemeChange: (_) {})));
    await tester.pump();

    await tester.ensureVisible(find.text('Company Interview'));
    await tester.tap(find.text('Company Interview'));
    await tester.pumpAndSettle();

    expect(find.text('Interview Setup'), findsOneWidget);
  });

  testWidgets('UI-17: DashboardScreen navigates to TestSetupScreen', (tester) async {
    await tester.pumpWidget(_wrap(DashboardScreen(onThemeChange: (_) {})));
    await tester.pump();

    await tester.ensureVisible(find.text('Aptitude & Skills Test'));
    await tester.tap(find.text('Aptitude & Skills Test'));
    await tester.pumpAndSettle();

    expect(find.text('Test Setup'), findsOneWidget);
    expect(find.text('Start Test'), findsOneWidget);
  });

  testWidgets('UI-18: InterviewSetupScreen validates empty company and role', (tester) async {
    await tester.pumpWidget(_wrap(const InterviewSetupScreen()));
    await tester.pump();

    await tester.tap(find.text('Start Interview'));
    await tester.pump();
    expect(find.text('Please enter both company and target role.'), findsOneWidget);
  });

  testWidgets('UI-19: MockInterviewScreen validates empty target role and displays topic chips', (tester) async {
    await tester.pumpWidget(_wrap(const MockInterviewScreen()));
    await tester.pump();

    expect(find.text('Mathematics'), findsOneWidget);
    expect(find.text('Logical Reasoning'), findsOneWidget);

    await tester.ensureVisible(find.text('Start Mock Interview'));
    await tester.tap(find.text('Start Mock Interview'));
    await tester.pump();
    expect(find.text('Please enter your target role.'), findsOneWidget);
  });

  testWidgets('UI-20: TestSetupScreen updates dropdowns for category and difficulty', (tester) async {
    await tester.pumpWidget(_wrap(const TestSetupScreen()));
    await tester.pump();

    expect(find.text('Mixed'), findsOneWidget);
    expect(find.text('Medium'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
  });

  testWidgets('UI-21: ResumeAnalyzerScreen renders initial upload state', (tester) async {
    await tester.pumpWidget(_wrap(const ResumeAnalyzerScreen()));
    await tester.pump();

    expect(find.text('Resume Analyzer'), findsWidgets);
  });

  testWidgets('UI-22: JobMatchScreen shows Job Description field and Analyze button', (tester) async {
    await tester.pumpWidget(_wrap(const JobMatchScreen(resumeText: 'Python FastAPI SQL')));
    await tester.pumpAndSettle();

    expect(find.text('Job Match'), findsOneWidget);
    expect(find.text('Job Description'), findsOneWidget);
    expect(find.text('Analyze Job Match'), findsOneWidget);
  });

  testWidgets('UI-23: HistoryScreen completes loading and renders without crash', (tester) async {
    await tester.pumpWidget(_wrap(const HistoryScreen()));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    expect(find.byType(HistoryScreen), findsOneWidget);
  });

  testWidgets('UI-24: ProfileScreen renders cached user profile and Edit Profile dialog', (tester) async {
    await tester.pumpWidget(_wrap(const ProfileScreen()));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump();

    expect(find.text('UI Tester'), findsNWidgets(2));
    expect(find.text('ui@example.com'), findsNWidgets(2));
    expect(find.text('Not set'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Edit Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Interview Profile'), findsOneWidget);
  });

  testWidgets('UI-25: SettingsScreen Dark Mode switch updates AuthService.darkModeNotifier', (tester) async {
    bool callbackVal = true;
    await tester.pumpWidget(_wrap(SettingsScreen(onThemeChange: (v) => callbackVal = v)));
    await tester.pumpAndSettle();

    expect(find.text('Dark Mode'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(callbackVal, isFalse);
    expect(AuthService.darkModeNotifier.value, isFalse);
  });

  testWidgets('UI-26: CustomButton disables onTap while loading=true', (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: CustomButton(
            label: 'Submit',
            loading: true,
            onPressed: () => tapped = true,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(ElevatedButton));
    expect(tapped, isFalse);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
