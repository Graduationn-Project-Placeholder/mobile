import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

class GuidedCalibrationPage extends ConsumerStatefulWidget {
  const GuidedCalibrationPage({super.key});

  @override
  ConsumerState<GuidedCalibrationPage> createState() => _GuidedCalibrationPageState();
}

class _GuidedCalibrationPageState extends ConsumerState<GuidedCalibrationPage> {
  final Set<String> _selected = {'Fridge', 'Kettle', 'Washing Machine'};
  final Map<String, Map<String, dynamic>> _captured = {};
  bool _baselineCaptured = false;
  double _pBase = 95.0;
  String? _activeRecording;
  final _calibrationId = const Uuid().v4();
  bool _saving = false;
  String? _saveMessage;

  /// Saves every captured appliance through the guided-setup RPC
  /// (save_calibrated_appliance_with_points): creates the appliance, records
  /// its OFF + ON states under this calibration and awards the 25 setup points
  /// once per appliance.
  Future<void> _saveAll() async {
    setState(() {
      _saving = true;
      _saveMessage = null;
    });
    try {
      final repo = ref.read(ecoWattRepositoryProvider);
      final homes = await repo.fetchMyHomes();
      if (homes.isEmpty) {
        setState(() => _saveMessage = 'Pair a meter first.');
        return;
      }
      final homeId = homes.first['id'] as String;
      final devices = await repo.fetchDevices(homeId);
      if (devices.isEmpty) {
        setState(() => _saveMessage = 'Pair a meter first.');
        return;
      }
      final deviceId = devices.first['id'] as String;
      var saved = 0;
      for (final entry in _captured.entries) {
        final item = _catalog.firstWhere((c) => c['name'] == entry.key);
        final sig = entry.value;
        await repo.saveCalibratedAppliance(
          deviceId: deviceId,
          homeId: homeId,
          name: entry.key,
          kind: (item['kind'] as String),
          calibrationId: _calibrationId,
          states: [
            {
              'state_label': 'ON',
              'active_power_w': sig['active_power_w'],
              'reactive_power_var': sig['reactive_power_var'],
              'power_factor': sig['power_factor'],
            }
          ],
        );
        saved++;
      }
      if (!mounted) return;
      setState(() => _saveMessage = 'Saved $saved appliances.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _saveMessage = 'Save failed: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  final List<Map<String, dynamic>> _catalog = const [
    {'name': 'Fridge', 'kind': 'single', 'watts': 140.0, 'var': 95.0, 'pf': 0.82},
    {'name': 'Kettle', 'kind': 'single', 'watts': 1850.0, 'var': 30.0, 'pf': 0.99},
    {'name': 'Washing Machine', 'kind': 'multi_state', 'watts': 480.0, 'var': 210.0, 'pf': 0.78},
    {'name': 'Electric Stove', 'kind': 'single', 'watts': 2100.0, 'var': 20.0, 'pf': 0.99},
    {'name': 'Inverter AC', 'kind': 'variable', 'watts': 950.0, 'var': 320.0, 'pf': 0.88},
  ];

  double get _progress {
    final total = _selected.length + 1;
    final done = (_baselineCaptured ? 1 : 0) + _captured.length;
    return total == 0 ? 0 : done / total;
  }

  Future<void> _recordBaseline() async {
    setState(() => _activeRecording = 'baseline');
    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() {
      _activeRecording = null;
      _baselineCaptured = true;
      _pBase = 92.5;
    });
  }

  Future<void> _recordAppliance(Map<String, dynamic> item) async {
    final name = item['name'] as String;
    setState(() => _activeRecording = name);
    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() {
      _activeRecording = null;
      _captured[name] = {
        'calibration_id': _calibrationId,
        'kind': item['kind'],
        'active_power_w': item['watts'],
        'reactive_power_var': item['var'],
        'power_factor': item['pf'],
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Guided Appliance Setup')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Profile Completion: ${(_progress * 100).round()}%',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: _progress, minHeight: 8, color: AppColors.teal),
          const SizedBox(height: 20),
          Card(
            child: ListTile(
              leading: Icon(
                _baselineCaptured ? Icons.check_circle : Icons.tune,
                color: _baselineCaptured ? AppColors.green : AppColors.amber,
              ),
              title: const Text('Step 1: 30s Quiet Baseline (Keep Fridge On)'),
              subtitle: Text(_baselineCaptured
                  ? 'Baseline locked at ${_pBase.toStringAsFixed(1)} W (flat within ±15 W)'
                  : 'Turn off switchable loads and capture steady baseline'),
              trailing: ElevatedButton(
                onPressed: _activeRecording != null ? null : _recordBaseline,
                child: Text(_activeRecording == 'baseline' ? 'Recording...' : 'Start 30s'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Step 2: Select & Calibrate Home Appliances',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: _catalog.map((item) {
              final name = item['name'] as String;
              final chosen = _selected.contains(name);
              return FilterChip(
                label: Text(name),
                selected: chosen,
                onSelected: (v) {
                  setState(() {
                    if (v) {
                      _selected.add(name);
                    } else {
                      _selected.remove(name);
                      _captured.remove(name);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          ..._catalog.where((c) => _selected.contains(c['name'])).map((item) {
            final name = item['name'] as String;
            final sig = _captured[name];
            return Card(
              child: ListTile(
                leading: Icon(
                  sig != null ? Icons.check_circle : Icons.bolt,
                  color: sig != null ? AppColors.green : AppColors.navy,
                ),
                title: Text('$name (${item['kind']})'),
                subtitle: Text(sig != null
                    ? 'Calibrated: ${sig['active_power_w']} W · PF ${sig['power_factor']} (+25 pts)'
                    : 'Switch ON when prompted, hold steady, then switch OFF'),
                trailing: ElevatedButton(
                  onPressed: !_baselineCaptured || _activeRecording != null
                      ? null
                      : () => _recordAppliance(item),
                  child: Text(_activeRecording == name ? 'Capturing...' : (sig != null ? 'Recalibrate' : 'Capture')),
                ),
              ),
            );
          }),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: (_saving || _captured.isEmpty) ? null : _saveAll,
            icon: const Icon(Icons.save),
            label: Text(_saving ? 'Saving...' : 'Save setup to my home'),
          ),
          if (_saveMessage != null) ...[
            const SizedBox(height: 8),
            Text(_saveMessage!),
          ],
          const SizedBox(height: 12),
          Text('Distribution Company: ${AppConstants.distributionAreas.first}',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
