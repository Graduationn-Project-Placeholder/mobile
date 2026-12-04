import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import '../config/data_source.dart';
import '../theme/app_colors.dart';

/// Global banner when sample data or full demo mode is active.
///
/// Always visible while sample domains are in use so readings cannot be
/// mistaken for live telemetry.
class DemoModeBanner extends StatelessWidget {
  const DemoModeBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final message = DataSourceConfig.bannerMessage(
      AppLocalizations.of(context)!,
    );
    if (message.isEmpty) return const SizedBox.shrink();

    final isHybrid = DataSourceConfig.isHybridMode;
    final color = isHybrid ? AppColors.teal : AppColors.amber;

    return Material(
      color: color.withOpacity(0.12),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isHybrid ? Icons.info_outline : Icons.science_outlined,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: color.withOpacity(0.95),
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
