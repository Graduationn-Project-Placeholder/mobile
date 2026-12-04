import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

/// Pair a new meter with a home. Shows the one-time device token the firmware
/// needs; it is shown once here and never again.
class PairingPage extends ConsumerStatefulWidget {
  const PairingPage({super.key});

  @override
  ConsumerState<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends ConsumerState<PairingPage> {
  final _homeNameController = TextEditingController(text: 'My Home');
  final _deviceNameController = TextEditingController(text: 'Main meter');
  static const _areas = [
    'North Cairo', 'South Cairo', 'Alexandria', 'Canal', 'North Delta',
    'South Delta', 'Al Behira', 'Middle Egypt', 'Upper Egypt',
  ];
  String? _area; // no default: the resident picks it
  Map<String, dynamic>? _paired;
  bool _busy = false;
  String? _error;

  Future<void> _pair() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(ecoWattRepositoryProvider);
      var homes = await repo.fetchMyHomes();
      if (homes.isEmpty) {
        if (_area == null) {
          setState(() => _error = 'Choose your distribution area first.');
          return;
        }
        final created = await repo.createHome(
          name: _homeNameController.text.trim().isEmpty
              ? 'My Home'
              : _homeNameController.text.trim(),
          distributionArea: _area!,
        );
        homes = [created];
      }
      final homeId = homes.first['id'] as String;
      final res = await repo.pairDevice(
        homeId: homeId,
        name: _deviceNameController.text.trim().isEmpty
            ? 'Main meter'
            : _deviceNameController.text.trim(),
      );
      if (!mounted) return;
      setState(() => _paired = res);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final token = _paired?['plaintext_token'] as String?;
    final wifi = _paired?['wifi_qr_payload'] as String?;
    return Scaffold(
      appBar: AppBar(title: const Text('Pair a Meter')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_paired == null) ...[
            const Text(
              'Connect your EcoWatt meter. If this is your first home, it is created for you.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _homeNameController,
              decoration: const InputDecoration(labelText: 'Home name'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _area,
              decoration: const InputDecoration(
                labelText: 'Distribution area (needed for your first home)',
              ),
              items: [for (final a in _areas) DropdownMenuItem(value: a, child: Text(a))],
              onChanged: (v) => setState(() => _area = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _deviceNameController,
              decoration: const InputDecoration(labelText: 'Meter name'),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _busy ? null : _pair,
              icon: const Icon(Icons.link),
              label: Text(_busy ? 'Pairing...' : 'Pair meter'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.amber)),
            ],
          ] else ...[
            const Icon(Icons.check_circle, color: AppColors.green, size: 48),
            const SizedBox(height: 12),
            const Text(
              'Meter paired. Enter this one-time token on the meter setup page. It is shown only now:',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                title: SelectableText(token ?? '',
                    style: const TextStyle(fontFamily: 'monospace')),
                trailing: IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: token == null
                      ? null
                      : () {
                          Clipboard.setData(ClipboardData(text: token));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Token copied')),
                          );
                        },
                ),
              ),
            ),
            if (wifi != null && wifi.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Wi-Fi setup payload: $wifi'),
            ],
            const SizedBox(height: 16),
            const Text(
              'Next: power the meter, join its setup network, paste the token. Readings appear on the dashboard within a minute.',
            ),
          ],
        ],
      ),
    );
  }
}
