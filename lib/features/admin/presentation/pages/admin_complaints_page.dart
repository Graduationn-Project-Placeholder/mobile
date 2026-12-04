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

class AdminComplaintsPage extends ConsumerStatefulWidget {
  const AdminComplaintsPage({super.key});

  @override
  ConsumerState<AdminComplaintsPage> createState() => _AdminComplaintsPageState();
}

class _AdminComplaintsPageState extends ConsumerState<AdminComplaintsPage> {
  late List<Complaint> _complaints;
  String? _statusFilter;

  @override
  void initState() {
    super.initState();
    _complaints = DataSourceConfig.complaints == DataSource.sample
        ? DemoDataService.generateComplaints('demo-admin')
        : [];
  }

  List<Complaint> get _filtered {
    if (_statusFilter == null) return _complaints;
    return _complaints.where((c) => c.status == _statusFilter).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Complaint management'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          PopupMenuButton<String?>(
            onSelected: (v) => setState(() => _statusFilter = v),
            itemBuilder: (_) => [
              const PopupMenuItem(value: null, child: Text('All statuses')),
              ...AppConstants.complaintStatuses.map(
                (s) => PopupMenuItem(
                  value: s,
                  child: Text(s.replaceAll('_', ' ')),
                ),
              ),
            ],
            icon: const Icon(Icons.filter_list),
          ),
        ],
      ),
      body: _filtered.isEmpty
          ? const EmptyState(
              icon: Icons.inbox_outlined,
              title: 'No complaints',
              subtitle: 'Complaints submitted by residents will appear here.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final c = _filtered[index];
                return Card(
                  child: ExpansionTile(
                    title: Text(
                      c.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${c.referenceNumber} · ${c.category.replaceAll('_', ' ')} · ${DateFormat.yMMMd().format(c.createdAt)}',
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.description),
                            const SizedBox(height: 12),
                            Text(
                              'Status: ${c.status.replaceAll('_', ' ')}',
                              style: const TextStyle(fontWeight: FontWeight.w500),
                            ),
                            if (c.resolutionNotes != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Internal note (not visible to the resident): ${c.resolutionNotes}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.navy,
                                ),
                              ),
                            ],
                            if (c.residentVisibleResponse != null) ...[
                              const SizedBox(height: 8),
                              Text('Resident response: ${c.residentVisibleResponse}'),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final next in AppConstants
                                        .complaintTransitions[c.status] ??
                                    [])
                                  OutlinedButton(
                                    onPressed: () {
                                      setState(() {
                                        final i = _complaints
                                            .indexWhere((x) => x.id == c.id);
                                        if (i >= 0) {
                                          // In a real app, call repository with audit trail
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Status would change to $next (requires live backend).',
                                              ),
                                            ),
                                          );
                                        }
                                      });
                                    },
                                    child: Text('→ ${next.replaceAll('_', ' ')}'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
