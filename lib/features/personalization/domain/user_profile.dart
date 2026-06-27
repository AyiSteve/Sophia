/// Purpose: The user's onboarding answers — what they want Sophie to do and how.
/// Feeds the assistant's system prompt so Sophie is tailored to them.
/// Responsibilities: Hold + (de)serialize the profile.
/// Dependencies: none (pure Dart).
library;

class UserProfile {
  const UserProfile({
    required this.name,
    required this.role,
    required this.focus,
    required this.goals,
    required this.tone,
  });

  /// What Sophie should call the user.
  final String name;

  /// Who they are / context (role, situation).
  final String role;

  /// Guided focus areas the user picked (e.g. "Flag important emails").
  final List<String> focus;

  /// Free-text specifics the user added (optional).
  final String goals;

  /// Preferred communication style.
  final String tone;

  Map<String, dynamic> toJson() => {
        'name': name,
        'role': role,
        'focus': focus,
        'goals': goals,
        'tone': tone,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        name: (json['name'] ?? '').toString(),
        role: (json['role'] ?? '').toString(),
        focus: (json['focus'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
        goals: (json['goals'] ?? '').toString(),
        tone: (json['tone'] ?? '').toString(),
      );
}
