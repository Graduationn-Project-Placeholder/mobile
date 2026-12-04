import 'package:ecowatt/core/config/app_config.dart';
import 'package:ecowatt/core/config/data_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppConfig demo flags (no dart-defines in tests)', () {
    test('without credentials, demo mode is active', () {
      expect(AppConfig.hasSupabaseConfig, isFalse);
      expect(AppConfig.isDemoMode, isTrue);
      expect(AppConfig.isDemoModeForced, isFalse);
    });
  });

  group('DataSourceConfig', () {
    test('telemetry is sample without credentials', () {
      expect(DataSourceConfig.telemetry, DataSource.sample);
    });

    test('complaints and alerts are sample by default', () {
      expect(DataSourceConfig.complaints, DataSource.sample);
      expect(DataSourceConfig.alerts, DataSource.sample);
      expect(DataSourceConfig.recommendations, DataSource.sample);
    });

    test('anySampleDataInUse is true while flags are off', () {
      expect(DataSourceConfig.anySampleDataInUse, isTrue);
    });

    test('full demo when credentials missing', () {
      expect(DataSourceConfig.isFullDemo, isTrue);
      expect(DataSourceConfig.bannerMessage(), contains('Demonstration mode'));
    });

    test('short labels are distinct', () {
      expect(DataSourceConfig.shortLabel(DataSource.sample), 'SAMPLE');
      expect(DataSourceConfig.shortLabel(DataSource.live), 'LIVE');
      expect(DataSourceConfig.shortLabel(DataSource.unavailable), 'N/A');
    });

    test('explanations never claim sample is live', () {
      final text = DataSourceConfig.explanation(DataSource.sample).toLowerCase();
      expect(text.contains('sample') || text.contains('demonstration'), isTrue);
      expect(text.contains('from the configured backend'), isFalse);
      expect(RegExp(r'\bis live\b').hasMatch(text), isFalse);
    });
  });
}
