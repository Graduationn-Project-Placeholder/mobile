import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:ecowatt/l10n/app_localizations_en.dart';
import 'package:ecowatt/widgets/mascot_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('MascotView builds every style and state without errors',
      (tester) async {
    for (final style in MascotStyle.values) {
      for (final state in MascotState.values) {
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Center(
              child: SizedBox(
                width: 120,
                child: MascotView(state: state, style: style),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(MascotView), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('MascotView shows localized bubbles and semantic labels',
      (tester) async {
    final l10n = AppLocalizationsEn();
    final messages = {
      MascotState.normal: l10n.mascotBubbleNormal,
      MascotState.saving: l10n.mascotBubbleDoingWell,
      MascotState.overuse: l10n.mascotBubbleUsingTooMuch,
      MascotState.dead: l10n.mascotBubbleDead,
      MascotState.reward: l10n.mascotBubbleReward,
    };
    final labels = {
      MascotState.normal: l10n.mascotStateNormal,
      MascotState.saving: l10n.mascotStateDoingWell,
      MascotState.overuse: l10n.mascotStateUsingTooMuch,
      MascotState.dead: l10n.mascotStateDead,
      MascotState.reward: l10n.mascotStateReward,
    };

    for (final state in MascotState.values) {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Center(
            child: SizedBox(
              width: 180,
              child: MascotView(state: state, showBubble: true),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text(messages[state]!), findsOneWidget);

      final semanticLabel = '${labels[state]}. ${messages[state]}';
      final semantics = tester.widget<Semantics>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.label == semanticLabel,
        ),
      );
      expect(semantics.properties.label, semanticLabel);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('tapping an interactive mascot zooms and returns to rest',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Center(
          child: SizedBox(
            width: 180,
            child: MascotView(
              state: MascotState.normal,
              interactive: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final gestureFinder = find.descendant(
      of: find.byType(MascotView),
      matching: find.byType(GestureDetector),
    );
    expect(tester.widget<GestureDetector>(gestureFinder).onTap, isNotNull);
    await tester.tap(gestureFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    var transform = tester.widget<Transform>(
      find.descendant(
        of: find.byType(MascotView),
        matching: find.byType(Transform),
      ),
    );
    expect(transform.transform.storage[0], greaterThan(1.1));

    await tester.pump(const Duration(milliseconds: 500));
    transform = tester.widget<Transform>(
      find.descendant(
        of: find.byType(MascotView),
        matching: find.byType(Transform),
      ),
    );
    expect(transform.transform.storage[0], lessThan(1.05));
  });

  testWidgets('long press displays a wink until the press ends',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Center(
          child: SizedBox(
            width: 180,
            child: MascotView(
              state: MascotState.normal,
              interactive: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(MascotView)),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      find.byKey(const ValueKey('mascot-expression-winking')),
      findsOneWidget,
    );

    await gesture.up();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('mascot-expression-winking')),
      findsNothing,
    );
  });
}
