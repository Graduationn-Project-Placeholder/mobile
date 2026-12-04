import '../../../telemetry/presentation/providers/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/utils/localized_labels.dart';
import '../../../../core/widgets/sample_data_badge.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class AdminDashboardPage extends ConsumerWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final profile = ref.watch(authStateProvider).valueOrNull;
    final profileName = profile?.fullName;

    final _repo = ref.watch(ecoWattRepositoryProvider);
    final _complaintsRepo = ref.watch(complaintsRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.adminDashboard),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline),
            onPressed: () => context.go('/profile'),
            tooltip: l10n.profile,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            l10n.adminProfileWelcome(
              profileName == null
                  ? l10n.administrator
                  : AppConfig.isDemoMode
                      ? l10n.localizedDemoName(profileName)
                      : profileName,
            ),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              if (DataSourceConfig.adminMetrics == DataSource.sample) ...[
                const SampleDataBadge(),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  DataSourceConfig.adminMetrics == DataSource.sample
                      ? l10n.sampleStatisticsNote
                      : l10n.systemOverviewNote,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondaryLight,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final cross = constraints.maxWidth > 600 ? 4 : 2;
              return GridView.count(
                crossAxisCount: cross,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.3,
                children: [
                  _AdminMetric(
                      label: l10n.activeDevices,
                      value: '1',
                      icon: Icons.sensors),
                  _AdminMetric(
                      label: l10n.openComplaints,
                      value: '1',
                      icon: Icons.report_problem),
                  _AdminMetric(
                      label: l10n.recommendations,
                      value: '3',
                      icon: Icons.lightbulb),
                  _AdminMetric(
                      label: l10n.highConsumptionEvents,
                      value: '1',
                      icon: Icons.warning_amber),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            l10n.management,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading:
                      const Icon(Icons.report_problem, color: AppColors.teal),
                  title: Text(l10n.complaintManagement),
                  subtitle: Text(l10n.reviewAssignResolveComplaints),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/admin/complaints'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading:
                      const Icon(Icons.people_outline, color: AppColors.navy),
                  title: Text(l10n.users),
                  subtitle: Text(l10n.viewRegisteredProfilesDemo),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.userManagementLiveOnly),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.download_outlined,
                      color: AppColors.green),
                  title: Text(l10n.exportReports),
                  subtitle: Text(l10n.csvExportPermitted),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.csvExportLiveOnly),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _AdminMetric({
    required this.label,
    required this.value,
    required this.icon,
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
            Icon(icon, color: AppColors.teal, size: 22),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondaryLight,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
