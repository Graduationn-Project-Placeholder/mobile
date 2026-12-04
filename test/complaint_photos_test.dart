import 'package:ecowatt/core/config/app_config.dart';
import 'package:ecowatt/core/utils/complaint_photos.dart';
import 'package:ecowatt/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = AppLocalizationsEn();
  group('complaint photo cap', () {
    test('the cap is 3', () {
      expect(ComplaintPhotos.max, 3);
      expect(AppConfig.maxComplaintPhotos, 3);
    });

    test('canAdd stops at the cap', () {
      expect(ComplaintPhotos.canAdd(0), isTrue);
      expect(ComplaintPhotos.canAdd(2), isTrue);
      expect(ComplaintPhotos.canAdd(3), isFalse);
      expect(ComplaintPhotos.canAdd(4), isFalse);
    });

    test('add keeps the first three of a four-photo selection', () {
      final kept = ComplaintPhotos.add(const [], const [
        'a.jpg',
        'b.jpg',
        'c.jpg',
        'd.jpg',
      ]);
      expect(kept, ['a.jpg', 'b.jpg', 'c.jpg']);
    });

    test('add counts photos already on the complaint', () {
      final kept = ComplaintPhotos.add(const ['a.jpg', 'b.jpg'], const ['c.jpg', 'd.jpg']);
      expect(kept, ['a.jpg', 'b.jpg', 'c.jpg']);
    });

    test('add on a full complaint changes nothing', () {
      final kept = ComplaintPhotos.add(
        const ['a.jpg', 'b.jpg', 'c.jpg'],
        const ['d.jpg'],
      );
      expect(kept, ['a.jpg', 'b.jpg', 'c.jpg']);
    });

    test('the limit message names the number', () {
      expect(
        ComplaintPhotos.limitMessage(l10n),
        'A complaint can hold up to 3 photos.',
      );
    });
  });
}
