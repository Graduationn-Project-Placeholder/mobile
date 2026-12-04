import 'package:ecowatt/core/widgets/shell_scaffold.dart';
import 'package:ecowatt/features/home_settings/presentation/pages/my_home_page.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:ecowatt/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

Widget _routerApp(GoRouter router) {
  return MaterialApp.router(
    routerConfig: router,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
  );
}

void main() {
  testWidgets('main navigation has five requested tabs', (tester) async {
    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        ShellRoute(
          builder: (context, state, child) => ShellScaffold(child: child),
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (_, __) =>
                  const Scaffold(body: Text('DASHBOARD_SCREEN')),
            ),
            GoRoute(
              path: '/recommendations',
              builder: (_, __) => const Scaffold(body: Text('TIPS_SCREEN')),
            ),
            GoRoute(
              path: '/alerts',
              builder: (_, __) => const Scaffold(body: Text('ALERTS_SCREEN')),
            ),
            GoRoute(
              path: '/complaints',
              builder: (_, __) =>
                  const Scaffold(body: Text('COMPLAINTS_SCREEN')),
            ),
            GoRoute(
              path: '/my-home',
              builder: (_, __) => const Scaffold(body: Text('MY_HOME_SCREEN')),
            ),
          ],
        ),
      ],
    );
    await tester.pumpWidget(_routerApp(router));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationDestination), findsNWidgets(5));
    for (final label in [
      AppLocalizationsEn().dashboard,
      AppLocalizationsEn().tips,
      AppLocalizationsEn().alerts,
      AppLocalizationsEn().complaints,
      AppLocalizationsEn().myHome,
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text(AppLocalizationsEn().myHome));
    await tester.pumpAndSettle();
    expect(find.text('MY_HOME_SCREEN'), findsOneWidget);
  });

  testWidgets('My Home actions keep their existing routes', (tester) async {
    final router = GoRouter(
      initialLocation: '/my-home',
      routes: [
        GoRoute(
          path: '/my-home',
          builder: (_, __) => const MyHomePage(),
        ),
        GoRoute(
          path: '/pairing',
          builder: (_, __) => const Scaffold(body: Text('PAIRING_ROUTE')),
        ),
        GoRoute(
          path: '/home-settings',
          builder: (_, __) => const Scaffold(body: Text('HOME_SETTINGS_ROUTE')),
        ),
        GoRoute(
          path: '/calibration',
          builder: (_, __) => const Scaffold(body: Text('CALIBRATION_ROUTE')),
        ),
      ],
    );
    await tester.pumpWidget(_routerApp(router));
    await tester.pumpAndSettle();

    for (final (label, route) in [
      (AppLocalizationsEn().pairMeter, 'PAIRING_ROUTE'),
      (AppLocalizationsEn().homeSettings, 'HOME_SETTINGS_ROUTE'),
      (AppLocalizationsEn().guidedApplianceSetup, 'CALIBRATION_ROUTE'),
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text(route), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
    }
  });
}
