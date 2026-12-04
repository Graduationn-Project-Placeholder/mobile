import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

/// Complaints assigned to the signed-in technician. The route is guarded in
/// the router; the database policies are the real boundary.
class TechnicianJobsPage extends ConsumerStatefulWidget {
  const TechnicianJobsPage({super.key});

  @override
  ConsumerState<TechnicianJobsPage> createState() => _TechnicianJobsPageState();
}

class _TechnicianJobsPageState extends ConsumerState<TechnicianJobsPage> {
  late Future<List<Map<String, dynamic>>> _jobs;

  @override
  void initState() {
    super.initState();
    _jobs = ref.read(ecoWattRepositoryProvider).fetchTechnicianJobs();
  }

  Future<void> _complete(Map<String, dynamic> job, String status) async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(status == AppConstants.statusFixed ? 'Mark fixed' : 'Reject'),
        content: TextField(
          controller: note,
          decoration: const InputDecoration(labelText: 'Note for the resident'),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(ecoWattRepositoryProvider).resolveComplaintAsTechnician(
            complaintId: job['id'] as String,
            finalStatus: status,
            technicianNote: note.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _jobs = ref.read(ecoWattRepositoryProvider).fetchTechnicianJobs();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Assigned Field Jobs')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _jobs,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final jobs = snap.data!;
          if (jobs.isEmpty) {
            return const Center(child: Text('No jobs assigned to you.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: jobs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, idx) {
              final job = jobs[idx];
              final status = job['status'] as String;
              final isOpen = status == AppConstants.statusInProgress;
              final area = (job['homes'] as Map?)?['distribution_area'] ?? '';
              final id = (job['id'] as String).substring(0, 8).toUpperCase();
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('$id · $area', style: const TextStyle(fontWeight: FontWeight.bold)),
                          const Spacer(),
                          Chip(
                            label: Text(status.toUpperCase()),
                            backgroundColor: isOpen
                                ? AppColors.amber.withValues(alpha: 0.2)
                                : AppColors.green.withValues(alpha: 0.2),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('${job['description'] ?? ''}'),
                      if (isOpen) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            ElevatedButton.icon(
                              onPressed: () => _complete(job, AppConstants.statusFixed),
                              icon: const Icon(Icons.check),
                              label: const Text('Mark Fixed'),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () => _complete(job, AppConstants.statusRejected),
                              icon: const Icon(Icons.close),
                              label: const Text('Reject'),
                            ),
                          ],
                        ),
                      ]
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
