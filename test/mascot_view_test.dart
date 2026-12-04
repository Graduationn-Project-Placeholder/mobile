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
}
