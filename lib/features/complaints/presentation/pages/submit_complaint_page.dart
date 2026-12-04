import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/widgets/sample_data_badge.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/complaint_photos.dart';
import '../../../../core/utils/localized_labels.dart';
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
    final l10n = AppLocalizations.of(context)!;
    if (!_formKey.currentState!.validate() || _submitting) return;
    if (_category == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.categoryRequired)),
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
          SnackBar(
            content: Text(l10n.liveComplaintUnavailable),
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
    final l10n = AppLocalizations.of(context)!;
    if (_refNumber != null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.complaintSubmitted)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle, size: 64, color: AppColors.green),
                const SizedBox(height: 16),
                Text(
                  l10n.complaintSubmittedConfirmation,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.referenceNumber,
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
                  l10n.demonstrationReferenceNotice,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => context.go('/complaints'),
                  child: Text(l10n.backToComplaints),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.submitComplaint),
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
                    l10n.describeIssue,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (DataSourceConfig.complaints == DataSource.sample) ...[
                    const SizedBox(height: 12),
                    const SampleDataCaption(source: DataSource.sample),
                  ],
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    value: _category,
                    decoration: InputDecoration(
                      labelText: l10n.complaintCategory,
                      prefixIcon: Icon(Icons.category_outlined),
                    ),
                    items: AppConstants.complaintCategories
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(l10n.complaintCategoryLabel(c)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _category = v),
                    validator: (v) =>
                        v == null ? l10n.categoryRequired : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _titleCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.complaintTitle,
                      prefixIcon: Icon(Icons.title),
                    ),
                    validator: (v) => Validators.minLength(
                      v,
                      5,
                      field: l10n.complaintTitle,
                      l10n: l10n,
                    ),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _descCtrl,
                    decoration: InputDecoration(
                      labelText: l10n.complaintDescription,
                      alignLabelWithHint: true,
                    ),
                    maxLines: 6,
                    validator: (v) => Validators.minLength(
                      v,
                      20,
                      field: l10n.complaintDescription,
                      l10n: l10n,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.photo_outlined, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.photosCount(
                            _photos.length,
                            ComplaintPhotos.max,
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: ComplaintPhotos.canAdd(_photos.length)
                            ? () => ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      l10n.photoUploadUnavailable,
                                    ),
                                  ),
                                )
                            : null,
                        child: Text(l10n.addPhoto),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _submitting ? null : _submit,
                    child: Text(l10n.submitComplaint),
                  ),
                ],
              ),
            ),
          ),
          if (_submitting) LoadingOverlay(message: l10n.loading),
        ],
      ),
    );
  }
}
