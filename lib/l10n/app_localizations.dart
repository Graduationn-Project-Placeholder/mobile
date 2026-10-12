import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SmartGov Platform'**
  String get appTitle;

  /// No description provided for @telemetry.
  ///
  /// In en, this message translates to:
  /// **'Telemetry'**
  String get telemetry;

  /// No description provided for @report.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get report;

  /// No description provided for @ethics.
  ///
  /// In en, this message translates to:
  /// **'Ethics'**
  String get ethics;

  /// No description provided for @alerts.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get alerts;

  /// No description provided for @energyTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Energy Telemetry'**
  String get energyTelemetry;

  /// No description provided for @monthlyUsage.
  ///
  /// In en, this message translates to:
  /// **'Monthly Usage'**
  String get monthlyUsage;

  /// No description provided for @dailyConsumption.
  ///
  /// In en, this message translates to:
  /// **'Daily Consumption (kWh)'**
  String get dailyConsumption;

  /// No description provided for @tier.
  ///
  /// In en, this message translates to:
  /// **'Tier {level} (1-7)'**
  String tier(String level);

  /// No description provided for @whistleblowingTitle.
  ///
  /// In en, this message translates to:
  /// **'Secure Whistleblowing'**
  String get whistleblowingTitle;

  /// No description provided for @reportIncident.
  ///
  /// In en, this message translates to:
  /// **'Report an Incident'**
  String get reportIncident;

  /// No description provided for @incidentType.
  ///
  /// In en, this message translates to:
  /// **'Incident Type'**
  String get incidentType;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @submitReport.
  ///
  /// In en, this message translates to:
  /// **'Prepare Report'**
  String get submitReport;

  /// No description provided for @reportPrivacyNotice.
  ///
  /// In en, this message translates to:
  /// **'This form does not send or store reports.'**
  String get reportPrivacyNotice;

  /// No description provided for @incidentTypeRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an incident type'**
  String get incidentTypeRequired;

  /// No description provided for @descriptionRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a description'**
  String get descriptionRequired;

  /// No description provided for @reportNotSent.
  ///
  /// In en, this message translates to:
  /// **'Report prepared. Secure submission is not connected yet.'**
  String get reportNotSent;

  /// No description provided for @ethicsTitle.
  ///
  /// In en, this message translates to:
  /// **'Ethics & Integrity'**
  String get ethicsTitle;

  /// No description provided for @codeOfConduct.
  ///
  /// In en, this message translates to:
  /// **'Code of Conduct'**
  String get codeOfConduct;

  /// No description provided for @transparencyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Transparency & Anti-Corruption Policy'**
  String get transparencyPolicy;

  /// No description provided for @alertsTitle.
  ///
  /// In en, this message translates to:
  /// **'System Alerts'**
  String get alertsTitle;

  /// No description provided for @alertOveruse.
  ///
  /// In en, this message translates to:
  /// **'High Energy Usage Detected'**
  String get alertOveruse;

  /// No description provided for @alertOveruseDesc.
  ///
  /// In en, this message translates to:
  /// **'Grid node 4B exceeded threshold by 18%.'**
  String get alertOveruseDesc;

  /// No description provided for @alertMaintenance.
  ///
  /// In en, this message translates to:
  /// **'Scheduled Maintenance'**
  String get alertMaintenance;

  /// No description provided for @alertMaintenanceDesc.
  ///
  /// In en, this message translates to:
  /// **'Sensor calibration scheduled for tomorrow at 02:00 UTC.'**
  String get alertMaintenanceDesc;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @dateRange.
  ///
  /// In en, this message translates to:
  /// **'Date Range'**
  String get dateRange;

  /// No description provided for @startDate.
  ///
  /// In en, this message translates to:
  /// **'Start Date'**
  String get startDate;

  /// No description provided for @endDate.
  ///
  /// In en, this message translates to:
  /// **'End Date'**
  String get endDate;

  /// No description provided for @aggregationLevel.
  ///
  /// In en, this message translates to:
  /// **'Aggregation Level'**
  String get aggregationLevel;

  /// No description provided for @hourly.
  ///
  /// In en, this message translates to:
  /// **'Hourly'**
  String get hourly;

  /// No description provided for @daily.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get daily;

  /// No description provided for @weekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get weekly;

  /// No description provided for @monthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get monthly;

  /// No description provided for @apply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get apply;

  /// No description provided for @noDataAvailable.
  ///
  /// In en, this message translates to:
  /// **'No data available'**
  String get noDataAvailable;

  /// No description provided for @darkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark Mode'**
  String get darkMode;

  /// No description provided for @presetRange.
  ///
  /// In en, this message translates to:
  /// **'Preset Range'**
  String get presetRange;

  /// No description provided for @today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// No description provided for @yesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// No description provided for @thisWeek.
  ///
  /// In en, this message translates to:
  /// **'This Week'**
  String get thisWeek;

  /// No description provided for @lastWeek.
  ///
  /// In en, this message translates to:
  /// **'Last Week'**
  String get lastWeek;

  /// No description provided for @thisMonth.
  ///
  /// In en, this message translates to:
  /// **'This Month'**
  String get thisMonth;

  /// No description provided for @lastMonth.
  ///
  /// In en, this message translates to:
  /// **'Last Month'**
  String get lastMonth;

  /// No description provided for @thisQuarter.
  ///
  /// In en, this message translates to:
  /// **'This Quarter'**
  String get thisQuarter;

  /// No description provided for @customRange.
  ///
  /// In en, this message translates to:
  /// **'Custom Range'**
  String get customRange;

  /// No description provided for @totalConsumption.
  ///
  /// In en, this message translates to:
  /// **'Total Consumption'**
  String get totalConsumption;

  /// No description provided for @averageConsumption.
  ///
  /// In en, this message translates to:
  /// **'Average Consumption'**
  String get averageConsumption;

  /// No description provided for @peakConsumption.
  ///
  /// In en, this message translates to:
  /// **'Peak Consumption'**
  String get peakConsumption;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
