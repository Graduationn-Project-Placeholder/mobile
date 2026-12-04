import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../models/telemetry_reading.dart';
import '../models/recommendation.dart';
import '../models/alert.dart';
import '../models/complaint.dart';

/// Provides clearly labelled sample data for demonstration mode.
/// Never present this as live telemetry.
///
/// HARDENING: every reading sets dataQuality to `demo` and isCalculated
/// where power is derived from assumed voltage × current × PF.
class DemoDataService {
  DemoDataService._();
  static final _uuid = const Uuid();

  static List<TelemetryReading> generateReadings({
    required String userId,
    int hours = 48,
  }) {
    final now = DateTime.now();
    final readings = <TelemetryReading>[];
    final baseCurrent = 2.5;

    for (var i = hours; i >= 0; i--) {
      final t = now.subtract(Duration(hours: i));
      // Simulate daily pattern: higher evening, lower night
      final hourFactor = _hourFactor(t.hour);
      final noise = (i % 7) * 0.05 - 0.15;
      final current = (baseCurrent * hourFactor + noise).clamp(0.3, 12.0);
      const voltage = 230.0;
      // Power assumes PF ≈ 0.9 — clearly marked as calculated
      final power = current * voltage * 0.9;

      readings.add(TelemetryReading(
        id: _uuid.v4(),
        deviceId: AppConstants.demoDeviceId,
        userId: userId,
        measuredAt: t,
        currentAmps: double.parse(current.toStringAsFixed(2)),
        voltageVolts: voltage,
        powerWatts: double.parse(power.toStringAsFixed(1)),
        energyKwh: null,
        isCalculated: true,
        dataQuality: 'demo',
        status: 'ok',
        receivedAt: t,
      ));
    }
    return readings;
  }

  static double _hourFactor(int hour) {
    if (hour >= 18 && hour <= 22) return 2.2; // evening peak
    if (hour >= 7 && hour <= 9) return 1.6; // morning
    if (hour >= 0 && hour <= 5) return 0.4; // night
    return 1.0;
  }

  static List<Recommendation> generateRecommendations(String userId) {
    final now = DateTime.now();
    return [
      Recommendation(
        id: _uuid.v4(),
        userId: userId,
        title: 'Elevated evening consumption',
        reason:
            'Your monitored circuit showed higher consumption than its recent baseline during 18:00–22:00.',
        action:
            'Check whether unnecessary equipment was left running and switch it off if it is not needed.',
        priority: AppConstants.priorityHigh,
        createdAt: now.subtract(const Duration(hours: 2)),
        relatedMetric: 'power_watts',
        relatedValue: 1850,
        baselineComparison: '+42% vs 7-day evening average',
        ruleId: 'high_evening_baseline',
      ),
      Recommendation(
        id: _uuid.v4(),
        userId: userId,
        title: 'Overnight standby load detected',
        reason:
            'Sustained current draw was observed between 00:00 and 05:00 when occupancy is typically low.',
        action:
            'Identify devices that remain powered overnight (chargers, entertainment systems) and unplug or switch them off.',
        priority: AppConstants.priorityMedium,
        createdAt: now.subtract(const Duration(hours: 8)),
        relatedMetric: 'current_amps',
        relatedValue: 1.2,
        baselineComparison: 'Continuous ~1.2 A overnight',
        ruleId: 'overnight_standby',
      ),
      Recommendation(
        id: _uuid.v4(),
        userId: userId,
        title: 'Repeated morning peak',
        reason:
            'Consumption repeatedly peaks between 07:00 and 09:00 across recent days.',
        action:
            'Stagger high-power appliances (kettle, heater, iron) by a few minutes to reduce simultaneous load.',
        priority: AppConstants.priorityLow,
        createdAt: now.subtract(const Duration(days: 1)),
        relatedMetric: 'power_watts',
        relatedValue: 2100,
        baselineComparison: 'Peak cluster on 4 of last 5 mornings',
        ruleId: 'repeated_morning_peak',
      ),
    ];
  }

  static List<AppAlert> generateAlerts(String userId) {
    final now = DateTime.now();
    return [
      AppAlert(
        id: _uuid.v4(),
        userId: userId,
        type: AppConstants.alertHighConsumption,
        title: 'High consumption event',
        message: 'Power exceeded 2 kW for more than 15 minutes at 19:42.',
        createdAt: now.subtract(const Duration(hours: 1)),
        isRead: false,
      ),
      AppAlert(
        id: _uuid.v4(),
        userId: userId,
        type: AppConstants.alertNewRecommendation,
        title: 'New energy-saving tip',
        message: 'A recommendation about elevated evening consumption is available.',
        createdAt: now.subtract(const Duration(hours: 2)),
        isRead: false,
      ),
      AppAlert(
        id: _uuid.v4(),
        userId: userId,
        type: AppConstants.alertDeviceStatus,
        title: 'Device status',
        message: 'Demo device is reporting normally (simulation).',
        createdAt: now.subtract(const Duration(hours: 6)),
        isRead: true,
      ),
    ];
  }

  static List<Complaint> generateComplaints(String userId) {
    final now = DateTime.now();
    return [
      Complaint(
        id: _uuid.v4(),
        referenceNumber: 'EW-2026-00041',
        userId: userId,
        category: 'billing',
        title: 'Unexpected bill increase',
        description:
            'My latest statement shows a significant increase compared with the previous month without a clear explanation.',
        status: AppConstants.statusInProgress,
        createdAt: now.subtract(const Duration(days: 3)),
        updatedAt: now.subtract(const Duration(days: 1)),
        residentVisibleResponse:
            'We are reviewing your account and will respond within 3 working days.',
      ),
      Complaint(
        id: _uuid.v4(),
        referenceNumber: 'EW-2026-00028',
        userId: userId,
        category: 'meter_issue',
        title: 'Meter display intermittent',
        description: 'The outdoor meter display goes blank for several hours at a time.',
        status: AppConstants.statusFixed,
        createdAt: now.subtract(const Duration(days: 14)),
        updatedAt: now.subtract(const Duration(days: 5)),
        residentVisibleResponse:
            'A technician replaced the display module. Please confirm the issue is resolved.',
        resolutionNotes: 'Display module replaced on site.',
      ),
    ];
  }
}
