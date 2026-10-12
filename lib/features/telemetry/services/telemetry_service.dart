import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/secure_storage_service.dart';
import '../models/telemetry_models.dart';

/// Service for handling telemetry data operations with filtering capabilities
class TelemetryService {
  final String _baseUrl;

  TelemetryService({String? baseUrl})
      : _baseUrl = baseUrl ??
            (dotenv.env['API_BASE_URL'] ?? 'https://api.smartgov.eg/v1');

  /// Fetch telemetry data with filtering options
  Future<List<TelemetryData>> getTelemetryData({
    required DateTime startDate,
    required DateTime endDate,
    TelemetryAggregation aggregation = TelemetryAggregation.daily,
  }) async {
    try {
      final token = await SecureStorageService.getJwtToken();
      if (token == null) {
        throw Exception('User not authenticated');
      }

      final response = await http.get(
        Uri.parse('$_baseUrl/telemetry/data').replace(
          queryParameters: {
            'start_date': startDate.toIso8601String().split('T')[0],
            'end_date': endDate.toIso8601String().split('T')[0],
            'aggregation': aggregation.name,
          },
        ),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((json) => TelemetryData.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load telemetry data: ${response.statusCode}');
      }
    } catch (e) {
      // Return mock data for development/testing
      return _generateMockTelemetryData(startDate, endDate, aggregation);
    }
  }

  /// Fetch aggregated telemetry data
  Future<List<AggregatedTelemetryData>> getAggregatedTelemetryData({
    required DateTime startDate,
    required DateTime endDate,
    TelemetryAggregation aggregation = TelemetryAggregation.daily,
  }) async {
    try {
      final token = await SecureStorageService.getJwtToken();
      if (token == null) {
        throw Exception('User not authenticated');
      }

      final response = await http.get(
        Uri.parse('$_baseUrl/telemetry/aggregated').replace(
          queryParameters: {
            'start_date': startDate.toIso8601String().split('T')[0],
            'end_date': endDate.toIso8601String().split('T')[0],
            'aggregation': aggregation.name,
          },
        ),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((json) => AggregatedTelemetryData.fromJson(json))
            .toList();
      } else {
        throw Exception(
            'Failed to load aggregated telemetry data: ${response.statusCode}');
      }
    } catch (e) {
      // Return mock aggregated data for development/testing
      return _generateMockAggregatedTelemetryData(
          startDate, endDate, aggregation);
    }
  }

  /// Generate mock telemetry data for development
  List<TelemetryData> _generateMockTelemetryData(
      DateTime startDate, DateTime endDate, TelemetryAggregation aggregation) {
    final List<TelemetryData> data = [];
    DateTime current = startDate;
    final DateTime end = endDate;

    double baseValue = 10.0;
    final random = math.Random();

    while (current.isBefore(end) || current.isAtSameMomentAs(end)) {
      // Add some variance to the data
      double variance = (random.nextDouble() - 0.5) * 4; // -2 to +2
      double value = baseValue + variance;

      // Ensure value stays within reasonable bounds
      value = value.clamp(5.0, 25.0);

      data.add(TelemetryData(
        timestamp: current,
        value: value,
        metricName: 'energy_consumption',
        unit: 'kWh',
      ));

      // Increment based on aggregation level
      switch (aggregation) {
        case TelemetryAggregation.raw:
          current = current.add(const Duration(hours: 1));
          break;
        case TelemetryAggregation.hourly:
          current = current.add(const Duration(hours: 1));
          break;
        case TelemetryAggregation.daily:
          current = current.add(const Duration(days: 1));
          break;
        case TelemetryAggregation.weekly:
          current = current.add(const Duration(days: 7));
          break;
        case TelemetryAggregation.monthly:
          current = current.add(const Duration(days: 30));
          break;
      }

      // Slightly vary the base value for more realistic data
      baseValue += (random.nextDouble() - 0.5) * 0.5;
    }

    return data;
  }

  /// Generate mock aggregated telemetry data for development
  List<AggregatedTelemetryData> _generateMockAggregatedTelemetryData(
      DateTime startDate, DateTime endDate, TelemetryAggregation aggregation) {
    final List<AggregatedTelemetryData> data = [];
    DateTime periodStart = startDate;
    final DateTime periodEnd = endDate;

    while (periodStart.isBefore(periodEnd) ||
        periodStart.isAtSameMomentAs(periodEnd)) {
      DateTime periodEndCalc;
      switch (aggregation) {
        case TelemetryAggregation.raw:
          periodEndCalc = periodStart.add(const Duration(hours: 1));
          break;
        case TelemetryAggregation.hourly:
          periodEndCalc = periodStart.add(const Duration(hours: 1));
          break;
        case TelemetryAggregation.daily:
          periodEndCalc = periodStart.add(const Duration(days: 1));
          break;
        case TelemetryAggregation.weekly:
          periodEndCalc = periodStart.add(const Duration(days: 7));
          break;
        case TelemetryAggregation.monthly:
          periodEndCalc = periodStart.add(const Duration(days: 30));
          break;
      }

      // Don't go beyond the requested end date
      if (periodEndCalc.isAfter(periodEnd)) {
        periodEndCalc = periodEnd;
      }

      // Generate mock data for this period
      final List<TelemetryData> periodData =
          _generateMockTelemetryData(periodStart, periodEndCalc, aggregation);

      if (periodData.isNotEmpty) {
        final double sum =
            periodData.map((e) => e.value).reduce((a, b) => a + b);
        final double avg = sum / periodData.length;
        final double min =
            periodData.map((e) => e.value).reduce(math.min);
        final double max =
            periodData.map((e) => e.value).reduce(math.max);

        data.add(AggregatedTelemetryData(
          periodStart: periodStart,
          periodEnd: periodEndCalc,
          averageValue: avg,
          minValue: min,
          maxValue: max,
          totalValue: sum,
          dataPointCount: periodData.length,
        ));
      }

      // Move to next period
      periodStart = periodEndCalc.add(const Duration(seconds: 1));
    }

    return data;
  }
}

/// Riverpod provider for telemetry service
final telemetryServiceProvider = Provider<TelemetryService>((ref) {
  return TelemetryService();
});

/// Riverpod provider for telemetry data with filtering
class TelemetryFilterNotifier extends StateNotifier<TelemetryFilter> {
  TelemetryFilterNotifier()
      : super(TelemetryFilter(
          startDate: DateTime.now().subtract(const Duration(days: 30)),
          endDate: DateTime.now(),
          aggregation: TelemetryAggregation.daily,
        ));

  void updateDateRange(DateTime startDate, DateTime endDate) {
    state = state.copyWith(
      startDate: startDate,
      endDate: endDate,
    );
  }

  void updateAggregation(TelemetryAggregation aggregation) {
    state = state.copyWith(aggregation: aggregation);
  }

  void toggleShowPreviousPeriod() {
    state = state.copyWith(
      showPreviousPeriod: !state.showPreviousPeriod,
    );
  }

  void setFilter(TelemetryFilter filter) {
    state = filter;
  }
}

/// State notifier provider for telemetry filter
final telemetryFilterProvider =
    StateNotifierProvider<TelemetryFilterNotifier, TelemetryFilter>((ref) {
  return TelemetryFilterNotifier();
});