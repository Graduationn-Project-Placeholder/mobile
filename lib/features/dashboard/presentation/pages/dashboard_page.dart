import 'dart:async';

import '../../../telemetry/presentation/providers/repository_providers.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/widgets/sample_data_badge.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/mascot_state.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/profile_action.dart';
import '../../../../core/utils/localized_labels.dart';
import '../../../../shared/providers/mascot_style_provider.dart';
import 'package:ecowatt/widgets/mascot_view.dart' as ampy;
import '../../../../shared/services/demo_data_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/models/telemetry_reading.dart';
import '../../../../shared/models/recommendation.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  late List<TelemetryReading> _sampleWeekReadings;
  late Future<List<TelemetryReading>> _weekReadingsFuture;
  late final Timer _refreshTimer;

  @override
  void initState() {
    super.initState();
    if (DataSourceConfig.telemetry == DataSource.sample) {
      _sampleWeekReadings =
          DemoDataService.generateReadings(userId: 'demo', hours: 168);
      _weekReadingsFuture = Future.value(_sampleWeekReadings);
    } else {
      _sampleWeekReadings = const [];
      _weekReadingsFuture = _loadWeekReadings();
    }
    _refreshTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _refreshWeekReadings(),
    );
  }

  void _refreshWeekReadings() {
    if (!mounted) return;
    setState(() {
      if (DataSourceConfig.telemetry == DataSource.sample) {
        _sampleWeekReadings =
            DemoDataService.generateReadings(userId: 'demo', hours: 168);
        _weekReadingsFuture = Future.value(_sampleWeekReadings);
      } else {
        _weekReadingsFuture = _loadWeekReadings();
      }
    });
  }

  Future<List<TelemetryReading>> _loadWeekReadings() async {
    if (DataSourceConfig.telemetry != DataSource.live) return const [];
    final repository = ref.read(ecoWattRepositoryProvider);
    final homes = await repository.fetchMyHomes();
    if (homes.isEmpty) return const [];

    final readings = await repository.fetchHistoryReadings(
      homeId: homes.first['id'] as String,
      window: const Duration(days: 7),
    );
    readings.sort((a, b) => a.measuredAt.compareTo(b.measuredAt));
    return readings;
  }

  @override
  void dispose() {
    _refreshTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    final l10n = AppLocalizations.of(context)!;
    final profile = ref.watch(authStateProvider).valueOrNull;
    final userId = profile?.id ?? 'demo';
    final telemetrySource = DataSourceConfig.telemetry;
    final readings = telemetrySource == DataSource.sample
        ? DemoDataService.generateReadings(userId: userId)
        : <TelemetryReading>[];
    final recommendations =
        DataSourceConfig.recommendations == DataSource.sample
            ? DemoDataService.generateRecommendations(userId)
            : <Recommendation>[];

    final profileName = profile?.fullName;
    final latest = readings.isNotEmpty ? readings.last : null;
    final isWide = MediaQuery.sizeOf(context).width >= 700;

    final _repo = ref.watch(ecoWattRepositoryProvider);
    final _complaintsRepo = ref.watch(complaintsRepositoryProvider);
    final dashboardHeader = FutureBuilder<List<TelemetryReading>>(
      future: _weekReadingsFuture,
      initialData: _sampleWeekReadings,
      builder: (context, weekSnapshot) {
        final weekReadings = weekSnapshot.data ?? const <TelemetryReading>[];
        final powerValues = weekReadings
            .map((reading) => reading.powerWatts)
            .whereType<double>()
            .toList();
        final averageWatts = powerValues.isEmpty
            ? null
            : powerValues.reduce((a, b) => a + b) / powerValues.length;
        final latestWeekReading =
            weekReadings.isEmpty ? null : weekReadings.last;
        final mascotState =
            mascotStateForReading(latestWeekReading, averageWatts);
        final mascotViewState = switch (mascotState) {
          MascotState.normal => ampy.MascotState.normal,
          MascotState.doingWell => ampy.MascotState.saving,
          MascotState.usingTooMuch => ampy.MascotState.overuse,
          MascotState.dead => ampy.MascotState.dead,
          MascotState.reward => ampy.MascotState.reward,
        };
        final mascotSemanticLabel = switch (mascotState) {
          MascotState.normal => l10n.mascotStateNormal,
          MascotState.doingWell => l10n.mascotStateDoingWell,
          MascotState.usingTooMuch => l10n.mascotStateUsingTooMuch,
          MascotState.dead => l10n.mascotStateDead,
          MascotState.reward => l10n.mascotStateReward,
        };

        return Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 52),
              child: SizedBox(
                width: 180,
                child: ampy.MascotView(
                  state: mascotViewState,
                  style: ref.watch(mascotStyleProvider),
                  semanticLabel: mascotSemanticLabel,
                  interactive: true,
                  showBubble: true,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.welcomeUser(
                profileName == null
                    ? l10n.resident
                    : AppConfig.isDemoMode
                        ? l10n.localizedDemoName(profileName)
                        : profileName,
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.lastUpdatedAt(
                latestWeekReading != null
                    ? AppFormatters.date(
                        context,
                        latestWeekReading.measuredAt,
                        style: AppDateStyle.dateTime,
                      )
                    : '—',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondaryLight,
                  ),
            ),
            if (weekSnapshot.hasError)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l10n.localizedErrorMessage(weekSnapshot.error.toString()),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.error,
                      ),
                ),
              ),
          ],
        );
      },
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.dashboard),
        actions: [
          IconButton(
            tooltip: l10n.historyButton,
            onPressed: () => context.push('/history'),
            icon: const Icon(Icons.history),
          ),
          if (telemetrySource == DataSource.sample)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(child: SampleDataBadge()),
            ),
          const ProfileAction(),
        ],
      ),
      body: readings.isEmpty
          ? Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: dashboardHeader,
                ),
                Expanded(
                  child: EmptyState(
                    icon: Icons.sensors_off,
                    title: telemetrySource == DataSource.unavailable
                        ? l10n.telemetryUnavailable
                        : l10n.noTelemetryData,
                    subtitle: telemetrySource == DataSource.sample
                        ? l10n.sampleGeneratorEmpty
                        : l10n.connectDeviceForTelemetry,
                  ),
                ),
              ],
            )
          : RefreshIndicator(
              onRefresh: () async {},
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    dashboardHeader,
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
                              label: l10n.current,
                              value: latest?.currentDisplay ?? '—',
                              subtitle: latest?.isCalculated == true
                                  ? l10n.calculated
                                  : l10n.actual,
                              icon: Icons.electric_bolt,
                              color: AppColors.teal,
                            ),
                            _KpiCard(
                              label: l10n.power,
                              value: latest?.powerDisplay ?? '—',
                              subtitle: latest?.isCalculated == true
                                  ? l10n.estimatedPowerFactor
                                  : l10n.measured,
                              icon: Icons.power,
                              color: AppColors.teal,
                            ),
                            _KpiCard(
                              label: l10n.voltageLabel,
                              value: latest?.voltageVolts != null
                                  ? AppFormatters.numberWithUnit(
                                      latest!.voltageVolts!,
                                      AppConstants.unitVolts,
                                    )
                                  : '—',
                              subtitle: l10n.assumedOrMeasured,
                              icon: Icons.electrical_services,
                              color: AppColors.green,
                            ),
                            _KpiCard(
                              label: l10n.device,
                              value: telemetrySource == DataSource.sample
                                  ? l10n.simulated
                                  : l10n.online,
                              subtitle: telemetrySource == DataSource.sample
                                  ? l10n.notPhysicalDevice
                                  : l10n.liveFeed,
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
                      l10n.powerTrendLast48Hours,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.calculatedValuesNote,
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
                          l10n.recommendationsTitle,
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        TextButton(
                          onPressed: () {},
                          child: Text(l10n.viewAll),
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
                    style: const TextStyle(
                        fontSize: 10, color: AppColors.textMutedLight),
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
                      AppFormatters.date(
                        context,
                        readings[i].measuredAt,
                        style: AppDateStyle.time,
                      ),
                      style: const TextStyle(
                          fontSize: 10, color: AppColors.textMutedLight),
                    );
                  },
                ),
              ),
              topTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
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
                      '${r.powerDisplay}\n${AppFormatters.date(
                        context,
                        r.measuredAt,
                        style: AppDateStyle.monthDayTime,
                      )}',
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
        return AppColors.error;
      case 'medium':
        return AppColors.amber;
      default:
        return AppColors.teal;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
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
                    l10n.recommendationTitle(recommendation),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.recommendationAction(recommendation),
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
