import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme/app_theme.dart';
import 'core/providers/app_providers.dart';
import 'l10n/app_localizations.dart';
import 'features/telemetry/presentation/telemetry_page.dart';
import 'features/whistleblowing/presentation/whistleblowing_page.dart';
import 'features/ethics/presentation/ethics_page.dart';
import 'features/alerts/presentation/alerts_page.dart';
import 'features/settings/presentation/settings_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load environment variables from .env file
  await dotenv.load(fileName: ".env").catchError((e) {
    debugPrint("Failed to load .env file: $e");
  });

  // Initialize Supabase
  await Supabase.initialize(
    url: dotenv.env['SUPABASE_URL'] ?? '',
    publishableKey: dotenv.env['SUPABASE_ANON_KEY'] ?? '',
  );

  runApp(const ProviderScope(child: SmartGovApp()));
}

/// Main application widget
class SmartGovApp extends ConsumerWidget {
  const SmartGovApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Observe locale changes for dynamic language switching
    final currentLocale = ref.watch(localeProvider);
    // Observe theme mode changes for dynamic theme switching
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'SmartGov Platform',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      locale: Locale(currentLocale),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const MainDashboard(),
    );
  }
}

/// Main dashboard with bottom navigation
class MainDashboard extends StatefulWidget {
  const MainDashboard({super.key});

  @override
  State<MainDashboard> createState() => _MainDashboardState();
}

class _MainDashboardState extends State<MainDashboard> {
  int _selectedIndex = 0;

  // Pages for bottom navigation - order must match navigation destinations
  final List<Widget> _pages = const [
    TelemetryPage(),
    WhistleblowingPage(),
    EthicsPage(),
    AlertsPage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.show_chart_outlined),
            selectedIcon: const Icon(Icons.show_chart),
            label: l10n?.telemetry ?? 'Telemetry',
          ),
          NavigationDestination(
            icon: const Icon(Icons.shield_outlined),
            selectedIcon: const Icon(Icons.shield),
            label: l10n?.report ?? 'Report',
          ),
          NavigationDestination(
            icon: const Icon(Icons.verified_user_outlined),
            selectedIcon: const Icon(Icons.verified_user),
            label: l10n?.ethics ?? 'Ethics',
          ),
          NavigationDestination(
            icon: const Icon(Icons.notifications_outlined),
            selectedIcon: const Icon(Icons.notifications),
            label: l10n?.alerts ?? 'Alerts',
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            // Show localized text for profile based on current language
            label: l10n?.localeName == 'ar' ? 'الحساب' : 'Profile',
          ),
        ],
      ),
    );
  }
}
