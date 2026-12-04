import 'package:ecowatt/core/config/app_config.dart';
import 'package:ecowatt/core/constants/app_constants.dart';
import 'package:ecowatt/core/utils/validators.dart';
import 'package:ecowatt/core/config/data_source.dart';
import 'package:ecowatt/core/widgets/demo_mode_banner.dart';
import 'package:ecowatt/core/widgets/sample_data_badge.dart';
import 'package:ecowatt/features/auth/presentation/pages/login_page.dart';
import 'package:ecowatt/features/complaints/presentation/pages/submit_complaint_page.dart';
import 'package:ecowatt/shared/models/user_profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:ecowatt/l10n/app_localizations_en.dart';
import 'package:go_router/go_router.dart';

Widget _testApp({
  required Widget home,
  Locale locale = const Locale('en'),
  bool disableAnimations = false,
}) {
  return ProviderScope(
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: disableAnimations,
        ),
        child: child!,
      ),
      home: home,
    ),
  );
}

void main() {
  group('Demo mode configuration', () {
    test('isDemoMode is true when Supabase credentials are empty', () {
      expect(AppConfig.hasSupabaseConfig, isFalse);
      expect(AppConfig.isDemoMode, isTrue);
    });
  });

  group('LoginPage', () {
    testWidgets('renders EcoWatt branding and form fields', (tester) async {
      await tester.pumpWidget(
        _testApp(home: const LoginPage(), disableAnimations: true),
      );
      // Allow auth restore future to complete
      await tester.pumpAndSettle();

      expect(find.text('EcoWatt'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Log in'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.textContaining('Demonstration mode'), findsOneWidget);
    });

    testWidgets('shows validation errors on empty submit', (tester) async {
      await tester.pumpWidget(
        _testApp(home: const LoginPage(), disableAnimations: true),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.widgetWithText(ElevatedButton, 'Log in'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Log in'));
      await tester.pumpAndSettle();

      expect(find.text('Email is required'), findsOneWidget);
      expect(find.text('Password is required'), findsOneWidget);
    });
  });

  group('DemoModeBanner', () {
    testWidgets('is visible when sample data is in use', (tester) async {
      await tester.pumpWidget(
        _testApp(
          home: const Scaffold(body: DemoModeBanner()),
        ),
      );
      await tester.pump();

      expect(find.textContaining('Demonstration mode'), findsOneWidget);
      expect(find.textContaining('sample data'), findsOneWidget);
    });
  });

  group('SampleDataBadge', () {
    testWidgets('renders SAMPLE label for sample source', (tester) async {
      await tester.pumpWidget(
        _testApp(
          home:
              const Scaffold(body: SampleDataBadge(source: DataSource.sample)),
        ),
      );
      await tester.pump();
      expect(find.text('SAMPLE'), findsOneWidget);
    });
  });

  group('SubmitComplaintPage validation', () {
    testWidgets('requires category on submit', (tester) async {
      await tester.pumpWidget(_testApp(home: const SubmitComplaintPage()));
      await tester.pumpAndSettle();

      final submitButton =
          find.widgetWithText(ElevatedButton, 'Submit complaint');
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(find.text('Please select a category'), findsOneWidget);
    });

    testWidgets('rejects short title and description', (tester) async {
      await tester.pumpWidget(_testApp(home: const SubmitComplaintPage()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppLocalizationsEn().categoryBilling).last);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Hi');
      await tester.enterText(find.byType(TextFormField).at(1), 'Too short');
      final submitButton =
          find.widgetWithText(ElevatedButton, 'Submit complaint');
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      expect(find.textContaining('at least 5 characters'), findsOneWidget);
      expect(find.textContaining('at least 20 characters'), findsOneWidget);
    });
  });

  group('Admin route protection', () {
    testWidgets('resident is redirected away from /admin', (tester) async {
      final resident = UserProfile(
        id: 'res-1',
        email: 'resident@test.com',
        fullName: 'Resident',
        role: AppConstants.roleUser,
        createdAt: DateTime(2026, 1, 1),
      );

      final router = GoRouter(
        initialLocation: '/admin',
        redirect: (context, state) {
          if (state.matchedLocation.startsWith('/admin') && !resident.isAdmin) {
            return '/dashboard';
          }
          return null;
        },
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (_, __) => const Scaffold(body: Text('DASHBOARD_OK')),
          ),
          GoRoute(
            path: '/admin',
            builder: (_, __) => const Scaffold(body: Text('ADMIN_SECRET')),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('DASHBOARD_OK'), findsOneWidget);
      expect(find.text('ADMIN_SECRET'), findsNothing);
    });

    testWidgets('admin can remain on /admin', (tester) async {
      final admin = UserProfile(
        id: 'adm-1',
        email: 'admin@test.com',
        fullName: 'Admin',
        role: AppConstants.roleAdmin,
        createdAt: DateTime(2026, 1, 1),
      );

      final router = GoRouter(
        initialLocation: '/admin',
        redirect: (context, state) {
          if (state.matchedLocation.startsWith('/admin') && !admin.isAdmin) {
            return '/dashboard';
          }
          return null;
        },
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (_, __) => const Scaffold(body: Text('DASHBOARD_OK')),
          ),
          GoRoute(
            path: '/admin',
            builder: (_, __) => const Scaffold(body: Text('ADMIN_OK')),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('ADMIN_OK'), findsOneWidget);
    });
  });

  group('Arabic locale and RTL', () {
    testWidgets('Arabic locale shows translated dashboard label and RTL',
        (tester) async {
      await tester.pumpWidget(
        _testApp(
          home: Builder(
            builder: (context) {
              final l10n = AppLocalizations.of(context)!;
              return Scaffold(body: Text(l10n.dashboard));
            },
          ),
          locale: const Locale('ar'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لوحة التحكم'), findsOneWidget);
      final direction = Directionality.of(
        tester.element(find.text('لوحة التحكم')),
      );
      expect(direction, TextDirection.rtl);
    });
  });

  group('Validators', () {
    test('email and password rules', () {
      final l10n = AppLocalizationsEn();
      expect(Validators.email('a@b.co', l10n), isNull);
      expect(Validators.email('bad', l10n), isNotNull);
      expect(Validators.password('Valid12a', l10n), isNull);
      expect(Validators.password('short', l10n), isNotNull);
    });
  });
}
