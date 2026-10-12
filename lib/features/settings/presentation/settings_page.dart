import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLocale = ref.watch(localeProvider);
    final isArabic = currentLocale == 'ar';
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(isArabic ? 'الإعدادات والحساب' : 'Settings & Profile'),
      ),
      body: _buildGlassmorphismContainer(
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            _buildSettingsListTileGlassmorphic(
              leading: const Icon(Icons.language),
              title: Text(isArabic ? 'لغة التطبيق' : 'App Language'),
              subtitle: Text(isArabic ? 'العربية' : 'English'),
              trailing: DropdownButton<String>(
                value: currentLocale,
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(
                    value: 'en',
                    child: Text('English'),
                  ),
                  DropdownMenuItem(
                    value: 'ar',
                    child: Text('العربية'),
                  ),
                ],
                onChanged: (String? newLocale) {
                  if (newLocale != null) {
                    ref.read(localeProvider.notifier).state = newLocale;
                  }
                },
              ),
              context: context,
            ),
          ],
        ),
        context: context,
      ),
    );
  }

  Widget _buildSettingsListTileGlassmorphic({
    required Widget leading,
    required Widget title,
    required Widget subtitle,
    required Widget trailing,
    required BuildContext context,
  }) {
    return _buildGlassmorphismContainer(
      child: ListTile(
        leading: leading,
        title: title,
        subtitle: subtitle,
        trailing: trailing,
      ),
      context: context,
    );
  }

  Widget _buildGlassmorphismContainer({required Widget child, required BuildContext context}) {
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;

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