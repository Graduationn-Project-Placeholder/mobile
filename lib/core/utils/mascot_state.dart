import '../../shared/models/telemetry_reading.dart';

const double mascotNormalDeviation = 0.15;
const double mascotDoingWellThreshold = 0.85;
const double mascotUsingTooMuchThreshold = 1.20;
const Duration mascotReadingStaleAfter = Duration(minutes: 5);

enum MascotState { normal, doingWell, usingTooMuch, dead, reward }

MascotState mascotStateForReading(
  TelemetryReading? latestReading,
  double? sevenDayAverageWatts, {
  DateTime? now,
}) {
  final currentTime = now ?? DateTime.now();
  if (latestReading == null ||
      currentTime.difference(latestReading.measuredAt) >=
          mascotReadingStaleAfter) {
    return MascotState.dead;
  }

  final currentWatts = latestReading.powerWatts;
  if (currentWatts == null ||
      sevenDayAverageWatts == null ||
      sevenDayAverageWatts <= 0) {
    return MascotState.normal;
  }

  final ratio = currentWatts / sevenDayAverageWatts;
  if (ratio < mascotDoingWellThreshold) return MascotState.doingWell;
  if (ratio > mascotUsingTooMuchThreshold) return MascotState.usingTooMuch;

  final deviation =
      (currentWatts - sevenDayAverageWatts).abs() / sevenDayAverageWatts;
  if (deviation <= mascotNormalDeviation) return MascotState.normal;

  return MascotState.normal;
}
