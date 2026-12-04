import 'package:flutter_test/flutter_test.dart';
import 'package:ecowatt/features/recommendations/domain/recommendation_engine.dart';
import 'package:ecowatt/shared/models/telemetry_reading.dart';

void main() {
  test('engine returns empty for empty readings', () {
    final engine = RecommendationEngine();
    final result = engine.evaluate(userId: 'u1', readings: []);
    expect(result, isEmpty);
  });

  test('overnight rule fires on sustained night load', () {
    final now = DateTime(2026, 10, 12, 3, 0);
    final readings = List.generate(6, (i) {
      return TelemetryReading(
        id: 'r$i',
        deviceId: 'd1',
        measuredAt: now.subtract(Duration(hours: i)),
        currentAmps: 1.5,
        powerWatts: 300,
        isCalculated: true,
        receivedAt: now,
      );
    });
    final engine = RecommendationEngine(rules: [OvernightStandbyRule()]);
    final result = engine.evaluate(userId: 'u1', readings: readings);
    expect(result, isNotEmpty);
    expect(result.first.ruleId, 'overnight_standby');
  });
}
