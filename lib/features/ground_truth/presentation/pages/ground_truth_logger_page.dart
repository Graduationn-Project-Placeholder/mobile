import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

/// Ground-truth event logger (design milestone 1: no accuracy number without
/// it). Every tap is written to ground_truth_events so the NILM evaluation can
/// line predictions up against what really happened, and the log can be
/// exported as CSV for the report.
class GroundTruthLoggerPage extends ConsumerStatefulWidget {
  const GroundTruthLoggerPage({super.key});

  @override
  ConsumerState<GroundTruthLoggerPage> createState() => _GroundTruthLoggerPageState();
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
    if (_selectedApplianceId == null || _deviceId == null) return;
    final app = _appliances.firstWhere(
      (a) => a['id'] == _selectedApplianceId,
      orElse: () => {'id': 'unknown', 'name': 'Appliance'},
    );
    final ts = DateTime.now();
    setState(() {
      _events.insert(0, {
        'appliance': (app['name'] as String?) ?? 'Appliance',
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
      setState(() => _message = 'Saved locally only: $e');
    }
  }

  Future<void> _exportCsv() async {
    try {
      final repo = ref.read(ecoWattRepositoryProvider);
      final rows = _deviceId == null
          ? <Map<String, dynamic>>[]
          : await repo.fetchGroundTruthEvents(deviceId: _deviceId!);
      final csvRows = <List<dynamic>>[
        ['appliance_id', 'action', 'client_timestamp'],
        for (final r in rows) [r['appliance_id'], r['action'], r['client_timestamp']],
      ];
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/ground_truth_events.csv');
      await file.writeAsString(const ListToCsvConverter().convert(csvRows));
      if (!mounted) return;
      setState(() => _message = 'CSV saved: ${file.path}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = 'CSV export failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ground Truth Event Logger'),
        actions: [
          IconButton(icon: const Icon(Icons.download), onPressed: _exportCsv),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_deviceId == null || _appliances.isEmpty)
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Pair a meter and calibrate appliances first.',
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
                  decoration: const InputDecoration(labelText: 'Appliance'),
                  items: _appliances
                      .map((a) => DropdownMenuItem(
                            value: a['id'] as String,
                            child: Text((a['name'] as String?) ?? 'Appliance'),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedApplianceId = v),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _logEvent('ON'),
                        child: const Text('Mark ON'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _logEvent('OFF'),
                        child: const Text('Mark OFF'),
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
                        title: Text('${ev['appliance']} -> ${ev['action']}'),
                        subtitle: Text(ev['ts'] ?? ''),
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
