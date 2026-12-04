import 'package:flutter_test/flutter_test.dart';
import 'package:ecowatt/l10n/app_localizations_en.dart';
import 'package:ecowatt/core/utils/validators.dart';

void main() {
  final l10n = AppLocalizationsEn();
  group('Validators.email', () {
    test('rejects empty', () {
      expect(Validators.email(null, l10n), isNotNull);
      expect(Validators.email('', l10n), isNotNull);
    });
    test('rejects invalid', () {
      expect(Validators.email('not-an-email', l10n), isNotNull);
    });
    test('accepts valid', () {
      expect(Validators.email('user@example.com', l10n), isNull);
    });
  });

  group('Validators.password', () {
    test('requires length and complexity', () {
      expect(Validators.password('short', l10n), isNotNull);
      expect(Validators.password('allletters', l10n), isNotNull);
      expect(Validators.password('12345678', l10n), isNotNull);
      expect(Validators.password('Valid12a', l10n), isNull);
    });
  });

  group('Validators.confirmPassword', () {
    test('must match', () {
      expect(Validators.confirmPassword('abc', 'xyz', l10n), isNotNull);
      expect(Validators.confirmPassword('same', 'same', l10n), isNull);
    });
  });
}
