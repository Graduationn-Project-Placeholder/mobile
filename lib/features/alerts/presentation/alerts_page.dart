import 'package:flutter/material.dart';
import 'package:smartgov_mobile/l10n/app_localizations.dart';

class AlertsPage extends StatelessWidget {
  const AlertsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.alertsTitle ?? 'System Alerts'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.warning, color: Colors.amber),
              title: Text(l10n?.alertOveruse ?? 'High Energy Usage Detected'),
              subtitle: Text(l10n?.alertOveruseDesc ?? 'Grid node 4B exceeded threshold by 18%.'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info, color: Colors.blue),
              title: Text(l10n?.alertMaintenance ?? 'Scheduled Maintenance'),
              subtitle: Text(l10n?.alertMaintenanceDesc ?? 'Sensor calibration scheduled for tomorrow at 02:00 UTC.'),
            ),
          ),
        ],
      ),
    );
  }
}