// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get back => 'Back';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get continueAction => 'Continue';

  @override
  String get openSettings => 'Open settings';

  @override
  String get tryAgain => 'Try again';

  @override
  String get retry => 'Retry';

  @override
  String get stop => 'Stop';

  @override
  String get play => 'Play';

  @override
  String get close => 'Close';

  @override
  String get send => 'Send';

  @override
  String get somethingWentWrong => 'Something went wrong.';

  @override
  String get password => 'Password';

  @override
  String get enterPassword => 'Enter your password';

  @override
  String termsAgree(String terms, String privacy) {
    return 'By continuing you agree to the $terms and $privacy.';
  }

  @override
  String get termsOfUse => 'Terms of Use';

  @override
  String get privacyPolicy => 'Privacy Policy';

  @override
  String get openOnWeb => 'Open on the web';

  @override
  String get deleteAccountHelp => 'Deleting your account';

  @override
  String get linkFailed =>
      'Couldn\'t open the page. Check your browser and try again.';

  @override
  String working(String label) {
    return '$label, working';
  }

  @override
  String minutesShort(int minutes) {
    return '${minutes}m';
  }

  @override
  String get tabRecord => 'Record';

  @override
  String get tabHistory => 'History';

  @override
  String get tabAi => 'AI';

  @override
  String get tabSettings => 'Settings';

  @override
  String get statusTranscribing => 'Transcribing…';

  @override
  String get statusSummarizing => 'Summarizing…';

  @override
  String get statusDone => 'Summary ready';

  @override
  String get statusFailed => 'AI failed';

  @override
  String get statusWaiting => 'Waiting for internet';

  @override
  String get waitingForInternet =>
      'Your recording is safe on this phone. It will be transcribed and summarized by itself when you\'re back online.';

  @override
  String get tryNow => 'Try now';

  @override
  String get redoOffline => 'You\'re offline. Your transcript is unchanged.';

  @override
  String get historyEmpty =>
      'No recordings yet.\nTap the mic on Record to start.';

  @override
  String get goodMorning => 'Good morning,';

  @override
  String get goodAfternoon => 'Good afternoon,';

  @override
  String get goodEvening => 'Good evening,';

  @override
  String get notifications => 'Notifications';

  @override
  String get welcomeToConvora => 'Welcome to Convora';

  @override
  String get profile => 'Profile';

  @override
  String profileNamed(String name) {
    return 'Profile, $name';
  }

  @override
  String get startRecording => 'Start recording';

  @override
  String get tapToStart => 'Tap to start';

  @override
  String get weeklyActivity => 'Your Weekly Activity';

  @override
  String get statRecordings => 'Recording';

  @override
  String get statRecorded => 'Recorded';

  @override
  String get summaries => 'Summaries';

  @override
  String get newChat => 'New chat';

  @override
  String get chat => 'Chat';

  @override
  String get summariesEmpty =>
      'Record something and Convora will transcribe and summarize it.';

  @override
  String get allRecordings => 'All recordings';

  @override
  String get chooseScope => 'Choose what to ask about';

  @override
  String askingAbout(String scope) {
    return 'Asking about: $scope';
  }

  @override
  String get askAbout => 'Ask about';

  @override
  String withTranscripts(int count) {
    return '$count with transcripts';
  }

  @override
  String get suggestLastRecording => 'Key notes from my last recording';

  @override
  String get suggestThisWeek => 'Key notes from this week';

  @override
  String get suggestMyActions => 'List my action items';

  @override
  String get suggestMostTalked => 'What did I talk about most?';

  @override
  String get suggestThisRecording => 'Key notes from this recording';

  @override
  String get suggestActions => 'List the action items';

  @override
  String get suggestThreeBullets => 'Summarize it in 3 bullets';

  @override
  String get suggestOpenQuestions => 'What questions were left open?';

  @override
  String get chatEmptyTitle => 'Ask about your recordings';

  @override
  String get chatNothingTitle => 'Record something first';

  @override
  String get chatEmptyBody =>
      'Get key notes, find what was decided, or pull out to-dos. Answers come only from what you recorded.';

  @override
  String get chatNothingBody =>
      'Once a recording is transcribed, you can ask about it here.';

  @override
  String get youAsked => 'You asked';

  @override
  String get answerCopied => 'Answer copied';

  @override
  String get copyAnswer => 'Copy answer';

  @override
  String get readingRecordings => 'Reading your recordings…';

  @override
  String get nothingToAsk => 'Nothing to ask about yet';

  @override
  String get errAiNotConfigured =>
      'AI isn\'t set up yet. Add the API keys to the Convora backend.';

  @override
  String get errTooLong => 'This recording is too long to transcribe.';

  @override
  String get errTooMuch => 'Too much to read at once. Ask about one recording.';

  @override
  String get errNetwork =>
      'Couldn\'t reach the AI service. Check your connection.';

  @override
  String get errSignedOut => 'Please sign in again.';

  @override
  String get errRefused => 'The AI couldn\'t help with this one.';

  @override
  String get errAiFailed => 'The AI request failed. Try again.';

  @override
  String get errTranscribeFailed => 'Transcription failed. Try again.';

  @override
  String get errLimit => 'AI limit reached, try again shortly.';

  @override
  String get errNoSpeech => 'No speech was found in this recording.';

  @override
  String get errSomethingTryAgain => 'Something went wrong. Try again.';

  @override
  String get errInterrupted => 'Interrupted.';

  @override
  String get authWrongCredentials => 'Email or password is wrong.';

  @override
  String get authEmailInUse =>
      'An account with this email already exists. Log in instead.';

  @override
  String get authWeakPassword =>
      'Choose a longer password (at least 8 characters).';

  @override
  String get authInvalidEmail => 'That email address doesn\'t look right.';

  @override
  String get authTooManyAttempts =>
      'Too many attempts. Wait a minute and try again.';

  @override
  String get authNetwork => 'No connection. Check your internet and try again.';

  @override
  String get authCancelled => 'Sign-in was cancelled.';

  @override
  String get authUseOtherMethod =>
      'This email already has a password account. Log in with your password.';

  @override
  String get authGoogleUnavailable =>
      'Google sign-in isn\'t available on this device.';

  @override
  String get authNotConfigured => 'Sign-in isn\'t set up in this build yet.';

  @override
  String authUnknown(String detail) {
    return 'Couldn\'t sign you in$detail. Try again.';
  }

  @override
  String get enterName => 'Enter your name';

  @override
  String get enterValidEmail => 'Enter a valid email';

  @override
  String get useAtLeast8 => 'Use at least 8 characters';

  @override
  String get enterEmailFirst => 'Enter your email above first.';

  @override
  String resetSent(String email) {
    return 'If $email has an account, a reset link is on its way.';
  }

  @override
  String get createAccountTitle => 'Create Your\nAccount.';

  @override
  String get welcomeBackTitle => 'Welcome\nBack.';

  @override
  String get signUpBody =>
      'Sign up to keep your recordings, transcripts and summaries tied to you.';

  @override
  String get logInBody => 'Log in to pick up where you left off.';

  @override
  String get signUp => 'Sign up';

  @override
  String get logIn => 'Log in';

  @override
  String get nameField => 'Name';

  @override
  String get emailField => 'Email';

  @override
  String get atLeast8 => 'At least 8 characters';

  @override
  String get hidePassword => 'Hide password';

  @override
  String get showPassword => 'Show password';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get createAccount => 'Create account';

  @override
  String get orDivider => 'or';

  @override
  String get continueWithApple => 'Continue with Apple';

  @override
  String get appleComingSoon =>
      'Sign in with Apple is coming soon. Use Google or email for now.';

  @override
  String get continueWithGoogle => 'Continue with Google';

  @override
  String get voiceRecording => 'Voice Recording';

  @override
  String get welcomeHeadline => 'Every Word Is\nCarefully Captured';

  @override
  String get welcomeBody =>
      'Transcripts, summaries and action items from every meeting, lecture and voice note.';

  @override
  String get getStarted => 'Get started';

  @override
  String get alreadyHaveAccount => 'I Already Have An Account';

  @override
  String get exampleSummaryLabel =>
      'Example summary: Team standup, 3 action items';

  @override
  String get exampleTitle => 'Team standup';

  @override
  String get exampleActions => '3 action items';

  @override
  String get exampleItemShip => 'Ship beta Friday';

  @override
  String get exampleItemNotes => 'Release notes';

  @override
  String get exampleTranscriptLabel => 'Example transcript';

  @override
  String get transcript => 'Transcript';

  @override
  String get exampleQuote =>
      '“Okay, so the beta is ready. Let’s ship it on Friday and write the release notes tomorrow.”';

  @override
  String get allowMicrophone => 'Allow microphone';

  @override
  String get maybeLater => 'Maybe later';

  @override
  String stepOf(int step, int total) {
    return 'Step $step of $total';
  }

  @override
  String get skip => 'Skip';

  @override
  String get useCasesTitle => 'What Will You\nRecord Most.';

  @override
  String get useCasesBody =>
      'Pick all that apply. We\'ll tailor summary templates and vocabulary to match.';

  @override
  String get styleTitle => 'How Should\nSummaries Read.';

  @override
  String get styleBody => 'You can change this any time in Settings.';

  @override
  String get micAllowed => 'Microphone allowed. You’re ready to record.';

  @override
  String get micNotAllowed =>
      'Not allowed. Convora will ask again when you record.';

  @override
  String get micBlocked =>
      'Microphone is blocked. Turn it on in system settings.';

  @override
  String get micPrivacy =>
      'Only used while you record. Audio stays on your phone until you ask for a summary.';

  @override
  String get micTitle => 'Let Convora\nHear You.';

  @override
  String get micBody =>
      'Convora needs your microphone to record meetings, lectures and notes.';

  @override
  String get qualityStandard => 'Standard';

  @override
  String get qualityStandardDetail =>
      'About 0.5 MB a minute. Best for speech. Up to ~50 min for AI.';

  @override
  String get qualityHigh => 'High';

  @override
  String get qualityHighDetail => 'About 1 MB a minute. Up to ~25 min for AI.';

  @override
  String get useMeetings => 'Meetings';

  @override
  String get useMeetingsDetail => 'Team calls & syncs';

  @override
  String get useLectures => 'Lectures';

  @override
  String get useLecturesDetail => 'Classes & talks';

  @override
  String get useInterviews => 'Interviews';

  @override
  String get useInterviewsDetail => 'Research & hiring';

  @override
  String get useVoiceNotes => 'Voice Notes';

  @override
  String get useVoiceNotesDetail => 'Ideas on the go';

  @override
  String get usePodcasts => 'Podcasts';

  @override
  String get usePodcastsDetail => 'Content & shows';

  @override
  String get useSalesCalls => 'Sales Calls';

  @override
  String get useSalesCallsDetail => 'Demos & deals';

  @override
  String get styleBalanced => 'Balanced';

  @override
  String get styleBalancedDetail => 'Overview, key points and action items.';

  @override
  String get styleBrief => 'Brief';

  @override
  String get styleBriefDetail => 'A few lines. Just the gist.';

  @override
  String get styleDetailed => 'Detailed';

  @override
  String get styleDetailedDetail => 'Fuller overview, more key points.';

  @override
  String get styleActionFocused => 'Action-focused';

  @override
  String get styleActionFocusedDetail =>
      'Decisions, owners and next steps first.';

  @override
  String get deleteAllTitle => 'Delete all recordings?';

  @override
  String deleteAllBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'recordings',
      one: 'recording',
    );
    return 'This permanently deletes $count $_temp0, with their audio, transcripts and summaries, on this device and in your cloud backup.';
  }

  @override
  String get deleteAll => 'Delete all';

  @override
  String get allDeleted => 'All recordings deleted';

  @override
  String get summaryStyle => 'Summary style';

  @override
  String get signOutTitle => 'Sign out?';

  @override
  String get signOutBody =>
      'Your recordings stay on this device and in your cloud backup. Sign in again to keep using Convora.';

  @override
  String get signOut => 'Sign out';

  @override
  String get accountDeleted => 'Account deleted';

  @override
  String get signedInAs => 'Signed in as';

  @override
  String get yourName => 'Your name';

  @override
  String get notSet => 'Not set';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get deleteAccountSubtitle =>
      'Removes your account and the recordings on this device.';

  @override
  String get autoProcess => 'Transcribe & summarize automatically';

  @override
  String get autoProcessBody =>
      'Right after you save. When off, start it from a recording\'s page.';

  @override
  String get privacyTitle => 'How your data is handled';

  @override
  String get privacyBody =>
      'Groq transcribes your audio and Claude writes summaries and answers. While you\'re signed in, recordings are backed up to your account until you delete them. No ads, and usage data only if you say yes.';

  @override
  String get crashReports => 'Send crash reports';

  @override
  String get crashReportsBody =>
      'When Convora crashes, this tells us what went wrong and which phone it happened on. Your recordings, transcripts and notes are never included.';

  @override
  String get usageTitle => 'Help improve Convora?';

  @override
  String get usageBody =>
      'Share which features you use and where things go wrong, so we know what to fix first.';

  @override
  String get usageNever =>
      'Your recordings, transcripts, notes, chats, name and email are never part of it.';

  @override
  String get usageRandom => 'It\'s linked to a random ID, not to your account.';

  @override
  String get usageChange => 'You can change your mind any time in Settings.';

  @override
  String get usageYes => 'Yes, share';

  @override
  String get usageNo => 'No thanks';

  @override
  String get shareUsage => 'Share usage data';

  @override
  String get shareUsageBody =>
      'Which features you use and where things go wrong, linked to a random ID. Never your recordings, transcripts or notes.';

  @override
  String get sectionLanguage => 'Language';

  @override
  String get appLanguage => 'App language';

  @override
  String get phoneLanguage => 'Phone\'s language';

  @override
  String get spokenLanguage => 'Language you speak';

  @override
  String get spokenLanguageBody =>
      'Used to transcribe your recordings. Picking it makes transcripts more accurate.';

  @override
  String get detectAutomatically => 'Detect automatically';

  @override
  String get sectionAppearance => 'Appearance';

  @override
  String get sectionRecording => 'Recording';

  @override
  String get audioQuality => 'Audio quality';

  @override
  String get sectionStorage => 'Storage';

  @override
  String recordingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count recordings',
      one: '1 recording',
    );
    return '$_temp0';
  }

  @override
  String audioSize(String size) {
    return '$size of audio';
  }

  @override
  String get sizeError => 'Couldn\'t read the size';

  @override
  String get measuring => 'Measuring…';

  @override
  String get deleteAllRecordings => 'Delete all recordings';

  @override
  String get sectionAbout => 'About';

  @override
  String version(String version) {
    return 'Version $version';
  }

  @override
  String get micAllowedShort => 'Allowed';

  @override
  String get micNotYet => 'Not allowed yet. Convora asks when you record.';

  @override
  String get micBlockedShort => 'Blocked. Turn it on in system settings.';

  @override
  String get checking => 'Checking…';

  @override
  String get micBrowser => 'Managed by your browser';

  @override
  String get microphone => 'Microphone';

  @override
  String get darkMode => 'Dark mode';

  @override
  String get on => 'On';

  @override
  String get off => 'Off';

  @override
  String get nameHint => 'Shown on the Record tab';

  @override
  String get deleteAccountWarning =>
      'This permanently deletes your Convora account and every recording, transcript and summary, on this device and in your cloud backup.';

  @override
  String get confirmWithPassword => 'Enter your password to confirm.';

  @override
  String get confirmWithGoogle => 'Pick your Google account to confirm.';

  @override
  String get deleteAccountTitle => 'Delete your account?';

  @override
  String get deleting => 'Deleting…';

  @override
  String get switchMicTitle => 'Switch microphone?';

  @override
  String switchMicBody(String device) {
    return 'Recording will restart using $device. What has been recorded so far will be discarded.';
  }

  @override
  String get keepCurrent => 'Keep current';

  @override
  String get switchAction => 'Switch';

  @override
  String elapsed(String time) {
    return 'Elapsed $time';
  }

  @override
  String get pause => 'Pause';

  @override
  String get resume => 'Resume';

  @override
  String get micNeededTitle => 'Microphone access needed';

  @override
  String get micNeededBody =>
      'Convora needs your microphone to record. Audio stays on your device.';

  @override
  String get micOffTitle => 'Microphone is turned off';

  @override
  String get micOffBody =>
      'Microphone access is blocked for Convora. Turn it on in Settings, then come back to start recording.';

  @override
  String get errorTitle => 'Something went wrong';

  @override
  String get recorderStopped => 'The recorder stopped unexpectedly.';

  @override
  String get waitingForMic => 'Waiting for microphone';

  @override
  String get notNow => 'Not now';

  @override
  String get defaultMic => 'Default mic';

  @override
  String micNamed(String name) {
    return 'Microphone: $name';
  }

  @override
  String get chooseMic => 'Choose microphone';

  @override
  String get heroLabel => 'AI-Powered Recording Made Simple';

  @override
  String get heroLead => 'AI-Powered\nRecording Made\n';

  @override
  String get heroAccent => 'Simple';

  @override
  String get recordingNow => 'Recording';

  @override
  String get paused => 'Paused';

  @override
  String recErrCheck(String error) {
    return 'Could not check microphone access ($error).';
  }

  @override
  String recErrStart(String error) {
    return 'Could not start recording ($error).';
  }

  @override
  String recErrSave(String error) {
    return 'Could not save the recording ($error).';
  }

  @override
  String recErrRecorder(String error) {
    return 'Recorder error ($error).';
  }

  @override
  String defaultRecordingName(String date) {
    return 'Recording $date';
  }

  @override
  String get untitledRecording => 'Untitled recording';

  @override
  String get nameThisRecording => 'Name This Recording';

  @override
  String get stopPreview => 'Stop preview';

  @override
  String get playPreview => 'Play preview';

  @override
  String get recordingName => 'Recording name';

  @override
  String get summary => 'Summary';

  @override
  String get summaryCopied => 'Summary copied';

  @override
  String get transcriptCopied => 'Transcript copied';

  @override
  String get askAboutRecording => 'Ask about this recording';

  @override
  String get notProcessed => 'Not processed yet.';

  @override
  String get copySummary => 'Copy summary';

  @override
  String get keyPoints => 'Key points';

  @override
  String get actionItems => 'Action items';

  @override
  String get copyTranscript => 'Copy transcript';

  @override
  String get noSpeechFound => '(No speech found.)';

  @override
  String get transcribingRecording => 'Transcribing your recording…';

  @override
  String get writingSummary => 'Writing the summary…';

  @override
  String get noAiResults => 'No AI results yet.';

  @override
  String get transcribeAndSummarize => 'Transcribe & summarize';

  @override
  String get recordingDeleted => 'This recording was deleted.';

  @override
  String get goBack => 'Go back';

  @override
  String get cloudBackup => 'Cloud backup';

  @override
  String get backupSynced => 'Your recordings are saved to your account';

  @override
  String get backupSyncing => 'Backing up…';

  @override
  String get backupFailed => 'Couldn\'t back up. Tap to try again.';

  @override
  String get backupOff => 'Off';

  @override
  String get downloadingAudio => 'Downloading audio';

  @override
  String get audioDownloadFailed =>
      'Couldn\'t download the audio. Check your connection.';

  @override
  String get statusRewriting => 'Converting…';

  @override
  String get rewritingTranscript => 'Converting the transcript…';

  @override
  String get transcriptScript => 'Transcript writing';

  @override
  String get transcriptScriptDetail =>
      'How transcripts and summaries are written.';

  @override
  String get scriptAsSpoken => 'As spoken';

  @override
  String get scriptAsSpokenDetail =>
      'Written the way speech recognition hears it';

  @override
  String get scriptRomanUrdu => 'Roman Urdu';

  @override
  String get scriptRomanUrduDetail =>
      'Urdu in English letters, e.g. \"kal meeting 3 baje hai\"';

  @override
  String get scriptUrdu => 'Urdu script';

  @override
  String get scriptUrduDetail =>
      'Urdu in Urdu letters, even when it was heard as Hindi';

  @override
  String get scriptEnglish => 'English (translated)';

  @override
  String get scriptEnglishDetail => 'Translated into English';

  @override
  String voiceNoteName(String date) {
    return 'Voice note · $date';
  }

  @override
  String get importedVoiceNote => 'Voice note added. Transcribing…';

  @override
  String get unsupportedAudio =>
      'Convora can\'t open that file. Share an audio file, voice note or video.';

  @override
  String widgetRecordingsSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count recordings from the widget added. Transcribing…',
      one: 'Recording from the widget added. Transcribing…',
    );
    return '$_temp0';
  }

  @override
  String get importFailed => 'Couldn\'t add that file.';

  @override
  String get showOriginal => 'Original';

  @override
  String get showConverted => 'Converted';

  @override
  String get translateToEnglish => 'Translate to English';

  @override
  String get translating => 'Translating to English…';

  @override
  String get showEnglish => 'English';

  @override
  String get translateFailed => 'Couldn\'t translate it. Try again.';

  @override
  String get transcribeAgain => 'Transcribe again';

  @override
  String get whichLanguageSpoken => 'Which language was spoken?';

  @override
  String get bgRecordingTitle => 'Recording';

  @override
  String get bgPausedTitle => 'Paused';

  @override
  String get bgStop => 'Stop';

  @override
  String bgWorkingMany(int count) {
    return 'Working on $count recordings';
  }

  @override
  String get bgSheetTitle => 'Keep recording when your phone is locked';

  @override
  String get bgSheetBody =>
      'Allow notifications and unrestricted battery use, so Convora keeps recording and transcribing with the screen off. While it works, you\'ll see a notification with a Stop button.';

  @override
  String get bgAllow => 'Allow';

  @override
  String get bgSetting => 'Recording with the phone locked';

  @override
  String get bgSettingOn =>
      'Allowed. Some phones also need Convora set to \"No restrictions\" in battery settings.';

  @override
  String get bgSettingOff =>
      'Not allowed: recording stops when the screen turns off. Tap to allow.';

  @override
  String get bgPause => 'Pause';

  @override
  String get bgResume => 'Resume';

  @override
  String get bgTranscribingTitle => 'Transcribing';

  @override
  String get bgSummarizingTitle => 'Summarizing';

  @override
  String get bgConvertingTitle => 'Converting';

  @override
  String get todosTitle => 'To-dos';

  @override
  String todosOpenCount(int count) {
    return '$count open to-dos';
  }

  @override
  String get todosEmpty =>
      'No to-dos yet.\nAction items from your recordings show up here.';

  @override
  String get todosOverdue => 'Overdue';

  @override
  String get todosToday => 'Today';

  @override
  String get todosUpcoming => 'Upcoming';

  @override
  String get todosNoDate => 'No date';

  @override
  String todosDone(int count) {
    return 'Done ($count)';
  }

  @override
  String get dueToday => 'Today';

  @override
  String get dueTomorrow => 'Tomorrow';

  @override
  String dayAndTime(String day, String time) {
    return '$day, $time';
  }

  @override
  String get markDone => 'Mark done';

  @override
  String get markNotDone => 'Mark not done';

  @override
  String get setReminder => 'Set reminder';

  @override
  String get changeReminder => 'Change reminder';

  @override
  String get removeReminder => 'Remove reminder';

  @override
  String reminderAt(String when) {
    return 'Reminder: $when';
  }

  @override
  String reminderSet(String when) {
    return 'I\'ll remind you $when.';
  }

  @override
  String get reminderInPast => 'Pick a time that hasn\'t passed yet.';

  @override
  String get remindersBlocked =>
      'Notifications are off for Convora, so it can\'t remind you. Turn them on in settings.';

  @override
  String reminderFrom(String name) {
    return 'From \"$name\"';
  }

  @override
  String get remindersChannel => 'Reminders';

  @override
  String fromRecording(String name) {
    return 'From $name';
  }

  @override
  String get tabCalendar => 'Calendar';

  @override
  String get previousMonth => 'Previous month';

  @override
  String get nextMonth => 'Next month';

  @override
  String calendarDay(String day, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count to-dos',
      one: '1 to-do',
      zero: 'no to-dos',
    );
    return '$day, $_temp0';
  }

  @override
  String get calendarEmptyDay => 'Nothing on this day.';

  @override
  String calendarNoDate(int count) {
    return 'No date ($count)';
  }

  @override
  String get addTodo => 'Add to-do';

  @override
  String get todoHint => 'What do you need to do?';

  @override
  String get addTime => 'Add time';

  @override
  String get removeTime => 'Remove time';

  @override
  String get addedByYou => 'Added by you';

  @override
  String get deleteTodo => 'Delete to-do';

  @override
  String get todoDeleted => 'To-do deleted.';

  @override
  String get undo => 'Undo';

  @override
  String reminderBody(String when, String source) {
    return '$when · $source';
  }

  @override
  String get sectionReminders => 'Reminders';

  @override
  String get autoReminders => 'Automatic reminders';

  @override
  String get autoRemindersDetail =>
      'To-dos with a date remind you before they\'re due, or at 9 AM on the day when there\'s no time.';

  @override
  String get reminderLead => 'Remind me before';

  @override
  String leadMinutes(int minutes) {
    return '$minutes minutes before';
  }

  @override
  String get leadHour => '1 hour before';

  @override
  String get searchHint => 'Search recordings';

  @override
  String get clearSearch => 'Clear search';

  @override
  String searchNoResults(String query) {
    return 'No recordings match \"$query\".';
  }

  @override
  String get foundInTranscript => 'Found in transcript';

  @override
  String get foundInSummary => 'Found in summary';

  @override
  String get foundInTodos => 'Found in to-dos';

  @override
  String get foundInName => 'Found in name';

  @override
  String matchOf(int current, int total) {
    return '$current of $total';
  }

  @override
  String get previousMatch => 'Previous match';

  @override
  String get nextMatch => 'Next match';

  @override
  String get filterAll => 'All';

  @override
  String get starred => 'Starred';

  @override
  String get star => 'Star';

  @override
  String get unstar => 'Remove star';

  @override
  String get foldersMenu => 'Folders';

  @override
  String get manageFolders => 'Manage folders';

  @override
  String get noFoldersYet =>
      'No folders yet. Make one to sort your recordings.';

  @override
  String folderCreated(String name) {
    return 'Folder “$name” created';
  }

  @override
  String get renameRecording => 'Rename recording';

  @override
  String get folderLabel => 'Folder';

  @override
  String get recordingRemoved => 'Recording deleted';

  @override
  String get deleteAction => 'Delete';

  @override
  String get moveToFolder => 'Move to folder';

  @override
  String get newFolder => 'New folder';

  @override
  String get noFolder => 'No folder';

  @override
  String get folderName => 'Folder name';

  @override
  String get renameFolder => 'Rename folder';

  @override
  String get removeFolder => 'Remove folder';

  @override
  String removeFolderBody(String name) {
    return 'The recordings in \"$name\" stay; they just won\'t be in a folder.';
  }

  @override
  String get create => 'Create';

  @override
  String get rename => 'Rename';

  @override
  String get remove => 'Remove';

  @override
  String get deleteRecording => 'Delete recording';

  @override
  String movedToFolder(String name) {
    return 'Moved to $name.';
  }

  @override
  String get folderEmpty => 'Nothing in this folder yet.';

  @override
  String get starredEmpty =>
      'No starred recordings yet. Star one to find it here quickly.';

  @override
  String get recordingActions => 'More actions';

  @override
  String playFrom(String time) {
    return 'Play from $time';
  }

  @override
  String get tapLineToPlay => 'Tap a line to play it.';

  @override
  String get exportShare => 'Export or share';

  @override
  String get exportInclude => 'Include';

  @override
  String get exportBoth => 'Both';

  @override
  String get exportFormat => 'Format';

  @override
  String get formatPdf => 'PDF';

  @override
  String get formatWord => 'Word';

  @override
  String get formatText => 'Text';

  @override
  String get share => 'Share';

  @override
  String get shareAudio => 'Share the audio';

  @override
  String get saveAudio => 'Save audio to Files';

  @override
  String get audioSaved => 'Audio saved to your files.';

  @override
  String get audioSaveFailed => 'Couldn\'t save the audio. Please try again.';

  @override
  String get exportFailed => 'Couldn\'t make the file. Please try again.';

  @override
  String get sectionSecurity => 'Security';

  @override
  String get appLock => 'App lock';

  @override
  String get appLockDetail =>
      'Ask for your fingerprint, face or screen lock when Convora opens.';

  @override
  String get lockedTitle => 'Convora is locked';

  @override
  String get lockedBody => 'Your recordings stay private until you unlock.';

  @override
  String get unlock => 'Unlock';

  @override
  String get unlockReason => 'Unlock Convora';

  @override
  String get confirmLockReason => 'Confirm it\'s you to turn on the app lock';

  @override
  String get needScreenLock => 'Set a screen lock on your phone first.';

  @override
  String get skipBack10 => 'Back 10 seconds';

  @override
  String get skipForward10 => 'Forward 10 seconds';

  @override
  String playbackSpeedLabel(String speed) {
    return 'Playback speed $speed';
  }

  @override
  String get seekLabel => 'Position in recording';

  @override
  String get markMoment => 'Mark';

  @override
  String get markMomentHint => 'Mark this moment';

  @override
  String marksCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count marks',
      one: '1 mark',
    );
    return '$_temp0';
  }

  @override
  String get marksTitle => 'Marked moments';

  @override
  String playFromMark(String time) {
    return 'Play from $time';
  }

  @override
  String get exactAlarmTitle => 'Get reminders right on time?';

  @override
  String get exactAlarmBody =>
      'Android may hold reminders back by several minutes. Allow Convora to set alarms & reminders so they arrive on the minute.';

  @override
  String get allowAction => 'Allow';

  @override
  String get remindersOnTime => 'Reminders on time';

  @override
  String get remindersOnTimeOff =>
      'Off: reminders may come a few minutes late. Tap to allow.';

  @override
  String get reminderPassed =>
      'That time has already passed, so there\'s no reminder.';

  @override
  String get remindersOffNote => 'Automatic reminders are off in Settings.';

  @override
  String reminderFailed(String reason) {
    return 'Couldn\'t set the reminder: $reason';
  }

  @override
  String get checkReminders => 'Check reminders';

  @override
  String get checkRemindersHint =>
      'See what could stop a reminder from arriving';

  @override
  String get notificationsStatus => 'Notifications';

  @override
  String get notificationsOn => 'Allowed';

  @override
  String get notificationsOff => 'Off: reminders can\'t show';

  @override
  String get exactStatus => 'Alarms & reminders';

  @override
  String get exactOn => 'On time';

  @override
  String get exactOff => 'Not allowed: reminders may come late';

  @override
  String waitingReminders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reminders waiting',
      one: '1 reminder waiting',
      zero: 'No reminders waiting',
    );
    return '$_temp0';
  }

  @override
  String nextReminder(String title, String when) {
    return 'Next: $title, $when';
  }

  @override
  String get lastReminderError => 'Last problem';

  @override
  String get timeZoneLabel => 'Time zone';

  @override
  String get repeatAction => 'Repeat';

  @override
  String get repeatNone => 'Doesn\'t repeat';

  @override
  String get repeatDaily => 'Every day';

  @override
  String get repeatWeekdays => 'Every weekday';

  @override
  String get repeatWeekly => 'Every week';

  @override
  String get repeatMonthly => 'Every month';

  @override
  String repeatNext(String when) {
    return 'Done. Next: $when';
  }

  @override
  String get morningSummary => 'Morning summary';

  @override
  String morningSummaryDetail(String time) {
    return 'At $time, a list of the day\'s to-dos, on days with something planned.';
  }

  @override
  String morningTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Today: $count to-dos',
      one: 'Today: 1 to-do',
    );
    return '$_temp0';
  }

  @override
  String morningMore(int count) {
    return '+$count more';
  }

  @override
  String get morningSummaryTime => 'Morning summary time';

  @override
  String get notesTab => 'Notes';

  @override
  String get noteStyleMinutes => 'Meeting minutes';

  @override
  String get noteStyleLecture => 'Lecture notes';

  @override
  String get noteStyleStudy => 'Study guide';

  @override
  String get noteStyleEmail => 'Email recap';

  @override
  String get noteMinutesHint =>
      'Who was there, what was discussed and decided, and who does what by when.';

  @override
  String get noteLectureHint =>
      'Each topic in order, with definitions, examples and key takeaways.';

  @override
  String get noteStudyHint =>
      'A summary, key terms, likely questions and flashcards to test yourself.';

  @override
  String get noteEmailHint =>
      'A short, ready-to-send email of what was decided and what happens next.';

  @override
  String get makeNotes => 'Make notes';

  @override
  String get makingNotes => 'Writing your notes…';

  @override
  String get remakeNotes => 'Make again';

  @override
  String get copyNotes => 'Copy';

  @override
  String get notesCopied => 'Notes copied';

  @override
  String get notesNeedTranscript =>
      'Notes can be made once the recording has a transcript.';

  @override
  String get flashcardsTitle => 'Flashcards';

  @override
  String get tapToReveal => 'Tap to see the answer';

  @override
  String get questionShort => 'Q';

  @override
  String get answerShort => 'A';

  @override
  String get addFiles => 'Add a voice note, photos or files';

  @override
  String get attachPhotos => 'Photos and screenshots';

  @override
  String get attachCamera => 'Take a photo';

  @override
  String get attachDocument => 'Document (PDF or text)';

  @override
  String get attachToWhich => 'Add to which recording?';

  @override
  String attachedTo(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count files to “$name”',
      one: 'Added 1 file to “$name”',
    );
    return '$_temp0';
  }

  @override
  String attachSkipped(int count) {
    return 'Some files weren’t added. Photos, PDFs and text files work, up to $count per recording on your plan.';
  }

  @override
  String attachmentsFull(int count) {
    return 'This recording already has $count files, the most your plan allows.';
  }

  @override
  String get attachmentsTitle => 'Photos and files';

  @override
  String get attachmentsHint =>
      'The AI reads these with the transcript when you make notes or ask about this recording. They stay on this phone.';

  @override
  String get addFile => 'Add';

  @override
  String get removeFile => 'Remove';

  @override
  String get openFile => 'Open';

  @override
  String removeFileConfirm(String name) {
    return 'Remove “$name” from this recording?';
  }

  @override
  String get fileMissing => 'This file is no longer on the phone.';

  @override
  String get seePlans => 'See plans';

  @override
  String get plansTitle => 'Plans';

  @override
  String get planSection => 'Your plan';

  @override
  String get planFree => 'Free';

  @override
  String get planPro => 'Pro';

  @override
  String get planUltra => 'Ultra';

  @override
  String get billingMonthly => 'Monthly';

  @override
  String get billingYearly => 'Yearly';

  @override
  String pricePerMonth(String price) {
    return '$price a month';
  }

  @override
  String pricePerYear(String price) {
    return '$price a year';
  }

  @override
  String get priceFree => 'Free';

  @override
  String trialBadge(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days-day free trial',
      one: '1-day free trial',
    );
    return '$_temp0';
  }

  @override
  String get currentPlan => 'Your current plan';

  @override
  String choosePlan(String plan) {
    return 'Get $plan';
  }

  @override
  String get startTrial => 'Start free trial';

  @override
  String get restorePurchases => 'Restore purchases';

  @override
  String get manageSubscription => 'Manage subscription';

  @override
  String get plansNotOnSale =>
      'Plans go on sale in the Google Play version of Convora.';

  @override
  String purchaseDone(String plan) {
    return 'You’re on $plan now. Thank you!';
  }

  @override
  String get purchasePending => 'Thank you! Your plan will update in a moment.';

  @override
  String get purchaseFailed =>
      'The purchase didn’t go through. Please try again.';

  @override
  String get restoreDone => 'Purchases checked. Your plan is up to date.';

  @override
  String get featRecording => 'Unlimited recording on your phone';

  @override
  String featTranscriptions(int count, int minutes) {
    return '$count transcriptions a month, up to $minutes min each';
  }

  @override
  String featMinutes(String count, int minutes) {
    return '$count transcription minutes a month, up to $minutes min a recording';
  }

  @override
  String featMessages(String count) {
    return '$count AI messages a month (chat questions and notes)';
  }

  @override
  String get featSummaries => 'Summaries, to-dos and note styles';

  @override
  String featFiles(int count) {
    return '$count photos or files per recording';
  }

  @override
  String get featBackupText =>
      'Cloud backup of transcripts, summaries and notes';

  @override
  String get featBackupAll => 'Cloud backup with the audio too';

  @override
  String get featBeta => 'New features before everyone else';

  @override
  String planRenews(String date) {
    return 'Renews or ends on $date';
  }

  @override
  String get planUnknown =>
      'Your plan couldn’t be loaded. Pull to try again later.';

  @override
  String usageTranscriptions(int used, int limit) {
    return 'Transcriptions: $used of $limit';
  }

  @override
  String usageMinutes(int used, String limit) {
    return 'Transcription minutes: $used of $limit';
  }

  @override
  String usageMessages(int used, String limit) {
    return 'AI messages: $used of $limit';
  }

  @override
  String get limitTranscriptions => 'You’ve used this month’s transcriptions.';

  @override
  String get limitMinutes => 'You’ve used this month’s transcription minutes.';

  @override
  String get limitLength =>
      'This recording is longer than your plan transcribes.';

  @override
  String get limitMessages => 'You’ve used this month’s AI messages.';

  @override
  String get limitFiles => 'Your plan reads fewer files per recording.';

  @override
  String get limitBackup => 'Cloud backup comes with Pro and Ultra.';

  @override
  String get limitSummaries => 'You’ve used this month’s AI summaries.';

  @override
  String get limitRewrites =>
      'You’ve used this month’s transcript conversions and translations.';

  @override
  String limitUpgrade(String reason) {
    return '$reason See plans to do more.';
  }

  @override
  String get backupTextOnly =>
      'Backing up transcripts and notes. Audio backup comes with Ultra.';

  @override
  String get deleteDataFailed =>
      'Your data couldn’t be deleted, so your account was kept. Check your connection and try again.';

  @override
  String get deleteKeepsSubscription =>
      'Deleting your account doesn’t cancel your subscription. Cancel it in Google Play first so you aren’t charged again.';

  @override
  String subscriptionTermsTrial(int days, String price) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days free',
      one: '1 day free',
    );
    return '$_temp0, then $price. Renews automatically until you cancel. Cancel anytime in Google Play, at least 24 hours before the trial ends, to avoid being charged.';
  }

  @override
  String subscriptionTerms(String price) {
    return '$price. Renews automatically until you cancel in Google Play.';
  }

  @override
  String get lengthNote =>
      'Recordings longer than about 50 minutes at Standard quality (25 at High) are too big to transcribe.';

  @override
  String get trialReminderTitle => 'Your Convora trial ends soon';

  @override
  String get trialReminderBody =>
      'Your free trial ends in 2 days. You’ll be charged then unless you cancel in Google Play.';

  @override
  String get aiLabel => 'Made by AI. It can make mistakes.';

  @override
  String get reportAi => 'Report';

  @override
  String get reportAiTitle => 'Report this AI content?';

  @override
  String get reportAiBody =>
      'If the AI wrote something harmful, offensive or wrong, we’ll review it. The text you report is sent to Convora for review.';

  @override
  String get reportSent => 'Thanks. We’ll look into it.';

  @override
  String get reportFailed => 'The report couldn’t be sent. Try again later.';

  @override
  String get consentTitle => 'Recording other people?';

  @override
  String get consentBody =>
      'Ask them first. In many places, everyone in a conversation must agree before it’s recorded. You’re responsible for following the law where you are.';

  @override
  String get consentOk => 'Got it';

  @override
  String get licenses => 'Open-source licences';

  @override
  String get phoneAudioRestart =>
      'Recording will start over. What has been recorded so far will be discarded.';

  @override
  String get phoneAudioDeclined => 'Recording your mic only';

  @override
  String get recordFrom => 'Record from';

  @override
  String recordFromNamed(String source) {
    return 'Record from: $source';
  }

  @override
  String get sourceMic => 'Mic';

  @override
  String get sourcePhoneAndMic => 'Phone + mic';

  @override
  String get sourcePhone => 'Phone only';

  @override
  String get startAction => 'Start';

  @override
  String get applyAction => 'Apply';

  @override
  String get recordPhoneAudio => 'Record phone audio';

  @override
  String get recordPhoneAudioHint =>
      'Videos, music and most apps. Taken straight from the phone, so no room noise.';

  @override
  String get recordMicrophone => 'Record microphone';

  @override
  String get recordMicrophoneHint => 'Your voice and the room around you.';

  @override
  String get reduceRoomNoise => 'Reduce room noise';

  @override
  String get reduceRoomNoiseHint => 'Keeps the mic quiet until you speak.';

  @override
  String get iphonePhoneAudioNote =>
      'iPhone doesn’t let apps record other apps’ sound, so Convora records the microphone.';

  @override
  String get reduceRoomNoiseIphoneHint =>
      'Uses iPhone’s voice processing to cut background noise. Best for one voice up close; turn it off for lectures or a whole room.';

  @override
  String get phoneAudioAllowNote =>
      'Android asks you to allow this each time, on its own “Start now” screen.';

  @override
  String get micOnlyNote =>
      'Only the microphone records. Turn on phone audio to record videos and apps without the room.';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get updateChecking => 'Checking…';

  @override
  String get updateUpToDate => 'You’re up to date';

  @override
  String updateAvailableShort(String version) {
    return 'Update available: $version';
  }

  @override
  String get updateAvailableTitle => 'Update available';

  @override
  String updateAvailableBody(String version, int build, String size) {
    return 'Convora $version (build $build) is ready. It’s a $size download and installs over this version. Your recordings stay.';
  }

  @override
  String get updateNow => 'Update';

  @override
  String get updateLater => 'Later';

  @override
  String updateDownloading(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get updateCheckFailed =>
      'Couldn’t check for updates. Check your connection.';

  @override
  String get updateDownloadFailed =>
      'The update couldn’t be downloaded. Try again.';

  @override
  String get updateAllowTitle => 'Allow Convora to install updates';

  @override
  String get updateAllowBody =>
      'Android asks for this once. Turn on “Allow from this source”, then come back and tap Update again.';

  @override
  String versionBuild(String version, int build) {
    return 'Version $version (build $build)';
  }

  @override
  String get phoneAudioCallsNote =>
      'Calls and meeting apps such as WhatsApp, Zoom and Meet can’t be recorded by other apps on Android. To keep a meeting, use its own recording and share the file to Convora.';

  @override
  String get muteMic => 'Mute mic';

  @override
  String get unmuteMic => 'Unmute mic';

  @override
  String get callActiveBanner =>
      'A call or meeting is on. Android doesn’t let other apps hear calls, so Convora may record silence until it ends. To keep a meeting, use Zoom’s or Meet’s own recording and share the file to Convora.';

  @override
  String get voiceNoteFromFiles => 'Voice note, audio or video file';

  @override
  String get addVoiceNote => 'Add a voice note';

  @override
  String get historyAddVoiceNote => 'Add a voice note or video from Files';

  @override
  String transcribingVoiceNote(String name) {
    return 'Transcribing $name…';
  }

  @override
  String get voiceNoteReady => 'Ready. Ask anything about this voice note.';

  @override
  String get voiceNoteFailed =>
      'Couldn\'t transcribe the voice note. Open it in History to try again.';

  @override
  String get pickedNotAudio =>
      'That isn\'t an audio or video file. Pick a voice note, audio or video file.';

  @override
  String get chatNothingVoiceHint =>
      'Or add a voice note from your Files, such as one saved from WhatsApp.';

  @override
  String get updateRequiredTitle => 'Update Convora';

  @override
  String updateRequiredBody(String version, String size) {
    return 'Version $version ($size) is ready. Update to keep using Convora. Your recordings stay on your phone.';
  }

  @override
  String get whatsNew => 'What\'s new';

  @override
  String get updateFailedRetry =>
      'Couldn\'t download the update. Check your connection and try again.';

  @override
  String videoName(String date) {
    return 'Video · $date';
  }

  @override
  String get importedVideo => 'Video added. Transcribing…';

  @override
  String get videoFrames => 'From the video';

  @override
  String videoFrameAt(String time) {
    return 'Frame at $time';
  }

  @override
  String get chatHistory => 'Chats';

  @override
  String get chatHistoryButton => 'Chat history';

  @override
  String get searchChats => 'Search chats';

  @override
  String get chatsPinned => 'Pinned';

  @override
  String get chatsToday => 'Today';

  @override
  String get chatsYesterday => 'Yesterday';

  @override
  String get chatsWeek => 'Previous 7 days';

  @override
  String get chatsOlder => 'Older';

  @override
  String get chatsEmpty => 'No chats yet. Your conversations are kept here.';

  @override
  String get chatsNoMatch => 'No chats match.';

  @override
  String get untitledChat => 'Untitled chat';

  @override
  String get renameChat => 'Rename chat';

  @override
  String get chatName => 'Chat name';

  @override
  String get pinChat => 'Pin';

  @override
  String get unpinChat => 'Unpin';

  @override
  String get deleteChat => 'Delete chat';

  @override
  String get chatDeleted => 'Chat deleted';

  @override
  String get openChat => 'Open now';

  @override
  String statusOnPhone(int percent) {
    return 'Transcribing on this phone · $percent%';
  }

  @override
  String transcribingOnPhone(int percent) {
    return 'Transcribing on this phone, without internet · $percent%';
  }

  @override
  String get summaryWaiting =>
      'Transcribed. The summary will be added by itself when you\'re back online.';

  @override
  String get sectionOffline => 'Offline mode';

  @override
  String get offlineTitle => 'Transcribe without internet';

  @override
  String offlineBody(String size) {
    return 'One download of $size. Then Urdu and English recordings made offline are transcribed on this phone. Summaries, AI chat and other languages still need internet.';
  }

  @override
  String get offlinePlan =>
      'Part of Pro and Ultra. Urdu and English recordings made without internet are transcribed on your phone.';

  @override
  String get offlinePlanUnknown =>
      'Couldn\'t check your plan. Try again when you\'re online.';

  @override
  String get featOffline => 'Transcribing without internet, on your phone';

  @override
  String get offlineReady =>
      'Ready. Urdu and English recordings made offline are transcribed on this phone. Summaries, AI chat and other languages still need internet.';

  @override
  String offlineDownloading(String done, String size) {
    return 'Downloading: $done of $size';
  }

  @override
  String get offlineChecking => 'Checking the download…';

  @override
  String offlinePaused(String done, String size) {
    return 'Download stopped at $done of $size';
  }

  @override
  String get offlineContinue => 'Continue';

  @override
  String get offlineTooSmall =>
      'This phone doesn\'t have enough memory for it. About 4 GB is needed.';

  @override
  String offlineNoSpace(String size) {
    return 'Not enough free space. Free up about $size and try again.';
  }

  @override
  String get offlineMobileTitle => 'Use mobile data?';

  @override
  String offlineMobileBody(String size) {
    return 'You\'re not on Wi-Fi. The download is $size.';
  }

  @override
  String get offlineDownload => 'Download';

  @override
  String get offlineDelete => 'Delete the download';

  @override
  String offlineDeleteBody(String size) {
    return 'Frees $size. You can download it again any time.';
  }

  @override
  String offlineLastRun(String sound, String took) {
    return 'Last time: $sound of sound took $took';
  }

  @override
  String get bgDownloadingOffline => 'Downloading offline mode';

  @override
  String get voiceMessage => 'Voice message';

  @override
  String get voiceListening => 'Listening…';

  @override
  String get voiceTranscribing => 'Understanding your message…';

  @override
  String get voiceAnswering => 'Answering…';

  @override
  String get voiceNothingHeard =>
      'Didn\'t catch that. Try again, a little closer to the phone.';

  @override
  String get voiceMicNeeded =>
      'Convora needs your microphone for voice messages.';

  @override
  String get voiceMicOff =>
      'Microphone access is blocked for Convora. Turn it on in Settings to send voice messages.';
}
