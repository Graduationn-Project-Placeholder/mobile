import '../../../telemetry/presentation/providers/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../shared/models/alert.dart';
import '../../../../shared/services/demo_data_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class AlertsPage extends ConsumerStatefulWidget {
  const AlertsPage({super.key});

  @override
  ConsumerState<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends ConsumerState<AlertsPage> {
  late List<AppAlert> _alerts;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// In live mode the list comes from the notifications table. Before this it
  /// came back empty, so alerts never appeared once the app was on live data.
  Future<void> _load() async {
    final userId = ref.read(authStateProvider).valueOrNull?.id ?? 'demo';
    if (DataSourceConfig.alerts == DataSource.sample) {
      setState(() => _alerts = DemoDataService.generateAlerts(userId));
      return;
    }
    final rows = await ref.read(ecoWattRepositoryProvider).fetchAlerts();
    if (!mounted) return;
    setState(() => _alerts = rows);
  }

  List<AppAlert> get _filtered {
    if (_filter == 'unread') return _alerts.where((a) => !a.isRead).toList();
    return _alerts;
  }

  Future<void> _markRead(int index) async {
    final alert = _filtered[index];
    final realIndex = _alerts.indexWhere((a) => a.id == alert.id);
    if (realIndex < 0) return;
    setState(() {
      _alerts[realIndex] = _alerts[realIndex].copyWith(isRead: true);
    });
    if (DataSourceConfig.alerts == DataSource.live) {
      await ref.read(ecoWattRepositoryProvider).markNotificationRead(alert.id);
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case AppConstants.alertHighConsumption:
        return Icons.warning_amber_rounded;
      case AppConstants.alertNewRecommendation:
        return Icons.lightbulb_outline;
      case AppConstants.alertDeviceStatus:
        return Icons.sensors;
      case AppConstants.alertComplaintUpdate:
        return Icons.report_problem_outlined;
      default:
        return Icons.notifications_outlined;
    }
  }

  Color _colorFor(String type) {
    switch (type) {
      case AppConstants.alertHighConsumption:
        return AppColors.amber;
      case AppConstants.alertNewRecommendation:
        return AppColors.teal;
      case AppConstants.alertDeviceStatus:
        return AppColors.green;
      default:
        return AppColors.navy;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alerts'),
        actions: [
          PopupMenuButton<String>(
            initialValue: _filter,
            onSelected: (v) => setState(() => _filter = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'all', child: Text('All')),
              PopupMenuItem(value: 'unread', child: Text('Unread')),
            ],
            icon: const Icon(Icons.filter_list),
          ),
        ],
      ),
      body: _filtered.isEmpty
          ? const EmptyState(
              icon: Icons.notifications_none,
              title: 'No alerts',
              subtitle: 'High-consumption events, recommendations, and status updates will appear here.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final a = _filtered[index];
                return Card(
                  color: a.isRead
                      ? null
                      : AppColors.teal.withOpacity(0.04),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    leading: CircleAvatar(
                      backgroundColor: _colorFor(a.type).withOpacity(0.15),
                      child: Icon(_iconFor(a.type),
                          color: _colorFor(a.type), size: 22),
                    ),
                    title: Text(
                      a.title,
                      style: TextStyle(
                        fontWeight: a.isRead ? FontWeight.w500 : FontWeight.w700,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(a.message),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat.MMMd().add_Hm().format(a.createdAt),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.textMutedLight,
                              ),
                        ),
                      ],
                    ),
                    trailing: a.isRead
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.done, size: 20),
                            tooltip: 'Mark as read',
                            onPressed: () => _markRead(index),
                          ),
                    isThreeLine: true,
                  ),
                );
              },
            ),
    );
  }
}
