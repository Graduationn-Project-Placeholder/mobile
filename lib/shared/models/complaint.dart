import 'package:equatable/equatable.dart';
import '../../core/constants/app_constants.dart';

class Complaint extends Equatable {
  final String id;
  final String referenceNumber;
  final String userId;
  final String category;
  final String title;
  final String description;
  final String status;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? assignedAdminId;
  final String? resolutionNotes;
  final String? residentVisibleResponse;
  final List<ComplaintStatusEvent> history;

  const Complaint({
    required this.id,
    required this.referenceNumber,
    required this.userId,
    required this.category,
    required this.title,
    required this.description,
    required this.status,
    required this.createdAt,
    this.updatedAt,
    this.assignedAdminId,
    this.resolutionNotes,
    this.residentVisibleResponse,
    this.history = const [],
  });

  /// Resident-safe copy. Drops internal resolution notes and internal history.
  ///
  /// This is client defense-in-depth only. It does not stop a resident from
  /// reading `complaints.resolution_notes` via the API while that column still
  /// exists. See migration 002.
  Complaint withoutInternalNotes() {
    return Complaint(
      id: id,
      referenceNumber: referenceNumber,
      userId: userId,
      category: category,
      title: title,
      description: description,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt,
      assignedAdminId: assignedAdminId,
      resolutionNotes: null,
      residentVisibleResponse: residentVisibleResponse,
      history: history.where((event) => !event.isInternal).toList(),
    );
  }

  factory Complaint.fromJson(
    Map<String, dynamic> json, {
    bool includeInternalNotes = false,
  }) {
    final historyJson = json['history'] as List<dynamic>? ?? [];
    final events = historyJson
        .map((e) => ComplaintStatusEvent.fromJson(e as Map<String, dynamic>))
        .where((event) => includeInternalNotes || !event.isInternal)
        .toList();
    return Complaint(
      id: json['id'] as String,
      referenceNumber: json['reference_number'] as String,
      userId: json['user_id'] as String,
      category: json['category'] as String,
      title: json['title'] as String,
      description: json['description'] as String,
      status: json['status'] as String? ?? AppConstants.statusSubmitted,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      assignedAdminId: json['assigned_admin_id'] as String?,
      resolutionNotes: includeInternalNotes
          ? json['resolution_notes'] as String?
          : null,
      residentVisibleResponse: json['resident_visible_response'] as String?,
      history: events,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'reference_number': referenceNumber,
        'user_id': userId,
        'category': category,
        'title': title,
        'description': description,
        'status': status,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt?.toIso8601String(),
        'assigned_admin_id': assignedAdminId,
        'resolution_notes': resolutionNotes,
        'resident_visible_response': residentVisibleResponse,
      };

  bool get isOpen =>
      status != AppConstants.statusFixed && status != AppConstants.statusRejected;

  @override
  List<Object?> get props => [
        id,
        referenceNumber,
        userId,
        category,
        title,
        description,
        status,
        createdAt,
        updatedAt,
        assignedAdminId,
        resolutionNotes,
        residentVisibleResponse,
        history,
      ];
}

class ComplaintStatusEvent extends Equatable {
  final String id;
  final String complaintId;
  final String fromStatus;
  final String toStatus;
  final String? changedBy;
  final String? note;
  final bool isInternal;
  final DateTime createdAt;

  const ComplaintStatusEvent({
    required this.id,
    required this.complaintId,
    required this.fromStatus,
    required this.toStatus,
    this.changedBy,
    this.note,
    this.isInternal = false,
    required this.createdAt,
  });

  factory ComplaintStatusEvent.fromJson(Map<String, dynamic> json) {
    return ComplaintStatusEvent(
      id: json['id'] as String,
      complaintId: json['complaint_id'] as String,
      fromStatus: json['from_status'] as String? ?? '',
      toStatus: json['to_status'] as String,
      changedBy: json['changed_by'] as String?,
      note: json['note'] as String?,
      isInternal: json['is_internal'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  @override
  List<Object?> get props => [
        id,
        complaintId,
        fromStatus,
        toStatus,
        changedBy,
        note,
        isInternal,
        createdAt,
      ];
}
