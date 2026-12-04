import 'package:uuid/uuid.dart';
import '../../../core/constants/app_constants.dart';
import '../../../shared/models/recommendation.dart';
import '../../../shared/models/telemetry_reading.dart';

/// Explainable, rule-based recommendation engine.
/// Designed so additional rules or a future AI service can be plugged in
/// without rewriting the UI.
class RecommendationEngine {
  final List<RecommendationRule> rules;

  RecommendationEngine({List<RecommendationRule>? rules})
      : rules = rules ?? defaultRules;

  static final List<RecommendationRule> defaultRules = [
    HighEveningBaselineRule(),
    OvernightStandbyRule(),
    RepeatedMorningPeakRule(),
  ];

  List<Recommendation> evaluate({
    required String userId,
    required List<TelemetryReading> readings,
  }) {
    if (readings.isEmpty) return [];
    final results = <Recommendation>[];
    for (final rule in rules) {
      final rec = rule.evaluate(userId: userId, readings: readings);
      if (rec != null) results.add(rec);
    }
    return results;
  }
}

abstract class RecommendationRule {
  String get id;
  Recommendation? evaluate({
    required String userId,
    required List<TelemetryReading> readings,
  });
}

/// Consumption unusually high vs recent evening baseline.
class HighEveningBaselineRule implements RecommendationRule {
  @override
  String get id => 'high_evening_baseline';

  @override
  Recommendation? evaluate({
    required String userId,
    required List<TelemetryReading> readings,
  }) {
    final evenings = readings.where((r) {
      final h = r.measuredAt.hour;
      return h >= 18 && h <= 22 && r.powerWatts != null;
    }).toList();
    if (evenings.length < 4) return null;

    final powers = evenings.map((r) => r.powerWatts!).toList()..sort();
    final median = powers[powers.length ~/ 2];
    final latest = evenings.last.powerWatts!;
    if (latest <= median * 1.3) return null;

    final pct = ((latest - median) / median * 100).round();
    return Recommendation(
      id: const Uuid().v4(),
      userId: userId,
      title: 'Elevated evening consumption',
      reason:
          'Your monitored circuit showed higher consumption than its recent baseline during the evening.',
      action:
          'Check whether unnecessary equipment was left running and switch it off if it is not needed.',
      priority: pct > 50 ? AppConstants.priorityHigh : AppConstants.priorityMedium,
      createdAt: DateTime.now(),
      relatedMetric: 'power_watts',
      relatedValue: latest,
      baselineComparison: '+$pct% vs recent evening median',
      ruleId: id,
    );
  }
}

/// Sustained load during typical inactive hours.
class OvernightStandbyRule implements RecommendationRule {
  @override
  String get id => 'overnight_standby';

  @override
  Recommendation? evaluate({
    required String userId,
    required List<TelemetryReading> readings,
  }) {
    final night = readings.where((r) {
      final h = r.measuredAt.hour;
      return h >= 0 && h <= 5 && r.currentAmps != null;
    }).toList();
    if (night.length < 3) return null;

    final avg =
        night.map((r) => r.currentAmps!).reduce((a, b) => a + b) / night.length;
    if (avg < 0.8) return null;

    return Recommendation(
      id: const Uuid().v4(),
      userId: userId,
      title: 'Overnight standby load detected',
      reason:
          'Sustained current draw was observed between 00:00 and 05:00 when the area would normally be expected to be inactive.',
      action:
          'Identify devices that remain powered overnight and unplug or switch them off when not needed.',
      priority: AppConstants.priorityMedium,
      createdAt: DateTime.now(),
      relatedMetric: 'current_amps',
      relatedValue: double.parse(avg.toStringAsFixed(2)),
      baselineComparison: 'Average ~${avg.toStringAsFixed(1)} A overnight',
      ruleId: id,
    );
  }
}

/// Repeated peaks in the same morning window.
class RepeatedMorningPeakRule implements RecommendationRule {
  @override
  String get id => 'repeated_morning_peak';

  @override
  Recommendation? evaluate({
    required String userId,
    required List<TelemetryReading> readings,
  }) {
    final mornings = readings.where((r) {
      final h = r.measuredAt.hour;
      return h >= 7 && h <= 9 && r.powerWatts != null;
    }).toList();
    if (mornings.length < 5) return null;

    final days = <DateTime>{};
    for (final r in mornings) {
      final d = DateTime(r.measuredAt.year, r.measuredAt.month, r.measuredAt.day);
      if (r.powerWatts! > 1500) days.add(d);
    }
    if (days.length < 3) return null;

    final maxP = mornings.map((r) => r.powerWatts!).reduce((a, b) => a > b ? a : b);
    return Recommendation(
      id: const Uuid().v4(),
      userId: userId,
      title: 'Repeated morning peak',
      reason:
          'Consumption repeatedly peaks between 07:00 and 09:00 across recent days.',
      action:
          'Stagger high-power appliances by a few minutes to reduce simultaneous load.',
      priority: AppConstants.priorityLow,
      createdAt: DateTime.now(),
      relatedMetric: 'power_watts',
      relatedValue: maxP,
      baselineComparison: 'Peak cluster on ${days.length} recent mornings',
      ruleId: id,
    );
  }
}
