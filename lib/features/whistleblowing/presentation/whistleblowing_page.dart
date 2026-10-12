import 'package:flutter/material.dart';
import 'package:smartgov_mobile/l10n/app_localizations.dart';

class WhistleblowingPage extends StatefulWidget {
  const WhistleblowingPage({super.key});

  @override
  State<WhistleblowingPage> createState() => _WhistleblowingPageState();
}

class _WhistleblowingPageState extends State<WhistleblowingPage> {
  final _formKey = GlobalKey<FormState>();
  final _incidentTypeController = TextEditingController();
  final _descriptionController = TextEditingController();

  @override
  void dispose() {
    _incidentTypeController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _prepareReport(AppLocalizations? l10n) {
    if (!_formKey.currentState!.validate()) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          l10n?.reportNotSent ??
              'Report prepared. Secure submission is not connected yet.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.whistleblowingTitle ?? 'Secure Whistleblowing'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n?.reportIncident ?? 'Report an Incident',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n?.reportPrivacyNotice ??
                          'This form does not send or store reports.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.secondary,
                          ),
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _incidentTypeController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: l10n?.incidentType ?? 'Incident Type',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                              ? l10n?.incidentTypeRequired ??
                                  'Enter an incident type'
                              : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _descriptionController,
                      minLines: 5,
                      maxLines: 8,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        alignLabelWithHint: true,
                        labelText: l10n?.description ?? 'Description',
                      ),
                      validator: (value) => value == null ||
                              value.trim().isEmpty
                          ? l10n?.descriptionRequired ?? 'Enter a description'
                          : null,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _prepareReport(l10n),
                        icon: const Icon(Icons.assignment_outlined),
                        label: Text(l10n?.submitReport ?? 'Prepare Report'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
