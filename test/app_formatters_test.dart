import 'package:ecowatt/core/utils/app_formatters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('numberWithUnit keeps Western digits and isolates number before unit',
      () {
    expect(
      AppFormatters.numberWithUnit(1234.5, 'kWh', fractionDigits: 2),
      '\u20661,234.50 kWh\u2069',
    );
  });

  testWidgets('date formatting follows the current app locale', (tester) async {
    late String formatted;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) {
            formatted = AppFormatters.date(
              context,
              DateTime(2026, 1, 5),
              style: AppDateStyle.date,
            );
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(formatted, contains('يناير'));
    expect(formatted, contains('2026'));
  });
}
