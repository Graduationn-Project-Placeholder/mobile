import '../../../telemetry/presentation/providers/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/widgets/profile_action.dart';
import '../../../../shared/providers/mascot_style_provider.dart';
import 'package:ecowatt/widgets/mascot_view.dart' as ampy;
import '../../../../core/utils/localized_labels.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../shared/models/complaint.dart';
import '../../../../shared/services/demo_data_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class ComplaintsPage extends ConsumerStatefulWidget {
  const ComplaintsPage({super.key});

  @override
  ConsumerState<ComplaintsPage> createState() => _ComplaintsPageState();
}

class _ComplaintsPageState extends ConsumerState<ComplaintsPage> {
  late List<Complaint> _complaints;

  @override
  void initState() {
    super.initState();
    final userId = ref.read(authStateProvider).valueOrNull?.id ?? 'demo';
    _complaints = DataSourceConfig.complaints == DataSource.sample
        ? DemoDataService.generateComplaints(userId)
        : [];
  }

  Color _statusColor(String status) {
    switch (status) {
      case AppConstants.statusSubmitted:
        return AppColors.navy;
      case AppConstants.statusInProgress:
        return AppColors.teal;
      case AppConstants.statusFixed:
        return AppColors.green;
      case AppConstants.statusRejected:
        return AppColors.error;
      default:
        return AppColors.textMutedLight;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.complaints),
        actions: const [ProfileAction()],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/complaints/submit'),
        icon: const Icon(Icons.add),
        label: Text(l10n.submitShort),
        backgroundColor: AppColors.teal,
        foregroundColor: Colors.white,
      ),
      body: _complaints.isEmpty
          ? EmptyState(
              icon: Icons.report_problem_outlined,
              title: l10n.noComplaints,
              subtitle: l10n.noComplaintsYetSubtitle,
              illustration: SizedBox(
                width: 140,
                child: ampy.MascotView(
                  state: ampy.MascotState.normal,
                  style: ref.watch(mascotStyleProvider),
                ),
              ),
              action: ElevatedButton.icon(
                onPressed: () => context.push('/complaints/submit'),
                icon: const Icon(Icons.add),
                label: Text(l10n.submitComplaint),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
              itemCount: _complaints.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final c = _complaints[index];
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => context.push('/complaints/${c.id}'),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                c.referenceNumber,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.teal,
                                    ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color:
                                      _statusColor(c.status).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  l10n.complaintStatusLabel(c.status),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _statusColor(c.status),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            l10n.localizedComplaintTitle(c),
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.complaintCategoryLabel(c.category),
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.textSecondaryLight,
                                    ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            AppFormatters.date(
                              context,
                              c.createdAt,
                              style: AppDateStyle.date,
                            ),
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.textMutedLight,
                                    ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
