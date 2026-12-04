import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/signup_page.dart';
import '../../features/auth/presentation/pages/forgot_password_page.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/dashboard/presentation/pages/dashboard_page.dart';
import '../../features/recommendations/presentation/pages/recommendations_page.dart';
import '../../features/alerts/presentation/pages/alerts_page.dart';
import '../../features/complaints/presentation/pages/complaints_page.dart';
import '../../features/complaints/presentation/pages/submit_complaint_page.dart';
import '../../features/complaints/presentation/pages/complaint_detail_page.dart';
import '../../features/profile/presentation/pages/profile_page.dart';
import '../../features/admin/presentation/pages/admin_dashboard_page.dart';
import '../../features/admin/presentation/pages/admin_complaints_page.dart';
import '../../features/calibration/presentation/pages/guided_calibration_page.dart';
import '../../features/rewards/presentation/pages/goals_rewards_page.dart';
import '../../features/technician/presentation/pages/technician_jobs_page.dart';
import '../../features/ground_truth/presentation/pages/ground_truth_logger_page.dart';
import '../../features/history/presentation/pages/history_page.dart';
import '../../features/pairing/presentation/pages/pairing_page.dart';
import '../../features/home_settings/presentation/pages/home_settings_page.dart';
import '../../features/home_settings/presentation/pages/my_home_page.dart';
import '../widgets/shell_scaffold.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/login',
    redirect: (context, state) {
      final profile = authState.valueOrNull;
      final isLoggedIn = profile != null;
      final isAuthRoute = state.matchedLocation == '/login' ||
          state.matchedLocation == '/signup' ||
          state.matchedLocation == '/forgot-password';

      if (!isLoggedIn && !isAuthRoute) return '/login';
      if (isLoggedIn && isAuthRoute) {
        if (profile.isAdmin) return '/admin';
        if (profile.isTechnician) return '/technician';
        return '/dashboard';
      }
      if (isLoggedIn &&
          state.matchedLocation.startsWith('/admin') &&
          !profile.isAdmin) {
        return '/dashboard';
      }
      // Technician screens are for technicians (and admins) only.
      if (isLoggedIn &&
          state.matchedLocation.startsWith('/technician') &&
          !(profile.isTechnician || profile.isAdmin)) {
        return '/dashboard';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginPage()),
      GoRoute(path: '/signup', builder: (_, __) => const SignUpPage()),
      GoRoute(
          path: '/forgot-password',
          builder: (_, __) => const ForgotPasswordPage()),
      GoRoute(
          path: '/technician', builder: (_, __) => const TechnicianJobsPage()),
      GoRoute(
          path: '/calibration',
          builder: (_, __) => const GuidedCalibrationPage()),
      GoRoute(
          path: '/rewards', builder: (_, __) => const GoalsAndRewardsPage()),
      GoRoute(
          path: '/ground-truth',
          builder: (_, __) => const GroundTruthLoggerPage()),
      GoRoute(path: '/history', builder: (_, __) => const HistoryPage()),
      GoRoute(path: '/pairing', builder: (_, __) => const PairingPage()),
      GoRoute(
          path: '/home-settings', builder: (_, __) => const HomeSettingsPage()),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => ShellScaffold(child: child),
        routes: [
          GoRoute(
              path: '/dashboard',
              pageBuilder: (_, __) =>
                  const NoTransitionPage(child: DashboardPage())),
          GoRoute(
              path: '/recommendations',
              pageBuilder: (_, __) =>
                  const NoTransitionPage(child: RecommendationsPage())),
          GoRoute(
              path: '/alerts',
              pageBuilder: (_, __) =>
                  const NoTransitionPage(child: AlertsPage())),
          GoRoute(
            path: '/my-home',
            pageBuilder: (_, __) => const NoTransitionPage(child: MyHomePage()),
          ),
          GoRoute(
            path: '/complaints',
            pageBuilder: (_, __) =>
                const NoTransitionPage(child: ComplaintsPage()),
            routes: [
              GoRoute(
                  path: 'submit',
                  parentNavigatorKey: _rootNavigatorKey,
                  builder: (_, __) => const SubmitComplaintPage()),
              GoRoute(
                path: ':id',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (_, state) => ComplaintDetailPage(
                    complaintId: state.pathParameters['id']!),
              ),
            ],
          ),
          GoRoute(
              path: '/profile',
              pageBuilder: (_, __) =>
                  const NoTransitionPage(child: ProfilePage())),
        ],
      ),
      GoRoute(
        path: '/admin',
        builder: (_, __) => const AdminDashboardPage(),
        routes: [
          GoRoute(
              path: 'complaints',
              builder: (_, __) => const AdminComplaintsPage()),
        ],
      ),
    ],
  );
});
