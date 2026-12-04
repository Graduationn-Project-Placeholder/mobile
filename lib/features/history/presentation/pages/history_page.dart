import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

/// Energy history from hourly_summaries (the doc's rule: history reads the
/// rollup table, never raw readings).
class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(ecoWattRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Energy History')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: repo.fetchMyHomes(),
        builder: (context, homesSnap) {
          if (!homesSnap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final homes = homesSnap.data!;
          if (homes.isEmpty) {
            return const Center(child: Text('Add a home first.'));
          }
          final homeId = homes.first['id'] as String;
          return FutureBuilder<List<Map<String, dynamic>>>(
            future: repo.fetchHourlySummaries(homeId: homeId, days: _days),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rows = snap.data!;
              // Fold the hourly rows into one value per day.
              final byDay = <String, double>{};
              for (final r in rows) {
                final day = DateFormat('yyyy-MM-dd')
                    .format(DateTime.parse(r['hour_start'] as String).toLocal());
                byDay[day] = (byDay[day] ?? 0) + ((r['energy_kwh'] as num).toDouble());
              }
              final days = byDay.keys.toList()..sort();
              if (days.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'No history yet. Hourly summaries appear after the rollup job has run on live data.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              final maxY = byDay.values.fold<double>(0, (a, b) => a > b ? a : b) * 1.2 + 0.5;
              final total = byDay.values.fold<double>(0, (a, b) => a + b);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 7, label: Text('Week')),
                      ButtonSegment(value: 30, label: Text('Month')),
                      ButtonSegment(value: 90, label: Text('3 months')),
                    ],
                    selected: {_days},
                    onSelectionChanged: (s) => setState(() => _days = s.first),
                  ),
                  const SizedBox(height: 16),
                  Text('${total.toStringAsFixed(1)} kWh over the last $_days days',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 240,
                    child: BarChart(
                      BarChartData(
                        maxY: maxY,
                        gridData: const FlGridData(show: true),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: (days.length / 7).ceilToDouble().clamp(1, 30),
                              getTitlesWidget: (v, meta) {
                                final i = v.toInt();
                                if (i < 0 || i >= days.length) return const SizedBox.shrink();
                                return Text(DateFormat('d/M').format(DateTime.parse(days[i])),
                                    style: const TextStyle(fontSize: 9));
                              },
                            ),
                          ),
                        ),
                        barGroups: [
                          for (var i = 0; i < days.length; i++)
                            BarChartGroupData(x: i, barRods: [
                              BarChartRodData(toY: byDay[days[i]]!, color: AppColors.teal, width: 8),
                            ]),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
