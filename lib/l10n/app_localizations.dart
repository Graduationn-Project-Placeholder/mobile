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

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'EcoWatt'**
  String get appName;

  /// No description provided for @mascotStateNormal.
  ///
  /// In en, this message translates to:
  /// **'EcoWatt mascot: steady'**
  String get mascotStateNormal;

  /// No description provided for @mascotStateDoingWell.
  ///
  /// In en, this message translates to:
  /// **'EcoWatt mascot: doing well'**
  String get mascotStateDoingWell;

  /// No description provided for @mascotStateUsingTooMuch.
  ///
  /// In en, this message translates to:
  /// **'EcoWatt mascot: high energy use'**
  String get mascotStateUsingTooMuch;

  /// No description provided for @mascotStateDead.
  ///
  /// In en, this message translates to:
  /// **'EcoWatt mascot: no recent reading'**
  String get mascotStateDead;

  /// No description provided for @mascotStateReward.
  ///
  /// In en, this message translates to:
  /// **'EcoWatt mascot: celebrating a goal'**
  String get mascotStateReward;

  /// No description provided for @mascotBubbleNormal.
  ///
  /// In en, this message translates to:
  /// **'Everything looks steady.'**
  String get mascotBubbleNormal;

  /// No description provided for @mascotBubbleDoingWell.
  ///
  /// In en, this message translates to:
  /// **'You\'re using less than usual. Nice!'**
  String get mascotBubbleDoingWell;

  /// No description provided for @mascotBubbleUsingTooMuch.
  ///
  /// In en, this message translates to:
  /// **'Power is running high right now.'**
  String get mascotBubbleUsingTooMuch;

  /// No description provided for @mascotBubbleDead.
  ///
  /// In en, this message translates to:
  /// **'I can\'t see your meter.'**
  String get mascotBubbleDead;

  /// No description provided for @mascotBubbleReward.
  ///
  /// In en, this message translates to:
  /// **'We did it! Your goal is achieved.'**
  String get mascotBubbleReward;

  /// No description provided for @mascotAppearance.
  ///
  /// In en, this message translates to:
  /// **'Mascot'**
  String get mascotAppearance;

  /// No description provided for @mascotStyleClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get mascotStyleClassic;

  /// No description provided for @mascotStyleRedesign.
  ///
  /// In en, this message translates to:
  /// **'Redesign'**
  String get mascotStyleRedesign;

  /// No description provided for @mascotStyleSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get mascotStyleSelected;

  /// No description provided for @mascotStyleSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save your mascot style. Please try again.'**
  String get mascotStyleSaveFailed;

  /// No description provided for @profileAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get profileAppearance;

  /// No description provided for @mascotStyleCuteClassic.
  ///
  /// In en, this message translates to:
  /// **'Classic'**
  String get mascotStyleCuteClassic;

  /// No description provided for @mascotStyleCuteClassicFemale.
  ///
  /// In en, this message translates to:
  /// **'Classic Female'**
  String get mascotStyleCuteClassicFemale;

  /// No description provided for @mascotStyleHeadspaceModern.
  ///
  /// In en, this message translates to:
  /// **'Afro Bold'**
  String get mascotStyleHeadspaceModern;

  /// No description provided for @mascotStyleHeadspacePonytail.
  ///
  /// In en, this message translates to:
  /// **'Ponytail'**
  String get mascotStyleHeadspacePonytail;

  /// No description provided for @mascotStyleGlowingSpark.
  ///
  /// In en, this message translates to:
  /// **'Spark ⚡'**
  String get mascotStyleGlowingSpark;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Smart Digital Governance Platform'**
  String get tagline;

  /// No description provided for @login.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get login;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get signUp;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPassword;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @resetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get resetPassword;

  /// No description provided for @sendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get sendResetLink;

  /// No description provided for @fullName.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get fullName;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account?'**
  String get alreadyHaveAccount;

  /// No description provided for @dontHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account?'**
  String get dontHaveAccount;

  /// No description provided for @dashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get dashboard;

  /// No description provided for @recommendations.
  ///
  /// In en, this message translates to:
  /// **'Recommendations'**
  String get recommendations;

  /// No description provided for @tips.
  ///
  /// In en, this message translates to:
  /// **'Tips'**
  String get tips;

  /// No description provided for @alerts.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get alerts;

  /// No description provided for @complaints.
  ///
  /// In en, this message translates to:
  /// **'Complaints'**
  String get complaints;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @admin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get admin;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @currentReading.
  ///
  /// In en, this message translates to:
  /// **'Current reading'**
  String get currentReading;

  /// No description provided for @energyConsumption.
  ///
  /// In en, this message translates to:
  /// **'Energy consumption'**
  String get energyConsumption;

  /// No description provided for @historicalTrends.
  ///
  /// In en, this message translates to:
  /// **'Historical trends'**
  String get historicalTrends;

  /// No description provided for @dailySummary.
  ///
  /// In en, this message translates to:
  /// **'Daily summary'**
  String get dailySummary;

  /// No description provided for @monthlySummary.
  ///
  /// In en, this message translates to:
  /// **'Monthly summary'**
  String get monthlySummary;

  /// No description provided for @highConsumption.
  ///
  /// In en, this message translates to:
  /// **'High consumption'**
  String get highConsumption;

  /// No description provided for @deviceStatus.
  ///
  /// In en, this message translates to:
  /// **'Device status'**
  String get deviceStatus;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @disconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get disconnected;

  /// No description provided for @demoMode.
  ///
  /// In en, this message translates to:
  /// **'Demonstration mode'**
  String get demoMode;

  /// No description provided for @demoModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Sample data only. Not live sensor readings.'**
  String get demoModeDescription;

  /// No description provided for @submitComplaint.
  ///
  /// In en, this message translates to:
  /// **'Submit complaint'**
  String get submitComplaint;

  /// No description provided for @complaintCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get complaintCategory;

  /// No description provided for @complaintTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get complaintTitle;

  /// No description provided for @complaintDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get complaintDescription;

  /// No description provided for @complaintStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get complaintStatus;

  /// No description provided for @referenceNumber.
  ///
  /// In en, this message translates to:
  /// **'Reference number'**
  String get referenceNumber;

  /// No description provided for @submitted.
  ///
  /// In en, this message translates to:
  /// **'Submitted'**
  String get submitted;

  /// No description provided for @underReview.
  ///
  /// In en, this message translates to:
  /// **'Under review'**
  String get underReview;

  /// No description provided for @inProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get inProgress;

  /// No description provided for @resolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get resolved;

  /// No description provided for @rejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get rejected;

  /// No description provided for @closed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get closed;

  /// No description provided for @markAsRead.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get markAsRead;

  /// No description provided for @acknowledge.
  ///
  /// In en, this message translates to:
  /// **'Acknowledge'**
  String get acknowledge;

  /// No description provided for @complete.
  ///
  /// In en, this message translates to:
  /// **'Mark complete'**
  String get complete;

  /// No description provided for @priority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get priority;

  /// No description provided for @high.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get high;

  /// No description provided for @medium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get medium;

  /// No description provided for @low.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get low;

  /// No description provided for @noData.
  ///
  /// In en, this message translates to:
  /// **'No data available'**
  String get noData;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @exportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get exportCsv;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @light.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get light;

  /// No description provided for @dark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get dark;

  /// No description provided for @system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get system;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @errorOccurred.
  ///
  /// In en, this message translates to:
  /// **'An error occurred'**
  String get errorOccurred;

  /// No description provided for @sessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Please log in again.'**
  String get sessionExpired;

  /// No description provided for @invalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password'**
  String get invalidCredentials;

  /// No description provided for @emailAlreadyRegistered.
  ///
  /// In en, this message translates to:
  /// **'This email is already registered'**
  String get emailAlreadyRegistered;

  /// No description provided for @passwordResetSent.
  ///
  /// In en, this message translates to:
  /// **'Password reset email sent. Check your inbox.'**
  String get passwordResetSent;

  /// No description provided for @welcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get welcomeBack;

  /// No description provided for @getStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started with EcoWatt'**
  String get getStarted;

  /// No description provided for @power.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get power;

  /// No description provided for @energy.
  ///
  /// In en, this message translates to:
  /// **'Energy'**
  String get energy;

  /// No description provided for @voltage.
  ///
  /// In en, this message translates to:
  /// **'Voltage'**
  String get voltage;

  /// No description provided for @current.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get current;

  /// No description provided for @lastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated'**
  String get lastUpdated;

  /// No description provided for @viewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get viewAll;

  /// No description provided for @adminDashboard.
  ///
  /// In en, this message translates to:
  /// **'Admin dashboard'**
  String get adminDashboard;

  /// No description provided for @users.
  ///
  /// In en, this message translates to:
  /// **'Users'**
  String get users;

  /// No description provided for @reports.
  ///
  /// In en, this message translates to:
  /// **'Reports'**
  String get reports;

  /// No description provided for @complaintManagement.
  ///
  /// In en, this message translates to:
  /// **'Complaint management'**
  String get complaintManagement;

  /// No description provided for @addResponse.
  ///
  /// In en, this message translates to:
  /// **'Add response'**
  String get addResponse;

  /// No description provided for @internalNote.
  ///
  /// In en, this message translates to:
  /// **'Internal note'**
  String get internalNote;

  /// No description provided for @residentResponse.
  ///
  /// In en, this message translates to:
  /// **'Response to resident'**
  String get residentResponse;

  /// No description provided for @changeStatus.
  ///
  /// In en, this message translates to:
  /// **'Change status'**
  String get changeStatus;

  /// No description provided for @noComplaints.
  ///
  /// In en, this message translates to:
  /// **'No complaints yet'**
  String get noComplaints;

  /// No description provided for @noAlerts.
  ///
  /// In en, this message translates to:
  /// **'No alerts'**
  String get noAlerts;

  /// No description provided for @noRecommendations.
  ///
  /// In en, this message translates to:
  /// **'No recommendations'**
  String get noRecommendations;

  /// No description provided for @actualMeasurement.
  ///
  /// In en, this message translates to:
  /// **'Actual measurement'**
  String get actualMeasurement;

  /// No description provided for @calculatedValue.
  ///
  /// In en, this message translates to:
  /// **'Calculated value'**
  String get calculatedValue;

  /// No description provided for @estimate.
  ///
  /// In en, this message translates to:
  /// **'Estimate'**
  String get estimate;

  /// No description provided for @unavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get unavailable;

  /// No description provided for @emailRequired.
  ///
  /// In en, this message translates to:
  /// **'Email is required'**
  String get emailRequired;

  /// No description provided for @validEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get validEmail;

  /// No description provided for @passwordRequired.
  ///
  /// In en, this message translates to:
  /// **'Password is required'**
  String get passwordRequired;

  /// No description provided for @passwordMinLength.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters'**
  String get passwordMinLength;

  /// No description provided for @passwordLetter.
  ///
  /// In en, this message translates to:
  /// **'Password must contain at least one letter'**
  String get passwordLetter;

  /// No description provided for @passwordNumber.
  ///
  /// In en, this message translates to:
  /// **'Password must contain at least one number'**
  String get passwordNumber;

  /// No description provided for @confirmPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Please confirm your password'**
  String get confirmPasswordRequired;

  /// No description provided for @passwordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordMismatch;

  /// No description provided for @fieldRequired.
  ///
  /// In en, this message translates to:
  /// **'{field} is required'**
  String fieldRequired(Object field);

  /// No description provided for @recommendationRecentEveningBaseline.
  ///
  /// In en, this message translates to:
  /// **'{percent}% vs recent evening median'**
  String recommendationRecentEveningBaseline(Object percent);

  /// No description provided for @fieldMinLength.
  ///
  /// In en, this message translates to:
  /// **'{field} must be at least {min} characters'**
  String fieldMinLength(Object field, int min);

  /// No description provided for @recommendationRecentMorningBaseline.
  ///
  /// In en, this message translates to:
  /// **'Peak cluster on {count} recent mornings'**
  String recommendationRecentMorningBaseline(int count);

  /// No description provided for @fieldMaxLength.
  ///
  /// In en, this message translates to:
  /// **'{field} must be at most {max} characters'**
  String fieldMaxLength(Object field, int max);

  /// No description provided for @passwordHelp.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters, with a letter and a number'**
  String get passwordHelp;

  /// No description provided for @joinEcoWatt.
  ///
  /// In en, this message translates to:
  /// **'Join {appName}'**
  String joinEcoWatt(Object appName);

  /// No description provided for @signupDescription.
  ///
  /// In en, this message translates to:
  /// **'Monitor energy, receive recommendations, and submit governance complaints.'**
  String get signupDescription;

  /// No description provided for @demoLoginHelp.
  ///
  /// In en, this message translates to:
  /// **'Any email/password works for a resident.\nUse {email} / {password} for admin.\nThese credentials only work when Supabase is not configured.'**
  String demoLoginHelp(Object email, Object password);

  /// No description provided for @signingIn.
  ///
  /// In en, this message translates to:
  /// **'Signing in…'**
  String get signingIn;

  /// No description provided for @creatingAccount.
  ///
  /// In en, this message translates to:
  /// **'Creating account…'**
  String get creatingAccount;

  /// No description provided for @signUpFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign-up failed'**
  String get signUpFailed;

  /// No description provided for @checkInbox.
  ///
  /// In en, this message translates to:
  /// **'Check your inbox'**
  String get checkInbox;

  /// No description provided for @resetEmailSentFor.
  ///
  /// In en, this message translates to:
  /// **'If an account exists for {email}, a password reset link has been sent.'**
  String resetEmailSentFor(Object email);

  /// No description provided for @backToLogin.
  ///
  /// In en, this message translates to:
  /// **'Back to login'**
  String get backToLogin;

  /// No description provided for @resetPasswordInstructions.
  ///
  /// In en, this message translates to:
  /// **'Enter the email associated with your account and we will send a reset link.'**
  String get resetPasswordInstructions;

  /// No description provided for @demoBannerMessage.
  ///
  /// In en, this message translates to:
  /// **'Demonstration mode: sample data only. Configure SUPABASE_URL and SUPABASE_ANON_KEY for live mode.'**
  String get demoBannerMessage;

  /// No description provided for @hybridBannerMessage.
  ///
  /// In en, this message translates to:
  /// **'Hybrid mode: live data active on verified domains; unverified domains use sample data.'**
  String get hybridBannerMessage;

  /// No description provided for @sampleDataLabel.
  ///
  /// In en, this message translates to:
  /// **'SAMPLE'**
  String get sampleDataLabel;

  /// No description provided for @liveDataLabel.
  ///
  /// In en, this message translates to:
  /// **'LIVE'**
  String get liveDataLabel;

  /// No description provided for @unavailableShortLabel.
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get unavailableShortLabel;

  /// No description provided for @sampleDataExplanation.
  ///
  /// In en, this message translates to:
  /// **'Showing sample data. Readings here are illustrative.'**
  String get sampleDataExplanation;

  /// No description provided for @liveDataExplanation.
  ///
  /// In en, this message translates to:
  /// **'Showing live data from your home.'**
  String get liveDataExplanation;

  /// No description provided for @unavailableDataExplanation.
  ///
  /// In en, this message translates to:
  /// **'Live data is unavailable right now.'**
  String get unavailableDataExplanation;

  /// No description provided for @adminNoComplaints.
  ///
  /// In en, this message translates to:
  /// **'No complaints'**
  String get adminNoComplaints;

  /// No description provided for @noComplaintsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Complaints submitted by residents will appear here.'**
  String get noComplaintsSubtitle;

  /// No description provided for @allStatuses.
  ///
  /// In en, this message translates to:
  /// **'All statuses'**
  String get allStatuses;

  /// No description provided for @statusPrefix.
  ///
  /// In en, this message translates to:
  /// **'Status: {status}'**
  String statusPrefix(Object status);

  /// No description provided for @internalNotePrivate.
  ///
  /// In en, this message translates to:
  /// **'Internal note (not visible to the resident): {note}'**
  String internalNotePrivate(Object note);

  /// No description provided for @residentResponsePrefix.
  ///
  /// In en, this message translates to:
  /// **'Resident response: {response}'**
  String residentResponsePrefix(Object response);

  /// No description provided for @statusWouldChange.
  ///
  /// In en, this message translates to:
  /// **'Status would change to {status} (requires live backend).'**
  String statusWouldChange(Object status);

  /// No description provided for @all.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get all;

  /// No description provided for @unread.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get unread;

  /// No description provided for @noAlertsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'High-consumption events, recommendations, and status updates will appear here.'**
  String get noAlertsSubtitle;

  /// No description provided for @markAsReadTooltip.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get markAsReadTooltip;

  /// No description provided for @highConsumptionAlertTitle.
  ///
  /// In en, this message translates to:
  /// **'High consumption event'**
  String get highConsumptionAlertTitle;

  /// No description provided for @highConsumptionAlertMessage.
  ///
  /// In en, this message translates to:
  /// **'Power exceeded {powerWithUnit} for more than 15 minutes at 19:42.'**
  String highConsumptionAlertMessage(Object powerWithUnit);

  /// No description provided for @newRecommendationAlertTitle.
  ///
  /// In en, this message translates to:
  /// **'New energy-saving tip'**
  String get newRecommendationAlertTitle;

  /// No description provided for @newRecommendationAlertMessage.
  ///
  /// In en, this message translates to:
  /// **'A recommendation about elevated evening consumption is available.'**
  String get newRecommendationAlertMessage;

  /// No description provided for @deviceStatusAlertTitle.
  ///
  /// In en, this message translates to:
  /// **'Device status'**
  String get deviceStatusAlertTitle;

  /// No description provided for @deviceStatusAlertMessage.
  ///
  /// In en, this message translates to:
  /// **'Demo device is reporting normally (simulation).'**
  String get deviceStatusAlertMessage;

  /// No description provided for @noComplaintsYetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Submit a governance complaint to track its progress.'**
  String get noComplaintsYetSubtitle;

  /// No description provided for @submitShort.
  ///
  /// In en, this message translates to:
  /// **'Submit'**
  String get submitShort;

  /// No description provided for @complaintNotFound.
  ///
  /// In en, this message translates to:
  /// **'Complaint not found'**
  String get complaintNotFound;

  /// No description provided for @complaint.
  ///
  /// In en, this message translates to:
  /// **'Complaint'**
  String get complaint;

  /// No description provided for @categoryPrefix.
  ///
  /// In en, this message translates to:
  /// **'Category: {category}'**
  String categoryPrefix(Object category);

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @response.
  ///
  /// In en, this message translates to:
  /// **'Response'**
  String get response;

  /// No description provided for @categoryRequired.
  ///
  /// In en, this message translates to:
  /// **'Please select a category'**
  String get categoryRequired;

  /// No description provided for @liveComplaintUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Live complaint API is not connected yet.'**
  String get liveComplaintUnavailable;

  /// No description provided for @complaintSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Complaint submitted'**
  String get complaintSubmitted;

  /// No description provided for @complaintSubmittedConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Your complaint has been submitted'**
  String get complaintSubmittedConfirmation;

  /// No description provided for @demonstrationReferenceNotice.
  ///
  /// In en, this message translates to:
  /// **'This reference was generated locally for demonstration. It was not saved to a server.'**
  String get demonstrationReferenceNotice;

  /// No description provided for @backToComplaints.
  ///
  /// In en, this message translates to:
  /// **'Back to complaints'**
  String get backToComplaints;

  /// No description provided for @describeIssue.
  ///
  /// In en, this message translates to:
  /// **'Describe the issue clearly so the administration can act on it.'**
  String get describeIssue;

  /// No description provided for @photosCount.
  ///
  /// In en, this message translates to:
  /// **'Photos: {count} of {max}'**
  String photosCount(int count, int max);

  /// No description provided for @addPhoto.
  ///
  /// In en, this message translates to:
  /// **'Add photo'**
  String get addPhoto;

  /// No description provided for @photoUploadUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Photo upload arrives with the live complaints API.'**
  String get photoUploadUnavailable;

  /// No description provided for @energyHistory.
  ///
  /// In en, this message translates to:
  /// **'Energy history'**
  String get energyHistory;

  /// No description provided for @historyButton.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyButton;

  /// No description provided for @pairMeter.
  ///
  /// In en, this message translates to:
  /// **'Pair a meter'**
  String get pairMeter;

  /// No description provided for @homeSettings.
  ///
  /// In en, this message translates to:
  /// **'Home settings'**
  String get homeSettings;

  /// No description provided for @guidedApplianceSetup.
  ///
  /// In en, this message translates to:
  /// **'Guided appliance setup'**
  String get guidedApplianceSetup;

  /// No description provided for @goalsAndRewards.
  ///
  /// In en, this message translates to:
  /// **'Goals and rewards'**
  String get goalsAndRewards;

  /// No description provided for @groundTruthLogger.
  ///
  /// In en, this message translates to:
  /// **'Ground truth logger'**
  String get groundTruthLogger;

  /// No description provided for @developerSection.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get developerSection;

  /// No description provided for @appVersion.
  ///
  /// In en, this message translates to:
  /// **'App version'**
  String get appVersion;

  /// No description provided for @dataMode.
  ///
  /// In en, this message translates to:
  /// **'Data mode'**
  String get dataMode;

  /// No description provided for @englishLanguage.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get englishLanguage;

  /// No description provided for @arabicLanguage.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get arabicLanguage;

  /// No description provided for @fullDemoMode.
  ///
  /// In en, this message translates to:
  /// **'Full demonstration (auth + data)'**
  String get fullDemoMode;

  /// No description provided for @hybridMode.
  ///
  /// In en, this message translates to:
  /// **'Hybrid (live auth, sample data)'**
  String get hybridMode;

  /// No description provided for @liveMode.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get liveMode;

  /// No description provided for @demoModeLabel.
  ///
  /// In en, this message translates to:
  /// **'DEMO'**
  String get demoModeLabel;

  /// No description provided for @hybridModeLabel.
  ///
  /// In en, this message translates to:
  /// **'HYBRID'**
  String get hybridModeLabel;

  /// No description provided for @liveModeLabel.
  ///
  /// In en, this message translates to:
  /// **'LIVE'**
  String get liveModeLabel;

  /// No description provided for @telemetryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Telemetry unavailable'**
  String get telemetryUnavailable;

  /// No description provided for @noTelemetryData.
  ///
  /// In en, this message translates to:
  /// **'No telemetry data'**
  String get noTelemetryData;

  /// No description provided for @sampleGeneratorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Sample generator returned no points.'**
  String get sampleGeneratorEmpty;

  /// No description provided for @connectDeviceForTelemetry.
  ///
  /// In en, this message translates to:
  /// **'Connect a device and enable live telemetry, or run with DEMO_MODE to view sample readings.'**
  String get connectDeviceForTelemetry;

  /// No description provided for @welcomeUser.
  ///
  /// In en, this message translates to:
  /// **'Hello, {name}'**
  String welcomeUser(Object name);

  /// No description provided for @resident.
  ///
  /// In en, this message translates to:
  /// **'Resident'**
  String get resident;

  /// No description provided for @lastUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'Last updated: {date}'**
  String lastUpdatedAt(Object date);

  /// No description provided for @calculated.
  ///
  /// In en, this message translates to:
  /// **'Calculated'**
  String get calculated;

  /// No description provided for @actual.
  ///
  /// In en, this message translates to:
  /// **'Actual'**
  String get actual;

  /// No description provided for @estimatedPowerFactor.
  ///
  /// In en, this message translates to:
  /// **'Est. (PF 0.9)'**
  String get estimatedPowerFactor;

  /// No description provided for @measured.
  ///
  /// In en, this message translates to:
  /// **'Measured'**
  String get measured;

  /// No description provided for @assumedOrMeasured.
  ///
  /// In en, this message translates to:
  /// **'Assumed / measured'**
  String get assumedOrMeasured;

  /// No description provided for @device.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get device;

  /// No description provided for @simulated.
  ///
  /// In en, this message translates to:
  /// **'Simulated'**
  String get simulated;

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @notPhysicalDevice.
  ///
  /// In en, this message translates to:
  /// **'Not a physical device'**
  String get notPhysicalDevice;

  /// No description provided for @liveFeed.
  ///
  /// In en, this message translates to:
  /// **'Live feed'**
  String get liveFeed;

  /// No description provided for @powerTrendLast48Hours.
  ///
  /// In en, this message translates to:
  /// **'Power trend (last 48 h)'**
  String get powerTrendLast48Hours;

  /// No description provided for @calculatedValuesNote.
  ///
  /// In en, this message translates to:
  /// **'Values marked calculated use assumed voltage and power factor.'**
  String get calculatedValuesNote;

  /// No description provided for @adminProfileWelcome.
  ///
  /// In en, this message translates to:
  /// **'Welcome, {name}'**
  String adminProfileWelcome(Object name);

  /// No description provided for @administrator.
  ///
  /// In en, this message translates to:
  /// **'Administrator'**
  String get administrator;

  /// No description provided for @demoAdminName.
  ///
  /// In en, this message translates to:
  /// **'App Admin'**
  String get demoAdminName;

  /// No description provided for @demoTechnicianName.
  ///
  /// In en, this message translates to:
  /// **'Field Technician'**
  String get demoTechnicianName;

  /// No description provided for @demoHomeOwnerName.
  ///
  /// In en, this message translates to:
  /// **'Home Owner'**
  String get demoHomeOwnerName;

  /// No description provided for @mainApartment.
  ///
  /// In en, this message translates to:
  /// **'Main Apartment'**
  String get mainApartment;

  /// No description provided for @sampleStatisticsNote.
  ///
  /// In en, this message translates to:
  /// **'Sample statistics — not production figures.'**
  String get sampleStatisticsNote;

  /// No description provided for @systemOverviewNote.
  ///
  /// In en, this message translates to:
  /// **'System overview based on available data.'**
  String get systemOverviewNote;

  /// No description provided for @activeDevices.
  ///
  /// In en, this message translates to:
  /// **'Active devices'**
  String get activeDevices;

  /// No description provided for @openComplaints.
  ///
  /// In en, this message translates to:
  /// **'Open complaints'**
  String get openComplaints;

  /// No description provided for @highConsumptionEvents.
  ///
  /// In en, this message translates to:
  /// **'High-consumption events'**
  String get highConsumptionEvents;

  /// No description provided for @management.
  ///
  /// In en, this message translates to:
  /// **'Management'**
  String get management;

  /// No description provided for @reviewAssignResolveComplaints.
  ///
  /// In en, this message translates to:
  /// **'Review, assign, and resolve complaints'**
  String get reviewAssignResolveComplaints;

  /// No description provided for @viewRegisteredProfilesDemo.
  ///
  /// In en, this message translates to:
  /// **'View registered profiles (read-only in demo)'**
  String get viewRegisteredProfilesDemo;

  /// No description provided for @userManagementLiveOnly.
  ///
  /// In en, this message translates to:
  /// **'User management requires a live Supabase project with admin RLS policies.'**
  String get userManagementLiveOnly;

  /// No description provided for @exportReports.
  ///
  /// In en, this message translates to:
  /// **'Export reports'**
  String get exportReports;

  /// No description provided for @csvExportPermitted.
  ///
  /// In en, this message translates to:
  /// **'CSV export of permitted datasets'**
  String get csvExportPermitted;

  /// No description provided for @csvExportLiveOnly.
  ///
  /// In en, this message translates to:
  /// **'CSV export is available when live data is connected.'**
  String get csvExportLiveOnly;

  /// No description provided for @noRecommendationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Energy-saving tips will appear here when the rule engine detects actionable patterns.'**
  String get noRecommendationsSubtitle;

  /// No description provided for @energyTip.
  ///
  /// In en, this message translates to:
  /// **'Energy tip'**
  String get energyTip;

  /// No description provided for @acknowledged.
  ///
  /// In en, this message translates to:
  /// **'Acknowledged'**
  String get acknowledged;

  /// No description provided for @completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completed;

  /// No description provided for @markFixed.
  ///
  /// In en, this message translates to:
  /// **'Mark fixed'**
  String get markFixed;

  /// No description provided for @noteForResident.
  ///
  /// In en, this message translates to:
  /// **'Note for the resident'**
  String get noteForResident;

  /// No description provided for @assignedFieldJobs.
  ///
  /// In en, this message translates to:
  /// **'Assigned field jobs'**
  String get assignedFieldJobs;

  /// No description provided for @noAssignedJobs.
  ///
  /// In en, this message translates to:
  /// **'No jobs assigned to you.'**
  String get noAssignedJobs;

  /// No description provided for @failedMessage.
  ///
  /// In en, this message translates to:
  /// **'Failed: {message}'**
  String failedMessage(Object message);

  /// No description provided for @voltageLabel.
  ///
  /// In en, this message translates to:
  /// **'Voltage'**
  String get voltageLabel;

  /// No description provided for @recommendationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recommendations'**
  String get recommendationsTitle;

  /// No description provided for @month.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get month;

  /// No description provided for @week.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get week;

  /// No description provided for @threeMonths.
  ///
  /// In en, this message translates to:
  /// **'3 months'**
  String get threeMonths;

  /// No description provided for @addHomeFirst.
  ///
  /// In en, this message translates to:
  /// **'Add a home first.'**
  String get addHomeFirst;

  /// No description provided for @noHistoryYet.
  ///
  /// In en, this message translates to:
  /// **'No history yet. Hourly summaries appear after the rollup job has run on live data.'**
  String get noHistoryYet;

  /// No description provided for @energyOverLastDays.
  ///
  /// In en, this message translates to:
  /// **'{energyWithUnit} over the last {days} days'**
  String energyOverLastDays(Object energyWithUnit, int days);

  /// No description provided for @pairMeterFirst.
  ///
  /// In en, this message translates to:
  /// **'Pair a meter first.'**
  String get pairMeterFirst;

  /// No description provided for @addressOptional.
  ///
  /// In en, this message translates to:
  /// **'Address (optional)'**
  String get addressOptional;

  /// No description provided for @billingCycleStartDay.
  ///
  /// In en, this message translates to:
  /// **'Billing cycle start day (1-28)'**
  String get billingCycleStartDay;

  /// No description provided for @openingMeterReading.
  ///
  /// In en, this message translates to:
  /// **'Opening meter reading (kWh)'**
  String get openingMeterReading;

  /// No description provided for @openingReadingHelp.
  ///
  /// In en, this message translates to:
  /// **'Only set this on installation day; it anchors this cycle\'s bill.'**
  String get openingReadingHelp;

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// No description provided for @saved.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get saved;

  /// No description provided for @homeName.
  ///
  /// In en, this message translates to:
  /// **'Home name'**
  String get homeName;

  /// No description provided for @distributionArea.
  ///
  /// In en, this message translates to:
  /// **'Distribution area'**
  String get distributionArea;

  /// No description provided for @meterName.
  ///
  /// In en, this message translates to:
  /// **'Meter name'**
  String get meterName;

  /// No description provided for @myHome.
  ///
  /// In en, this message translates to:
  /// **'My Home'**
  String get myHome;

  /// No description provided for @mainMeter.
  ///
  /// In en, this message translates to:
  /// **'Main meter'**
  String get mainMeter;

  /// No description provided for @chooseDistributionArea.
  ///
  /// In en, this message translates to:
  /// **'Choose your distribution area first.'**
  String get chooseDistributionArea;

  /// No description provided for @connectMeterFirstHome.
  ///
  /// In en, this message translates to:
  /// **'Connect your EcoWatt meter. If this is your first home, it is created for you.'**
  String get connectMeterFirstHome;

  /// No description provided for @distributionAreaFirstHome.
  ///
  /// In en, this message translates to:
  /// **'Distribution area (needed for your first home)'**
  String get distributionAreaFirstHome;

  /// No description provided for @pairing.
  ///
  /// In en, this message translates to:
  /// **'Pairing…'**
  String get pairing;

  /// No description provided for @meterPairedInstructions.
  ///
  /// In en, this message translates to:
  /// **'Meter paired. Enter this one-time token on the meter setup page. It is shown only now:'**
  String get meterPairedInstructions;

  /// No description provided for @tokenCopied.
  ///
  /// In en, this message translates to:
  /// **'Token copied'**
  String get tokenCopied;

  /// No description provided for @wifiSetupPayload.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi setup payload: {payload}'**
  String wifiSetupPayload(Object payload);

  /// No description provided for @meterNextSteps.
  ///
  /// In en, this message translates to:
  /// **'Next: power the meter, join its setup network, paste the token. Readings appear on the dashboard within a minute.'**
  String get meterNextSteps;

  /// No description provided for @savingGoal.
  ///
  /// In en, this message translates to:
  /// **'Saving goal…'**
  String get savingGoal;

  /// No description provided for @monthlyHomeTarget.
  ///
  /// In en, this message translates to:
  /// **'Monthly home target'**
  String get monthlyHomeTarget;

  /// No description provided for @energyUsedThisCycle.
  ///
  /// In en, this message translates to:
  /// **'Used {usedWithUnit} of {goalWithUnit} this cycle'**
  String energyUsedThisCycle(Object usedWithUnit, Object goalWithUnit);

  /// No description provided for @points.
  ///
  /// In en, this message translates to:
  /// **'{count} points'**
  String points(Object count);

  /// No description provided for @level.
  ///
  /// In en, this message translates to:
  /// **'Level: {name}'**
  String level(Object name);

  /// No description provided for @starterLevel.
  ///
  /// In en, this message translates to:
  /// **'Starter'**
  String get starterLevel;

  /// No description provided for @levelSaver.
  ///
  /// In en, this message translates to:
  /// **'Saver'**
  String get levelSaver;

  /// No description provided for @levelBronze.
  ///
  /// In en, this message translates to:
  /// **'Bronze'**
  String get levelBronze;

  /// No description provided for @levelSilver.
  ///
  /// In en, this message translates to:
  /// **'Silver'**
  String get levelSilver;

  /// No description provided for @levelGold.
  ///
  /// In en, this message translates to:
  /// **'Gold'**
  String get levelGold;

  /// No description provided for @levelPlatinum.
  ///
  /// In en, this message translates to:
  /// **'Platinum'**
  String get levelPlatinum;

  /// No description provided for @streakDays.
  ///
  /// In en, this message translates to:
  /// **'{count} days'**
  String streakDays(Object count);

  /// No description provided for @goalStreak.
  ///
  /// In en, this message translates to:
  /// **'Goal streak (max 2.0x)'**
  String get goalStreak;

  /// No description provided for @badges.
  ///
  /// In en, this message translates to:
  /// **'Badges'**
  String get badges;

  /// No description provided for @badgeFirstSteps.
  ///
  /// In en, this message translates to:
  /// **'First Steps'**
  String get badgeFirstSteps;

  /// No description provided for @badgeFirstSaving.
  ///
  /// In en, this message translates to:
  /// **'First Saving'**
  String get badgeFirstSaving;

  /// No description provided for @badgeSevenDays.
  ///
  /// In en, this message translates to:
  /// **'Seven Days'**
  String get badgeSevenDays;

  /// No description provided for @badgeGoalMet.
  ///
  /// In en, this message translates to:
  /// **'Goal Met'**
  String get badgeGoalMet;

  /// No description provided for @badgeTipMaster.
  ///
  /// In en, this message translates to:
  /// **'Tip Master'**
  String get badgeTipMaster;

  /// No description provided for @badgeBaselineAce.
  ///
  /// In en, this message translates to:
  /// **'Baseline Ace'**
  String get badgeBaselineAce;

  /// No description provided for @noBadgesFirstSteps.
  ///
  /// In en, this message translates to:
  /// **'No badges yet. Calibrate an appliance to earn First Steps.'**
  String get noBadgesFirstSteps;

  /// No description provided for @partnerRewards.
  ///
  /// In en, this message translates to:
  /// **'Partner rewards'**
  String get partnerRewards;

  /// No description provided for @partnerRewardsSetup.
  ///
  /// In en, this message translates to:
  /// **'Partner rewards are being set up.'**
  String get partnerRewardsSetup;

  /// No description provided for @assignedAppliance.
  ///
  /// In en, this message translates to:
  /// **'Appliance'**
  String get assignedAppliance;

  /// No description provided for @markOn.
  ///
  /// In en, this message translates to:
  /// **'Mark ON'**
  String get markOn;

  /// No description provided for @markOff.
  ///
  /// In en, this message translates to:
  /// **'Mark OFF'**
  String get markOff;

  /// No description provided for @pairAndCalibrateFirst.
  ///
  /// In en, this message translates to:
  /// **'Pair a meter and calibrate appliances first.'**
  String get pairAndCalibrateFirst;

  /// No description provided for @savedLocallyOnly.
  ///
  /// In en, this message translates to:
  /// **'Saved locally only: {message}'**
  String savedLocallyOnly(Object message);

  /// No description provided for @csvSaved.
  ///
  /// In en, this message translates to:
  /// **'CSV saved: {path}'**
  String csvSaved(Object path);

  /// No description provided for @csvExportFailed.
  ///
  /// In en, this message translates to:
  /// **'CSV export failed: {message}'**
  String csvExportFailed(Object message);

  /// No description provided for @groundTruthEventLogger.
  ///
  /// In en, this message translates to:
  /// **'Ground truth event logger'**
  String get groundTruthEventLogger;

  /// No description provided for @applianceAction.
  ///
  /// In en, this message translates to:
  /// **'{appliance} → {action}'**
  String applianceAction(Object appliance, Object action);

  /// No description provided for @guidedSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Guided appliance setup'**
  String get guidedSetupTitle;

  /// No description provided for @profileCompletion.
  ///
  /// In en, this message translates to:
  /// **'Profile completion: {percent}%'**
  String profileCompletion(int percent);

  /// No description provided for @quietBaselineStep.
  ///
  /// In en, this message translates to:
  /// **'Step 1: 30s quiet baseline (keep fridge on)'**
  String get quietBaselineStep;

  /// No description provided for @baselineLocked.
  ///
  /// In en, this message translates to:
  /// **'Baseline locked at {powerWithUnit} (flat within {toleranceWithUnit})'**
  String baselineLocked(Object powerWithUnit, Object toleranceWithUnit);

  /// No description provided for @baselineInstructions.
  ///
  /// In en, this message translates to:
  /// **'Turn off switchable loads and capture steady baseline'**
  String get baselineInstructions;

  /// No description provided for @recording.
  ///
  /// In en, this message translates to:
  /// **'Recording…'**
  String get recording;

  /// No description provided for @startThirtySeconds.
  ///
  /// In en, this message translates to:
  /// **'Start 30s'**
  String get startThirtySeconds;

  /// No description provided for @selectCalibrateAppliances.
  ///
  /// In en, this message translates to:
  /// **'Step 2: Select & calibrate home appliances'**
  String get selectCalibrateAppliances;

  /// No description provided for @calibratedPower.
  ///
  /// In en, this message translates to:
  /// **'Calibrated: {powerWithUnit} · PF {factor} (+25 points)'**
  String calibratedPower(Object powerWithUnit, Object factor);

  /// No description provided for @applianceCaptureInstructions.
  ///
  /// In en, this message translates to:
  /// **'Switch ON when prompted, hold steady, then switch OFF'**
  String get applianceCaptureInstructions;

  /// No description provided for @capturing.
  ///
  /// In en, this message translates to:
  /// **'Capturing…'**
  String get capturing;

  /// No description provided for @capture.
  ///
  /// In en, this message translates to:
  /// **'Capture'**
  String get capture;

  /// No description provided for @recalibrate.
  ///
  /// In en, this message translates to:
  /// **'Recalibrate'**
  String get recalibrate;

  /// No description provided for @saveSetupToHome.
  ///
  /// In en, this message translates to:
  /// **'Save setup to my home'**
  String get saveSetupToHome;

  /// No description provided for @savedAppliances.
  ///
  /// In en, this message translates to:
  /// **'Saved {count} appliances.'**
  String savedAppliances(int count);

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed: {message}'**
  String saveFailed(Object message);

  /// No description provided for @distributionCompany.
  ///
  /// In en, this message translates to:
  /// **'Distribution company: {area}'**
  String distributionCompany(Object area);

  /// No description provided for @categoryPowerOutage.
  ///
  /// In en, this message translates to:
  /// **'Power outage'**
  String get categoryPowerOutage;

  /// No description provided for @categoryVoltage.
  ///
  /// In en, this message translates to:
  /// **'Voltage'**
  String get categoryVoltage;

  /// No description provided for @categoryFlickering.
  ///
  /// In en, this message translates to:
  /// **'Flickering'**
  String get categoryFlickering;

  /// No description provided for @categoryBilling.
  ///
  /// In en, this message translates to:
  /// **'Billing'**
  String get categoryBilling;

  /// No description provided for @categoryDamagedMeter.
  ///
  /// In en, this message translates to:
  /// **'Damaged meter'**
  String get categoryDamagedMeter;

  /// No description provided for @categoryDeviceProblem.
  ///
  /// In en, this message translates to:
  /// **'Device problem'**
  String get categoryDeviceProblem;

  /// No description provided for @categoryMeterIssue.
  ///
  /// In en, this message translates to:
  /// **'Meter issue'**
  String get categoryMeterIssue;

  /// No description provided for @statusFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed'**
  String get statusFixed;

  /// No description provided for @areaNorthCairo.
  ///
  /// In en, this message translates to:
  /// **'North Cairo'**
  String get areaNorthCairo;

  /// No description provided for @areaSouthCairo.
  ///
  /// In en, this message translates to:
  /// **'South Cairo'**
  String get areaSouthCairo;

  /// No description provided for @areaAlexandria.
  ///
  /// In en, this message translates to:
  /// **'Alexandria'**
  String get areaAlexandria;

  /// No description provided for @areaCanal.
  ///
  /// In en, this message translates to:
  /// **'Canal'**
  String get areaCanal;

  /// No description provided for @areaNorthDelta.
  ///
  /// In en, this message translates to:
  /// **'North Delta'**
  String get areaNorthDelta;

  /// No description provided for @areaSouthDelta.
  ///
  /// In en, this message translates to:
  /// **'South Delta'**
  String get areaSouthDelta;

  /// No description provided for @areaAlBehira.
  ///
  /// In en, this message translates to:
  /// **'Al Behira'**
  String get areaAlBehira;

  /// No description provided for @areaMiddleEgypt.
  ///
  /// In en, this message translates to:
  /// **'Middle Egypt'**
  String get areaMiddleEgypt;

  /// No description provided for @areaUpperEgypt.
  ///
  /// In en, this message translates to:
  /// **'Upper Egypt'**
  String get areaUpperEgypt;

  /// No description provided for @roleResident.
  ///
  /// In en, this message translates to:
  /// **'Resident'**
  String get roleResident;

  /// No description provided for @roleTechnician.
  ///
  /// In en, this message translates to:
  /// **'Technician'**
  String get roleTechnician;

  /// No description provided for @roleAdmin.
  ///
  /// In en, this message translates to:
  /// **'Administrator'**
  String get roleAdmin;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get priorityHigh;

  /// No description provided for @priorityMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get priorityMedium;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get priorityLow;

  /// No description provided for @applianceFridge.
  ///
  /// In en, this message translates to:
  /// **'Fridge'**
  String get applianceFridge;

  /// No description provided for @applianceKettle.
  ///
  /// In en, this message translates to:
  /// **'Kettle'**
  String get applianceKettle;

  /// No description provided for @applianceWashingMachine.
  ///
  /// In en, this message translates to:
  /// **'Washing machine'**
  String get applianceWashingMachine;

  /// No description provided for @applianceElectricStove.
  ///
  /// In en, this message translates to:
  /// **'Electric stove'**
  String get applianceElectricStove;

  /// No description provided for @applianceInverterAc.
  ///
  /// In en, this message translates to:
  /// **'Inverter AC'**
  String get applianceInverterAc;

  /// No description provided for @applianceKindSingle.
  ///
  /// In en, this message translates to:
  /// **'Single-state'**
  String get applianceKindSingle;

  /// No description provided for @applianceKindMultiState.
  ///
  /// In en, this message translates to:
  /// **'Multi-state'**
  String get applianceKindMultiState;

  /// No description provided for @applianceKindVariable.
  ///
  /// In en, this message translates to:
  /// **'Variable'**
  String get applianceKindVariable;

  /// No description provided for @recommendationEveningTitle.
  ///
  /// In en, this message translates to:
  /// **'Elevated evening consumption'**
  String get recommendationEveningTitle;

  /// No description provided for @recommendationEveningReason.
  ///
  /// In en, this message translates to:
  /// **'Your monitored circuit showed higher consumption than its recent baseline during the evening.'**
  String get recommendationEveningReason;

  /// No description provided for @recommendationEveningAction.
  ///
  /// In en, this message translates to:
  /// **'Check whether unnecessary equipment was left running and switch it off if it is not needed.'**
  String get recommendationEveningAction;

  /// No description provided for @recommendationOvernightTitle.
  ///
  /// In en, this message translates to:
  /// **'Overnight standby load detected'**
  String get recommendationOvernightTitle;

  /// No description provided for @recommendationOvernightReason.
  ///
  /// In en, this message translates to:
  /// **'Sustained current draw was observed between 00:00 and 05:00 when the area would normally be expected to be inactive.'**
  String get recommendationOvernightReason;

  /// No description provided for @recommendationOvernightAction.
  ///
  /// In en, this message translates to:
  /// **'Identify devices that remain powered overnight and unplug or switch them off when not needed.'**
  String get recommendationOvernightAction;

  /// No description provided for @recommendationMorningTitle.
  ///
  /// In en, this message translates to:
  /// **'Repeated morning peak'**
  String get recommendationMorningTitle;

  /// No description provided for @recommendationMorningReason.
  ///
  /// In en, this message translates to:
  /// **'Consumption repeatedly peaks between 07:00 and 09:00 across recent days.'**
  String get recommendationMorningReason;

  /// No description provided for @recommendationMorningAction.
  ///
  /// In en, this message translates to:
  /// **'Stagger high-power appliances by a few minutes to reduce simultaneous load.'**
  String get recommendationMorningAction;

  /// No description provided for @recommendationEveningBaseline.
  ///
  /// In en, this message translates to:
  /// **'{percent}% vs 7-day evening average'**
  String recommendationEveningBaseline(Object percent);

  /// No description provided for @recommendationOvernightBaseline.
  ///
  /// In en, this message translates to:
  /// **'Overnight load: {currentWithUnit}'**
  String recommendationOvernightBaseline(Object currentWithUnit);

  /// No description provided for @recommendationMorningBaseline.
  ///
  /// In en, this message translates to:
  /// **'Peak cluster on {count} of the last 5 mornings'**
  String recommendationMorningBaseline(int count);

  /// No description provided for @demoComplaintBillTitle.
  ///
  /// In en, this message translates to:
  /// **'Unexpected bill increase'**
  String get demoComplaintBillTitle;

  /// No description provided for @demoComplaintBillDescription.
  ///
  /// In en, this message translates to:
  /// **'My latest statement shows a significant increase compared with the previous month without a clear explanation.'**
  String get demoComplaintBillDescription;

  /// No description provided for @demoComplaintBillResponse.
  ///
  /// In en, this message translates to:
  /// **'We are reviewing your account and will respond within 3 working days.'**
  String get demoComplaintBillResponse;

  /// No description provided for @demoComplaintMeterTitle.
  ///
  /// In en, this message translates to:
  /// **'Meter display intermittent'**
  String get demoComplaintMeterTitle;

  /// No description provided for @demoComplaintMeterDescription.
  ///
  /// In en, this message translates to:
  /// **'The outdoor meter display goes blank for several hours at a time.'**
  String get demoComplaintMeterDescription;

  /// No description provided for @demoComplaintMeterResponse.
  ///
  /// In en, this message translates to:
  /// **'A technician replaced the display module. Please confirm the issue is resolved.'**
  String get demoComplaintMeterResponse;

  /// No description provided for @demoComplaintMeterNote.
  ///
  /// In en, this message translates to:
  /// **'Display module replaced on site.'**
  String get demoComplaintMeterNote;

  /// No description provided for @complaintPhotoLimit.
  ///
  /// In en, this message translates to:
  /// **'A complaint can hold up to {max} photos.'**
  String complaintPhotoLimit(int max);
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
