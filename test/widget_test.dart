// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:smartgov_mobile/main.dart';
import 'package:smartgov_mobile/features/telemetry/presentation/telemetry_page.dart';

void main() {
  testWidgets('app opens on the telemetry dashboard',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: SmartGovApp()));

    expect(find.byType(TelemetryPage), findsOneWidget);
    expect(find.byIcon(Icons.show_chart), findsOneWidget);
  });

  testWidgets('report form validates fields and discloses unavailable delivery',
      (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: SmartGovApp()));
    await tester.tap(find.byIcon(Icons.shield_outlined));
    await tester.pumpAndSettle();

    final prepareButton = find.byType(ElevatedButton);
    await tester.tap(prepareButton);
    await tester.pumpAndSettle();
    expect(find.text('يرجى إدخال نوع المخالفة'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'مخالفة إدارية');
    await tester.enterText(fields.at(1), 'تفاصيل البلاغ');
    await tester.ensureVisible(prepareButton);
    await tester.tap(prepareButton);
    await tester.pump();

    expect(find.textContaining('غير متصلة بعد'), findsOneWidget);
  });
}
