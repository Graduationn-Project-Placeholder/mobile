import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import '../config/data_source.dart';
import '../theme/app_colors.dart';

/// Compact chip that marks a value or section as sample / live / unavailable.
class SampleDataBadge extends StatelessWidget {
  final DataSource source;
  final bool compact;

  const SampleDataBadge({
    super.key,
    this.source = DataSource.sample,
    this.compact = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final Color color;
    switch (source) {
      case DataSource.sample:
        color = AppColors.amber;
        break;
      case DataSource.live:
        color = AppColors.green;
        break;
      case DataSource.unavailable:
        color = AppColors.textMutedLight;
        break;
    }

    return Tooltip(
      message: DataSourceConfig.explanation(source, l10n),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 10,
          vertical: compact ? 2 : 4,
        ),
        decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withOpacity(0.35)),
        ),
        child: Text(
          DataSourceConfig.shortLabel(source, l10n),
          style: TextStyle(
            fontSize: compact ? 10 : 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: color,
          ),
        ),
      ),
    );
  }
}

/// Inline caption under charts / lists.
class SampleDataCaption extends StatelessWidget {
  final DataSource source;

  const SampleDataCaption({super.key, required this.source});

  @override
  Widget build(BuildContext context) {
    if (source == DataSource.live) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          SampleDataBadge(source: source),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              DataSourceConfig.explanation(source, l10n),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textMutedLight,
                    fontSize: 11,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
