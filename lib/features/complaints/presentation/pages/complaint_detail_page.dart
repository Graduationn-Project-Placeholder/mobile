import '../../../telemetry/presentation/providers/repository_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../shared/models/complaint.dart';
import '../../../../shared/services/demo_data_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class ComplaintDetailPage extends ConsumerWidget {
  final String complaintId;

  const ComplaintDetailPage({super.key, required this.complaintId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(authStateProvider).valueOrNull?.id ?? 'demo';
    final list = DataSourceConfig.complaints == DataSource.sample
        ? DemoDataService.generateComplaints(userId)
        : <Complaint>[];
    // In demo, match by any id since generated ids differ each run
    final complaint = list.isNotEmpty
        ? list.first.withoutInternalNotes()
        : null;

    if (complaint == null) {
      final _repo = ref.watch(ecoWattRepositoryProvider);
    final _complaintsRepo = ref.watch(complaintsRepositoryProvider);
    return Scaffold(
        appBar: AppBar(title: const Text('Complaint')),
        body: const EmptyState(
          icon: Icons.search_off,
          title: 'Complaint not found',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(complaint.referenceNumber),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _StatusChip(status: complaint.status),
                const Spacer(),
                Text(
                  DateFormat.yMMMd().add_Hm().format(complaint.createdAt),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              complaint.title,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Category: ${complaint.category.replaceAll('_', ' ')}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondaryLight,
                  ),
            ),
            const SizedBox(height: 20),
            Text(
              'Description',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 6),
            Text(complaint.description),
            if (complaint.residentVisibleResponse != null) ...[
              const SizedBox(height: 24),
              Text(
                'Response',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.teal.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.teal.withOpacity(0.25),
                  ),
                ),
                child: Text(complaint.residentVisibleResponse!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    Color color;
    switch (status) {
      case AppConstants.statusInProgress:
        color = AppColors.teal;
        break;
      case AppConstants.statusFixed:
        color = AppColors.green;
        break;
      case AppConstants.statusRejected:
        color = AppColors.error;
        break;
      default:
        color = AppColors.navy;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status.replaceAll('_', ' ').toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
