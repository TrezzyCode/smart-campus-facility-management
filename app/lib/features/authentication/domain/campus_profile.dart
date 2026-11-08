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
  });

  factory CampusProfile.fromJson(Map<String, dynamic> json) => CampusProfile(
    id: json['id'] as String,
    email: json['email'] as String,
    fullName: json['full_name'] as String,
    role: CampusAccountRole.fromDatabase(json['role'] as String),
    isActive: json['is_active'] as bool,
  );

  final String id;
  final String email;
  final String fullName;
  final CampusAccountRole role;
  final bool isActive;

  bool canUse(CampusPortal portal) => switch (portal) {
    CampusPortal.student => role == CampusAccountRole.student,
    CampusPortal.staff =>
      role == CampusAccountRole.staff || role == CampusAccountRole.admin,
  };
}
