import 'package:ecowatt/l10n/app_localizations.dart';

/// Form and input validators used across the app.
class Validators {
  Validators._();

  static String? email(String? value, AppLocalizations l10n) {
    if (value == null || value.trim().isEmpty) {
      return l10n.emailRequired;
    }
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailRegex.hasMatch(value.trim())) {
      return l10n.validEmail;
    }
    return null;
  }

  static String? password(String? value, AppLocalizations l10n) {
    if (value == null || value.isEmpty) {
      return l10n.passwordRequired;
    }
    if (value.length < 8) {
      return l10n.passwordMinLength;
    }
    if (!RegExp(r'[A-Za-z]').hasMatch(value)) {
      return l10n.passwordLetter;
    }
    if (!RegExp(r'[0-9]').hasMatch(value)) {
      return l10n.passwordNumber;
    }
    return null;
  }

  static String? confirmPassword(
    String? value,
    String original,
    AppLocalizations l10n,
  ) {
    if (value == null || value.isEmpty) {
      return l10n.confirmPasswordRequired;
    }
    if (value != original) {
      return l10n.passwordMismatch;
    }
    return null;
  }

  static String? required(
    String? value, {
    required String field,
    required AppLocalizations l10n,
  }) {
    if (value == null || value.trim().isEmpty) {
      return l10n.fieldRequired(field);
    }
    return null;
  }

  static String? minLength(
    String? value,
    int min, {
    required String field,
    required AppLocalizations l10n,
  }) {
    if (value == null || value.trim().length < min) {
      return l10n.fieldMinLength(field, min);
    }
    return null;
  }

  static String? maxLength(
    String? value,
    int max, {
    required String field,
    required AppLocalizations l10n,
  }) {
    if (value != null && value.length > max) {
      return l10n.fieldMaxLength(field, max);
    }
    return null;
  }
}
