import 'package:equatable/equatable.dart';
import '../../core/constants/app_constants.dart';

/// Single telemetry sample from an IoT device.
///
/// Power and energy may be calculated or estimated; the [dataQuality]
/// and [isCalculated] flags make that distinction explicit.
class TelemetryReading extends Equatable {
  final String id;
  final String deviceId;
  final String? userId;
  final DateTime measuredAt;
  final double? currentAmps;
  final double? voltageVolts;
  final double? powerWatts;
  final double? energyKwh;
  final bool isCalculated;
  final String? dataQuality;
  final String? status;
  final DateTime receivedAt;

  const TelemetryReading({
    required this.id,
    required this.deviceId,
    this.userId,
    required this.measuredAt,
    this.currentAmps,
    this.voltageVolts,
    this.powerWatts,
    this.energyKwh,
    this.isCalculated = false,
    this.dataQuality,
    this.status,
    required this.receivedAt,
  });

  factory TelemetryReading.fromJson(Map<String, dynamic> json) {
    return TelemetryReading(
      id: json['id'] as String,
      deviceId: json['device_id'] as String,
      userId: json['user_id'] as String?,
      measuredAt: DateTime.parse(json['measured_at'] as String),
      currentAmps: (json['current_amps'] as num?)?.toDouble(),
      voltageVolts: (json['voltage_volts'] as num?)?.toDouble(),
      powerWatts: (json['power_watts'] as num?)?.toDouble(),
      energyKwh: (json['energy_kwh'] as num?)?.toDouble(),
      isCalculated: json['is_calculated'] as bool? ?? false,
      dataQuality: json['data_quality'] as String?,
      status: json['status'] as String?,
      receivedAt: DateTime.parse(
        json['received_at'] as String? ?? json['measured_at'] as String,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'device_id': deviceId,
        'user_id': userId,
        'measured_at': measuredAt.toIso8601String(),
        'current_amps': currentAmps,
        'voltage_volts': voltageVolts,
        'power_watts': powerWatts,
        'energy_kwh': energyKwh,
        'is_calculated': isCalculated,
        'data_quality': dataQuality,
        'status': status,
        'received_at': receivedAt.toIso8601String(),
      };

  String get currentDisplay {
    if (currentAmps == null) return '—';
    return '${currentAmps!.toStringAsFixed(2)} ${AppConstants.unitAmps}';
  }

  String get powerDisplay {
    if (powerWatts == null) return '—';
    if (powerWatts! >= 1000) {
      return '${(powerWatts! / 1000).toStringAsFixed(2)} ${AppConstants.unitKilowatts}';
    }
    return '${powerWatts!.toStringAsFixed(1)} ${AppConstants.unitWatts}';
  }

  @override
  List<Object?> get props => [
        id,
        deviceId,
        userId,
        measuredAt,
        currentAmps,
        voltageVolts,
        powerWatts,
        energyKwh,
        isCalculated,
        dataQuality,
        status,
        receivedAt,
      ];
}
