class AppConstants {
  AppConstants._();

  static const String roleUser = 'user';
  static const String roleTechnician = 'technician';
  static const String roleAdmin = 'app_admin';

  static const String unitWatts = 'W';
  static const String unitKilowatts = 'kW';
  static const String unitAmps = 'A';
  static const String unitVolts = 'V';
  static const String unitKwh = 'kWh';
  static const String unitCurrency = 'EGP';

  static const String priorityHigh = 'high';
  static const String priorityMedium = 'medium';
  static const String priorityLow = 'low';

  static const String statusSubmitted = 'submitted';
  static const String statusInProgress = 'in_progress';
  static const String statusFixed = 'fixed';
  static const String statusRejected = 'rejected';

  static const List<String> complaintStatuses = [
    statusSubmitted,
    statusInProgress,
    statusFixed,
    statusRejected,
  ];

  static const Map<String, List<String>> complaintTransitions = {
    statusSubmitted: [statusInProgress],
    statusInProgress: [statusFixed, statusRejected],
    statusFixed: [],
    statusRejected: [],
  };

  static const List<String> complaintCategories = [
    'power_outage',
    'voltage',
    'flickering',
    'billing',
    'damaged_meter',
    'device_problem',
  ];

  static const List<String> distributionAreas = [
    'North Cairo',
    'South Cairo',
    'Alexandria',
    'Canal',
    'North Delta',
    'South Delta',
    'Al Behira',
    'Middle Egypt',
    'Upper Egypt',
  ];

  static const String demoDeviceId = '00000000-0000-0000-0000-000000000001';
  static const String demoHomeId = '00000000-0000-0000-0000-000000000002';

  static const String alertHighConsumption = 'high_demand_warning';
  static const String alertNewRecommendation = 'new_recommendation';
  static const String alertDeviceStatus = 'voltage_problem';
  static const String alertComplaintUpdate = 'complaint_status';
}
