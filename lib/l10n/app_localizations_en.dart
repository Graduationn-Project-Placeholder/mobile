// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SmartGov Platform';

  @override
  String get telemetry => 'Telemetry';

  @override
  String get report => 'Report';

  @override
  String get ethics => 'Ethics';

  @override
  String get alerts => 'Alerts';

  @override
  String get energyTelemetry => 'Energy Telemetry';

  @override
  String get monthlyUsage => 'Monthly Usage';

  @override
  String get dailyConsumption => 'Daily Consumption (kWh)';

  @override
  String tier(String level) {
    return 'Tier $level (1-7)';
  }

  @override
  String get whistleblowingTitle => 'Secure Whistleblowing';

  @override
  String get reportIncident => 'Report an Incident';

  @override
  String get incidentType => 'Incident Type';

  @override
  String get description => 'Description';

  @override
  String get submitReport => 'Prepare Report';

  @override
  String get reportPrivacyNotice => 'This form does not send or store reports.';

  @override
  String get incidentTypeRequired => 'Enter an incident type';

  @override
  String get descriptionRequired => 'Enter a description';

  @override
  String get reportNotSent =>
      'Report prepared. Secure submission is not connected yet.';

  @override
  String get ethicsTitle => 'Ethics & Integrity';

  @override
  String get codeOfConduct => 'Code of Conduct';

  @override
  String get transparencyPolicy => 'Transparency & Anti-Corruption Policy';

  @override
  String get alertsTitle => 'System Alerts';

  @override
  String get alertOveruse => 'High Energy Usage Detected';

  @override
  String get alertOveruseDesc => 'Grid node 4B exceeded threshold by 18%.';

  @override
  String get alertMaintenance => 'Scheduled Maintenance';

  @override
  String get alertMaintenanceDesc =>
      'Sensor calibration scheduled for tomorrow at 02:00 UTC.';

  @override
  String get filter => 'Filter';

  @override
  String get dateRange => 'Date Range';

  @override
  String get startDate => 'Start Date';

  @override
  String get endDate => 'End Date';

  @override
  String get aggregationLevel => 'Aggregation Level';

  @override
  String get hourly => 'Hourly';

  @override
  String get daily => 'Daily';

  @override
  String get weekly => 'Weekly';

  @override
  String get monthly => 'Monthly';

  @override
  String get apply => 'Apply';

  @override
  String get noDataAvailable => 'No data available';

  @override
  String get darkMode => 'Dark Mode';

  @override
  String get presetRange => 'Preset Range';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get thisWeek => 'This Week';

  @override
  String get lastWeek => 'Last Week';

  @override
  String get thisMonth => 'This Month';

  @override
  String get lastMonth => 'Last Month';

  @override
  String get thisQuarter => 'This Quarter';

  @override
  String get customRange => 'Custom Range';

  @override
  String get totalConsumption => 'Total Consumption';

  @override
  String get averageConsumption => 'Average Consumption';

  @override
  String get peakConsumption => 'Peak Consumption';
}
