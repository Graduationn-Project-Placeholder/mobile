import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/config/data_source.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../shared/providers/locale_provider.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(authStateProvider).valueOrNull;
    final l10n = AppLocalizations.of(context)!;
    final locale = ref.watch(localeProvider);
    final langCode = locale?.languageCode ??
        Localizations.localeOf(context).languageCode;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.profile)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: CircleAvatar(
              radius: 40,
              backgroundColor: AppColors.teal.withOpacity(0.15),
              child: Text(
                (profile?.fullName ?? 'U').substring(0, 1).toUpperCase(),
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: AppColors.teal,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            profile?.fullName ?? 'User',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          Text(
            profile?.email ?? '',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondaryLight,
                ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Chip(
              label: Text(profile?.role.toUpperCase() ?? 'RESIDENT'),
              backgroundColor: AppColors.navy.withOpacity(0.08),
            ),
          ),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.language),
                  title: Text(l10n.language),
                  subtitle: Text(
                    langCode == 'ar' ? 'العربية' : 'English',
                  ),
                  trailing: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'en', label: Text('EN')),
                      ButtonSegment(value: 'ar', label: Text('AR')),
                    ],
                    selected: {langCode == 'ar' ? 'ar' : 'en'},
                    onSelectionChanged: (s) {
                      final code = s.first;
                      ref.read(localeProvider.notifier).setLocale(Locale(code));
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('Energy history'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/history'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.link),
                  title: const Text('Pair a meter'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/pairing'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.home),
                  title: const Text('Home settings'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/home-settings'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.tune),
                  title: const Text('Guided appliance setup'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/calibration'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.emoji_events),
                  title: const Text('Goals and rewards'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/rewards'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.rule),
                  title: const Text('Ground truth logger'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/ground-truth'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('App version'),
                  trailing: Text(AppConfig.appVersion),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.science_outlined),
                  title: const Text('Data mode'),
                  subtitle: Text(
                    DataSourceConfig.isFullDemo
                        ? 'Full demonstration (auth + data)'
                        : DataSourceConfig.isHybridMode
                            ? 'Hybrid (live auth, sample data)'
                            : 'Live',
                  ),
                  trailing: Text(
                    DataSourceConfig.isFullDemo
                        ? 'DEMO'
                        : DataSourceConfig.isHybridMode
                            ? 'HYBRID'
                            : 'LIVE',
                    style: TextStyle(
                      color: DataSourceConfig.anySampleDataInUse
                          ? AppColors.amber
                          : AppColors.green,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (profile?.isAdmin == true)
            Card(
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings,
                    color: AppColors.teal),
                title: Text(l10n.adminDashboard),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.go('/admin'),
              ),
            ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () async {
              await ref.read(authStateProvider.notifier).signOut();
              if (context.mounted) context.go('/login');
            },
            icon: const Icon(Icons.logout),
            label: Text(l10n.logout),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              side: const BorderSide(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }
}
