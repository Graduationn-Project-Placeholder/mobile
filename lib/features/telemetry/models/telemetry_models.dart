import 'package:flutter/foundation.dart';

/// Enum for telemetry data aggregation levels
enum TelemetryAggregation { raw, hourly, daily, weekly, monthly }

/// Model representing telemetry data point
@immutable
class TelemetryData {
  final DateTime timestamp;
  final double value;
  final String? metricName;
  final String? unit;

  const TelemetryData({
    required this.timestamp,
    required this.value,
    this.metricName,
    this.unit,
  });

  factory TelemetryData.fromJson(Map<String, dynamic> json) {
    return TelemetryData(
      timestamp: DateTime.parse(json['timestamp'] as String),
      value: (json['value'] as num).toDouble(),
      metricName: json['metric_name'] as String?,
      unit: json['unit'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'value': value,
        'metric_name': metricName,
        'unit': unit,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TelemetryData &&
          runtimeType == other.runtimeType &&
          timestamp == other.timestamp &&
          value == other.value &&
          metricName == other.metricName &&
          unit == other.unit;

  @override
  int get hashCode =>
      Object.hash(timestamp, value, metricName, unit);
}

/// Model representing aggregated telemetry data
@immutable
class AggregatedTelemetryData {
  final DateTime periodStart;
  final DateTime periodEnd;
  final double averageValue;
  final double minValue;
  final double maxValue;
  final double totalValue;
  final int dataPointCount;

  const AggregatedTelemetryData({
    required this.periodStart,
    required this.periodEnd,
    required this.averageValue,
    required this.minValue,
    required this.maxValue,
    required this.totalValue,
    required this.dataPointCount,
  });

  factory AggregatedTelemetryData.fromJson(Map<String, dynamic> json) {
    return AggregatedTelemetryData(
      periodStart: DateTime.parse(json['period_start'] as String),
      periodEnd: DateTime.parse(json['period_end'] as String),
      averageValue: (json['average_value'] as num).toDouble(),
      minValue: (json['min_value'] as num).toDouble(),
      maxValue: (json['max_value'] as num).toDouble(),
      totalValue: (json['total_value'] as num).toDouble(),
      dataPointCount: json['data_point_count'] as int,
    );
  }

  Map<String, dynamic> toJson() => {
        'period_start': periodStart.toIso8601String(),
        'period_end': periodEnd.toIso8601String(),
        'average_value': averageValue,
        'min_value': minValue,
        'max_value': maxValue,
        'total_value': totalValue,
        'data_point_count': dataPointCount,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AggregatedTelemetryData &&
          runtimeType == other.runtimeType &&
          periodStart == other.periodStart &&
          periodEnd == other.periodEnd &&
          averageValue == other.averageValue &&
          minValue == other.minValue &&
          maxValue == other.maxValue &&
          totalValue == other.totalValue &&
          dataPointCount == other.dataPointCount;

  @override
  int get hashCode =>
      Object.hash(
          periodStart,
          periodEnd,
          averageValue,
          minValue,
          maxValue,
          totalValue,
          dataPointCount);
}

/// Filter options for telemetry data queries
@immutable
class TelemetryFilter {
  final DateTime startDate;
  final DateTime endDate;
  final TelemetryAggregation aggregation;
  final bool showPreviousPeriod;

  const TelemetryFilter({
    required this.startDate,
    required this.endDate,
    this.aggregation = TelemetryAggregation.daily,
    this.showPreviousPeriod = false,
  });

  TelemetryFilter copyWith({
    DateTime? startDate,
    DateTime? endDate,
    TelemetryAggregation? aggregation,
    bool? showPreviousPeriod,
  }) {
    return TelemetryFilter(
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      aggregation: aggregation ?? this.aggregation,
      showPreviousPeriod: showPreviousPeriod ?? this.showPreviousPeriod,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TelemetryFilter &&
          runtimeType == other.runtimeType &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          aggregation == other.aggregation &&
          showPreviousPeriod == other.showPreviousPeriod;

  @override
  int get hashCode =>
      Object.hash(startDate, endDate, aggregation, showPreviousPeriod);
}