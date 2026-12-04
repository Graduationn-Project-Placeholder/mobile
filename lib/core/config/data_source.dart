import 'app_config.dart';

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

  static String bannerMessage() {
    if (isFullDemo) {
      return 'Demonstration mode: sample data only. Configure SUPABASE_URL and SUPABASE_ANON_KEY for live mode.';
    }
    if (isHybridMode) {
      return 'Hybrid mode: live data active on verified domains; unverified domains use sample data.';
    }
    return '';
  }

  static String shortLabel(DataSource source) {
    switch (source) {
      case DataSource.sample:
        return 'SAMPLE';
      case DataSource.live:
        return 'LIVE';
      case DataSource.unavailable:
        return 'N/A';
    }
  }

  static String explanation(DataSource source) {
    switch (source) {
      case DataSource.sample:
        return 'Showing sample data. Readings here are illustrative.';
      case DataSource.live:
        return 'Showing live data from your home.';
      case DataSource.unavailable:
        return 'Live data is unavailable right now.';
    }
  }
}
