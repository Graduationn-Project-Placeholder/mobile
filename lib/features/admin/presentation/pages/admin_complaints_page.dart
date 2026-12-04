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
import '../../../../core/utils/localized_labels.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../shared/models/complaint.dart';
import '../../../../shared/services/demo_data_service.dart';

class AdminComplaintsPage extends ConsumerStatefulWidget {
  const AdminComplaintsPage({super.key});

  @override
  ConsumerState<AdminComplaintsPage> createState() =>
      _AdminComplaintsPageState();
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
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.complaintManagement),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          PopupMenuButton<String?>(
            onSelected: (v) => setState(() => _statusFilter = v),
            itemBuilder: (_) => [
              PopupMenuItem(value: null, child: Text(l10n.allStatuses)),
              ...AppConstants.complaintStatuses.map(
                (s) => PopupMenuItem(
                  value: s,
                  child: Text(l10n.complaintStatusLabel(s)),
                ),
              ),
            ],
            icon: const Icon(Icons.filter_list),
          ),
        ],
      ),
      body: _filtered.isEmpty
          ? EmptyState(
              icon: Icons.inbox_outlined,
              title: l10n.adminNoComplaints,
              subtitle: l10n.noComplaintsSubtitle,
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final c = _filtered[index];
                final resolutionNote = l10n.localizedComplaintResolutionNote(c);
                final residentResponse = l10n.localizedComplaintResponse(c);
                return Card(
                  child: ExpansionTile(
                    title: Text(
                      l10n.localizedComplaintTitle(c),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${c.referenceNumber} · ${l10n.complaintCategoryLabel(c.category)} · ${AppFormatters.date(context, c.createdAt, style: AppDateStyle.date)}',
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.localizedComplaintDescription(c)),
                            const SizedBox(height: 12),
                            Text(
                              l10n.statusPrefix(
                                l10n.complaintStatusLabel(c.status),
                              ),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w500),
                            ),
                            if (resolutionNote != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                l10n.internalNotePrivate(resolutionNote),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.navy,
                                ),
                              ),
                            ],
                            if (residentResponse != null) ...[
                              const SizedBox(height: 8),
                              Text(l10n
                                  .residentResponsePrefix(residentResponse)),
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
                                                l10n.statusWouldChange(
                                                  l10n.complaintStatusLabel(
                                                      next),
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      });
                                    },
                                    child: Text(
                                      '→ ${l10n.complaintStatusLabel(next)}',
                                    ),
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
