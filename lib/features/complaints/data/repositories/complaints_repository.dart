import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../shared/models/complaint.dart';
import '../../../../shared/services/demo_data_service.dart';

class ComplaintsRepository {
  final SupabaseClient? _client;
  ComplaintsRepository(this._client);

  bool get isLive =>
      DataSourceConfig.authIsLive &&
      DataSourceConfig.complaintsRepositoryTested &&
      _client != null;

  Future<List<Complaint>> getComplaints() async {
    if (!isLive) {
      return DemoDataService.generateComplaints('demo');
    }
    final rows = await _client!
        .from('complaints')
        .select()
        .order('created_at', ascending: false);

    return (rows as List).map((raw) {
      final m = raw as Map<String, dynamic>;
      return Complaint(
        id: m['id'] as String,
        referenceNumber: (m['id'] as String).substring(0, 8).toUpperCase(),
        userId: m['raised_by'] as String,
        category: m['category'] as String,
        title: (m['category'] as String).replaceAll('_', ' ').toUpperCase(),
        description: m['description'] as String,
        status: m['status'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
        assignedAdminId: m['assigned_to'] as String?,
        residentVisibleResponse: m['technician_note'] as String?,
      );
    }).toList();
  }

  Future<void> createComplaint({
    required String homeId,
    required String category,
    required String description,
    String? photoUrl,
  }) async {
    if (!isLive) return;
    final uid = _client!.auth.currentUser!.id;
    await _client!.from('complaints').insert({
      'home_id': homeId,
      'raised_by': uid,
      'category': category,
      'description': description,
      'photo_url': photoUrl,
    });
  }

  Future<void> transitionStatus({
    required String complaintId,
    required String nextStatus,
    String? assignedTo,
    String? technicianNote,
  }) async {
    if (!isLive) return;
    final payload = <String, dynamic>{'status': nextStatus};
    if (assignedTo != null) payload['assigned_to'] = assignedTo;
    if (technicianNote != null) payload['technician_note'] = technicianNote;
    await _client!
        .from('complaints')
        .update(payload)
        .eq('id', complaintId)
        .neq('status', AppConstants.statusFixed);
  }
}
