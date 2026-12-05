import 'package:ecowatt/core/config/app_config.dart';
import 'package:ecowatt/core/constants/app_constants.dart';
import 'package:ecowatt/features/auth/data/repositories/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Demo admin login (no dart-defines in tests)', () {
    test('no demo admin credentials are built into the app', () {
      expect(AppConfig.demoAdminEmail, isEmpty);
      expect(AppConfig.demoAdminPassword, isEmpty);
      expect(AppConfig.hasDemoAdmin, isFalse);
    });

    test('without the defines, no demo login becomes an admin', () async {
      final repo = AuthRepository();
      final profile = await repo.signIn(
        email: 'admin@example.com',
        password: 'any-password-1',
      );
      expect(profile.role, AppConstants.roleUser);
      expect(profile.role, isNot(AppConstants.roleAdmin));
    });
  });
}
