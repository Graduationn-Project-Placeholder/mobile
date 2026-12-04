import 'package:ecowatt/shared/models/complaint.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final payload = <String, dynamic>{
    'id': 'c1',
    'reference_number': 'EW-1',
    'user_id': 'resident-1',
    'category': 'billing',
    'title': 'Bill',
    'description': 'Too high',
    'status': 'resolved',
    'created_at': '2026-10-01T12:00:00Z',
    'resolution_notes': 'Suspect meter tampering — do not tell the resident yet.',
    'resident_visible_response': 'We replaced the display module.',
    'history': [
      {
        'id': 'h1',
        'complaint_id': 'c1',
        'from_status': 'submitted',
        'to_status': 'under_review',
        'note': 'Visible update',
        'is_internal': false,
        'created_at': '2026-10-02T12:00:00Z',
      },
      {
        'id': 'h2',
        'complaint_id': 'c1',
        'from_status': 'under_review',
        'to_status': 'in_progress',
        'note': 'Internal: possible fraud',
        'is_internal': true,
        'created_at': '2026-10-03T12:00:00Z',
      },
    ],
  };

  test('resident JSON parse drops internal notes and internal history', () {
    final complaint = Complaint.fromJson(payload);

    expect(complaint.resolutionNotes, isNull);
    expect(complaint.residentVisibleResponse, 'We replaced the display module.');
    expect(complaint.history, hasLength(1));
    expect(complaint.history.single.note, 'Visible update');
    expect(complaint.toJson()['resolution_notes'], isNull);
  });

  test('admin opt-in keeps internal notes and internal history', () {
    final complaint = Complaint.fromJson(payload, includeInternalNotes: true);

    expect(
      complaint.resolutionNotes,
      'Suspect meter tampering — do not tell the resident yet.',
    );
    expect(complaint.history, hasLength(2));
    expect(complaint.history.last.isInternal, isTrue);
  });

  test('withoutInternalNotes strips notes even if they were constructed', () {
    final adminView = Complaint.fromJson(payload, includeInternalNotes: true);
    final residentView = adminView.withoutInternalNotes();

    expect(residentView.resolutionNotes, isNull);
    expect(residentView.history.every((event) => !event.isInternal), isTrue);
    expect(residentView.residentVisibleResponse, isNotNull);
    expect(residentView.referenceNumber, adminView.referenceNumber);
  });
}
