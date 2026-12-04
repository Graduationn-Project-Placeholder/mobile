import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum AppDateStyle { date, dateTime, monthDayTime, time, dayMonth }

class AppFormatters {
  AppFormatters._();

  static const _arabicDigitZero = 0x0660;
  static const _persianDigitZero = 0x06f0;

  static String number(num value, {int fractionDigits = 0}) {
    if (fractionDigits < 0) {
      throw ArgumentError.value(fractionDigits, 'fractionDigits');
    }
    final pattern = fractionDigits == 0
        ? '#,##0'
        : '#,##0.${List.filled(fractionDigits, '0').join()}';
    return NumberFormat(pattern, 'en').format(value);
  }

  static String numberWithUnit(
    num value,
    String unit, {
    int fractionDigits = 0,
    String prefix = '',
  }) {
    return '\u2066$prefix${number(value, fractionDigits: fractionDigits)} $unit\u2069';
  }

  static String date(
    BuildContext context,
    DateTime value, {
    required AppDateStyle style,
  }) {
    final locale = Localizations.localeOf(context).toString();
    final format = switch (style) {
      AppDateStyle.date => DateFormat.yMMMd(locale),
      AppDateStyle.dateTime => DateFormat.yMMMd(locale).add_Hm(),
      AppDateStyle.monthDayTime => DateFormat.MMMd(locale).add_Hm(),
      AppDateStyle.time => DateFormat.Hm(locale),
      AppDateStyle.dayMonth => DateFormat('d/M', locale),
    };
    return _westernizeDigits(format.format(value));
  }

  static String _westernizeDigits(String value) {
    return value.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
      final digit = match.group(0)!.runes.single;
      final westernDigit = digit <= _arabicDigitZero + 9
          ? digit - _arabicDigitZero
          : digit - _persianDigitZero;
      return String.fromCharCode(0x30 + westernDigit);
    });
  }
}
