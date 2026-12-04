import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/widgets/sample_data_badge.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/complaint_photos.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/widgets/loading_overlay.dart';

class SubmitComplaintPage extends ConsumerStatefulWidget {
  const SubmitComplaintPage({super.key});

  @override
  ConsumerState<SubmitComplaintPage> createState() => _SubmitComplaintPageState();
}

class _SubmitComplaintPageState extends ConsumerState<SubmitComplaintPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String? _category;
  bool _submitting = false;
  String? _refNumber;

  /// Photos chosen for this complaint. Stays empty until the image picker
  /// lands; the picker will add through ComplaintPhotos.add and make this field
  /// change through setState.
  final List<String> _photos = const [];

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _submitting) return;
    if (_category == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a category')),
      );
      return;
    }
    setState(() => _submitting = true);
    // Sample path only until liveComplaintsEnabled is true.
    if (DataSourceConfig.complaints != DataSource.sample) {
      // Placeholder for future live repository.
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Live complaint API is not connected yet.'),
          ),
        );
      }
      return;
    }
    await Future.delayed(const Duration(milliseconds: 800));
    final ref = 'EW-DEMO-${DateTime.now().year}-${const Uuid().v4().substring(0, 5).toUpperCase()}';
    if (mounted) {
      setState(() {
        _submitting = false;
        _refNumber = ref;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_refNumber != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Complaint submitted')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle, size: 64, color: AppColors.green),
                const SizedBox(height: 16),
                Text(
                  'Your complaint has been submitted',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  'Reference number',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Text(
                  _refNumber!,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: AppColors.teal,
                      ),
                ),
                const SizedBox(height: 12),
                const SampleDataBadge(),
                const SizedBox(height: 8),
                Text(
                  'This reference was generated locally for demonstration. '
                  'It was not saved to a server.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => context.go('/complaints'),
                  child: const Text('Back to complaints'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Submit complaint'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Describe the issue clearly so the administration can act on it.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (DataSourceConfig.complaints == DataSource.sample) ...[
                    const SizedBox(height: 12),
                    const SampleDataCaption(source: DataSource.sample),
                  ],
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    value: _category,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      prefixIcon: Icon(Icons.category_outlined),
                    ),
                    items: AppConstants.complaintCategories
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(c.replaceAll('_', ' ')),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _category = v),
                    validator: (v) =>
                        v == null ? 'Please select a category' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      prefixIcon: Icon(Icons.title),
                    ),
                    validator: (v) =>
                        Validators.minLength(v, 5, field: 'Title'),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Description',
                      alignLabelWithHint: true,
                    ),
                    maxLines: 6,
                    validator: (v) =>
                        Validators.minLength(v, 20, field: 'Description'),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.photo_outlined, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Photos: ${_photos.length} of ${ComplaintPhotos.max}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: ComplaintPhotos.canAdd(_photos.length)
                            ? () => ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Photo upload arrives with the live complaints API.',
                                    ),
                                  ),
                                )
                            : null,
                        child: const Text('Add photo'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _submitting ? null : _submit,
                    child: const Text('Submit complaint'),
                  ),
                ],
              ),
            ),
          ),
          if (_submitting) const LoadingOverlay(message: 'Submitting…'),
        ],
      ),
    );
  }
}
