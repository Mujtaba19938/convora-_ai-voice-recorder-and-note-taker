import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';
import 'app_localizations_ur.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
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

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
    Locale('ur'),
  ];

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @continueAction.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get continueAction;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettings;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @somethingWentWrong.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong.'**
  String get somethingWentWrong;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @enterPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get enterPassword;

  /// No description provided for @termsAgree.
  ///
  /// In en, this message translates to:
  /// **'By continuing you agree to the {terms} and {privacy}.'**
  String termsAgree(String terms, String privacy);

  /// No description provided for @termsOfUse.
  ///
  /// In en, this message translates to:
  /// **'Terms of Use'**
  String get termsOfUse;

  /// No description provided for @privacyPolicy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get privacyPolicy;

  /// No description provided for @openOnWeb.
  ///
  /// In en, this message translates to:
  /// **'Open on the web'**
  String get openOnWeb;

  /// No description provided for @deleteAccountHelp.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account'**
  String get deleteAccountHelp;

  /// No description provided for @linkFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the page. Check your browser and try again.'**
  String get linkFailed;

  /// No description provided for @working.
  ///
  /// In en, this message translates to:
  /// **'{label}, working'**
  String working(String label);

  /// No description provided for @minutesShort.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String minutesShort(int minutes);

  /// No description provided for @tabRecord.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get tabRecord;

  /// No description provided for @tabHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get tabHistory;

  /// No description provided for @tabAi.
  ///
  /// In en, this message translates to:
  /// **'AI'**
  String get tabAi;

  /// No description provided for @tabSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get tabSettings;

  /// No description provided for @statusTranscribing.
  ///
  /// In en, this message translates to:
  /// **'Transcribing…'**
  String get statusTranscribing;

  /// No description provided for @statusSummarizing.
  ///
  /// In en, this message translates to:
  /// **'Summarizing…'**
  String get statusSummarizing;

  /// No description provided for @statusDone.
  ///
  /// In en, this message translates to:
  /// **'Summary ready'**
  String get statusDone;

  /// No description provided for @statusFailed.
  ///
  /// In en, this message translates to:
  /// **'AI failed'**
  String get statusFailed;

  /// No description provided for @statusWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for internet'**
  String get statusWaiting;

  /// No description provided for @waitingForInternet.
  ///
  /// In en, this message translates to:
  /// **'Your recording is safe on this phone. It will be transcribed and summarized by itself when you\'re back online.'**
  String get waitingForInternet;

  /// No description provided for @tryNow.
  ///
  /// In en, this message translates to:
  /// **'Try now'**
  String get tryNow;

  /// No description provided for @redoOffline.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Your transcript is unchanged.'**
  String get redoOffline;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recordings yet.\nTap the mic on Record to start.'**
  String get historyEmpty;

  /// No description provided for @goodMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning,'**
  String get goodMorning;

  /// No description provided for @goodAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon,'**
  String get goodAfternoon;

  /// No description provided for @goodEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening,'**
  String get goodEvening;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @welcomeToConvora.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Convora'**
  String get welcomeToConvora;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @profileNamed.
  ///
  /// In en, this message translates to:
  /// **'Profile, {name}'**
  String profileNamed(String name);

  /// No description provided for @startRecording.
  ///
  /// In en, this message translates to:
  /// **'Start recording'**
  String get startRecording;

  /// No description provided for @tapToStart.
  ///
  /// In en, this message translates to:
  /// **'Tap to start'**
  String get tapToStart;

  /// No description provided for @weeklyActivity.
  ///
  /// In en, this message translates to:
  /// **'Your Weekly Activity'**
  String get weeklyActivity;

  /// No description provided for @statRecordings.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get statRecordings;

  /// No description provided for @statRecorded.
  ///
  /// In en, this message translates to:
  /// **'Recorded'**
  String get statRecorded;

  /// No description provided for @summaries.
  ///
  /// In en, this message translates to:
  /// **'Summaries'**
  String get summaries;

  /// No description provided for @newChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get newChat;

  /// No description provided for @chat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chat;

  /// No description provided for @summariesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Record something and Convora will transcribe and summarize it.'**
  String get summariesEmpty;

  /// No description provided for @allRecordings.
  ///
  /// In en, this message translates to:
  /// **'All recordings'**
  String get allRecordings;

  /// No description provided for @chooseScope.
  ///
  /// In en, this message translates to:
  /// **'Choose what to ask about'**
  String get chooseScope;

  /// No description provided for @askingAbout.
  ///
  /// In en, this message translates to:
  /// **'Asking about: {scope}'**
  String askingAbout(String scope);

  /// No description provided for @askAbout.
  ///
  /// In en, this message translates to:
  /// **'Ask about'**
  String get askAbout;

  /// No description provided for @withTranscripts.
  ///
  /// In en, this message translates to:
  /// **'{count} with transcripts'**
  String withTranscripts(int count);

  /// No description provided for @suggestLastRecording.
  ///
  /// In en, this message translates to:
  /// **'Key notes from my last recording'**
  String get suggestLastRecording;

  /// No description provided for @suggestThisWeek.
  ///
  /// In en, this message translates to:
  /// **'Key notes from this week'**
  String get suggestThisWeek;

  /// No description provided for @suggestMyActions.
  ///
  /// In en, this message translates to:
  /// **'List my action items'**
  String get suggestMyActions;

  /// No description provided for @suggestMostTalked.
  ///
  /// In en, this message translates to:
  /// **'What did I talk about most?'**
  String get suggestMostTalked;

  /// No description provided for @suggestThisRecording.
  ///
  /// In en, this message translates to:
  /// **'Key notes from this recording'**
  String get suggestThisRecording;

  /// No description provided for @suggestActions.
  ///
  /// In en, this message translates to:
  /// **'List the action items'**
  String get suggestActions;

  /// No description provided for @suggestThreeBullets.
  ///
  /// In en, this message translates to:
  /// **'Summarize it in 3 bullets'**
  String get suggestThreeBullets;

  /// No description provided for @suggestOpenQuestions.
  ///
  /// In en, this message translates to:
  /// **'What questions were left open?'**
  String get suggestOpenQuestions;

  /// No description provided for @chatEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Ask about your recordings'**
  String get chatEmptyTitle;

  /// No description provided for @chatNothingTitle.
  ///
  /// In en, this message translates to:
  /// **'Record something first'**
  String get chatNothingTitle;

  /// No description provided for @chatEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Get key notes, find what was decided, or pull out to-dos. Answers come only from what you recorded.'**
  String get chatEmptyBody;

  /// No description provided for @chatNothingBody.
  ///
  /// In en, this message translates to:
  /// **'Once a recording is transcribed, you can ask about it here.'**
  String get chatNothingBody;

  /// No description provided for @youAsked.
  ///
  /// In en, this message translates to:
  /// **'You asked'**
  String get youAsked;

  /// No description provided for @answerCopied.
  ///
  /// In en, this message translates to:
  /// **'Answer copied'**
  String get answerCopied;

  /// No description provided for @copyAnswer.
  ///
  /// In en, this message translates to:
  /// **'Copy answer'**
  String get copyAnswer;

  /// No description provided for @readingRecordings.
  ///
  /// In en, this message translates to:
  /// **'Reading your recordings…'**
  String get readingRecordings;

  /// No description provided for @nothingToAsk.
  ///
  /// In en, this message translates to:
  /// **'Nothing to ask about yet'**
  String get nothingToAsk;

  /// No description provided for @errAiNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'AI isn\'t set up yet. Add the API keys to the Convora backend.'**
  String get errAiNotConfigured;

  /// No description provided for @errTooLong.
  ///
  /// In en, this message translates to:
  /// **'This recording is too long to transcribe.'**
  String get errTooLong;

  /// No description provided for @errTooMuch.
  ///
  /// In en, this message translates to:
  /// **'Too much to read at once. Ask about one recording.'**
  String get errTooMuch;

  /// No description provided for @errNetwork.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the AI service. Check your connection.'**
  String get errNetwork;

  /// No description provided for @errSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Please sign in again.'**
  String get errSignedOut;

  /// No description provided for @errRefused.
  ///
  /// In en, this message translates to:
  /// **'The AI couldn\'t help with this one.'**
  String get errRefused;

  /// No description provided for @errAiFailed.
  ///
  /// In en, this message translates to:
  /// **'The AI request failed. Try again.'**
  String get errAiFailed;

  /// No description provided for @errTranscribeFailed.
  ///
  /// In en, this message translates to:
  /// **'Transcription failed. Try again.'**
  String get errTranscribeFailed;

  /// No description provided for @errLimit.
  ///
  /// In en, this message translates to:
  /// **'AI limit reached, try again shortly.'**
  String get errLimit;

  /// No description provided for @errNoSpeech.
  ///
  /// In en, this message translates to:
  /// **'No speech was found in this recording.'**
  String get errNoSpeech;

  /// No description provided for @errSomethingTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get errSomethingTryAgain;

  /// No description provided for @errInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Interrupted.'**
  String get errInterrupted;

  /// No description provided for @authWrongCredentials.
  ///
  /// In en, this message translates to:
  /// **'Email or password is wrong.'**
  String get authWrongCredentials;

  /// No description provided for @authEmailInUse.
  ///
  /// In en, this message translates to:
  /// **'An account with this email already exists. Log in instead.'**
  String get authEmailInUse;

  /// No description provided for @authWeakPassword.
  ///
  /// In en, this message translates to:
  /// **'Choose a longer password (at least 8 characters).'**
  String get authWeakPassword;

  /// No description provided for @authInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'That email address doesn\'t look right.'**
  String get authInvalidEmail;

  /// No description provided for @authTooManyAttempts.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a minute and try again.'**
  String get authTooManyAttempts;

  /// No description provided for @authNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your internet and try again.'**
  String get authNetwork;

  /// No description provided for @authCancelled.
  ///
  /// In en, this message translates to:
  /// **'Sign-in was cancelled.'**
  String get authCancelled;

  /// No description provided for @authUseOtherMethod.
  ///
  /// In en, this message translates to:
  /// **'This email already has a password account. Log in with your password.'**
  String get authUseOtherMethod;

  /// No description provided for @authGoogleUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in isn\'t available on this device.'**
  String get authGoogleUnavailable;

  /// No description provided for @authNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Sign-in isn\'t set up in this build yet.'**
  String get authNotConfigured;

  /// No description provided for @authUnknown.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t sign you in{detail}. Try again.'**
  String authUnknown(String detail);

  /// No description provided for @enterName.
  ///
  /// In en, this message translates to:
  /// **'Enter your name'**
  String get enterName;

  /// No description provided for @enterValidEmail.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email'**
  String get enterValidEmail;

  /// No description provided for @useAtLeast8.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters'**
  String get useAtLeast8;

  /// No description provided for @enterEmailFirst.
  ///
  /// In en, this message translates to:
  /// **'Enter your email above first.'**
  String get enterEmailFirst;

  /// No description provided for @resetSent.
  ///
  /// In en, this message translates to:
  /// **'If {email} has an account, a reset link is on its way.'**
  String resetSent(String email);

  /// No description provided for @createAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Your\nAccount.'**
  String get createAccountTitle;

  /// No description provided for @welcomeBackTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome\nBack.'**
  String get welcomeBackTitle;

  /// No description provided for @signUpBody.
  ///
  /// In en, this message translates to:
  /// **'Sign up to keep your recordings, transcripts and summaries tied to you.'**
  String get signUpBody;

  /// No description provided for @logInBody.
  ///
  /// In en, this message translates to:
  /// **'Log in to pick up where you left off.'**
  String get logInBody;

  /// No description provided for @signUp.
  ///
  /// In en, this message translates to:
  /// **'Sign up'**
  String get signUp;

  /// No description provided for @logIn.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get logIn;

  /// No description provided for @nameField.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameField;

  /// No description provided for @emailField.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailField;

  /// No description provided for @atLeast8.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters'**
  String get atLeast8;

  /// No description provided for @hidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get hidePassword;

  /// No description provided for @showPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get showPassword;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @orDivider.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get orDivider;

  /// No description provided for @continueWithApple.
  ///
  /// In en, this message translates to:
  /// **'Continue with Apple'**
  String get continueWithApple;

  /// No description provided for @appleComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Apple is coming soon. Use Google or email for now.'**
  String get appleComingSoon;

  /// No description provided for @continueWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get continueWithGoogle;

  /// No description provided for @voiceRecording.
  ///
  /// In en, this message translates to:
  /// **'Voice Recording'**
  String get voiceRecording;

  /// No description provided for @welcomeHeadline.
  ///
  /// In en, this message translates to:
  /// **'Every Word Is\nCarefully Captured'**
  String get welcomeHeadline;

  /// No description provided for @welcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Transcripts, summaries and action items from every meeting, lecture and voice note.'**
  String get welcomeBody;

  /// No description provided for @getStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get getStarted;

  /// No description provided for @alreadyHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'I Already Have An Account'**
  String get alreadyHaveAccount;

  /// No description provided for @exampleSummaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Example summary: Team standup, 3 action items'**
  String get exampleSummaryLabel;

  /// No description provided for @exampleTitle.
  ///
  /// In en, this message translates to:
  /// **'Team standup'**
  String get exampleTitle;

  /// No description provided for @exampleActions.
  ///
  /// In en, this message translates to:
  /// **'3 action items'**
  String get exampleActions;

  /// No description provided for @exampleItemShip.
  ///
  /// In en, this message translates to:
  /// **'Ship beta Friday'**
  String get exampleItemShip;

  /// No description provided for @exampleItemNotes.
  ///
  /// In en, this message translates to:
  /// **'Release notes'**
  String get exampleItemNotes;

  /// No description provided for @exampleTranscriptLabel.
  ///
  /// In en, this message translates to:
  /// **'Example transcript'**
  String get exampleTranscriptLabel;

  /// No description provided for @transcript.
  ///
  /// In en, this message translates to:
  /// **'Transcript'**
  String get transcript;

  /// No description provided for @exampleQuote.
  ///
  /// In en, this message translates to:
  /// **'“Okay, so the beta is ready. Let’s ship it on Friday and write the release notes tomorrow.”'**
  String get exampleQuote;

  /// No description provided for @allowMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Allow microphone'**
  String get allowMicrophone;

  /// No description provided for @maybeLater.
  ///
  /// In en, this message translates to:
  /// **'Maybe later'**
  String get maybeLater;

  /// No description provided for @stepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total}'**
  String stepOf(int step, int total);

  /// No description provided for @skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// No description provided for @useCasesTitle.
  ///
  /// In en, this message translates to:
  /// **'What Will You\nRecord Most.'**
  String get useCasesTitle;

  /// No description provided for @useCasesBody.
  ///
  /// In en, this message translates to:
  /// **'Pick all that apply. We\'ll tailor summary templates and vocabulary to match.'**
  String get useCasesBody;

  /// No description provided for @styleTitle.
  ///
  /// In en, this message translates to:
  /// **'How Should\nSummaries Read.'**
  String get styleTitle;

  /// No description provided for @styleBody.
  ///
  /// In en, this message translates to:
  /// **'You can change this any time in Settings.'**
  String get styleBody;

  /// No description provided for @micAllowed.
  ///
  /// In en, this message translates to:
  /// **'Microphone allowed. You’re ready to record.'**
  String get micAllowed;

  /// No description provided for @micNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Not allowed. Convora will ask again when you record.'**
  String get micNotAllowed;

  /// No description provided for @micBlocked.
  ///
  /// In en, this message translates to:
  /// **'Microphone is blocked. Turn it on in system settings.'**
  String get micBlocked;

  /// No description provided for @micPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Only used while you record. Audio stays on your phone until you ask for a summary.'**
  String get micPrivacy;

  /// No description provided for @micTitle.
  ///
  /// In en, this message translates to:
  /// **'Let Convora\nHear You.'**
  String get micTitle;

  /// No description provided for @micBody.
  ///
  /// In en, this message translates to:
  /// **'Convora needs your microphone to record meetings, lectures and notes.'**
  String get micBody;

  /// No description provided for @qualityStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get qualityStandard;

  /// No description provided for @qualityStandardDetail.
  ///
  /// In en, this message translates to:
  /// **'About 0.5 MB a minute. Best for speech. Up to ~50 min for AI.'**
  String get qualityStandardDetail;

  /// No description provided for @qualityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get qualityHigh;

  /// No description provided for @qualityHighDetail.
  ///
  /// In en, this message translates to:
  /// **'About 1 MB a minute. Up to ~25 min for AI.'**
  String get qualityHighDetail;

  /// No description provided for @useMeetings.
  ///
  /// In en, this message translates to:
  /// **'Meetings'**
  String get useMeetings;

  /// No description provided for @useMeetingsDetail.
  ///
  /// In en, this message translates to:
  /// **'Team calls & syncs'**
  String get useMeetingsDetail;

  /// No description provided for @useLectures.
  ///
  /// In en, this message translates to:
  /// **'Lectures'**
  String get useLectures;

  /// No description provided for @useLecturesDetail.
  ///
  /// In en, this message translates to:
  /// **'Classes & talks'**
  String get useLecturesDetail;

  /// No description provided for @useInterviews.
  ///
  /// In en, this message translates to:
  /// **'Interviews'**
  String get useInterviews;

  /// No description provided for @useInterviewsDetail.
  ///
  /// In en, this message translates to:
  /// **'Research & hiring'**
  String get useInterviewsDetail;

  /// No description provided for @useVoiceNotes.
  ///
  /// In en, this message translates to:
  /// **'Voice Notes'**
  String get useVoiceNotes;

  /// No description provided for @useVoiceNotesDetail.
  ///
  /// In en, this message translates to:
  /// **'Ideas on the go'**
  String get useVoiceNotesDetail;

  /// No description provided for @usePodcasts.
  ///
  /// In en, this message translates to:
  /// **'Podcasts'**
  String get usePodcasts;

  /// No description provided for @usePodcastsDetail.
  ///
  /// In en, this message translates to:
  /// **'Content & shows'**
  String get usePodcastsDetail;

  /// No description provided for @useSalesCalls.
  ///
  /// In en, this message translates to:
  /// **'Sales Calls'**
  String get useSalesCalls;

  /// No description provided for @useSalesCallsDetail.
  ///
  /// In en, this message translates to:
  /// **'Demos & deals'**
  String get useSalesCallsDetail;

  /// No description provided for @styleBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get styleBalanced;

  /// No description provided for @styleBalancedDetail.
  ///
  /// In en, this message translates to:
  /// **'Overview, key points and action items.'**
  String get styleBalancedDetail;

  /// No description provided for @styleBrief.
  ///
  /// In en, this message translates to:
  /// **'Brief'**
  String get styleBrief;

  /// No description provided for @styleBriefDetail.
  ///
  /// In en, this message translates to:
  /// **'A few lines. Just the gist.'**
  String get styleBriefDetail;

  /// No description provided for @styleDetailed.
  ///
  /// In en, this message translates to:
  /// **'Detailed'**
  String get styleDetailed;

  /// No description provided for @styleDetailedDetail.
  ///
  /// In en, this message translates to:
  /// **'Fuller overview, more key points.'**
  String get styleDetailedDetail;

  /// No description provided for @styleActionFocused.
  ///
  /// In en, this message translates to:
  /// **'Action-focused'**
  String get styleActionFocused;

  /// No description provided for @styleActionFocusedDetail.
  ///
  /// In en, this message translates to:
  /// **'Decisions, owners and next steps first.'**
  String get styleActionFocusedDetail;

  /// No description provided for @deleteAllTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete all recordings?'**
  String get deleteAllTitle;

  /// No description provided for @deleteAllBody.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes {count} {count, plural, =1{recording} other{recordings}}, with their audio, transcripts and summaries, on this device and in your cloud backup.'**
  String deleteAllBody(int count);

  /// No description provided for @deleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get deleteAll;

  /// No description provided for @allDeleted.
  ///
  /// In en, this message translates to:
  /// **'All recordings deleted'**
  String get allDeleted;

  /// No description provided for @summaryStyle.
  ///
  /// In en, this message translates to:
  /// **'Summary style'**
  String get summaryStyle;

  /// No description provided for @signOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get signOutTitle;

  /// No description provided for @signOutBody.
  ///
  /// In en, this message translates to:
  /// **'Your recordings stay on this device and in your cloud backup. Sign in again to keep using Convora.'**
  String get signOutBody;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @accountDeleted.
  ///
  /// In en, this message translates to:
  /// **'Account deleted'**
  String get accountDeleted;

  /// No description provided for @signedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as'**
  String get signedInAs;

  /// No description provided for @yourName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get yourName;

  /// No description provided for @notSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get notSet;

  /// No description provided for @deleteAccount.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get deleteAccount;

  /// No description provided for @deleteAccountSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Removes your account and the recordings on this device.'**
  String get deleteAccountSubtitle;

  /// No description provided for @autoProcess.
  ///
  /// In en, this message translates to:
  /// **'Transcribe & summarize automatically'**
  String get autoProcess;

  /// No description provided for @autoProcessBody.
  ///
  /// In en, this message translates to:
  /// **'Right after you save. When off, start it from a recording\'s page.'**
  String get autoProcessBody;

  /// No description provided for @privacyTitle.
  ///
  /// In en, this message translates to:
  /// **'How your data is handled'**
  String get privacyTitle;

  /// No description provided for @privacyBody.
  ///
  /// In en, this message translates to:
  /// **'Groq transcribes your audio and Claude writes summaries and answers. While you\'re signed in, recordings are backed up to your account until you delete them. No ads, and usage data only if you say yes.'**
  String get privacyBody;

  /// No description provided for @crashReports.
  ///
  /// In en, this message translates to:
  /// **'Send crash reports'**
  String get crashReports;

  /// No description provided for @crashReportsBody.
  ///
  /// In en, this message translates to:
  /// **'When Convora crashes, this tells us what went wrong and which phone it happened on. Your recordings, transcripts and notes are never included.'**
  String get crashReportsBody;

  /// No description provided for @usageTitle.
  ///
  /// In en, this message translates to:
  /// **'Help improve Convora?'**
  String get usageTitle;

  /// No description provided for @usageBody.
  ///
  /// In en, this message translates to:
  /// **'Share which features you use and where things go wrong, so we know what to fix first.'**
  String get usageBody;

  /// No description provided for @usageNever.
  ///
  /// In en, this message translates to:
  /// **'Your recordings, transcripts, notes, chats, name and email are never part of it.'**
  String get usageNever;

  /// No description provided for @usageRandom.
  ///
  /// In en, this message translates to:
  /// **'It\'s linked to a random ID, not to your account.'**
  String get usageRandom;

  /// No description provided for @usageChange.
  ///
  /// In en, this message translates to:
  /// **'You can change your mind any time in Settings.'**
  String get usageChange;

  /// No description provided for @usageYes.
  ///
  /// In en, this message translates to:
  /// **'Yes, share'**
  String get usageYes;

  /// No description provided for @usageNo.
  ///
  /// In en, this message translates to:
  /// **'No thanks'**
  String get usageNo;

  /// No description provided for @shareUsage.
  ///
  /// In en, this message translates to:
  /// **'Share usage data'**
  String get shareUsage;

  /// No description provided for @shareUsageBody.
  ///
  /// In en, this message translates to:
  /// **'Which features you use and where things go wrong, linked to a random ID. Never your recordings, transcripts or notes.'**
  String get shareUsageBody;

  /// No description provided for @sectionLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get sectionLanguage;

  /// No description provided for @appLanguage.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get appLanguage;

  /// No description provided for @phoneLanguage.
  ///
  /// In en, this message translates to:
  /// **'Phone\'s language'**
  String get phoneLanguage;

  /// No description provided for @spokenLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language you speak'**
  String get spokenLanguage;

  /// No description provided for @spokenLanguageBody.
  ///
  /// In en, this message translates to:
  /// **'Used to transcribe your recordings. Picking it makes transcripts more accurate.'**
  String get spokenLanguageBody;

  /// No description provided for @detectAutomatically.
  ///
  /// In en, this message translates to:
  /// **'Detect automatically'**
  String get detectAutomatically;

  /// No description provided for @sectionAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get sectionAppearance;

  /// No description provided for @sectionRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get sectionRecording;

  /// No description provided for @audioQuality.
  ///
  /// In en, this message translates to:
  /// **'Audio quality'**
  String get audioQuality;

  /// No description provided for @sectionStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get sectionStorage;

  /// No description provided for @recordingCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 recording} other{{count} recordings}}'**
  String recordingCount(int count);

  /// No description provided for @audioSize.
  ///
  /// In en, this message translates to:
  /// **'{size} of audio'**
  String audioSize(String size);

  /// No description provided for @sizeError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the size'**
  String get sizeError;

  /// No description provided for @measuring.
  ///
  /// In en, this message translates to:
  /// **'Measuring…'**
  String get measuring;

  /// No description provided for @deleteAllRecordings.
  ///
  /// In en, this message translates to:
  /// **'Delete all recordings'**
  String get deleteAllRecordings;

  /// No description provided for @sectionAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get sectionAbout;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String version(String version);

  /// No description provided for @micAllowedShort.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get micAllowedShort;

  /// No description provided for @micNotYet.
  ///
  /// In en, this message translates to:
  /// **'Not allowed yet. Convora asks when you record.'**
  String get micNotYet;

  /// No description provided for @micBlockedShort.
  ///
  /// In en, this message translates to:
  /// **'Blocked. Turn it on in system settings.'**
  String get micBlockedShort;

  /// No description provided for @checking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get checking;

  /// No description provided for @micBrowser.
  ///
  /// In en, this message translates to:
  /// **'Managed by your browser'**
  String get micBrowser;

  /// No description provided for @microphone.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get microphone;

  /// No description provided for @darkMode.
  ///
  /// In en, this message translates to:
  /// **'Dark mode'**
  String get darkMode;

  /// No description provided for @on.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get on;

  /// No description provided for @off.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get off;

  /// No description provided for @nameHint.
  ///
  /// In en, this message translates to:
  /// **'Shown on the Record tab'**
  String get nameHint;

  /// No description provided for @deleteAccountWarning.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes your Convora account and every recording, transcript and summary, on this device and in your cloud backup.'**
  String get deleteAccountWarning;

  /// No description provided for @confirmWithPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter your password to confirm.'**
  String get confirmWithPassword;

  /// No description provided for @confirmWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Pick your Google account to confirm.'**
  String get confirmWithGoogle;

  /// No description provided for @deleteAccountTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get deleteAccountTitle;

  /// No description provided for @deleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting…'**
  String get deleting;

  /// No description provided for @switchMicTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch microphone?'**
  String get switchMicTitle;

  /// No description provided for @switchMicBody.
  ///
  /// In en, this message translates to:
  /// **'Recording will restart using {device}. What has been recorded so far will be discarded.'**
  String switchMicBody(String device);

  /// No description provided for @keepCurrent.
  ///
  /// In en, this message translates to:
  /// **'Keep current'**
  String get keepCurrent;

  /// No description provided for @switchAction.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get switchAction;

  /// No description provided for @elapsed.
  ///
  /// In en, this message translates to:
  /// **'Elapsed {time}'**
  String elapsed(String time);

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @resume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get resume;

  /// No description provided for @micNeededTitle.
  ///
  /// In en, this message translates to:
  /// **'Microphone access needed'**
  String get micNeededTitle;

  /// No description provided for @micNeededBody.
  ///
  /// In en, this message translates to:
  /// **'Convora needs your microphone to record. Audio stays on your device.'**
  String get micNeededBody;

  /// No description provided for @micOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Microphone is turned off'**
  String get micOffTitle;

  /// No description provided for @micOffBody.
  ///
  /// In en, this message translates to:
  /// **'Microphone access is blocked for Convora. Turn it on in Settings, then come back to start recording.'**
  String get micOffBody;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorTitle;

  /// No description provided for @recorderStopped.
  ///
  /// In en, this message translates to:
  /// **'The recorder stopped unexpectedly.'**
  String get recorderStopped;

  /// No description provided for @waitingForMic.
  ///
  /// In en, this message translates to:
  /// **'Waiting for microphone'**
  String get waitingForMic;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @defaultMic.
  ///
  /// In en, this message translates to:
  /// **'Default mic'**
  String get defaultMic;

  /// No description provided for @micNamed.
  ///
  /// In en, this message translates to:
  /// **'Microphone: {name}'**
  String micNamed(String name);

  /// No description provided for @chooseMic.
  ///
  /// In en, this message translates to:
  /// **'Choose microphone'**
  String get chooseMic;

  /// No description provided for @heroLabel.
  ///
  /// In en, this message translates to:
  /// **'AI-Powered Recording Made Simple'**
  String get heroLabel;

  /// No description provided for @heroLead.
  ///
  /// In en, this message translates to:
  /// **'AI-Powered\nRecording Made\n'**
  String get heroLead;

  /// No description provided for @heroAccent.
  ///
  /// In en, this message translates to:
  /// **'Simple'**
  String get heroAccent;

  /// No description provided for @recordingNow.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get recordingNow;

  /// No description provided for @paused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get paused;

  /// No description provided for @recErrCheck.
  ///
  /// In en, this message translates to:
  /// **'Could not check microphone access ({error}).'**
  String recErrCheck(String error);

  /// No description provided for @recErrStart.
  ///
  /// In en, this message translates to:
  /// **'Could not start recording ({error}).'**
  String recErrStart(String error);

  /// No description provided for @recErrSave.
  ///
  /// In en, this message translates to:
  /// **'Could not save the recording ({error}).'**
  String recErrSave(String error);

  /// No description provided for @recErrRecorder.
  ///
  /// In en, this message translates to:
  /// **'Recorder error ({error}).'**
  String recErrRecorder(String error);

  /// No description provided for @defaultRecordingName.
  ///
  /// In en, this message translates to:
  /// **'Recording {date}'**
  String defaultRecordingName(String date);

  /// No description provided for @untitledRecording.
  ///
  /// In en, this message translates to:
  /// **'Untitled recording'**
  String get untitledRecording;

  /// No description provided for @nameThisRecording.
  ///
  /// In en, this message translates to:
  /// **'Name This Recording'**
  String get nameThisRecording;

  /// No description provided for @stopPreview.
  ///
  /// In en, this message translates to:
  /// **'Stop preview'**
  String get stopPreview;

  /// No description provided for @playPreview.
  ///
  /// In en, this message translates to:
  /// **'Play preview'**
  String get playPreview;

  /// No description provided for @recordingName.
  ///
  /// In en, this message translates to:
  /// **'Recording name'**
  String get recordingName;

  /// No description provided for @summary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get summary;

  /// No description provided for @summaryCopied.
  ///
  /// In en, this message translates to:
  /// **'Summary copied'**
  String get summaryCopied;

  /// No description provided for @transcriptCopied.
  ///
  /// In en, this message translates to:
  /// **'Transcript copied'**
  String get transcriptCopied;

  /// No description provided for @askAboutRecording.
  ///
  /// In en, this message translates to:
  /// **'Ask about this recording'**
  String get askAboutRecording;

  /// No description provided for @notProcessed.
  ///
  /// In en, this message translates to:
  /// **'Not processed yet.'**
  String get notProcessed;

  /// No description provided for @copySummary.
  ///
  /// In en, this message translates to:
  /// **'Copy summary'**
  String get copySummary;

  /// No description provided for @keyPoints.
  ///
  /// In en, this message translates to:
  /// **'Key points'**
  String get keyPoints;

  /// No description provided for @actionItems.
  ///
  /// In en, this message translates to:
  /// **'Action items'**
  String get actionItems;

  /// No description provided for @copyTranscript.
  ///
  /// In en, this message translates to:
  /// **'Copy transcript'**
  String get copyTranscript;

  /// No description provided for @noSpeechFound.
  ///
  /// In en, this message translates to:
  /// **'(No speech found.)'**
  String get noSpeechFound;

  /// No description provided for @transcribingRecording.
  ///
  /// In en, this message translates to:
  /// **'Transcribing your recording…'**
  String get transcribingRecording;

  /// No description provided for @writingSummary.
  ///
  /// In en, this message translates to:
  /// **'Writing the summary…'**
  String get writingSummary;

  /// No description provided for @noAiResults.
  ///
  /// In en, this message translates to:
  /// **'No AI results yet.'**
  String get noAiResults;

  /// No description provided for @transcribeAndSummarize.
  ///
  /// In en, this message translates to:
  /// **'Transcribe & summarize'**
  String get transcribeAndSummarize;

  /// No description provided for @recordingDeleted.
  ///
  /// In en, this message translates to:
  /// **'This recording was deleted.'**
  String get recordingDeleted;

  /// No description provided for @goBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get goBack;

  /// No description provided for @cloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup'**
  String get cloudBackup;

  /// No description provided for @backupSynced.
  ///
  /// In en, this message translates to:
  /// **'Your recordings are saved to your account'**
  String get backupSynced;

  /// No description provided for @backupSyncing.
  ///
  /// In en, this message translates to:
  /// **'Backing up…'**
  String get backupSyncing;

  /// No description provided for @backupFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t back up. Tap to try again.'**
  String get backupFailed;

  /// No description provided for @backupOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get backupOff;

  /// No description provided for @downloadingAudio.
  ///
  /// In en, this message translates to:
  /// **'Downloading audio'**
  String get downloadingAudio;

  /// No description provided for @audioDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download the audio. Check your connection.'**
  String get audioDownloadFailed;

  /// No description provided for @statusRewriting.
  ///
  /// In en, this message translates to:
  /// **'Converting…'**
  String get statusRewriting;

  /// No description provided for @rewritingTranscript.
  ///
  /// In en, this message translates to:
  /// **'Converting the transcript…'**
  String get rewritingTranscript;

  /// No description provided for @transcriptScript.
  ///
  /// In en, this message translates to:
  /// **'Transcript writing'**
  String get transcriptScript;

  /// No description provided for @transcriptScriptDetail.
  ///
  /// In en, this message translates to:
  /// **'How transcripts and summaries are written.'**
  String get transcriptScriptDetail;

  /// No description provided for @scriptAsSpoken.
  ///
  /// In en, this message translates to:
  /// **'As spoken'**
  String get scriptAsSpoken;

  /// No description provided for @scriptAsSpokenDetail.
  ///
  /// In en, this message translates to:
  /// **'Written the way speech recognition hears it'**
  String get scriptAsSpokenDetail;

  /// No description provided for @scriptRomanUrdu.
  ///
  /// In en, this message translates to:
  /// **'Roman Urdu'**
  String get scriptRomanUrdu;

  /// No description provided for @scriptRomanUrduDetail.
  ///
  /// In en, this message translates to:
  /// **'Urdu in English letters, e.g. \"kal meeting 3 baje hai\"'**
  String get scriptRomanUrduDetail;

  /// No description provided for @scriptUrdu.
  ///
  /// In en, this message translates to:
  /// **'Urdu script'**
  String get scriptUrdu;

  /// No description provided for @scriptUrduDetail.
  ///
  /// In en, this message translates to:
  /// **'Urdu in Urdu letters, even when it was heard as Hindi'**
  String get scriptUrduDetail;

  /// No description provided for @scriptEnglish.
  ///
  /// In en, this message translates to:
  /// **'English (translated)'**
  String get scriptEnglish;

  /// No description provided for @scriptEnglishDetail.
  ///
  /// In en, this message translates to:
  /// **'Translated into English'**
  String get scriptEnglishDetail;

  /// No description provided for @voiceNoteName.
  ///
  /// In en, this message translates to:
  /// **'Voice note · {date}'**
  String voiceNoteName(String date);

  /// No description provided for @importedVoiceNote.
  ///
  /// In en, this message translates to:
  /// **'Voice note added. Transcribing…'**
  String get importedVoiceNote;

  /// No description provided for @unsupportedAudio.
  ///
  /// In en, this message translates to:
  /// **'Convora can\'t open that file. Share an audio file, voice note or video.'**
  String get unsupportedAudio;

  /// No description provided for @widgetRecordingsSaved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Recording from the widget added. Transcribing…} other{{count} recordings from the widget added. Transcribing…}}'**
  String widgetRecordingsSaved(int count);

  /// No description provided for @importFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add that file.'**
  String get importFailed;

  /// No description provided for @showOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get showOriginal;

  /// No description provided for @showConverted.
  ///
  /// In en, this message translates to:
  /// **'Converted'**
  String get showConverted;

  /// No description provided for @translateToEnglish.
  ///
  /// In en, this message translates to:
  /// **'Translate to English'**
  String get translateToEnglish;

  /// No description provided for @translating.
  ///
  /// In en, this message translates to:
  /// **'Translating to English…'**
  String get translating;

  /// No description provided for @showEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get showEnglish;

  /// No description provided for @translateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t translate it. Try again.'**
  String get translateFailed;

  /// No description provided for @transcribeAgain.
  ///
  /// In en, this message translates to:
  /// **'Transcribe again'**
  String get transcribeAgain;

  /// No description provided for @whichLanguageSpoken.
  ///
  /// In en, this message translates to:
  /// **'Which language was spoken?'**
  String get whichLanguageSpoken;

  /// No description provided for @bgRecordingTitle.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get bgRecordingTitle;

  /// No description provided for @bgPausedTitle.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get bgPausedTitle;

  /// No description provided for @bgStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get bgStop;

  /// No description provided for @bgWorkingMany.
  ///
  /// In en, this message translates to:
  /// **'Working on {count} recordings'**
  String bgWorkingMany(int count);

  /// No description provided for @bgSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep recording when your phone is locked'**
  String get bgSheetTitle;

  /// No description provided for @bgSheetBody.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications and unrestricted battery use, so Convora keeps recording and transcribing with the screen off. While it works, you\'ll see a notification with a Stop button.'**
  String get bgSheetBody;

  /// No description provided for @bgAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get bgAllow;

  /// No description provided for @bgSetting.
  ///
  /// In en, this message translates to:
  /// **'Recording with the phone locked'**
  String get bgSetting;

  /// No description provided for @bgSettingOn.
  ///
  /// In en, this message translates to:
  /// **'Allowed. Some phones also need Convora set to \"No restrictions\" in battery settings.'**
  String get bgSettingOn;

  /// No description provided for @bgSettingOff.
  ///
  /// In en, this message translates to:
  /// **'Not allowed: recording stops when the screen turns off. Tap to allow.'**
  String get bgSettingOff;

  /// No description provided for @bgPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get bgPause;

  /// No description provided for @bgResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get bgResume;

  /// No description provided for @bgTranscribingTitle.
  ///
  /// In en, this message translates to:
  /// **'Transcribing'**
  String get bgTranscribingTitle;

  /// No description provided for @bgSummarizingTitle.
  ///
  /// In en, this message translates to:
  /// **'Summarizing'**
  String get bgSummarizingTitle;

  /// No description provided for @bgConvertingTitle.
  ///
  /// In en, this message translates to:
  /// **'Converting'**
  String get bgConvertingTitle;

  /// No description provided for @todosTitle.
  ///
  /// In en, this message translates to:
  /// **'To-dos'**
  String get todosTitle;

  /// No description provided for @todosOpenCount.
  ///
  /// In en, this message translates to:
  /// **'{count} open to-dos'**
  String todosOpenCount(int count);

  /// No description provided for @todosEmpty.
  ///
  /// In en, this message translates to:
  /// **'No to-dos yet.\nAction items from your recordings show up here.'**
  String get todosEmpty;

  /// No description provided for @todosOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get todosOverdue;

  /// No description provided for @todosToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get todosToday;

  /// No description provided for @todosUpcoming.
  ///
  /// In en, this message translates to:
  /// **'Upcoming'**
  String get todosUpcoming;

  /// No description provided for @todosNoDate.
  ///
  /// In en, this message translates to:
  /// **'No date'**
  String get todosNoDate;

  /// No description provided for @todosDone.
  ///
  /// In en, this message translates to:
  /// **'Done ({count})'**
  String todosDone(int count);

  /// No description provided for @dueToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get dueToday;

  /// No description provided for @dueTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get dueTomorrow;

  /// No description provided for @dayAndTime.
  ///
  /// In en, this message translates to:
  /// **'{day}, {time}'**
  String dayAndTime(String day, String time);

  /// No description provided for @markDone.
  ///
  /// In en, this message translates to:
  /// **'Mark done'**
  String get markDone;

  /// No description provided for @markNotDone.
  ///
  /// In en, this message translates to:
  /// **'Mark not done'**
  String get markNotDone;

  /// No description provided for @setReminder.
  ///
  /// In en, this message translates to:
  /// **'Set reminder'**
  String get setReminder;

  /// No description provided for @changeReminder.
  ///
  /// In en, this message translates to:
  /// **'Change reminder'**
  String get changeReminder;

  /// No description provided for @removeReminder.
  ///
  /// In en, this message translates to:
  /// **'Remove reminder'**
  String get removeReminder;

  /// No description provided for @reminderAt.
  ///
  /// In en, this message translates to:
  /// **'Reminder: {when}'**
  String reminderAt(String when);

  /// No description provided for @reminderSet.
  ///
  /// In en, this message translates to:
  /// **'I\'ll remind you {when}.'**
  String reminderSet(String when);

  /// No description provided for @reminderInPast.
  ///
  /// In en, this message translates to:
  /// **'Pick a time that hasn\'t passed yet.'**
  String get reminderInPast;

  /// No description provided for @remindersBlocked.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off for Convora, so it can\'t remind you. Turn them on in settings.'**
  String get remindersBlocked;

  /// No description provided for @reminderFrom.
  ///
  /// In en, this message translates to:
  /// **'From \"{name}\"'**
  String reminderFrom(String name);

  /// No description provided for @remindersChannel.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get remindersChannel;

  /// No description provided for @fromRecording.
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String fromRecording(String name);

  /// No description provided for @tabCalendar.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get tabCalendar;

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// No description provided for @calendarDay.
  ///
  /// In en, this message translates to:
  /// **'{day}, {count, plural, =0{no to-dos} =1{1 to-do} other{{count} to-dos}}'**
  String calendarDay(String day, int count);

  /// No description provided for @calendarEmptyDay.
  ///
  /// In en, this message translates to:
  /// **'Nothing on this day.'**
  String get calendarEmptyDay;

  /// No description provided for @calendarNoDate.
  ///
  /// In en, this message translates to:
  /// **'No date ({count})'**
  String calendarNoDate(int count);

  /// No description provided for @addTodo.
  ///
  /// In en, this message translates to:
  /// **'Add to-do'**
  String get addTodo;

  /// No description provided for @todoHint.
  ///
  /// In en, this message translates to:
  /// **'What do you need to do?'**
  String get todoHint;

  /// No description provided for @addTime.
  ///
  /// In en, this message translates to:
  /// **'Add time'**
  String get addTime;

  /// No description provided for @removeTime.
  ///
  /// In en, this message translates to:
  /// **'Remove time'**
  String get removeTime;

  /// No description provided for @addedByYou.
  ///
  /// In en, this message translates to:
  /// **'Added by you'**
  String get addedByYou;

  /// No description provided for @deleteTodo.
  ///
  /// In en, this message translates to:
  /// **'Delete to-do'**
  String get deleteTodo;

  /// No description provided for @todoDeleted.
  ///
  /// In en, this message translates to:
  /// **'To-do deleted.'**
  String get todoDeleted;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @reminderBody.
  ///
  /// In en, this message translates to:
  /// **'{when} · {source}'**
  String reminderBody(String when, String source);

  /// No description provided for @sectionReminders.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get sectionReminders;

  /// No description provided for @autoReminders.
  ///
  /// In en, this message translates to:
  /// **'Automatic reminders'**
  String get autoReminders;

  /// No description provided for @autoRemindersDetail.
  ///
  /// In en, this message translates to:
  /// **'To-dos with a date remind you before they\'re due, or at 9 AM on the day when there\'s no time.'**
  String get autoRemindersDetail;

  /// No description provided for @reminderLead.
  ///
  /// In en, this message translates to:
  /// **'Remind me before'**
  String get reminderLead;

  /// No description provided for @leadMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} minutes before'**
  String leadMinutes(int minutes);

  /// No description provided for @leadHour.
  ///
  /// In en, this message translates to:
  /// **'1 hour before'**
  String get leadHour;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search recordings'**
  String get searchHint;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @searchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No recordings match \"{query}\".'**
  String searchNoResults(String query);

  /// No description provided for @foundInTranscript.
  ///
  /// In en, this message translates to:
  /// **'Found in transcript'**
  String get foundInTranscript;

  /// No description provided for @foundInSummary.
  ///
  /// In en, this message translates to:
  /// **'Found in summary'**
  String get foundInSummary;

  /// No description provided for @foundInTodos.
  ///
  /// In en, this message translates to:
  /// **'Found in to-dos'**
  String get foundInTodos;

  /// No description provided for @foundInName.
  ///
  /// In en, this message translates to:
  /// **'Found in name'**
  String get foundInName;

  /// No description provided for @matchOf.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total}'**
  String matchOf(int current, int total);

  /// No description provided for @previousMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get previousMatch;

  /// No description provided for @nextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get nextMatch;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @starred.
  ///
  /// In en, this message translates to:
  /// **'Starred'**
  String get starred;

  /// No description provided for @star.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get star;

  /// No description provided for @unstar.
  ///
  /// In en, this message translates to:
  /// **'Remove star'**
  String get unstar;

  /// No description provided for @foldersMenu.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get foldersMenu;

  /// No description provided for @manageFolders.
  ///
  /// In en, this message translates to:
  /// **'Manage folders'**
  String get manageFolders;

  /// No description provided for @noFoldersYet.
  ///
  /// In en, this message translates to:
  /// **'No folders yet. Make one to sort your recordings.'**
  String get noFoldersYet;

  /// No description provided for @folderCreated.
  ///
  /// In en, this message translates to:
  /// **'Folder “{name}” created'**
  String folderCreated(String name);

  /// No description provided for @renameRecording.
  ///
  /// In en, this message translates to:
  /// **'Rename recording'**
  String get renameRecording;

  /// No description provided for @folderLabel.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get folderLabel;

  /// No description provided for @recordingRemoved.
  ///
  /// In en, this message translates to:
  /// **'Recording deleted'**
  String get recordingRemoved;

  /// No description provided for @deleteAction.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteAction;

  /// No description provided for @moveToFolder.
  ///
  /// In en, this message translates to:
  /// **'Move to folder'**
  String get moveToFolder;

  /// No description provided for @newFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// No description provided for @noFolder.
  ///
  /// In en, this message translates to:
  /// **'No folder'**
  String get noFolder;

  /// No description provided for @folderName.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get folderName;

  /// No description provided for @renameFolder.
  ///
  /// In en, this message translates to:
  /// **'Rename folder'**
  String get renameFolder;

  /// No description provided for @removeFolder.
  ///
  /// In en, this message translates to:
  /// **'Remove folder'**
  String get removeFolder;

  /// No description provided for @removeFolderBody.
  ///
  /// In en, this message translates to:
  /// **'The recordings in \"{name}\" stay; they just won\'t be in a folder.'**
  String removeFolderBody(String name);

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @deleteRecording.
  ///
  /// In en, this message translates to:
  /// **'Delete recording'**
  String get deleteRecording;

  /// No description provided for @movedToFolder.
  ///
  /// In en, this message translates to:
  /// **'Moved to {name}.'**
  String movedToFolder(String name);

  /// No description provided for @folderEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing in this folder yet.'**
  String get folderEmpty;

  /// No description provided for @starredEmpty.
  ///
  /// In en, this message translates to:
  /// **'No starred recordings yet. Star one to find it here quickly.'**
  String get starredEmpty;

  /// No description provided for @recordingActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get recordingActions;

  /// No description provided for @playFrom.
  ///
  /// In en, this message translates to:
  /// **'Play from {time}'**
  String playFrom(String time);

  /// No description provided for @tapLineToPlay.
  ///
  /// In en, this message translates to:
  /// **'Tap a line to play it.'**
  String get tapLineToPlay;

  /// No description provided for @exportShare.
  ///
  /// In en, this message translates to:
  /// **'Export or share'**
  String get exportShare;

  /// No description provided for @exportInclude.
  ///
  /// In en, this message translates to:
  /// **'Include'**
  String get exportInclude;

  /// No description provided for @exportBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get exportBoth;

  /// No description provided for @exportFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get exportFormat;

  /// No description provided for @formatPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF'**
  String get formatPdf;

  /// No description provided for @formatWord.
  ///
  /// In en, this message translates to:
  /// **'Word'**
  String get formatWord;

  /// No description provided for @formatText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get formatText;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @shareAudio.
  ///
  /// In en, this message translates to:
  /// **'Share the audio'**
  String get shareAudio;

  /// No description provided for @saveAudio.
  ///
  /// In en, this message translates to:
  /// **'Save audio to Files'**
  String get saveAudio;

  /// No description provided for @audioSaved.
  ///
  /// In en, this message translates to:
  /// **'Audio saved to your files.'**
  String get audioSaved;

  /// No description provided for @audioSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the audio. Please try again.'**
  String get audioSaveFailed;

  /// No description provided for @exportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t make the file. Please try again.'**
  String get exportFailed;

  /// No description provided for @sectionSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get sectionSecurity;

  /// No description provided for @appLock.
  ///
  /// In en, this message translates to:
  /// **'App lock'**
  String get appLock;

  /// No description provided for @appLockDetail.
  ///
  /// In en, this message translates to:
  /// **'Ask for your fingerprint, face or screen lock when Convora opens.'**
  String get appLockDetail;

  /// No description provided for @lockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Convora is locked'**
  String get lockedTitle;

  /// No description provided for @lockedBody.
  ///
  /// In en, this message translates to:
  /// **'Your recordings stay private until you unlock.'**
  String get lockedBody;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @unlockReason.
  ///
  /// In en, this message translates to:
  /// **'Unlock Convora'**
  String get unlockReason;

  /// No description provided for @confirmLockReason.
  ///
  /// In en, this message translates to:
  /// **'Confirm it\'s you to turn on the app lock'**
  String get confirmLockReason;

  /// No description provided for @needScreenLock.
  ///
  /// In en, this message translates to:
  /// **'Set a screen lock on your phone first.'**
  String get needScreenLock;

  /// No description provided for @skipBack10.
  ///
  /// In en, this message translates to:
  /// **'Back 10 seconds'**
  String get skipBack10;

  /// No description provided for @skipForward10.
  ///
  /// In en, this message translates to:
  /// **'Forward 10 seconds'**
  String get skipForward10;

  /// No description provided for @playbackSpeedLabel.
  ///
  /// In en, this message translates to:
  /// **'Playback speed {speed}'**
  String playbackSpeedLabel(String speed);

  /// No description provided for @seekLabel.
  ///
  /// In en, this message translates to:
  /// **'Position in recording'**
  String get seekLabel;

  /// No description provided for @markMoment.
  ///
  /// In en, this message translates to:
  /// **'Mark'**
  String get markMoment;

  /// No description provided for @markMomentHint.
  ///
  /// In en, this message translates to:
  /// **'Mark this moment'**
  String get markMomentHint;

  /// No description provided for @marksCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 mark} other{{count} marks}}'**
  String marksCount(int count);

  /// No description provided for @marksTitle.
  ///
  /// In en, this message translates to:
  /// **'Marked moments'**
  String get marksTitle;

  /// No description provided for @playFromMark.
  ///
  /// In en, this message translates to:
  /// **'Play from {time}'**
  String playFromMark(String time);

  /// No description provided for @exactAlarmTitle.
  ///
  /// In en, this message translates to:
  /// **'Get reminders right on time?'**
  String get exactAlarmTitle;

  /// No description provided for @exactAlarmBody.
  ///
  /// In en, this message translates to:
  /// **'Android may hold reminders back by several minutes. Allow Convora to set alarms & reminders so they arrive on the minute.'**
  String get exactAlarmBody;

  /// No description provided for @allowAction.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allowAction;

  /// No description provided for @remindersOnTime.
  ///
  /// In en, this message translates to:
  /// **'Reminders on time'**
  String get remindersOnTime;

  /// No description provided for @remindersOnTimeOff.
  ///
  /// In en, this message translates to:
  /// **'Off: reminders may come a few minutes late. Tap to allow.'**
  String get remindersOnTimeOff;

  /// No description provided for @reminderPassed.
  ///
  /// In en, this message translates to:
  /// **'That time has already passed, so there\'s no reminder.'**
  String get reminderPassed;

  /// No description provided for @remindersOffNote.
  ///
  /// In en, this message translates to:
  /// **'Automatic reminders are off in Settings.'**
  String get remindersOffNote;

  /// No description provided for @reminderFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t set the reminder: {reason}'**
  String reminderFailed(String reason);

  /// No description provided for @checkReminders.
  ///
  /// In en, this message translates to:
  /// **'Check reminders'**
  String get checkReminders;

  /// No description provided for @checkRemindersHint.
  ///
  /// In en, this message translates to:
  /// **'See what could stop a reminder from arriving'**
  String get checkRemindersHint;

  /// No description provided for @notificationsStatus.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsStatus;

  /// No description provided for @notificationsOn.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get notificationsOn;

  /// No description provided for @notificationsOff.
  ///
  /// In en, this message translates to:
  /// **'Off: reminders can\'t show'**
  String get notificationsOff;

  /// No description provided for @exactStatus.
  ///
  /// In en, this message translates to:
  /// **'Alarms & reminders'**
  String get exactStatus;

  /// No description provided for @exactOn.
  ///
  /// In en, this message translates to:
  /// **'On time'**
  String get exactOn;

  /// No description provided for @exactOff.
  ///
  /// In en, this message translates to:
  /// **'Not allowed: reminders may come late'**
  String get exactOff;

  /// No description provided for @waitingReminders.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No reminders waiting} =1{1 reminder waiting} other{{count} reminders waiting}}'**
  String waitingReminders(int count);

  /// No description provided for @nextReminder.
  ///
  /// In en, this message translates to:
  /// **'Next: {title}, {when}'**
  String nextReminder(String title, String when);

  /// No description provided for @lastReminderError.
  ///
  /// In en, this message translates to:
  /// **'Last problem'**
  String get lastReminderError;

  /// No description provided for @timeZoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get timeZoneLabel;

  /// No description provided for @repeatAction.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get repeatAction;

  /// No description provided for @repeatNone.
  ///
  /// In en, this message translates to:
  /// **'Doesn\'t repeat'**
  String get repeatNone;

  /// No description provided for @repeatDaily.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get repeatDaily;

  /// No description provided for @repeatWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Every weekday'**
  String get repeatWeekdays;

  /// No description provided for @repeatWeekly.
  ///
  /// In en, this message translates to:
  /// **'Every week'**
  String get repeatWeekly;

  /// No description provided for @repeatMonthly.
  ///
  /// In en, this message translates to:
  /// **'Every month'**
  String get repeatMonthly;

  /// No description provided for @repeatNext.
  ///
  /// In en, this message translates to:
  /// **'Done. Next: {when}'**
  String repeatNext(String when);

  /// No description provided for @morningSummary.
  ///
  /// In en, this message translates to:
  /// **'Morning summary'**
  String get morningSummary;

  /// No description provided for @morningSummaryDetail.
  ///
  /// In en, this message translates to:
  /// **'At {time}, a list of the day\'s to-dos, on days with something planned.'**
  String morningSummaryDetail(String time);

  /// No description provided for @morningTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Today: 1 to-do} other{Today: {count} to-dos}}'**
  String morningTitle(int count);

  /// No description provided for @morningMore.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String morningMore(int count);

  /// No description provided for @morningSummaryTime.
  ///
  /// In en, this message translates to:
  /// **'Morning summary time'**
  String get morningSummaryTime;

  /// No description provided for @notesTab.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notesTab;

  /// No description provided for @noteStyleMinutes.
  ///
  /// In en, this message translates to:
  /// **'Meeting minutes'**
  String get noteStyleMinutes;

  /// No description provided for @noteStyleLecture.
  ///
  /// In en, this message translates to:
  /// **'Lecture notes'**
  String get noteStyleLecture;

  /// No description provided for @noteStyleStudy.
  ///
  /// In en, this message translates to:
  /// **'Study guide'**
  String get noteStyleStudy;

  /// No description provided for @noteStyleEmail.
  ///
  /// In en, this message translates to:
  /// **'Email recap'**
  String get noteStyleEmail;

  /// No description provided for @noteMinutesHint.
  ///
  /// In en, this message translates to:
  /// **'Who was there, what was discussed and decided, and who does what by when.'**
  String get noteMinutesHint;

  /// No description provided for @noteLectureHint.
  ///
  /// In en, this message translates to:
  /// **'Each topic in order, with definitions, examples and key takeaways.'**
  String get noteLectureHint;

  /// No description provided for @noteStudyHint.
  ///
  /// In en, this message translates to:
  /// **'A summary, key terms, likely questions and flashcards to test yourself.'**
  String get noteStudyHint;

  /// No description provided for @noteEmailHint.
  ///
  /// In en, this message translates to:
  /// **'A short, ready-to-send email of what was decided and what happens next.'**
  String get noteEmailHint;

  /// No description provided for @makeNotes.
  ///
  /// In en, this message translates to:
  /// **'Make notes'**
  String get makeNotes;

  /// No description provided for @makingNotes.
  ///
  /// In en, this message translates to:
  /// **'Writing your notes…'**
  String get makingNotes;

  /// No description provided for @remakeNotes.
  ///
  /// In en, this message translates to:
  /// **'Make again'**
  String get remakeNotes;

  /// No description provided for @copyNotes.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copyNotes;

  /// No description provided for @notesCopied.
  ///
  /// In en, this message translates to:
  /// **'Notes copied'**
  String get notesCopied;

  /// No description provided for @notesNeedTranscript.
  ///
  /// In en, this message translates to:
  /// **'Notes can be made once the recording has a transcript.'**
  String get notesNeedTranscript;

  /// No description provided for @flashcardsTitle.
  ///
  /// In en, this message translates to:
  /// **'Flashcards'**
  String get flashcardsTitle;

  /// No description provided for @tapToReveal.
  ///
  /// In en, this message translates to:
  /// **'Tap to see the answer'**
  String get tapToReveal;

  /// No description provided for @questionShort.
  ///
  /// In en, this message translates to:
  /// **'Q'**
  String get questionShort;

  /// No description provided for @answerShort.
  ///
  /// In en, this message translates to:
  /// **'A'**
  String get answerShort;

  /// No description provided for @addFiles.
  ///
  /// In en, this message translates to:
  /// **'Add a voice note, photos or files'**
  String get addFiles;

  /// No description provided for @attachPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos and screenshots'**
  String get attachPhotos;

  /// No description provided for @attachCamera.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get attachCamera;

  /// No description provided for @attachDocument.
  ///
  /// In en, this message translates to:
  /// **'Document (PDF or text)'**
  String get attachDocument;

  /// No description provided for @attachToWhich.
  ///
  /// In en, this message translates to:
  /// **'Add to which recording?'**
  String get attachToWhich;

  /// No description provided for @attachedTo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added 1 file to “{name}”} other{Added {count} files to “{name}”}}'**
  String attachedTo(int count, String name);

  /// No description provided for @attachSkipped.
  ///
  /// In en, this message translates to:
  /// **'Some files weren’t added. Photos, PDFs and text files work, up to {count} per recording on your plan.'**
  String attachSkipped(int count);

  /// No description provided for @attachmentsFull.
  ///
  /// In en, this message translates to:
  /// **'This recording already has {count} files, the most your plan allows.'**
  String attachmentsFull(int count);

  /// No description provided for @attachmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Photos and files'**
  String get attachmentsTitle;

  /// No description provided for @attachmentsHint.
  ///
  /// In en, this message translates to:
  /// **'The AI reads these with the transcript when you make notes or ask about this recording. They stay on this phone.'**
  String get attachmentsHint;

  /// No description provided for @addFile.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get addFile;

  /// No description provided for @removeFile.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeFile;

  /// No description provided for @openFile.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openFile;

  /// No description provided for @removeFileConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove “{name}” from this recording?'**
  String removeFileConfirm(String name);

  /// No description provided for @fileMissing.
  ///
  /// In en, this message translates to:
  /// **'This file is no longer on the phone.'**
  String get fileMissing;

  /// No description provided for @seePlans.
  ///
  /// In en, this message translates to:
  /// **'See plans'**
  String get seePlans;

  /// No description provided for @plansTitle.
  ///
  /// In en, this message translates to:
  /// **'Plans'**
  String get plansTitle;

  /// No description provided for @planSection.
  ///
  /// In en, this message translates to:
  /// **'Your plan'**
  String get planSection;

  /// No description provided for @planFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get planFree;

  /// No description provided for @planPro.
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get planPro;

  /// No description provided for @planUltra.
  ///
  /// In en, this message translates to:
  /// **'Ultra'**
  String get planUltra;

  /// No description provided for @billingMonthly.
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get billingMonthly;

  /// No description provided for @billingYearly.
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get billingYearly;

  /// No description provided for @pricePerMonth.
  ///
  /// In en, this message translates to:
  /// **'{price} a month'**
  String pricePerMonth(String price);

  /// No description provided for @pricePerYear.
  ///
  /// In en, this message translates to:
  /// **'{price} a year'**
  String pricePerYear(String price);

  /// No description provided for @priceFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get priceFree;

  /// No description provided for @trialBadge.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1-day free trial} other{{days}-day free trial}}'**
  String trialBadge(int days);

  /// No description provided for @currentPlan.
  ///
  /// In en, this message translates to:
  /// **'Your current plan'**
  String get currentPlan;

  /// No description provided for @choosePlan.
  ///
  /// In en, this message translates to:
  /// **'Get {plan}'**
  String choosePlan(String plan);

  /// No description provided for @startTrial.
  ///
  /// In en, this message translates to:
  /// **'Start free trial'**
  String get startTrial;

  /// No description provided for @restorePurchases.
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get restorePurchases;

  /// No description provided for @manageSubscription.
  ///
  /// In en, this message translates to:
  /// **'Manage subscription'**
  String get manageSubscription;

  /// No description provided for @plansNotOnSale.
  ///
  /// In en, this message translates to:
  /// **'Plans go on sale in the Google Play version of Convora.'**
  String get plansNotOnSale;

  /// No description provided for @purchaseDone.
  ///
  /// In en, this message translates to:
  /// **'You’re on {plan} now. Thank you!'**
  String purchaseDone(String plan);

  /// No description provided for @purchasePending.
  ///
  /// In en, this message translates to:
  /// **'Thank you! Your plan will update in a moment.'**
  String get purchasePending;

  /// No description provided for @purchaseFailed.
  ///
  /// In en, this message translates to:
  /// **'The purchase didn’t go through. Please try again.'**
  String get purchaseFailed;

  /// No description provided for @restoreDone.
  ///
  /// In en, this message translates to:
  /// **'Purchases checked. Your plan is up to date.'**
  String get restoreDone;

  /// No description provided for @featRecording.
  ///
  /// In en, this message translates to:
  /// **'Unlimited recording on your phone'**
  String get featRecording;

  /// No description provided for @featTranscriptions.
  ///
  /// In en, this message translates to:
  /// **'{count} transcriptions a month, up to {minutes} min each'**
  String featTranscriptions(int count, int minutes);

  /// No description provided for @featMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} transcription minutes a month, up to {minutes} min a recording'**
  String featMinutes(String count, int minutes);

  /// No description provided for @featMessages.
  ///
  /// In en, this message translates to:
  /// **'{count} AI messages a month (chat questions and notes)'**
  String featMessages(String count);

  /// No description provided for @featSummaries.
  ///
  /// In en, this message translates to:
  /// **'Summaries, to-dos and note styles'**
  String get featSummaries;

  /// No description provided for @featFiles.
  ///
  /// In en, this message translates to:
  /// **'{count} photos or files per recording'**
  String featFiles(int count);

  /// No description provided for @featBackupText.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup of transcripts, summaries and notes'**
  String get featBackupText;

  /// No description provided for @featBackupAll.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup with the audio too'**
  String get featBackupAll;

  /// No description provided for @featBeta.
  ///
  /// In en, this message translates to:
  /// **'New features before everyone else'**
  String get featBeta;

  /// No description provided for @planRenews.
  ///
  /// In en, this message translates to:
  /// **'Renews or ends on {date}'**
  String planRenews(String date);

  /// No description provided for @planUnknown.
  ///
  /// In en, this message translates to:
  /// **'Your plan couldn’t be loaded. Pull to try again later.'**
  String get planUnknown;

  /// No description provided for @usageTranscriptions.
  ///
  /// In en, this message translates to:
  /// **'Transcriptions: {used} of {limit}'**
  String usageTranscriptions(int used, int limit);

  /// No description provided for @usageMinutes.
  ///
  /// In en, this message translates to:
  /// **'Transcription minutes: {used} of {limit}'**
  String usageMinutes(int used, String limit);

  /// No description provided for @usageMessages.
  ///
  /// In en, this message translates to:
  /// **'AI messages: {used} of {limit}'**
  String usageMessages(int used, String limit);

  /// No description provided for @limitTranscriptions.
  ///
  /// In en, this message translates to:
  /// **'You’ve used this month’s transcriptions.'**
  String get limitTranscriptions;

  /// No description provided for @limitMinutes.
  ///
  /// In en, this message translates to:
  /// **'You’ve used this month’s transcription minutes.'**
  String get limitMinutes;

  /// No description provided for @limitLength.
  ///
  /// In en, this message translates to:
  /// **'This recording is longer than your plan transcribes.'**
  String get limitLength;

  /// No description provided for @limitMessages.
  ///
  /// In en, this message translates to:
  /// **'You’ve used this month’s AI messages.'**
  String get limitMessages;

  /// No description provided for @limitFiles.
  ///
  /// In en, this message translates to:
  /// **'Your plan reads fewer files per recording.'**
  String get limitFiles;

  /// No description provided for @limitBackup.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup comes with Pro and Ultra.'**
  String get limitBackup;

  /// No description provided for @limitSummaries.
  ///
  /// In en, this message translates to:
  /// **'You’ve used this month’s AI summaries.'**
  String get limitSummaries;

  /// No description provided for @limitRewrites.
  ///
  /// In en, this message translates to:
  /// **'You’ve used this month’s transcript conversions and translations.'**
  String get limitRewrites;

  /// No description provided for @limitUpgrade.
  ///
  /// In en, this message translates to:
  /// **'{reason} See plans to do more.'**
  String limitUpgrade(String reason);

  /// No description provided for @backupTextOnly.
  ///
  /// In en, this message translates to:
  /// **'Backing up transcripts and notes. Audio backup comes with Ultra.'**
  String get backupTextOnly;

  /// No description provided for @deleteDataFailed.
  ///
  /// In en, this message translates to:
  /// **'Your data couldn’t be deleted, so your account was kept. Check your connection and try again.'**
  String get deleteDataFailed;

  /// No description provided for @deleteKeepsSubscription.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account doesn’t cancel your subscription. Cancel it in Google Play first so you aren’t charged again.'**
  String get deleteKeepsSubscription;

  /// No description provided for @subscriptionTermsTrial.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day free} other{{days} days free}}, then {price}. Renews automatically until you cancel. Cancel anytime in Google Play, at least 24 hours before the trial ends, to avoid being charged.'**
  String subscriptionTermsTrial(int days, String price);

  /// No description provided for @subscriptionTerms.
  ///
  /// In en, this message translates to:
  /// **'{price}. Renews automatically until you cancel in Google Play.'**
  String subscriptionTerms(String price);

  /// No description provided for @lengthNote.
  ///
  /// In en, this message translates to:
  /// **'Recordings longer than about 50 minutes at Standard quality (25 at High) are too big to transcribe.'**
  String get lengthNote;

  /// No description provided for @trialReminderTitle.
  ///
  /// In en, this message translates to:
  /// **'Your Convora trial ends soon'**
  String get trialReminderTitle;

  /// No description provided for @trialReminderBody.
  ///
  /// In en, this message translates to:
  /// **'Your free trial ends in 2 days. You’ll be charged then unless you cancel in Google Play.'**
  String get trialReminderBody;

  /// No description provided for @aiLabel.
  ///
  /// In en, this message translates to:
  /// **'Made by AI. It can make mistakes.'**
  String get aiLabel;

  /// No description provided for @reportAi.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get reportAi;

  /// No description provided for @reportAiTitle.
  ///
  /// In en, this message translates to:
  /// **'Report this AI content?'**
  String get reportAiTitle;

  /// No description provided for @reportAiBody.
  ///
  /// In en, this message translates to:
  /// **'If the AI wrote something harmful, offensive or wrong, we’ll review it. The text you report is sent to Convora for review.'**
  String get reportAiBody;

  /// No description provided for @reportSent.
  ///
  /// In en, this message translates to:
  /// **'Thanks. We’ll look into it.'**
  String get reportSent;

  /// No description provided for @reportFailed.
  ///
  /// In en, this message translates to:
  /// **'The report couldn’t be sent. Try again later.'**
  String get reportFailed;

  /// No description provided for @consentTitle.
  ///
  /// In en, this message translates to:
  /// **'Recording other people?'**
  String get consentTitle;

  /// No description provided for @consentBody.
  ///
  /// In en, this message translates to:
  /// **'Ask them first. In many places, everyone in a conversation must agree before it’s recorded. You’re responsible for following the law where you are.'**
  String get consentBody;

  /// No description provided for @consentOk.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get consentOk;

  /// No description provided for @licenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get licenses;

  /// No description provided for @phoneAudioRestart.
  ///
  /// In en, this message translates to:
  /// **'Recording will start over. What has been recorded so far will be discarded.'**
  String get phoneAudioRestart;

  /// No description provided for @phoneAudioDeclined.
  ///
  /// In en, this message translates to:
  /// **'Recording your mic only'**
  String get phoneAudioDeclined;

  /// No description provided for @recordFrom.
  ///
  /// In en, this message translates to:
  /// **'Record from'**
  String get recordFrom;

  /// No description provided for @recordFromNamed.
  ///
  /// In en, this message translates to:
  /// **'Record from: {source}'**
  String recordFromNamed(String source);

  /// No description provided for @sourceMic.
  ///
  /// In en, this message translates to:
  /// **'Mic'**
  String get sourceMic;

  /// No description provided for @sourcePhoneAndMic.
  ///
  /// In en, this message translates to:
  /// **'Phone + mic'**
  String get sourcePhoneAndMic;

  /// No description provided for @sourcePhone.
  ///
  /// In en, this message translates to:
  /// **'Phone only'**
  String get sourcePhone;

  /// No description provided for @startAction.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get startAction;

  /// No description provided for @applyAction.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get applyAction;

  /// No description provided for @recordPhoneAudio.
  ///
  /// In en, this message translates to:
  /// **'Record phone audio'**
  String get recordPhoneAudio;

  /// No description provided for @recordPhoneAudioHint.
  ///
  /// In en, this message translates to:
  /// **'Videos, music and most apps. Taken straight from the phone, so no room noise.'**
  String get recordPhoneAudioHint;

  /// No description provided for @recordMicrophone.
  ///
  /// In en, this message translates to:
  /// **'Record microphone'**
  String get recordMicrophone;

  /// No description provided for @recordMicrophoneHint.
  ///
  /// In en, this message translates to:
  /// **'Your voice and the room around you.'**
  String get recordMicrophoneHint;

  /// No description provided for @reduceRoomNoise.
  ///
  /// In en, this message translates to:
  /// **'Reduce room noise'**
  String get reduceRoomNoise;

  /// No description provided for @reduceRoomNoiseHint.
  ///
  /// In en, this message translates to:
  /// **'Keeps the mic quiet until you speak.'**
  String get reduceRoomNoiseHint;

  /// No description provided for @iphonePhoneAudioNote.
  ///
  /// In en, this message translates to:
  /// **'iPhone doesn’t let apps record other apps’ sound, so Convora records the microphone.'**
  String get iphonePhoneAudioNote;

  /// No description provided for @reduceRoomNoiseIphoneHint.
  ///
  /// In en, this message translates to:
  /// **'Uses iPhone’s voice processing to cut background noise. Best for one voice up close; turn it off for lectures or a whole room.'**
  String get reduceRoomNoiseIphoneHint;

  /// No description provided for @phoneAudioAllowNote.
  ///
  /// In en, this message translates to:
  /// **'Android asks you to allow this each time, on its own “Start now” screen.'**
  String get phoneAudioAllowNote;

  /// No description provided for @micOnlyNote.
  ///
  /// In en, this message translates to:
  /// **'Only the microphone records. Turn on phone audio to record videos and apps without the room.'**
  String get micOnlyNote;

  /// No description provided for @checkForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkForUpdates;

  /// No description provided for @updateChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get updateChecking;

  /// No description provided for @updateUpToDate.
  ///
  /// In en, this message translates to:
  /// **'You’re up to date'**
  String get updateUpToDate;

  /// No description provided for @updateAvailableShort.
  ///
  /// In en, this message translates to:
  /// **'Update available: {version}'**
  String updateAvailableShort(String version);

  /// No description provided for @updateAvailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Update available'**
  String get updateAvailableTitle;

  /// No description provided for @updateAvailableBody.
  ///
  /// In en, this message translates to:
  /// **'Convora {version} (build {build}) is ready. It’s a {size} download and installs over this version. Your recordings stay.'**
  String updateAvailableBody(String version, int build, String size);

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateNow;

  /// No description provided for @updateLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateLater;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading {percent}%'**
  String updateDownloading(int percent);

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn’t check for updates. Check your connection.'**
  String get updateCheckFailed;

  /// No description provided for @updateDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'The update couldn’t be downloaded. Try again.'**
  String get updateDownloadFailed;

  /// No description provided for @updateAllowTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow Convora to install updates'**
  String get updateAllowTitle;

  /// No description provided for @updateAllowBody.
  ///
  /// In en, this message translates to:
  /// **'Android asks for this once. Turn on “Allow from this source”, then come back and tap Update again.'**
  String get updateAllowBody;

  /// No description provided for @versionBuild.
  ///
  /// In en, this message translates to:
  /// **'Version {version} (build {build})'**
  String versionBuild(String version, int build);

  /// No description provided for @phoneAudioCallsNote.
  ///
  /// In en, this message translates to:
  /// **'Calls and meeting apps such as WhatsApp, Zoom and Meet can’t be recorded by other apps on Android. To keep a meeting, use its own recording and share the file to Convora.'**
  String get phoneAudioCallsNote;

  /// No description provided for @muteMic.
  ///
  /// In en, this message translates to:
  /// **'Mute mic'**
  String get muteMic;

  /// No description provided for @unmuteMic.
  ///
  /// In en, this message translates to:
  /// **'Unmute mic'**
  String get unmuteMic;

  /// No description provided for @callActiveBanner.
  ///
  /// In en, this message translates to:
  /// **'A call or meeting is on. Android doesn’t let other apps hear calls, so Convora may record silence until it ends. To keep a meeting, use Zoom’s or Meet’s own recording and share the file to Convora.'**
  String get callActiveBanner;

  /// No description provided for @voiceNoteFromFiles.
  ///
  /// In en, this message translates to:
  /// **'Voice note, audio or video file'**
  String get voiceNoteFromFiles;

  /// No description provided for @addVoiceNote.
  ///
  /// In en, this message translates to:
  /// **'Add a voice note'**
  String get addVoiceNote;

  /// No description provided for @historyAddVoiceNote.
  ///
  /// In en, this message translates to:
  /// **'Add a voice note or video from Files'**
  String get historyAddVoiceNote;

  /// No description provided for @transcribingVoiceNote.
  ///
  /// In en, this message translates to:
  /// **'Transcribing {name}…'**
  String transcribingVoiceNote(String name);

  /// No description provided for @voiceNoteReady.
  ///
  /// In en, this message translates to:
  /// **'Ready. Ask anything about this voice note.'**
  String get voiceNoteReady;

  /// No description provided for @voiceNoteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t transcribe the voice note. Open it in History to try again.'**
  String get voiceNoteFailed;

  /// No description provided for @pickedNotAudio.
  ///
  /// In en, this message translates to:
  /// **'That isn\'t an audio or video file. Pick a voice note, audio or video file.'**
  String get pickedNotAudio;

  /// No description provided for @chatNothingVoiceHint.
  ///
  /// In en, this message translates to:
  /// **'Or add a voice note from your Files, such as one saved from WhatsApp.'**
  String get chatNothingVoiceHint;

  /// No description provided for @updateRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Update Convora'**
  String get updateRequiredTitle;

  /// No description provided for @updateRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'Version {version} ({size}) is ready. Update to keep using Convora. Your recordings stay on your phone.'**
  String updateRequiredBody(String version, String size);

  /// No description provided for @whatsNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get whatsNew;

  /// No description provided for @updateFailedRetry.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t download the update. Check your connection and try again.'**
  String get updateFailedRetry;

  /// Default name of a recording made from a video someone shared in or picked; date is short, e.g. Dec 9.
  ///
  /// In en, this message translates to:
  /// **'Video · {date}'**
  String videoName(String date);

  /// Toast after a shared or picked video was added.
  ///
  /// In en, this message translates to:
  /// **'Video added. Transcribing…'**
  String get importedVideo;

  /// Heading over the stills taken from a video, on its recording's page.
  ///
  /// In en, this message translates to:
  /// **'From the video'**
  String get videoFrames;

  /// Accessibility label of one still from a video; time is like 1:05.
  ///
  /// In en, this message translates to:
  /// **'Frame at {time}'**
  String videoFrameAt(String time);

  /// Title of the sheet listing saved AI chats.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get chatHistory;

  /// Tooltip of the button that opens the saved AI chats.
  ///
  /// In en, this message translates to:
  /// **'Chat history'**
  String get chatHistoryButton;

  /// No description provided for @searchChats.
  ///
  /// In en, this message translates to:
  /// **'Search chats'**
  String get searchChats;

  /// No description provided for @chatsPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get chatsPinned;

  /// No description provided for @chatsToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get chatsToday;

  /// No description provided for @chatsYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get chatsYesterday;

  /// Group of chats from 2 to 6 days ago.
  ///
  /// In en, this message translates to:
  /// **'Previous 7 days'**
  String get chatsWeek;

  /// No description provided for @chatsOlder.
  ///
  /// In en, this message translates to:
  /// **'Older'**
  String get chatsOlder;

  /// No description provided for @chatsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No chats yet. Your conversations are kept here.'**
  String get chatsEmpty;

  /// No description provided for @chatsNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No chats match.'**
  String get chatsNoMatch;

  /// No description provided for @untitledChat.
  ///
  /// In en, this message translates to:
  /// **'Untitled chat'**
  String get untitledChat;

  /// No description provided for @renameChat.
  ///
  /// In en, this message translates to:
  /// **'Rename chat'**
  String get renameChat;

  /// No description provided for @chatName.
  ///
  /// In en, this message translates to:
  /// **'Chat name'**
  String get chatName;

  /// No description provided for @pinChat.
  ///
  /// In en, this message translates to:
  /// **'Pin'**
  String get pinChat;

  /// No description provided for @unpinChat.
  ///
  /// In en, this message translates to:
  /// **'Unpin'**
  String get unpinChat;

  /// No description provided for @deleteChat.
  ///
  /// In en, this message translates to:
  /// **'Delete chat'**
  String get deleteChat;

  /// No description provided for @chatDeleted.
  ///
  /// In en, this message translates to:
  /// **'Chat deleted'**
  String get chatDeleted;

  /// Marks the chat that's open in the AI tab, in the chat history.
  ///
  /// In en, this message translates to:
  /// **'Open now'**
  String get openChat;

  /// No description provided for @statusOnPhone.
  ///
  /// In en, this message translates to:
  /// **'Transcribing on this phone · {percent}%'**
  String statusOnPhone(int percent);

  /// No description provided for @transcribingOnPhone.
  ///
  /// In en, this message translates to:
  /// **'Transcribing on this phone, without internet · {percent}%'**
  String transcribingOnPhone(int percent);

  /// No description provided for @summaryWaiting.
  ///
  /// In en, this message translates to:
  /// **'Transcribed. The summary will be added by itself when you\'re back online.'**
  String get summaryWaiting;

  /// No description provided for @sectionOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline mode'**
  String get sectionOffline;

  /// No description provided for @offlineTitle.
  ///
  /// In en, this message translates to:
  /// **'Transcribe without internet'**
  String get offlineTitle;

  /// No description provided for @offlineBody.
  ///
  /// In en, this message translates to:
  /// **'One download of {size}. Then Urdu and English recordings made offline are transcribed on this phone. Summaries, AI chat and other languages still need internet.'**
  String offlineBody(String size);

  /// No description provided for @offlinePlan.
  ///
  /// In en, this message translates to:
  /// **'Part of Pro and Ultra. Urdu and English recordings made without internet are transcribed on your phone.'**
  String get offlinePlan;

  /// No description provided for @offlinePlanUnknown.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check your plan. Try again when you\'re online.'**
  String get offlinePlanUnknown;

  /// No description provided for @featOffline.
  ///
  /// In en, this message translates to:
  /// **'Transcribing without internet, on your phone'**
  String get featOffline;

  /// No description provided for @offlineReady.
  ///
  /// In en, this message translates to:
  /// **'Ready. Urdu and English recordings made offline are transcribed on this phone. Summaries, AI chat and other languages still need internet.'**
  String get offlineReady;

  /// No description provided for @offlineDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading: {done} of {size}'**
  String offlineDownloading(String done, String size);

  /// No description provided for @offlineChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the download…'**
  String get offlineChecking;

  /// No description provided for @offlinePaused.
  ///
  /// In en, this message translates to:
  /// **'Download stopped at {done} of {size}'**
  String offlinePaused(String done, String size);

  /// No description provided for @offlineContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get offlineContinue;

  /// No description provided for @offlineTooSmall.
  ///
  /// In en, this message translates to:
  /// **'This phone doesn\'t have enough memory for it. About 4 GB is needed.'**
  String get offlineTooSmall;

  /// No description provided for @offlineNoSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough free space. Free up about {size} and try again.'**
  String offlineNoSpace(String size);

  /// No description provided for @offlineMobileTitle.
  ///
  /// In en, this message translates to:
  /// **'Use mobile data?'**
  String get offlineMobileTitle;

  /// No description provided for @offlineMobileBody.
  ///
  /// In en, this message translates to:
  /// **'You\'re not on Wi-Fi. The download is {size}.'**
  String offlineMobileBody(String size);

  /// No description provided for @offlineDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get offlineDownload;

  /// No description provided for @offlineDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete the download'**
  String get offlineDelete;

  /// No description provided for @offlineDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Frees {size}. You can download it again any time.'**
  String offlineDeleteBody(String size);

  /// No description provided for @offlineLastRun.
  ///
  /// In en, this message translates to:
  /// **'Last time: {sound} of sound took {took}'**
  String offlineLastRun(String sound, String took);

  /// No description provided for @bgDownloadingOffline.
  ///
  /// In en, this message translates to:
  /// **'Downloading offline mode'**
  String get bgDownloadingOffline;

  /// No description provided for @voiceMessage.
  ///
  /// In en, this message translates to:
  /// **'Voice message'**
  String get voiceMessage;

  /// No description provided for @voiceListening.
  ///
  /// In en, this message translates to:
  /// **'Listening…'**
  String get voiceListening;

  /// No description provided for @voiceTranscribing.
  ///
  /// In en, this message translates to:
  /// **'Understanding your message…'**
  String get voiceTranscribing;

  /// No description provided for @voiceAnswering.
  ///
  /// In en, this message translates to:
  /// **'Answering…'**
  String get voiceAnswering;

  /// No description provided for @voiceNothingHeard.
  ///
  /// In en, this message translates to:
  /// **'Didn\'t catch that. Try again, a little closer to the phone.'**
  String get voiceNothingHeard;

  /// No description provided for @voiceMicNeeded.
  ///
  /// In en, this message translates to:
  /// **'Convora needs your microphone for voice messages.'**
  String get voiceMicNeeded;

  /// No description provided for @voiceMicOff.
  ///
  /// In en, this message translates to:
  /// **'Microphone access is blocked for Convora. Turn it on in Settings to send voice messages.'**
  String get voiceMicOff;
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
      <String>['ar', 'en', 'ur'].contains(locale.languageCode);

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
    case 'ur':
      return AppLocalizationsUr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
