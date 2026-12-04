import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

class GoalsAndRewardsPage extends ConsumerStatefulWidget {
  const GoalsAndRewardsPage({super.key});

  @override
  ConsumerState<GoalsAndRewardsPage> createState() => _GoalsAndRewardsPageState();
}

class _GoalsAndRewardsPageState extends ConsumerState<GoalsAndRewardsPage> {
  double? _goalKwh;
  bool _savingGoal = false;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(ecoWattRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Goals & Rewards')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: repo.fetchMyHomes(),
        builder: (context, homesSnap) {
          if (!homesSnap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final homes = homesSnap.data!;
          final home = homes.isNotEmpty ? homes.first : null;
          final homeId = home?['id'] as String?;
          _goalKwh ??= ((home?['monthly_goal_kwh'] as num?) ?? 450).toDouble();
          return FutureBuilder<List<dynamic>>(
            future: Future.wait([
              homeId != null
                  ? repo.fetchGamificationSummary(homeId)
                  : Future.value(<String, dynamic>{}),
              homeId != null ? repo.fetchCycleBill(homeId) : Future.value(<String, dynamic>{}),
              repo.fetchRewardsSummary(),
            ]),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final gam = Map<String, dynamic>.from(snap.data![0] as Map);
              final bill = Map<String, dynamic>.from(snap.data![1] as Map);
              final rewards = Map<String, dynamic>.from(snap.data![2] as Map);
              final currentKwh = ((bill['total_kwh'] as num?) ?? 0).toDouble();
              final userPoints = (gam['user_points'] as num?) ?? 0;
              final streakDays = (gam['streak_days'] as num?) ?? 0;
              final multiplier = (gam['multiplier'] as num?) ?? 1.0;
              final badges = List<String>.from((rewards['badges'] as List?) ?? const []);
              final partnerRewards =
                  List<Map<String, dynamic>>.from((rewards['rewards'] as List?) ?? const []);
              final pct = (_goalKwh! <= 0) ? 0.0 : (currentKwh / _goalKwh!).clamp(0.0, 1.0);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Monthly Home Target',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          Text('${currentKwh.toStringAsFixed(1)} / ${_goalKwh!.round()} kWh used this cycle'),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                              value: pct,
                              minHeight: 10,
                              color: pct > 0.85 ? AppColors.amber : AppColors.green),
                          Slider(
                            min: 150,
                            max: 1500,
                            divisions: 27,
                            value: _goalKwh!,
                            label: '${_goalKwh!.round()} kWh',
                            onChanged: (v) => setState(() => _goalKwh = v),
                            onChangeEnd: homeId == null
                                ? null
                                : (v) async {
                                    setState(() => _savingGoal = true);
                                    try {
                                      await repo.updateHomeGoal(
                                          homeId: homeId,
                                          goalKwh: v,
                                          budgetEgp:
                                              ((home?['monthly_budget_egp'] as num?) ?? 0).toDouble());
                                    } finally {
                                      if (mounted) setState(() => _savingGoal = false);
                                    }
                                  },
                          ),
                          if (_savingGoal) const Text('Saving goal...'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                const Icon(Icons.stars, color: AppColors.amber, size: 32),
                                const SizedBox(height: 6),
                                Text('$userPoints pts',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.bold)),
                                Text('Level: ${rewards['level_name'] ?? 'Starter'}'),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                const Icon(Icons.local_fire_department,
                                    color: AppColors.teal, size: 32),
                                const SizedBox(height: 6),
                                Text('$streakDays days (${multiplier}x)',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.bold)),
                                const Text('Goal Streak (Max 2.0x)'),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('Badges',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Card(
                    child: badges.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('No badges yet. Calibrate an appliance to earn First Steps.'),
                          )
                        : Column(children: [
                            for (final b in badges)
                              ListTile(leading: const Icon(Icons.military_tech), title: Text(b)),
                          ]),
                  ),
                  const SizedBox(height: 16),
                  Text('Partner Rewards',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Card(
                    child: partnerRewards.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('Partner rewards are being set up.'),
                          )
                        : Column(children: [
                            for (final r in partnerRewards)
                              ListTile(
                                title: Text('${r['title'] ?? ''}'),
                                subtitle: Text('${r['description'] ?? ''}'),
                                trailing: Text('${r['points_cost'] ?? 0} pts'),
                              ),
                          ]),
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
