import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/presentation/login_page.dart';
import 'service_detail_page.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SmartGov Overview'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await AuthService().logout();
              if (context.mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginPage()),
                );
              }
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            int crossAxisCount = constraints.maxWidth > 600 ? 3 : 2;
            return GridView.count(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              children: [
                _buildGlassmorphicCard(
                  context,
                  'Energy Telemetry',
                  'Tariff Tiers 1–7 Tracking',
                  Icons.electric_meter_outlined,
                  AppTheme.darkGreen,
                ),
                _buildGlassmorphicCard(
                  context,
                  'Whistleblowing',
                  'Incident Reporting',
                  Icons.report_problem_outlined,
                  AppTheme.midnightGreen,
                ),
                _buildGlassmorphicCard(
                  context,
                  'Ethics & Gamification',
                  'Courses & Badges',
                  Icons.school_outlined,
                  AppTheme.mossGreen,
                ),
                _buildGlassmorphicCard(
                  context,
                  'System Alerts',
                  'Grid & Usage Notifications',
                  Icons.add_alert_outlined,
                  const Color(0xFFC0392B),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildGlassmorphicCard(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    Color accentColor,
  ) {
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return _buildGlassmorphismContainer(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ServiceDetailPage(
                  title: title,
                  subtitle: subtitle,
                  color: accentColor,
                ),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 36, color: accentColor),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isDarkMode ? Colors.white : accentColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: isDarkMode ? Colors.white70 : AppTheme.midnightGreen,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGlassmorphismContainer({required Widget child}) {
    final bool isDarkMode = Theme.of(child.context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: isDarkMode ? 10 : 5,
          sigmaY: isDarkMode ? 10 : 5,
        ),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDarkMode
                  ? [
                      Colors.black.withValues(alpha: 0.3),
                      Colors.black.withValues(alpha: 0.1),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.7),
                      Colors.white.withValues(alpha: 0.4),
                    ],
            ),
            border: Border.all(
              color: isDarkMode
                  ? Colors.white.withValues(alpha: 0.2)
                  : Colors.black.withValues(alpha: 0.1),
              width: 1.5,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}