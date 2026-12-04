import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../core/utils/localized_labels.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

/// Ground-truth event logger (design milestone 1: no accuracy number without
/// it). Every tap is written to ground_truth_events so the NILM evaluation can
/// line predictions up against what really happened, and the log can be
/// exported as CSV for the report.
class GroundTruthLoggerPage extends ConsumerStatefulWidget {
  const GroundTruthLoggerPage({super.key});

  @override
  ConsumerState<GroundTruthLoggerPage> createState() =>
      _GroundTruthLoggerPageState();
}

class _GroundTruthLoggerPageState extends ConsumerState<GroundTruthLoggerPage> {
  String? _selectedApplianceId;
  final List<Map<String, String>> _events = [];
  String? _deviceId;
  List<Map<String, dynamic>> _appliances = const [];
  String? _message;

  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(ecoWattRepositoryProvider);
    final homes = await repo.fetchMyHomes();
    if (homes.isNotEmpty) {
      final devices = await repo.fetchDevices(homes.first['id'] as String);
      if (devices.isNotEmpty) {
        _deviceId = devices.first['id'] as String;
        _appliances = await repo.fetchAppliances(_deviceId!);
        if (_appliances.isNotEmpty) {
          _selectedApplianceId = _appliances.first['id'] as String;
        }
      }
    }
    if (mounted) {
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _logEvent(String action) async {
    final l10n = AppLocalizations.of(context)!;
    if (_selectedApplianceId == null || _deviceId == null) return;
    final app = _appliances.firstWhere(
      (a) => a['id'] == _selectedApplianceId,
      orElse: () => {'id': 'unknown', 'name': l10n.assignedAppliance},
    );
    final ts = DateTime.now();
    setState(() {
      _events.insert(0, {
        'appliance': (app['name'] as String?) ?? l10n.assignedAppliance,
        'action': action,
        'ts': ts.toUtc().toIso8601String(),
      });
      _message = null;
    });
    try {
      await ref.read(ecoWattRepositoryProvider).logGroundTruthEvent(
            deviceId: _deviceId!,
            applianceId: _selectedApplianceId!,
            action: action,
            clientTimestamp: ts,
          );
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = l10n.savedLocallyOnly(e.toString()));
    }
  }

  Future<void> _exportCsv() async {
    final l10n = AppLocalizations.of(context)!;
    try {
      final repo = ref.read(ecoWattRepositoryProvider);
      final rows = _deviceId == null
          ? <Map<String, dynamic>>[]
          : await repo.fetchGroundTruthEvents(deviceId: _deviceId!);
      final csvRows = <List<dynamic>>[
        ['appliance_id', 'action', 'client_timestamp'],
        for (final r in rows)
          [r['appliance_id'], r['action'], r['client_timestamp']],
      ];
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/ground_truth_events.csv');
      await file.writeAsString(const ListToCsvConverter().convert(csvRows));
      if (!mounted) return;
      setState(() => _message = l10n.csvSaved(file.path));
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = l10n.csvExportFailed(e.toString()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.groundTruthEventLogger),
        actions: [
          IconButton(icon: const Icon(Icons.download), onPressed: _exportCsv),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_deviceId == null || _appliances.isEmpty)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(l10n.pairAndCalibrateFirst,
                        textAlign: TextAlign.center),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _selectedApplianceId,
                        decoration:
                            InputDecoration(labelText: l10n.assignedAppliance),
                        items: _appliances
                            .map((a) => DropdownMenuItem(
                                  value: a['id'] as String,
                                  child: Text(
                                    l10n.applianceLabel(
                                      (a['name'] as String?) ??
                                          l10n.assignedAppliance,
                                    ),
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) =>
                            setState(() => _selectedApplianceId = v),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () => _logEvent('ON'),
                              child: Text(l10n.markOn),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _logEvent('OFF'),
                              child: Text(l10n.markOff),
                            ),
                          ),
                        ],
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 8),
                        Text(_message!),
                      ],
                      const SizedBox(height: 16),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _events.length,
                          itemBuilder: (context, i) {
                            final ev = _events[i];
                            return ListTile(
                              title: Text(l10n.applianceAction(
                                l10n.applianceLabel(ev['appliance'] ?? ''),
                                ev['action'] == 'ON'
                                    ? l10n.markOn
                                    : l10n.markOff,
                              )),
                              subtitle: Text(
                                AppFormatters.date(
                                  context,
                                  DateTime.parse(ev['ts']!),
                                  style: AppDateStyle.dateTime,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }
}
