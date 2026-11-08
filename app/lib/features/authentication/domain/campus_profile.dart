enum CampusAccountRole {
  student,
  staff,
  admin;

  static CampusAccountRole fromDatabase(String value) => switch (value) {
    'student' => CampusAccountRole.student,
    'staff' => CampusAccountRole.staff,
    'admin' => CampusAccountRole.admin,
    _ => throw FormatException('Unknown campus role: $value'),
  };
}

enum CampusPortal { student, staff }

class CampusProfile {
  const CampusProfile({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.isActive,
    this.avatarPath,
  });

  factory CampusProfile.fromJson(Map<String, dynamic> json) => CampusProfile(
    id: json['id'] as String,
    email: json['email'] as String,
    fullName: _usableName(
      json['full_name'] as String?,
      json['email'] as String,
    ),
    role: CampusAccountRole.fromDatabase(json['role'] as String),
    isActive: json['is_active'] as bool,
    avatarPath: json['avatar_path'] as String?,
  );

  final String id;
  final String email;
  final String fullName;
  final CampusAccountRole role;
  final bool isActive;
  final String? avatarPath;

  CampusProfile copyWith({String? fullName, String? avatarPath}) =>
      CampusProfile(
        id: id,
        email: email,
        fullName: fullName ?? this.fullName,
        role: role,
        isActive: isActive,
        avatarPath: avatarPath ?? this.avatarPath,
      );

  bool canUse(CampusPortal portal) => switch (portal) {
    CampusPortal.student => role == CampusAccountRole.student,
    CampusPortal.staff =>
      role == CampusAccountRole.staff || role == CampusAccountRole.admin,
  };
}

String _usableName(String? value, String email) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isNotEmpty) return trimmed;
  final local = email.split('@').first;
  return local.substring(0, local.length < 5 ? local.length : 5);
}

