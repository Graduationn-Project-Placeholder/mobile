import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/profile_action.dart';
import '../../../../core/utils/localized_labels.dart';
import '../../../../shared/models/recommendation.dart';
import '../../../../shared/services/demo_data_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

class RecommendationsPage extends ConsumerStatefulWidget {
  const RecommendationsPage({super.key});

  @override
  ConsumerState<RecommendationsPage> createState() =>
      _RecommendationsPageState();
}

class _RecommendationsPageState extends ConsumerState<RecommendationsPage> {
  late List<Recommendation> _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Tips are read from the tips table in live mode, so every tip that was
  /// shown to the person is on record and can be counted in the results.
  Future<void> _load() async {
    final userId = ref.read(authStateProvider).valueOrNull?.id ?? 'demo';
    if (DataSourceConfig.recommendations == DataSource.sample) {
      setState(() => _items = DemoDataService.generateRecommendations(userId));
      return;
    }
    final repo = ref.read(ecoWattRepositoryProvider);
    final homes = await repo.fetchMyHomes();
    if (homes.isEmpty) {
      if (mounted) setState(() => _items = []);
      return;
    }
    final homeId = homes.first['id'] as String;
    final tips = await repo.fetchTips(homeId);
    final mapped = tips.map((t) {
      final action = (t['suggested_action'] as String?) ?? '';
      final acted = t['acted_on'] == true;
      return Recommendation(
        id: t['id'] as String,
        userId: userId,
        title: (t['title'] as String?) ?? '',
        reason: action,
        action: action,
        priority: AppConstants.priorityMedium,
        createdAt: DateTime.parse(t['shown_at'] as String),
        relatedMetric: 'kwh',
        relatedValue: (t['expected_saving_kwh'] as num?)?.toDouble(),
        acknowledged: acted,
        completed: acted,
        ruleId: t['rule_id'] as String?,
      );
    }).toList();
    if (!mounted) return;
    setState(() => _items = mapped);
  }

  void _acknowledge(int index) {
    setState(() {
      _items[index] = _items[index].copyWith(
        acknowledged: true,
        acknowledgedAt: DateTime.now(),
      );
    });
  }

  Future<void> _complete(int index) async {
    final tipId = _items[index].id;
    setState(() {
      _items[index] = _items[index].copyWith(
        completed: true,
        completedAt: DateTime.now(),
        acknowledged: true,
        acknowledgedAt: _items[index].acknowledgedAt ?? DateTime.now(),
      );
    });
    if (DataSourceConfig.recommendations == DataSource.live) {
      await ref.read(ecoWattRepositoryProvider).markTipActedOn(tipId);
    }
  }

  Color _priorityColor(String p) {
    switch (p) {
      case AppConstants.priorityHigh:
        return AppColors.error;
      case AppConstants.priorityMedium:
        return AppColors.amber;
      default:
        return AppColors.teal;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profile = ref.watch(authStateProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tips),
        actions: const [ProfileAction()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.emoji_events_outlined),
                title: Text(l10n.goalsAndRewards),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/rewards'),
              ),
            ),
          ),
          Expanded(
            child: _items.isEmpty
                ? EmptyState(
                    icon: Icons.lightbulb_outline,
                    title: l10n.noRecommendations,
                    subtitle: l10n.noRecommendationsSubtitle,
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final r = _items[index];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: _priorityColor(r.priority)
                                          .withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      l10n.priorityLabel(r.priority),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: _priorityColor(r.priority),
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    AppFormatters.date(
                                      context,
                                      r.createdAt,
                                      style: AppDateStyle.monthDayTime,
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: AppColors.textMutedLight,
                                        ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                l10n.recommendationTitle(r),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                l10n.recommendationReason(r),
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.teal.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.tips_and_updates,
                                        size: 18, color: AppColors.teal),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        l10n.recommendationAction(r),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (r.baselineComparison != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  l10n.recommendationBaseline(r)!,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: AppColors.textSecondaryLight,
                                      ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  if (!r.acknowledged)
                                    OutlinedButton(
                                      onPressed: () => _acknowledge(index),
                                      child: Text(l10n.acknowledge),
                                    ),
                                  if (r.acknowledged && !r.completed) ...[
                                    const Icon(Icons.check_circle,
                                        size: 18, color: AppColors.green),
                                    const SizedBox(width: 4),
                                    Text(l10n.acknowledged,
                                        style:
                                            TextStyle(color: AppColors.green)),
                                  ],
                                  const Spacer(),
                                  if (!r.completed)
                                    ElevatedButton(
                                      onPressed: () => _complete(index),
                                      child: Text(l10n.complete),
                                    )
                                  else
                                    Chip(
                                      label: Text(l10n.completed),
                                      avatar: Icon(Icons.done, size: 16),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
