import 'package:ecowatt/core/utils/mascot_state.dart';
import 'package:ecowatt/shared/widgets/mascot_view.dart';
import 'package:ecowatt/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('MascotView builds every state without errors', (tester) async {
    for (final state in MascotState.values) {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Center(
            child: SizedBox(
              width: 120,
              child: MascotView(state: state),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(MascotView), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('MascotView displays a localized bubble for each state',
      (tester) async {
    const messages = {
      MascotState.normal: 'Everything looks steady.',
      MascotState.doingWell: "You're using less than usual. Nice!",
      MascotState.usingTooMuch: 'Power is running high right now.',
      MascotState.dead: "I can't see your meter.",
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
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('tapping an interactive mascot zooms and returns to rest',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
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
}
