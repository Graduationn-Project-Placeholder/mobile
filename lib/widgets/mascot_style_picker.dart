import 'package:flutter/material.dart';
import 'package:ecowatt/l10n/app_localizations.dart';

import 'package:ecowatt/widgets/mascot_view.dart';

class MascotStylePicker extends StatelessWidget {
  const MascotStylePicker({
    super.key,
    required this.selectedStyle,
    required this.onStyleChanged,
  });

  final MascotStyle selectedStyle;
  final ValueChanged<MascotStyle> onStyleChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final options = [
      (MascotStyle.cuteClassic, l10n.mascotStyleCuteClassic),
      (MascotStyle.cuteClassicFemale, l10n.mascotStyleCuteClassicFemale),
      (MascotStyle.headspaceModern, l10n.mascotStyleHeadspaceModern),
      (MascotStyle.headspacePonytail, l10n.mascotStyleHeadspacePonytail),
      (MascotStyle.glowingSpark, l10n.mascotStyleGlowingSpark),
    ];

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: options.map((entry) {
        final (style, label) = entry;
        final isSelected = style == selectedStyle;

        return GestureDetector(
          key: ValueKey('mascot-style-${style.name}'),
          onTap: () => onStyleChanged(style),
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isSelected
                  ? const Color(0xFF3A6AA8).withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color:
                    isSelected ? const Color(0xFF3A6AA8) : Colors.grey.shade300,
                width: 2,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 84,
                  height: 84,
                  child: MascotView(
                    style: style,
                    state: isSelected ? MascotState.saving : MascotState.normal,
                    semanticLabel: label,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
