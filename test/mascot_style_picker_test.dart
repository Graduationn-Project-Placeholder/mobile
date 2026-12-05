import 'package:ecowatt/widgets/mascot_style_picker.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:ecowatt/shared/providers/mascot_style_provider.dart';
import 'package:ecowatt/widgets/mascot_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('picker previews all styles and saves the selected style',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => MascotStylePicker(
                selectedStyle: ref.watch(mascotStyleProvider),
                onStyleChanged: (style) async {
                  await ref.read(mascotStyleProvider.notifier).setStyle(style);
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(MascotView), findsNWidgets(5));
    expect(
      find.byKey(const ValueKey('mascot-style-cuteClassic')),
      findsOneWidget,
    );
    BoxDecoration styleDecoration(String styleName) {
      final container = tester.widget<AnimatedContainer>(
        find.descendant(
          of: find.byKey(ValueKey('mascot-style-$styleName')),
          matching: find.byType(AnimatedContainer),
        ),
      );
      return container.decoration! as BoxDecoration;
    }

    expect(
      styleDecoration(MascotStyle.cuteClassic.name).color,
      const Color(0xFF3A6AA8).withValues(alpha: 0.12),
    );

    await tester.tap(
      find.byKey(const ValueKey('mascot-style-headspaceModern')),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      styleDecoration(MascotStyle.headspaceModern.name).color,
      const Color(0xFF3A6AA8).withValues(alpha: 0.12),
    );

    expect(
      (await SharedPreferences.getInstance()).getString('mascot_style'),
      MascotStyle.headspaceModern.name,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => MascotStylePicker(
                selectedStyle: ref.watch(mascotStyleProvider),
                onStyleChanged: (style) async {
                  await ref.read(mascotStyleProvider.notifier).setStyle(style);
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.byKey(const ValueKey('mascot-style-headspaceModern')),
      findsOneWidget,
    );
    expect(
      styleDecoration(MascotStyle.headspaceModern.name).color,
      const Color(0xFF3A6AA8).withValues(alpha: 0.12),
    );
  });

  testWidgets('legacy style preferences map to current mascot styles',
      (tester) async {
    const legacyStyles = {
      'classic': MascotStyle.cuteClassic,
      'redesign': MascotStyle.headspaceModern,
    };

    for (final entry in legacyStyles.entries) {
      SharedPreferences.setMockInitialValues({
        'ecowatt_mascot_style': entry.key,
      });
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(entry.key),
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) =>
                  Text(ref.watch(mascotStyleProvider).name),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text(entry.value.name), findsOneWidget);
      expect(
        (await SharedPreferences.getInstance()).getString('mascot_style'),
        entry.value.name,
      );
    }
  });
}
