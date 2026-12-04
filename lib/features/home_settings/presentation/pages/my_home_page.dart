import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/widgets/profile_action.dart';

class MyHomePage extends StatelessWidget {
  const MyHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.myHome),
        actions: const [ProfileAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.link),
              title: Text(l10n.pairMeter),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/pairing'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.home_outlined),
              title: Text(l10n.homeSettings),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/home-settings'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.tune),
              title: Text(l10n.guidedApplianceSetup),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/calibration'),
            ),
          ),
        ],
      ),
    );
  }
}
