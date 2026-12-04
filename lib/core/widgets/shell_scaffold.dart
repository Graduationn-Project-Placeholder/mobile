import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../theme/app_colors.dart';
import 'demo_mode_banner.dart';

class ShellScaffold extends ConsumerWidget {
  final Widget child;

  const ShellScaffold({super.key, required this.child});

  int _currentIndex(String location) {
    if (location.startsWith('/dashboard')) return 0;
    if (location.startsWith('/recommendations')) return 1;
    if (location.startsWith('/alerts')) return 2;
    if (location.startsWith('/complaints')) return 3;
    if (location.startsWith('/profile') || location.startsWith('/admin')) {
      return 4;
    }
    return 0;
  }

  void _onTap(BuildContext context, int index, bool isAdmin) {
    switch (index) {
      case 0:
        context.go('/dashboard');
        break;
      case 1:
        context.go('/recommendations');
        break;
      case 2:
        context.go('/alerts');
        break;
      case 3:
        context.go('/complaints');
        break;
      case 4:
        if (isAdmin) {
          context.go('/admin');
        } else {
          context.go('/profile');
        }
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).matchedLocation;
    final profile = ref.watch(authStateProvider).valueOrNull;
    final isAdmin = profile?.isAdmin ?? false;
    final index = _currentIndex(location);
    final l10n = AppLocalizations.of(context)!;

    final isWide = MediaQuery.sizeOf(context).width >= 900;

    if (isWide) {
      return Scaffold(
        body: Column(
          children: [
            const DemoModeBanner(),
            Expanded(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: index,
                    onDestinationSelected: (i) => _onTap(context, i, isAdmin),
                    labelType: NavigationRailLabelType.all,
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    indicatorColor: AppColors.teal.withOpacity(0.15),
                    selectedIconTheme:
                        const IconThemeData(color: AppColors.teal),
                    selectedLabelTextStyle: const TextStyle(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                    destinations: [
                      NavigationRailDestination(
                        icon: const Icon(Icons.dashboard_outlined),
                        selectedIcon: const Icon(Icons.dashboard),
                        label: Text(l10n.dashboard),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.lightbulb_outline),
                        selectedIcon: const Icon(Icons.lightbulb),
                        label: Text(l10n.recommendations),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.notifications_outlined),
                        selectedIcon: const Icon(Icons.notifications),
                        label: Text(l10n.alerts),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.report_problem_outlined),
                        selectedIcon: const Icon(Icons.report_problem),
                        label: Text(l10n.complaints),
                      ),
                      NavigationRailDestination(
                        icon: Icon(isAdmin
                            ? Icons.admin_panel_settings_outlined
                            : Icons.person_outline),
                        selectedIcon: Icon(isAdmin
                            ? Icons.admin_panel_settings
                            : Icons.person),
                        label: Text(isAdmin ? l10n.admin : l10n.profile),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: child),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: Column(
        children: [
          const DemoModeBanner(),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => _onTap(context, i, isAdmin),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard),
            label: l10n.dashboard,
          ),
          NavigationDestination(
            icon: const Icon(Icons.lightbulb_outline),
            selectedIcon: const Icon(Icons.lightbulb),
            label: l10n.recommendations,
          ),
          NavigationDestination(
            icon: const Icon(Icons.notifications_outlined),
            selectedIcon: const Icon(Icons.notifications),
            label: l10n.alerts,
          ),
          NavigationDestination(
            icon: const Icon(Icons.report_problem_outlined),
            selectedIcon: const Icon(Icons.report_problem),
            label: l10n.complaints,
          ),
          NavigationDestination(
            icon: Icon(isAdmin
                ? Icons.admin_panel_settings_outlined
                : Icons.person_outline),
            selectedIcon:
                Icon(isAdmin ? Icons.admin_panel_settings : Icons.person),
            label: isAdmin ? l10n.admin : l10n.profile,
          ),
        ],
      ),
    );
  }
}
