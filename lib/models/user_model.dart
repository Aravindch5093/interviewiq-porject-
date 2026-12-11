class UserModel {
  final String name;
  final String email;
  final String careerGoal;
  final String interviewLevel;
  final int practiceStreak;
  final String accessToken;

  const UserModel({
    required this.name,
    required this.email,
    this.careerGoal = "Not set",
    this.interviewLevel = "Not set",
    this.practiceStreak = 0,
    this.accessToken = "",
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      name: json["name"]?.toString() ?? "User",
      email: json["email"]?.toString() ?? "",
      careerGoal: json["career_goal"]?.toString() ?? "Not set",
      interviewLevel: json["interview_level"]?.toString() ?? "Not set",
      practiceStreak: (json["practice_streak"] as num?)?.toInt() ?? 0,
      accessToken: json["access_token"]?.toString() ?? "",
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "name": name,
      "email": email,
      "career_goal": careerGoal,
      "interview_level": interviewLevel,
      "practice_streak": practiceStreak,
      "access_token": accessToken,
    };
  }
}
