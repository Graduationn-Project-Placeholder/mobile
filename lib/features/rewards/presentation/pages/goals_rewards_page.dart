import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/localized_labels.dart';
import '../../../../shared/providers/mascot_style_provider.dart';
import 'package:ecowatt/widgets/mascot_view.dart' as ampy;
import '../../../telemetry/presentation/providers/repository_providers.dart';

class GoalsAndRewardsPage extends ConsumerStatefulWidget {
  const GoalsAndRewardsPage({super.key});

  @override
  ConsumerState<GoalsAndRewardsPage> createState() =>
      _GoalsAndRewardsPageState();
}

class _GoalsAndRewardsPageState extends ConsumerState<GoalsAndRewardsPage> {
  double? _goalKwh;
  bool _savingGoal = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final repo = ref.watch(ecoWattRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.goalsAndRewards)),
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
              homeId != null
                  ? repo.fetchCycleBill(homeId)
                  : Future.value(<String, dynamic>{}),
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
              final badges =
                  List<String>.from((rewards['badges'] as List?) ?? const []);
              final partnerRewards = List<Map<String, dynamic>>.from(
                  (rewards['rewards'] as List?) ?? const []);
              final pct = (_goalKwh! <= 0)
                  ? 0.0
                  : (currentKwh / _goalKwh!).clamp(0.0, 1.0);
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              SizedBox(
                                width: 76,
                                child: ampy.MascotView(
                                  state: homeId != null &&
                                          _goalKwh! > 0 &&
                                          currentKwh <= _goalKwh!
                                      ? ampy.MascotState.reward
                                      : ampy.MascotState.normal,
                                  style: ref.watch(mascotStyleProvider),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  l10n.monthlyHomeTarget,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(l10n.energyUsedThisCycle(
                            AppFormatters.numberWithUnit(
                              currentKwh,
                              AppConstants.unitKwh,
                              fractionDigits: 1,
                            ),
                            AppFormatters.numberWithUnit(
                              _goalKwh!.round(),
                              AppConstants.unitKwh,
                            ),
                          )),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                              value: pct,
                              minHeight: 10,
                              color: pct > 0.85
                                  ? AppColors.amber
                                  : AppColors.green),
                          Slider(
                            min: 150,
                            max: 1500,
                            divisions: 27,
                            value: _goalKwh!,
                            label: AppFormatters.numberWithUnit(
                              _goalKwh!.round(),
                              AppConstants.unitKwh,
                            ),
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
                                              ((home?['monthly_budget_egp']
                                                          as num?) ??
                                                      0)
                                                  .toDouble());
                                    } finally {
                                      if (mounted)
                                        setState(() => _savingGoal = false);
                                    }
                                  },
                          ),
                          if (_savingGoal) Text(l10n.savingGoal),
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
                                const Icon(Icons.stars,
                                    color: AppColors.amber, size: 32),
                                const SizedBox(height: 6),
                                Text(l10n.points(userPoints),
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold)),
                                Text(l10n.level(l10n.rewardLevelLabel(
                                  '${rewards['level_name'] ?? l10n.starterLevel}',
                                ))),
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
                                Text(
                                    '${l10n.streakDays(streakDays)} (${multiplier}x)',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold)),
                                Text(l10n.goalStreak),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.badges,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Card(
                    child: badges.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(l10n.noBadgesFirstSteps),
                          )
                        : Column(children: [
                            for (final b in badges)
                              ListTile(
                                leading: const Icon(Icons.military_tech),
                                title: Text(l10n.rewardBadgeLabel(b)),
                              ),
                          ]),
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.partnerRewards,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Card(
                    child: partnerRewards.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(l10n.partnerRewardsSetup),
                          )
                        : Column(children: [
                            for (final r in partnerRewards)
                              ListTile(
                                title: Text('${r['title'] ?? ''}'),
                                subtitle: Text('${r['description'] ?? ''}'),
                                trailing: Text(
                                  l10n.points(r['points_cost'] ?? 0),
                                ),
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
