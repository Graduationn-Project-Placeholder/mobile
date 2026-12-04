import '../../../telemetry/presentation/providers/repository_providers.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/widgets/sample_data_badge.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../shared/services/demo_data_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/models/telemetry_reading.dart';
import '../../../../shared/models/recommendation.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authStateProvider).valueOrNull;
    final userId = profile?.id ?? 'demo';
    final telemetrySource = DataSourceConfig.telemetry;
    final readings = telemetrySource == DataSource.sample
        ? DemoDataService.generateReadings(userId: userId)
        : <TelemetryReading>[];
    final recommendations = DataSourceConfig.recommendations == DataSource.sample
        ? DemoDataService.generateRecommendations(userId)
        : <Recommendation>[];

    final latest = readings.isNotEmpty ? readings.last : null;
    final isWide = MediaQuery.sizeOf(context).width >= 700;

    final _repo = ref.watch(ecoWattRepositoryProvider);
    final _complaintsRepo = ref.watch(complaintsRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          if (telemetrySource == DataSource.sample)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(child: SampleDataBadge()),
            ),
        ],
      ),
      body: readings.isEmpty
          ? EmptyState(
              icon: Icons.sensors_off,
              title: telemetrySource == DataSource.unavailable
                  ? 'Telemetry unavailable'
                  : 'No telemetry data',
              subtitle: telemetrySource == DataSource.sample
                  ? 'Sample generator returned no points.'
                  : 'Connect a device and enable live telemetry, or run with DEMO_MODE to view sample readings.',
            )
          : RefreshIndicator(
              onRefresh: () async {},
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello, ${profile?.fullName ?? 'Resident'}',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Last updated: ${latest != null ? DateFormat.yMMMd().add_Hm().format(latest.measuredAt) : '—'}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondaryLight,
                          ),
                    ),
                    const SizedBox(height: 20),
                    // KPI cards
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cross = constraints.maxWidth > 600 ? 4 : 2;
                        return GridView.count(
                          crossAxisCount: cross,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.4,
                          children: [
                            _KpiCard(
                              label: 'Current',
                              value: latest?.currentDisplay ?? '—',
                              subtitle: latest?.isCalculated == true
                                  ? 'Calculated'
                                  : 'Actual',
                              icon: Icons.electric_bolt,
                              color: AppColors.teal,
                            ),
                            _KpiCard(
                              label: 'Power',
                              value: latest?.powerDisplay ?? '—',
                              subtitle: latest?.isCalculated == true
                                  ? 'Est. (PF 0.9)'
                                  : 'Measured',
                              icon: Icons.power,
                              color: AppColors.navy,
                            ),
                            _KpiCard(
                              label: 'Voltage',
                              value: latest?.voltageVolts != null
                                  ? '${latest!.voltageVolts!.toStringAsFixed(0)} V'
                                  : '—',
                              subtitle: 'Assumed / measured',
                              icon: Icons.electrical_services,
                              color: AppColors.green,
                            ),
                            _KpiCard(
                              label: 'Device',
                              value: telemetrySource == DataSource.sample
                                  ? 'Simulated'
                                  : 'Online',
                              subtitle: telemetrySource == DataSource.sample
                                  ? 'Not a physical device'
                                  : 'Live feed',
                              icon: Icons.sensors,
                              color: telemetrySource == DataSource.sample
                                  ? AppColors.amber
                                  : AppColors.greenLight,
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Power trend (last 48 h)',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Values marked calculated use assumed voltage and power factor.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textMutedLight,
                          ),
                    ),
                    SampleDataCaption(source: telemetrySource),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 220,
                      child: _PowerChart(readings: readings),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Recommendations',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        TextButton(
                          onPressed: () {},
                          child: const Text('View all'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...recommendations.take(2).map(
                          (r) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: _RecommendationTile(recommendation: r),
                          ),
                        ),
                    if (isWide) const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondaryLight,
                      ),
                ),
              ],
            ),
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textMutedLight,
                    fontSize: 11,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PowerChart extends StatelessWidget {
  final List<TelemetryReading> readings;

  const _PowerChart({required this.readings});

  @override
  Widget build(BuildContext context) {
    final spots = <FlSpot>[];
    for (var i = 0; i < readings.length; i++) {
      final p = readings[i].powerWatts ?? 0;
      spots.add(FlSpot(i.toDouble(), p));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 16, 12),
        child: LineChart(
          LineChartData(
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              horizontalInterval: 500,
              getDrawingHorizontalLine: (v) => FlLine(
                color: AppColors.borderLight,
                strokeWidth: 1,
              ),
            ),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 42,
                  getTitlesWidget: (v, m) => Text(
                    '${v.toInt()}',
                    style: const TextStyle(fontSize: 10, color: AppColors.textMutedLight),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: (readings.length / 4).clamp(1, 24).toDouble(),
                  getTitlesWidget: (v, m) {
                    final i = v.toInt();
                    if (i < 0 || i >= readings.length) return const SizedBox();
                    return Text(
                      DateFormat.Hm().format(readings[i].measuredAt),
                      style: const TextStyle(fontSize: 10, color: AppColors.textMutedLight),
                    );
                  },
                ),
              ),
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            ),
            borderData: FlBorderData(show: false),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                color: AppColors.teal,
                barWidth: 2.5,
                isStrokeCapRound: true,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(
                  show: true,
                  color: AppColors.teal.withOpacity(0.12),
                ),
              ),
            ],
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipItems: (touched) {
                  return touched.map((t) {
                    final i = t.x.toInt();
                    final r = readings[i];
                    return LineTooltipItem(
                      '${r.powerDisplay}\n${DateFormat.MMMd().add_Hm().format(r.measuredAt)}',
                      const TextStyle(color: Colors.white, fontSize: 12),
                    );
                  }).toList();
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecommendationTile extends StatelessWidget {
  final Recommendation recommendation;

  const _RecommendationTile({required this.recommendation});

  Color _priorityColor() {
    switch (recommendation.priority) {
      case AppConstants.priorityHigh:
      case 'high':
        return AppColors.error;
      case 'medium':
        return AppColors.amber;
      default:
        return AppColors.teal;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 48,
              decoration: BoxDecoration(
                color: _priorityColor(),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recommendation.title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    recommendation.action,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
