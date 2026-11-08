import 'package:flutter_test/flutter_test.dart';
import 'package:smart_campus_app/features/authentication/domain/campus_profile.dart';

void main() {
  group('CampusProfile portal access', () {
    CampusProfile profile(CampusAccountRole role) => CampusProfile(
      id: 'profile-id',
      email: 'demo@smartcampus.test',
      fullName: 'Demo User',
      role: role,
      isActive: true,
    );

    test('student can use only the student portal', () {
      final student = profile(CampusAccountRole.student);

      expect(student.canUse(CampusPortal.student), isTrue);
      expect(student.canUse(CampusPortal.staff), isFalse);
    });

    test('staff can use only the staff portal', () {
      final staff = profile(CampusAccountRole.staff);

      expect(staff.canUse(CampusPortal.student), isFalse);
      expect(staff.canUse(CampusPortal.staff), isTrue);
    });

    test('admin uses the staff portal', () {
      final admin = profile(CampusAccountRole.admin);

      expect(admin.canUse(CampusPortal.student), isFalse);
      expect(admin.canUse(CampusPortal.staff), isTrue);
    });
  });
}
