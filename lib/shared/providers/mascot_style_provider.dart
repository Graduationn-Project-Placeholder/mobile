import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ecowatt/widgets/mascot_view.dart';

export 'package:ecowatt/widgets/mascot_view.dart' show MascotStyle;

const _mascotStyleKey = 'mascot_style';
const _legacyMascotStyleKey = 'ecowatt_mascot_style';

final mascotStyleProvider =
    StateNotifierProvider<MascotStyleNotifier, MascotStyle>(
  (ref) => MascotStyleNotifier(),
);

class MascotStyleNotifier extends StateNotifier<MascotStyle> {
  bool _selectionChanged = false;

  MascotStyleNotifier({
    MascotStyle initialStyle = MascotStyle.cuteClassic,
    bool loadPreferences = true,
  }) : super(initialStyle) {
    if (loadPreferences) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedStyle = prefs.getString(_mascotStyleKey);
      final legacyStyle =
          storedStyle == null ? prefs.getString(_legacyMascotStyleKey) : null;
      if (_selectionChanged) return;

      final styleName = storedStyle ?? legacyStyle;
      for (final style in MascotStyle.values) {
        if (style.name == styleName) {
          state = style;
          if (storedStyle == null && legacyStyle != null) {
            await prefs.setString(_mascotStyleKey, style.name);
          }
          return;
        }
      }

      final migratedStyle = switch (styleName) {
        'classic' => MascotStyle.cuteClassic,
        'redesign' => MascotStyle.headspaceModern,
        _ => null,
      };
      if (migratedStyle != null) {
        state = migratedStyle;
        await prefs.setString(_mascotStyleKey, migratedStyle.name);
      }
    } catch (error) {
      debugPrint('Unable to load saved mascot style: $error');
    }
  }

  Future<void> setStyle(MascotStyle style) async {
    final previousStyle = state;
    _selectionChanged = true;
    state = style;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_mascotStyleKey, style.name);
    } catch (_) {
      state = previousStyle;
      rethrow;
    }
  }
}
