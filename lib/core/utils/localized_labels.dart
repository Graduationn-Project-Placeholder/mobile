import 'package:ecowatt/l10n/app_localizations.dart';
import '../constants/app_constants.dart';
import '../../shared/models/complaint.dart';
import '../../shared/models/recommendation.dart';
import 'app_formatters.dart';

extension LocalizedLabels on AppLocalizations {
  String complaintStatusLabel(String status) => switch (status) {
        'submitted' => submitted,
        'in_progress' => inProgress,
        'fixed' => statusFixed,
        'rejected' => rejected,
        _ => status.replaceAll('_', ' '),
      };

  String complaintCategoryLabel(String category) => switch (category) {
        'power_outage' => categoryPowerOutage,
        'voltage' => categoryVoltage,
        'flickering' => categoryFlickering,
        'billing' => categoryBilling,
        'damaged_meter' => categoryDamagedMeter,
        'device_problem' => categoryDeviceProblem,
        'meter_issue' => categoryMeterIssue,
        _ => category.replaceAll('_', ' '),
      };

  String distributionAreaLabel(String area) => switch (area) {
        'North Cairo' => areaNorthCairo,
        'South Cairo' => areaSouthCairo,
        'Alexandria' => areaAlexandria,
        'Canal' => areaCanal,
        'North Delta' => areaNorthDelta,
        'South Delta' => areaSouthDelta,
        'Al Behira' => areaAlBehira,
        'Middle Egypt' => areaMiddleEgypt,
        'Upper Egypt' => areaUpperEgypt,
        _ => area,
      };

  String roleLabel(String role) => switch (role) {
        'user' => roleResident,
        'technician' => roleTechnician,
        'app_admin' => roleAdmin,
        _ => role,
      };

  String localizedDemoName(String name) => switch (name) {
        'App Admin' => demoAdminName,
        'Field Technician' => demoTechnicianName,
        'Home Owner' => demoHomeOwnerName,
        'Main Apartment' => mainApartment,
        _ => name,
      };

  String rewardLevelLabel(String name) => switch (name) {
        'Starter' => starterLevel,
        'Saver' => levelSaver,
        'Bronze' => levelBronze,
        'Silver' => levelSilver,
        'Gold' => levelGold,
        'Platinum' => levelPlatinum,
        _ => name,
      };

  String rewardBadgeLabel(String code) => switch (code) {
        'first_steps' => badgeFirstSteps,
        'first_saving' => badgeFirstSaving,
        'streak_7' => badgeSevenDays,
        'goal_met' => badgeGoalMet,
        'tip_master' => badgeTipMaster,
        'baseline_ace' => badgeBaselineAce,
        _ => code,
      };

  String priorityLabel(String priority) => switch (priority.toLowerCase()) {
        'high' => priorityHigh,
        'medium' => priorityMedium,
        'low' => priorityLow,
        _ => priority,
      };

  String applianceLabel(String name) => switch (name) {
        'Fridge' => applianceFridge,
        'Kettle' => applianceKettle,
        'Washing Machine' => applianceWashingMachine,
        'Electric Stove' => applianceElectricStove,
        'Inverter AC' => applianceInverterAc,
        _ => name,
      };

  String applianceKindLabel(String kind) => switch (kind) {
        'single' => applianceKindSingle,
        'multi_state' => applianceKindMultiState,
        'variable' => applianceKindVariable,
        _ => kind,
      };

  String recommendationTitle(Recommendation recommendation) {
    return switch (recommendation.ruleId) {
      'high_evening_baseline' => recommendationEveningTitle,
      'overnight_standby' => recommendationOvernightTitle,
      'repeated_morning_peak' => recommendationMorningTitle,
      _ => recommendation.title.isEmpty ? energyTip : recommendation.title,
    };
  }

  String recommendationReason(Recommendation recommendation) =>
      switch (recommendation.ruleId) {
        'high_evening_baseline' => recommendationEveningReason,
        'overnight_standby' => recommendationOvernightReason,
        'repeated_morning_peak' => recommendationMorningReason,
        _ => recommendation.reason,
      };

  String recommendationAction(Recommendation recommendation) =>
      switch (recommendation.ruleId) {
        'high_evening_baseline' => recommendationEveningAction,
        'overnight_standby' => recommendationOvernightAction,
        'repeated_morning_peak' => recommendationMorningAction,
        _ => recommendation.action,
      };

  String? recommendationBaseline(Recommendation recommendation) {
    final baseline = recommendation.baselineComparison;
    if (baseline == null) return null;

    switch (recommendation.ruleId) {
      case 'high_evening_baseline':
        final percent = RegExp(r'\+?(\d+(?:\.\d+)?)%').firstMatch(baseline);
        if (percent == null) return baseline;
        return baseline.contains('7-day')
            ? recommendationEveningBaseline(percent.group(1)!)
            : recommendationRecentEveningBaseline(percent.group(1)!);
      case 'overnight_standby':
        final current = RegExp(r'~([\d.]+)\s*A').firstMatch(baseline);
        if (current == null) return baseline;
        return recommendationOvernightBaseline(
          AppFormatters.numberWithUnit(
            double.parse(current.group(1)!),
            AppConstants.unitAmps,
            fractionDigits: 1,
            prefix: '~',
          ),
        );
      case 'repeated_morning_peak':
        final count = RegExp(r'on (\d+)').firstMatch(baseline);
        if (count == null) return baseline;
        return baseline.contains('last 5')
            ? recommendationMorningBaseline(int.parse(count.group(1)!))
            : recommendationRecentMorningBaseline(int.parse(count.group(1)!));
      default:
        return baseline;
    }
  }

  String localizedComplaintTitle(Complaint complaint) =>
      switch (complaint.referenceNumber) {
        'EW-2026-00041' => demoComplaintBillTitle,
        'EW-2026-00028' => demoComplaintMeterTitle,
        _ => complaint.title ==
                complaint.category.replaceAll('_', ' ').toUpperCase()
            ? complaintCategoryLabel(complaint.category)
            : complaint.title,
      };

  String localizedComplaintDescription(Complaint complaint) =>
      switch (complaint.referenceNumber) {
        'EW-2026-00041' => demoComplaintBillDescription,
        'EW-2026-00028' => demoComplaintMeterDescription,
        _ => complaint.description,
      };

  String? localizedComplaintResponse(Complaint complaint) =>
      switch (complaint.referenceNumber) {
        'EW-2026-00041' => demoComplaintBillResponse,
        'EW-2026-00028' => demoComplaintMeterResponse,
        _ => complaint.residentVisibleResponse,
      };

  String? localizedComplaintResolutionNote(Complaint complaint) =>
      switch (complaint.referenceNumber) {
        'EW-2026-00028' => demoComplaintMeterNote,
        _ => complaint.resolutionNotes,
      };

  String localizedErrorMessage(String message) {
    if (message.contains('Invalid credentials')) return invalidCredentials;
    if (message.contains('Sign-up failed')) return signUpFailed;
    return message;
  }
}
