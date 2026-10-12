// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'منصة الحكومة الذكية';

  @override
  String get telemetry => 'القياسات';

  @override
  String get report => 'بلاغ';

  @override
  String get ethics => 'الأخلاقيات';

  @override
  String get alerts => 'التنبيهات';

  @override
  String get energyTelemetry => 'قياسات الطاقة';

  @override
  String get monthlyUsage => 'الاستهلاك الشهري';

  @override
  String get dailyConsumption => 'الاستهلاك اليومي (ك.و.س)';

  @override
  String tier(String level) {
    return 'المستوى $level (1-7)';
  }

  @override
  String get whistleblowingTitle => 'الإبلاغ الآمن';

  @override
  String get reportIncident => 'تقديم بلاغ عن مخالفة';

  @override
  String get incidentType => 'نوع المخالفة';

  @override
  String get description => 'تفاصيل البلاغ';

  @override
  String get submitReport => 'تجهيز البلاغ';

  @override
  String get reportPrivacyNotice => 'هذا النموذج لا يرسل البلاغات أو يحفظها.';

  @override
  String get incidentTypeRequired => 'يرجى إدخال نوع المخالفة';

  @override
  String get descriptionRequired => 'يرجى إدخال تفاصيل البلاغ';

  @override
  String get reportNotSent =>
      'تم تجهيز البلاغ. خدمة الإرسال الآمن غير متصلة بعد.';

  @override
  String get ethicsTitle => 'الأخلاقيات والنزاهة';

  @override
  String get codeOfConduct => 'ميثاق السلوك المهني';

  @override
  String get transparencyPolicy => 'سياسة الشفافية ومكافحة الفساد';

  @override
  String get alertsTitle => 'تنبيهات النظام';

  @override
  String get alertOveruse => 'تم رصد استهلاك مرتفع للطاقة';

  @override
  String get alertOveruseDesc => 'تجاوزت العقدة 4B الحد المسموح به بنسبة 18%.';

  @override
  String get alertMaintenance => 'صيانة مجدولة';

  @override
  String get alertMaintenanceDesc =>
      'تم جدولة معايرة المستشعرات غداً الساعة 02:00 UTC.';

  @override
  String get filter => 'تصفية';

  @override
  String get dateRange => 'نطاق التاريخ';

  @override
  String get startDate => 'تاريخ البداية';

  @override
  String get endDate => 'تاريخ النهاية';

  @override
  String get aggregationLevel => 'مستوى التجميع';

  @override
  String get hourly => 'ساعي';

  @override
  String get daily => 'يومي';

  @override
  String get weekly => 'أسبوعي';

  @override
  String get monthly => 'شهري';

  @override
  String get apply => 'تطبيق';

  @override
  String get noDataAvailable => 'لا توجد بيانات متاحة';

  @override
  String get darkMode => 'الوضع الداكن';

  @override
  String get presetRange => 'النطاق المحدد مسبقًا';

  @override
  String get today => 'اليوم';

  @override
  String get yesterday => 'أمس';

  @override
  String get thisWeek => 'هذا الأسبوع';

  @override
  String get lastWeek => 'الأسبوع الماضي';

  @override
  String get thisMonth => 'هذا الشهر';

  @override
  String get lastMonth => 'الشهر الماضي';

  @override
  String get thisQuarter => 'هذا الربع';

  @override
  String get customRange => 'نطاق مخصص';

  @override
  String get totalConsumption => 'الاستهلاك الإجمالي';

  @override
  String get averageConsumption => 'الاستهلاك المتوسط';

  @override
  String get peakConsumption => 'الاستهلاك الأقصى';
}
