/// Application configuration.
///
/// Supabase credentials MUST be supplied via `--dart-define` or a local
/// untracked `.env` / secrets file that is never committed.
///
/// Example launch:
/// ```
/// flutter run \
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///   --dart-define=SUPABASE_ANON_KEY=eyJhbGciOi...
/// ```
///
/// Force demonstration mode even with credentials:
/// ```
/// flutter run --dart-define=DEMO_MODE=true
/// ```
class AppConfig {
  AppConfig._();

  static const String appName = 'EcoWatt';
  static const String appVersion = '1.0.0';

  /// Public Supabase project URL (safe to ship in client).
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  /// Public / anon key only. NEVER put the service-role key here.
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  /// Explicit override from `--dart-define=DEMO_MODE=true|false`.
  static const String _demoModeDefine = String.fromEnvironment(
    'DEMO_MODE',
    defaultValue: '',
  );

  /// True when DEMO_MODE=true was passed (even if Supabase is configured).
  static bool get isDemoModeForced => _demoModeDefine == 'true';

  /// True when DEMO_MODE=false was passed (use live paths if credentials exist).
  static bool get isDemoModeExplicitlyDisabled => _demoModeDefine == 'false';

  /// Full demonstration mode: fake auth + sample data.
  ///
  /// Active when forced, or when credentials are missing (unless explicitly disabled
  /// with DEMO_MODE=false, which still cannot invent a backend).
  static bool get isDemoMode {
    if (isDemoModeForced) return true;
    if (isDemoModeExplicitlyDisabled) {
      // Still demo if there is nothing to connect to.
      return !hasSupabaseConfig;
    }
    return !hasSupabaseConfig;
  }

  static bool get hasSupabaseConfig =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Telemetry ingestion endpoint path (relative to Supabase functions or
  /// a dedicated edge function). Documented for ESP32 firmware.
  static const String telemetryIngestPath = '/functions/v1/ingest-telemetry';

  static const Duration sessionCheckInterval = Duration(minutes: 5);
  static const int maxComplaintAttachmentMb = 5;

  /// Handoff item 12: a complaint carries at most 3 photos. Migration 003
  /// refuses a fourth one with a trigger on storage.objects, and the app keeps
  /// the same number so the person is told before anything uploads.
  static const int maxComplaintPhotos = 3;
  static const List<String> allowedAttachmentExtensions = [
    'jpg',
    'jpeg',
    'png',
    'pdf',
  ];

  /// Optional demo admin login, only accepted when the [isDemoMode] auth path
  /// runs. Supplied at launch, never committed:
  /// ```
  /// flutter run \
  ///   --dart-define=DEMO_ADMIN_EMAIL=... \
  ///   --dart-define=DEMO_ADMIN_PASSWORD=...
  /// ```
  /// Without both values there is no demo admin login.
  static const String demoAdminEmail = String.fromEnvironment(
    'DEMO_ADMIN_EMAIL',
    defaultValue: '',
  );
  static const String demoAdminPassword = String.fromEnvironment(
    'DEMO_ADMIN_PASSWORD',
    defaultValue: '',
  );

  static bool get hasDemoAdmin =>
      demoAdminEmail.isNotEmpty && demoAdminPassword.isNotEmpty;
}
