import 'package:flutter/material.dart';
import 'package:smartgov_mobile/l10n/app_localizations.dart';

class EthicsPage extends StatelessWidget {
  const EthicsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.ethicsTitle ?? 'Ethics & Integrity'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.gavel),
              title: Text(l10n?.codeOfConduct ?? 'Code of Conduct'),
              subtitle: const Text('v2.1 (2026)'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.verified),
              title: Text(l10n?.transparencyPolicy ?? 'Transparency & Anti-Corruption Policy'),
              subtitle: const Text('v1.0 (2026)'),
            ),
          ),
        ],
      ),
    );
  }
}