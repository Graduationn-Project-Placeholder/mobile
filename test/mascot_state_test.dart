import 'package:ecowatt/core/utils/mascot_state.dart';
import 'package:ecowatt/shared/models/telemetry_reading.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const averageWatts = 100.0;
  final now = DateTime(2026, 12, 4, 12);

  TelemetryReading reading(double watts, DateTime measuredAt) {
    return TelemetryReading(
      id: 'reading',
      deviceId: 'meter',
      measuredAt: measuredAt,
      powerWatts: watts,
      receivedAt: measuredAt,
    );
  }

  test('mascot state follows average-use thresholds and reading freshness', () {
    expect(
      mascotStateForReading(null, averageWatts, now: now),
      MascotState.dead,
    );
    expect(
      mascotStateForReading(
        reading(50, now.subtract(const Duration(minutes: 5))),
        averageWatts,
        now: now,
      ),
      MascotState.dead,
    );
    expect(
      mascotStateForReading(reading(84, now), averageWatts, now: now),
      MascotState.doingWell,
    );
    expect(
      mascotStateForReading(reading(100, now), averageWatts, now: now),
      MascotState.normal,
    );
    expect(
      mascotStateForReading(reading(121, now), averageWatts, now: now),
      MascotState.usingTooMuch,
    );
  });
}
