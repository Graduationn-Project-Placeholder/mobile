import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/localized_labels.dart';
import '../../../telemetry/presentation/providers/repository_providers.dart';

const _kDistributionAreas = [
  'North Cairo',
  'South Cairo',
  'Alexandria',
  'Canal',
  'North Delta',
  'South Delta',
  'Al Behira',
  'Middle Egypt',
  'Upper Egypt',
];

/// Home settings: name, distribution area, billing cycle day, and the opening
/// meter reading. Saving a new opening reading stamps opening_kwh_recorded_at,
/// which decides which billing cycle it applies to.
class HomeSettingsPage extends ConsumerStatefulWidget {
  const HomeSettingsPage({super.key});

  @override
  ConsumerState<HomeSettingsPage> createState() => _HomeSettingsPageState();
}

class _HomeSettingsPageState extends ConsumerState<HomeSettingsPage> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _cycleDay = TextEditingController();
  final _opening = TextEditingController();
  String? _area;
  bool _loaded = false;
  bool _busy = false;
  String? _homeId;
  String? _message;

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    if (_homeId == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final repo = ref.read(ecoWattRepositoryProvider);
      await repo.updateHomeSettings(
        homeId: _homeId!,
        name: _name.text.trim(),
        distributionArea: _area,
        addressLine: _address.text.trim(),
        billingCycleStartDay: int.tryParse(_cycleDay.text.trim()),
      );
      final opening = double.tryParse(_opening.text.trim());
      if (opening != null) {
        await repo.recordOpeningKwh(homeId: _homeId!, openingKwh: opening);
      }
      if (!mounted) return;
      setState(() => _message = l10n.saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final repo = ref.watch(ecoWattRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.homeSettings)),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: repo.fetchMyHomes(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final homes = snap.data!;
          if (homes.isEmpty) {
            return Center(child: Text(l10n.pairMeterFirst));
          }
          final home = homes.first;
          _homeId = home['id'] as String;
          if (!_loaded) {
            _loaded = true;
            final homeName = (home['name'] as String?) ?? '';
            _name.text = DataSourceConfig.isFullDemo
                ? l10n.localizedDemoName(homeName)
                : homeName;
            _address.text = (home['address_line'] as String?) ?? '';
            _cycleDay.text = '${home['billing_cycle_start_day'] ?? 1}';
            _area = (home['distribution_area'] as String?) ??
                _kDistributionAreas.first;
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: l10n.homeName),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _area,
                decoration: InputDecoration(labelText: l10n.distributionArea),
                items: _kDistributionAreas
                    .map((a) => DropdownMenuItem(
                          value: a,
                          child: Text(l10n.distributionAreaLabel(a)),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _area = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _address,
                decoration: InputDecoration(labelText: l10n.addressOptional),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _cycleDay,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l10n.billingCycleStartDay,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _opening,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l10n.openingMeterReading,
                  helperText: l10n.openingReadingHelp,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? l10n.saving : l10n.save),
              ),
              if (_message != null) ...[
                const SizedBox(height: 12),
                Text(_message!,
                    style: TextStyle(
                        color: _message == l10n.saved
                            ? AppColors.green
                            : AppColors.amber)),
              ],
            ],
          );
        },
      ),
    );
  }
}
