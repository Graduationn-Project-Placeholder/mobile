import 'app_config.dart';
import 'package:ecowatt/l10n/app_localizations.dart';

enum DataSource { sample, live, unavailable }

class DataSourceConfig {
  DataSourceConfig._();

  static bool get authIsLive =>
      AppConfig.hasSupabaseConfig && !AppConfig.isDemoModeForced;

  // Per-domain live flags stay false until each repository has been verified
  // end-to-end on a real project (flutter run against Supabase). None of them
  // has had that run yet, so all flags are false: the app labels sample data
  // as sample instead of claiming live data it never fetched.
  static bool telemetryRepositoryTested = false;
  static bool complaintsRepositoryTested = false;
  static bool recommendationsRepositoryTested = false;
  static bool alertsRepositoryTested = false;
  static bool adminMetricsRepositoryTested = false;

  static DataSource get telemetry =>
      authIsLive && telemetryRepositoryTested ? DataSource.live : DataSource.sample;

  static DataSource get complaints =>
      authIsLive && complaintsRepositoryTested ? DataSource.live : DataSource.sample;

  static DataSource get recommendations =>
      authIsLive && recommendationsRepositoryTested ? DataSource.live : DataSource.sample;

  static DataSource get alerts =>
      authIsLive && alertsRepositoryTested ? DataSource.live : DataSource.sample;

  static DataSource get adminMetrics =>
      authIsLive && adminMetricsRepositoryTested ? DataSource.live : DataSource.sample;

  static bool get anySampleDataInUse {
    if (!authIsLive) return true;
    return !(telemetryRepositoryTested &&
        complaintsRepositoryTested &&
        recommendationsRepositoryTested &&
        alertsRepositoryTested &&
        adminMetricsRepositoryTested);
  }

  static bool get isFullDemo => AppConfig.isDemoMode;

  static bool get isHybridMode =>
      authIsLive && anySampleDataInUse && !AppConfig.isDemoModeForced;

  static String bannerMessage(AppLocalizations l10n) {
    if (isFullDemo) {
      return l10n.demoBannerMessage;
    }
    if (isHybridMode) {
      return l10n.hybridBannerMessage;
    }
    return '';
  }

  static String shortLabel(DataSource source, AppLocalizations l10n) {
    switch (source) {
      case DataSource.sample:
        return l10n.sampleDataLabel;
      case DataSource.live:
        return l10n.liveDataLabel;
      case DataSource.unavailable:
        return l10n.unavailableShortLabel;
    }
  }

  static String explanation(DataSource source, AppLocalizations l10n) {
    switch (source) {
      case DataSource.sample:
        return l10n.sampleDataExplanation;
      case DataSource.live:
        return l10n.liveDataExplanation;
      case DataSource.unavailable:
        return l10n.unavailableDataExplanation;
    }
  }
}
