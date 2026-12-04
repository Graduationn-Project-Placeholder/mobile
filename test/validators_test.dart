import 'package:flutter_test/flutter_test.dart';
import 'package:ecowatt/core/utils/validators.dart';

void main() {
  group('Validators.email', () {
    test('rejects empty', () {
      expect(Validators.email(null), isNotNull);
      expect(Validators.email(''), isNotNull);
    });
    test('rejects invalid', () {
      expect(Validators.email('not-an-email'), isNotNull);
    });
    test('accepts valid', () {
      expect(Validators.email('user@example.com'), isNull);
    });
  });

  group('Validators.password', () {
    test('requires length and complexity', () {
      expect(Validators.password('short'), isNotNull);
      expect(Validators.password('allletters'), isNotNull);
      expect(Validators.password('12345678'), isNotNull);
      expect(Validators.password('Valid12a'), isNull);
    });
  });

  group('Validators.confirmPassword', () {
    test('must match', () {
      expect(Validators.confirmPassword('abc', 'xyz'), isNotNull);
      expect(Validators.confirmPassword('same', 'same'), isNull);
    });
  });
}
