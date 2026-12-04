import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/localized_labels.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

/// Pair a new meter with a home. Shows the one-time device token the firmware
/// needs; it is shown once here and never again.
class PairingPage extends ConsumerStatefulWidget {
  const PairingPage({super.key});

  @override
  ConsumerState<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends ConsumerState<PairingPage> {
  final _homeNameController = TextEditingController();
  final _deviceNameController = TextEditingController();
  static const _areas = [
    'North Cairo', 'South Cairo', 'Alexandria', 'Canal', 'North Delta',
    'South Delta', 'Al Behira', 'Middle Egypt', 'Upper Egypt',
  ];
  String? _area; // no default: the resident picks it
  Map<String, dynamic>? _paired;
  bool _busy = false;
  String? _error;
  bool _localizedDefaultsSet = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_localizedDefaultsSet) return;
    final l10n = AppLocalizations.of(context)!;
    _homeNameController.text = l10n.myHome;
    _deviceNameController.text = l10n.mainMeter;
    _localizedDefaultsSet = true;
  }

  Future<void> _pair() async {
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(ecoWattRepositoryProvider);
      var homes = await repo.fetchMyHomes();
      if (homes.isEmpty) {
        if (_area == null) {
          setState(() => _error = l10n.chooseDistributionArea);
          return;
        }
        final created = await repo.createHome(
          name: _homeNameController.text.trim().isEmpty
              ? l10n.myHome
              : _homeNameController.text.trim(),
          distributionArea: _area!,
        );
        homes = [created];
      }
      final homeId = homes.first['id'] as String;
      final res = await repo.pairDevice(
        homeId: homeId,
        name: _deviceNameController.text.trim().isEmpty
            ? l10n.mainMeter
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
    final l10n = AppLocalizations.of(context)!;
    final token = _paired?['plaintext_token'] as String?;
    final wifi = _paired?['wifi_qr_payload'] as String?;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.pairMeter)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_paired == null) ...[
            Text(
              l10n.connectMeterFirstHome,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _homeNameController,
              decoration: InputDecoration(labelText: l10n.homeName),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _area,
              decoration: InputDecoration(
                labelText: l10n.distributionAreaFirstHome,
              ),
              items: [
                for (final a in _areas)
                  DropdownMenuItem(
                    value: a,
                    child: Text(l10n.distributionAreaLabel(a)),
                  ),
              ],
              onChanged: (v) => setState(() => _area = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _deviceNameController,
              decoration: InputDecoration(labelText: l10n.meterName),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _busy ? null : _pair,
              icon: const Icon(Icons.link),
              label: Text(_busy ? l10n.pairing : l10n.pairMeter),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.amber)),
            ],
          ] else ...[
            const Icon(Icons.check_circle, color: AppColors.green, size: 48),
            const SizedBox(height: 12),
            Text(
              l10n.meterPairedInstructions,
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
                            SnackBar(content: Text(l10n.tokenCopied)),
                          );
                        },
                ),
              ),
            ),
            if (wifi != null && wifi.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(l10n.wifiSetupPayload(wifi)),
            ],
            const SizedBox(height: 16),
            Text(
              l10n.meterNextSteps,
            ),
          ],
        ],
      ),
    );
  }
}
