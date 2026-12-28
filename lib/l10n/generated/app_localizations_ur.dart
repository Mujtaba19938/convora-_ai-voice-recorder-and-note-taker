// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Urdu (`ur`).
class AppLocalizationsUr extends AppLocalizations {
  AppLocalizationsUr([String locale = 'ur']) : super(locale);

  @override
  String get back => 'واپس';

  @override
  String get cancel => 'منسوخ کریں';

  @override
  String get save => 'محفوظ کریں';

  @override
  String get continueAction => 'جاری رکھیں';

  @override
  String get openSettings => 'ترتیبات کھولیں';

  @override
  String get tryAgain => 'دوبارہ کوشش کریں';

  @override
  String get retry => 'دوبارہ کوشش';

  @override
  String get stop => 'روکیں';

  @override
  String get play => 'چلائیں';

  @override
  String get close => 'بند کریں';

  @override
  String get send => 'بھیجیں';

  @override
  String get somethingWentWrong => 'کچھ غلط ہو گیا۔';

  @override
  String get password => 'پاس ورڈ';

  @override
  String get enterPassword => 'اپنا پاس ورڈ درج کریں';

  @override
  String termsAgree(String terms, String privacy) {
    return 'جاری رکھ کر آپ $terms اور $privacy سے اتفاق کرتے ہیں۔';
  }

  @override
  String get termsOfUse => 'استعمال کی شرائط';

  @override
  String get privacyPolicy => 'رازداری کی پالیسی';

  @override
  String get openOnWeb => 'ویب پر کھولیں';

  @override
  String get deleteAccountHelp => 'اکاؤنٹ ڈیلیٹ کرنا';

  @override
  String get linkFailed =>
      'صفحہ نہیں کھل سکا۔ اپنا براؤزر چیک کر کے دوبارہ کوشش کریں۔';

  @override
  String working(String label) {
    return '$label، جاری ہے';
  }

  @override
  String minutesShort(int minutes) {
    return '$minutes منٹ';
  }

  @override
  String get tabRecord => 'ریکارڈ';

  @override
  String get tabHistory => 'ہسٹری';

  @override
  String get tabAi => 'اے آئی';

  @override
  String get tabSettings => 'ترتیبات';

  @override
  String get statusTranscribing => 'ٹرانسکرائب ہو رہا ہے…';

  @override
  String get statusSummarizing => 'خلاصہ بن رہا ہے…';

  @override
  String get statusDone => 'خلاصہ تیار ہے';

  @override
  String get statusFailed => 'اے آئی ناکام';

  @override
  String get statusWaiting => 'انٹرنیٹ کا انتظار';

  @override
  String get waitingForInternet =>
      'آپ کی ریکارڈنگ اس فون پر محفوظ ہے۔ انٹرنیٹ آتے ہی یہ خود بخود ٹرانسکرائب ہو جائے گی اور اس کا خلاصہ بن جائے گا۔';

  @override
  String get tryNow => 'ابھی کوشش کریں';

  @override
  String get redoOffline => 'انٹرنیٹ نہیں ہے۔ آپ کا ٹرانسکرپٹ ویسا ہی ہے۔';

  @override
  String get historyEmpty =>
      'ابھی کوئی ریکارڈنگ نہیں۔\nشروع کرنے کے لیے ریکارڈ ٹیب پر مائیک دبائیں۔';

  @override
  String get goodMorning => 'صبح بخیر،';

  @override
  String get goodAfternoon => 'سہ پہر بخیر،';

  @override
  String get goodEvening => 'شام بخیر،';

  @override
  String get notifications => 'اطلاعات';

  @override
  String get welcomeToConvora => 'Convora میں خوش آمدید';

  @override
  String get profile => 'پروفائل';

  @override
  String profileNamed(String name) {
    return 'پروفائل، $name';
  }

  @override
  String get startRecording => 'ریکارڈنگ شروع کریں';

  @override
  String get tapToStart => 'شروع کرنے کے لیے دبائیں';

  @override
  String get weeklyActivity => 'آپ کی ہفتہ وار سرگرمی';

  @override
  String get statRecordings => 'ریکارڈنگز';

  @override
  String get statRecorded => 'ریکارڈ شدہ';

  @override
  String get summaries => 'خلاصے';

  @override
  String get newChat => 'نئی چیٹ';

  @override
  String get chat => 'چیٹ';

  @override
  String get summariesEmpty =>
      'کچھ ریکارڈ کریں، Convora اسے ٹرانسکرائب کر کے اس کا خلاصہ بنا دے گا۔';

  @override
  String get allRecordings => 'تمام ریکارڈنگز';

  @override
  String get chooseScope => 'منتخب کریں کہ کس بارے میں پوچھنا ہے';

  @override
  String askingAbout(String scope) {
    return 'کس بارے میں: $scope';
  }

  @override
  String get askAbout => 'کس بارے میں پوچھیں';

  @override
  String withTranscripts(int count) {
    return '$count ٹرانسکرپٹ کے ساتھ';
  }

  @override
  String get suggestLastRecording => 'میری آخری ریکارڈنگ کے اہم نکات';

  @override
  String get suggestThisWeek => 'اس ہفتے کے اہم نکات';

  @override
  String get suggestMyActions => 'میرے کرنے کے کام بتائیں';

  @override
  String get suggestMostTalked => 'میں نے سب سے زیادہ کس بارے میں بات کی؟';

  @override
  String get suggestThisRecording => 'اس ریکارڈنگ کے اہم نکات';

  @override
  String get suggestActions => 'کرنے کے کام بتائیں';

  @override
  String get suggestThreeBullets => 'اس کا خلاصہ 3 نکات میں کریں';

  @override
  String get suggestOpenQuestions => 'کون سے سوال حل طلب رہ گئے؟';

  @override
  String get chatEmptyTitle => 'اپنی ریکارڈنگز کے بارے میں پوچھیں';

  @override
  String get chatNothingTitle => 'پہلے کچھ ریکارڈ کریں';

  @override
  String get chatEmptyBody =>
      'اہم نکات لیں، جانیں کیا طے ہوا، یا کرنے کے کام نکالیں۔ جواب صرف آپ کی ریکارڈنگز سے آتے ہیں۔';

  @override
  String get chatNothingBody =>
      'ریکارڈنگ ٹرانسکرائب ہونے کے بعد آپ یہاں اس کے بارے میں پوچھ سکتے ہیں۔';

  @override
  String get youAsked => 'آپ نے پوچھا';

  @override
  String get answerCopied => 'جواب کاپی ہو گیا';

  @override
  String get copyAnswer => 'جواب کاپی کریں';

  @override
  String get readingRecordings => 'آپ کی ریکارڈنگز پڑھی جا رہی ہیں…';

  @override
  String get nothingToAsk => 'ابھی پوچھنے کو کچھ نہیں';

  @override
  String get errAiNotConfigured =>
      'اے آئی ابھی سیٹ اپ نہیں ہے۔ Convora بیک اینڈ میں API کیز شامل کریں۔';

  @override
  String get errTooLong => 'یہ ریکارڈنگ ٹرانسکرائب کرنے کے لیے بہت لمبی ہے۔';

  @override
  String get errTooMuch =>
      'ایک ساتھ پڑھنے کو بہت زیادہ ہے۔ ایک ریکارڈنگ کے بارے میں پوچھیں۔';

  @override
  String get errNetwork =>
      'اے آئی سروس سے رابطہ نہیں ہو سکا۔ اپنا کنکشن چیک کریں۔';

  @override
  String get errSignedOut => 'براہ کرم دوبارہ سائن اِن کریں۔';

  @override
  String get errRefused => 'اے آئی اس میں مدد نہیں کر سکا۔';

  @override
  String get errAiFailed => 'اے آئی کی درخواست ناکام ہو گئی۔ دوبارہ کوشش کریں۔';

  @override
  String get errTranscribeFailed =>
      'ٹرانسکرپشن ناکام ہو گئی۔ دوبارہ کوشش کریں۔';

  @override
  String get errLimit => 'اے آئی کی حد پوری ہو گئی، تھوڑی دیر بعد کوشش کریں۔';

  @override
  String get errNoSpeech => 'اس ریکارڈنگ میں کوئی گفتگو نہیں ملی۔';

  @override
  String get errSomethingTryAgain => 'کچھ غلط ہو گیا۔ دوبارہ کوشش کریں۔';

  @override
  String get errInterrupted => 'عمل رک گیا۔';

  @override
  String get authWrongCredentials => 'ای میل یا پاس ورڈ غلط ہے۔';

  @override
  String get authEmailInUse =>
      'اس ای میل سے اکاؤنٹ پہلے سے موجود ہے۔ اس کے بجائے لاگ ان کریں۔';

  @override
  String get authWeakPassword => 'لمبا پاس ورڈ منتخب کریں (کم از کم 8 حروف)۔';

  @override
  String get authInvalidEmail => 'یہ ای میل ایڈریس درست نہیں لگتا۔';

  @override
  String get authTooManyAttempts =>
      'بہت زیادہ کوششیں ہو گئیں۔ ایک منٹ رک کر دوبارہ کوشش کریں۔';

  @override
  String get authNetwork =>
      'کنکشن نہیں ہے۔ انٹرنیٹ چیک کر کے دوبارہ کوشش کریں۔';

  @override
  String get authCancelled => 'سائن اِن منسوخ ہو گیا۔';

  @override
  String get authUseOtherMethod =>
      'اس ای میل کا پاس ورڈ والا اکاؤنٹ پہلے سے ہے۔ اپنے پاس ورڈ سے لاگ ان کریں۔';

  @override
  String get authGoogleUnavailable => 'اس ڈیوائس پر گوگل سائن اِن دستیاب نہیں۔';

  @override
  String get authNotConfigured => 'اس ورژن میں ابھی سائن اِن سیٹ اپ نہیں ہے۔';

  @override
  String authUnknown(String detail) {
    return 'سائن اِن نہیں ہو سکا$detail۔ دوبارہ کوشش کریں۔';
  }

  @override
  String get enterName => 'اپنا نام درج کریں';

  @override
  String get enterValidEmail => 'درست ای میل درج کریں';

  @override
  String get useAtLeast8 => 'کم از کم 8 حروف استعمال کریں';

  @override
  String get enterEmailFirst => 'پہلے اوپر اپنی ای میل درج کریں۔';

  @override
  String resetSent(String email) {
    return 'اگر $email کا اکاؤنٹ ہے تو ری سیٹ لنک بھیج دیا گیا ہے۔';
  }

  @override
  String get createAccountTitle => 'اپنا اکاؤنٹ\nبنائیں۔';

  @override
  String get welcomeBackTitle => 'دوبارہ\nخوش آمدید۔';

  @override
  String get signUpBody =>
      'سائن اپ کریں تاکہ آپ کی ریکارڈنگز، ٹرانسکرپٹس اور خلاصے آپ کے اکاؤنٹ سے جڑے رہیں۔';

  @override
  String get logInBody =>
      'جہاں چھوڑا تھا وہیں سے شروع کرنے کے لیے لاگ ان کریں۔';

  @override
  String get signUp => 'سائن اپ';

  @override
  String get logIn => 'لاگ ان';

  @override
  String get nameField => 'نام';

  @override
  String get emailField => 'ای میل';

  @override
  String get atLeast8 => 'کم از کم 8 حروف';

  @override
  String get hidePassword => 'پاس ورڈ چھپائیں';

  @override
  String get showPassword => 'پاس ورڈ دکھائیں';

  @override
  String get forgotPassword => 'پاس ورڈ بھول گئے؟';

  @override
  String get createAccount => 'اکاؤنٹ بنائیں';

  @override
  String get orDivider => 'یا';

  @override
  String get continueWithApple => 'Apple کے ساتھ جاری رکھیں';

  @override
  String get appleComingSoon =>
      'Apple کے ساتھ سائن ان جلد آ رہا ہے۔ ابھی Google یا ای میل استعمال کریں۔';

  @override
  String get continueWithGoogle => 'گوگل کے ساتھ جاری رکھیں';

  @override
  String get voiceRecording => 'وائس ریکارڈنگ';

  @override
  String get welcomeHeadline => 'ہر لفظ\nاحتیاط سے محفوظ';

  @override
  String get welcomeBody =>
      'ہر میٹنگ، لیکچر اور وائس نوٹ کے ٹرانسکرپٹ، خلاصے اور کرنے کے کام۔';

  @override
  String get getStarted => 'شروع کریں';

  @override
  String get alreadyHaveAccount => 'میرا اکاؤنٹ پہلے سے ہے';

  @override
  String get exampleSummaryLabel => 'مثالی خلاصہ: ٹیم اسٹینڈ اپ، 3 کرنے کے کام';

  @override
  String get exampleTitle => 'ٹیم اسٹینڈ اپ';

  @override
  String get exampleActions => '3 کرنے کے کام';

  @override
  String get exampleItemShip => 'جمعہ کو بیٹا لانچ';

  @override
  String get exampleItemNotes => 'ریلیز نوٹس';

  @override
  String get exampleTranscriptLabel => 'مثالی ٹرانسکرپٹ';

  @override
  String get transcript => 'ٹرانسکرپٹ';

  @override
  String get exampleQuote =>
      '”ٹھیک ہے، بیٹا تیار ہے۔ اسے جمعہ کو جاری کرتے ہیں اور ریلیز نوٹس کل لکھیں گے۔“';

  @override
  String get allowMicrophone => 'مائیکروفون کی اجازت دیں';

  @override
  String get maybeLater => 'شاید بعد میں';

  @override
  String stepOf(int step, int total) {
    return 'مرحلہ $step از $total';
  }

  @override
  String get skip => 'چھوڑیں';

  @override
  String get useCasesTitle => 'آپ زیادہ تر\nکیا ریکارڈ کریں گے؟';

  @override
  String get useCasesBody =>
      'جو بھی لاگو ہوں منتخب کریں۔ ہم خلاصوں کا انداز اور الفاظ اسی کے مطابق ڈھالیں گے۔';

  @override
  String get styleTitle => 'خلاصے\nکیسے ہوں؟';

  @override
  String get styleBody => 'آپ اسے کسی بھی وقت ترتیبات میں بدل سکتے ہیں۔';

  @override
  String get micAllowed =>
      'مائیکروفون کی اجازت مل گئی۔ آپ ریکارڈ کرنے کے لیے تیار ہیں۔';

  @override
  String get micNotAllowed =>
      'اجازت نہیں ملی۔ ریکارڈ کرتے وقت Convora دوبارہ پوچھے گا۔';

  @override
  String get micBlocked => 'مائیکروفون بلاک ہے۔ اسے سسٹم ترتیبات میں آن کریں۔';

  @override
  String get micPrivacy =>
      'صرف ریکارڈنگ کے دوران استعمال ہوتا ہے۔ خلاصہ مانگنے تک آڈیو آپ کے فون پر ہی رہتی ہے۔';

  @override
  String get micTitle => 'Convora کو\nسننے دیں۔';

  @override
  String get micBody =>
      'میٹنگز، لیکچرز اور نوٹس ریکارڈ کرنے کے لیے Convora کو آپ کا مائیکروفون چاہیے۔';

  @override
  String get qualityStandard => 'معیاری';

  @override
  String get qualityStandardDetail =>
      'تقریباً 0.5 MB فی منٹ۔ گفتگو کے لیے بہترین۔ اے آئی کے لیے تقریباً 50 منٹ تک۔';

  @override
  String get qualityHigh => 'اعلیٰ';

  @override
  String get qualityHighDetail =>
      'تقریباً 1 MB فی منٹ۔ اے آئی کے لیے تقریباً 25 منٹ تک۔';

  @override
  String get useMeetings => 'میٹنگز';

  @override
  String get useMeetingsDetail => 'ٹیم کالز اور ملاقاتیں';

  @override
  String get useLectures => 'لیکچرز';

  @override
  String get useLecturesDetail => 'کلاسیں اور تقاریر';

  @override
  String get useInterviews => 'انٹرویوز';

  @override
  String get useInterviewsDetail => 'تحقیق اور بھرتی';

  @override
  String get useVoiceNotes => 'وائس نوٹس';

  @override
  String get useVoiceNotesDetail => 'چلتے پھرتے خیالات';

  @override
  String get usePodcasts => 'پوڈکاسٹس';

  @override
  String get usePodcastsDetail => 'مواد اور شوز';

  @override
  String get useSalesCalls => 'سیلز کالز';

  @override
  String get useSalesCallsDetail => 'ڈیمو اور سودے';

  @override
  String get styleBalanced => 'متوازن';

  @override
  String get styleBalancedDetail => 'جائزہ، اہم نکات اور کرنے کے کام۔';

  @override
  String get styleBrief => 'مختصر';

  @override
  String get styleBriefDetail => 'چند سطریں۔ بس لب لباب۔';

  @override
  String get styleDetailed => 'تفصیلی';

  @override
  String get styleDetailedDetail => 'مکمل جائزہ، زیادہ اہم نکات۔';

  @override
  String get styleActionFocused => 'کاموں پر مرکوز';

  @override
  String get styleActionFocusedDetail =>
      'فیصلے، ذمہ دار اور اگلے اقدامات پہلے۔';

  @override
  String get deleteAllTitle => 'تمام ریکارڈنگز حذف کریں؟';

  @override
  String deleteAllBody(int count) {
    return 'یہ $count ریکارڈنگز کو ان کی آڈیو، ٹرانسکرپٹس اور خلاصوں سمیت اس ڈیوائس اور آپ کے کلاؤڈ بیک اپ سے مستقل طور پر حذف کر دے گا۔';
  }

  @override
  String get deleteAll => 'سب حذف کریں';

  @override
  String get allDeleted => 'تمام ریکارڈنگز حذف ہو گئیں';

  @override
  String get summaryStyle => 'خلاصے کا انداز';

  @override
  String get signOutTitle => 'سائن آؤٹ کریں؟';

  @override
  String get signOutBody =>
      'آپ کی ریکارڈنگز اسی ڈیوائس اور آپ کے کلاؤڈ بیک اپ میں رہیں گی۔ Convora استعمال کرتے رہنے کے لیے دوبارہ سائن اِن کریں۔';

  @override
  String get signOut => 'سائن آؤٹ';

  @override
  String get accountDeleted => 'اکاؤنٹ حذف ہو گیا';

  @override
  String get signedInAs => 'سائن اِن اکاؤنٹ';

  @override
  String get yourName => 'آپ کا نام';

  @override
  String get notSet => 'سیٹ نہیں';

  @override
  String get deleteAccount => 'اکاؤنٹ حذف کریں';

  @override
  String get deleteAccountSubtitle =>
      'آپ کا اکاؤنٹ اور اس ڈیوائس کی ریکارڈنگز ہٹا دیتا ہے۔';

  @override
  String get autoProcess => 'خودکار طور پر ٹرانسکرائب اور خلاصہ کریں';

  @override
  String get autoProcessBody =>
      'محفوظ کرتے ہی۔ بند ہو تو ریکارڈنگ کے صفحے سے شروع کریں۔';

  @override
  String get privacyTitle => 'آپ کا ڈیٹا کیسے استعمال ہوتا ہے';

  @override
  String get privacyBody =>
      'Groq آپ کی آڈیو ٹرانسکرائب کرتا ہے اور Claude خلاصے اور جوابات لکھتا ہے۔ سائن ان ہونے پر ریکارڈنگز آپ کے اکاؤنٹ میں بیک اپ ہوتی ہیں جب تک آپ انہیں ڈیلیٹ نہ کریں۔ کوئی اشتہار نہیں، اور استعمال کا ڈیٹا صرف آپ کی اجازت سے۔';

  @override
  String get crashReports => 'کریش رپورٹس بھیجیں';

  @override
  String get crashReportsBody =>
      'جب Convora کریش ہو تو ہمیں پتا چلتا ہے کہ کیا خرابی ہوئی اور کس فون پر۔ آپ کی ریکارڈنگز، ٹرانسکرپٹس اور نوٹس کبھی شامل نہیں ہوتے۔';

  @override
  String get usageTitle => 'Convora کو بہتر بنانے میں مدد کریں؟';

  @override
  String get usageBody =>
      'بتائیں کہ آپ کون سے فیچر استعمال کرتے ہیں اور کہاں مسئلہ آتا ہے، تاکہ ہمیں پتا ہو کہ پہلے کیا ٹھیک کرنا ہے۔';

  @override
  String get usageNever =>
      'آپ کی ریکارڈنگز، ٹرانسکرپٹس، نوٹس، چیٹس، نام اور ای میل کبھی اس میں شامل نہیں ہوتے۔';

  @override
  String get usageRandom =>
      'یہ ایک بے ترتیب آئی ڈی سے جڑا ہوتا ہے، آپ کے اکاؤنٹ سے نہیں۔';

  @override
  String get usageChange =>
      'آپ سیٹنگز میں کسی بھی وقت اپنا فیصلہ بدل سکتے ہیں۔';

  @override
  String get usageYes => 'ہاں، شیئر کریں';

  @override
  String get usageNo => 'نہیں شکریہ';

  @override
  String get shareUsage => 'استعمال کا ڈیٹا شیئر کریں';

  @override
  String get shareUsageBody =>
      'آپ کون سے فیچر استعمال کرتے ہیں اور کہاں مسئلہ آتا ہے، ایک بے ترتیب آئی ڈی کے ساتھ۔ آپ کی ریکارڈنگز، ٹرانسکرپٹس یا نوٹس کبھی نہیں۔';

  @override
  String get sectionLanguage => 'زبان';

  @override
  String get appLanguage => 'ایپ کی زبان';

  @override
  String get phoneLanguage => 'فون کی زبان';

  @override
  String get spokenLanguage => 'آپ کی بولی جانے والی زبان';

  @override
  String get spokenLanguageBody =>
      'آپ کی ریکارڈنگز ٹرانسکرائب کرنے کے لیے۔ زبان منتخب کرنے سے ٹرانسکرپٹ زیادہ درست بنتے ہیں۔';

  @override
  String get detectAutomatically => 'خودکار شناخت';

  @override
  String get sectionAppearance => 'ظاہری شکل';

  @override
  String get sectionRecording => 'ریکارڈنگ';

  @override
  String get audioQuality => 'آڈیو کوالٹی';

  @override
  String get sectionStorage => 'اسٹوریج';

  @override
  String recordingCount(int count) {
    return '$count ریکارڈنگز';
  }

  @override
  String audioSize(String size) {
    return '$size آڈیو';
  }

  @override
  String get sizeError => 'سائز معلوم نہیں ہو سکا';

  @override
  String get measuring => 'حساب ہو رہا ہے…';

  @override
  String get deleteAllRecordings => 'تمام ریکارڈنگز حذف کریں';

  @override
  String get sectionAbout => 'متعلق';

  @override
  String version(String version) {
    return 'ورژن $version';
  }

  @override
  String get micAllowedShort => 'اجازت ہے';

  @override
  String get micNotYet => 'ابھی اجازت نہیں۔ ریکارڈ کرتے وقت Convora پوچھے گا۔';

  @override
  String get micBlockedShort => 'بلاک ہے۔ اسے سسٹم ترتیبات میں آن کریں۔';

  @override
  String get checking => 'چیک ہو رہا ہے…';

  @override
  String get micBrowser => 'آپ کا براؤزر اسے سنبھالتا ہے';

  @override
  String get microphone => 'مائیکروفون';

  @override
  String get darkMode => 'ڈارک موڈ';

  @override
  String get on => 'آن';

  @override
  String get off => 'آف';

  @override
  String get nameHint => 'ریکارڈ ٹیب پر دکھایا جاتا ہے';

  @override
  String get deleteAccountWarning =>
      'یہ آپ کا Convora اکاؤنٹ اور ہر ریکارڈنگ، ٹرانسکرپٹ اور خلاصہ، اس ڈیوائس اور آپ کے کلاؤڈ بیک اپ سے مستقل طور پر حذف کر دے گا۔';

  @override
  String get confirmWithPassword => 'تصدیق کے لیے اپنا پاس ورڈ درج کریں۔';

  @override
  String get confirmWithGoogle => 'تصدیق کے لیے اپنا گوگل اکاؤنٹ منتخب کریں۔';

  @override
  String get deleteAccountTitle => 'اپنا اکاؤنٹ حذف کریں؟';

  @override
  String get deleting => 'حذف ہو رہا ہے…';

  @override
  String get switchMicTitle => 'مائیکروفون بدلیں؟';

  @override
  String switchMicBody(String device) {
    return 'ریکارڈنگ $device کے ساتھ دوبارہ شروع ہوگی۔ اب تک کی ریکارڈنگ ضائع ہو جائے گی۔';
  }

  @override
  String get keepCurrent => 'موجودہ رکھیں';

  @override
  String get switchAction => 'بدلیں';

  @override
  String elapsed(String time) {
    return 'گزرا وقت $time';
  }

  @override
  String get pause => 'وقفہ دیں';

  @override
  String get resume => 'دوبارہ شروع کریں';

  @override
  String get micNeededTitle => 'مائیکروفون تک رسائی درکار ہے';

  @override
  String get micNeededBody =>
      'ریکارڈ کرنے کے لیے Convora کو آپ کا مائیکروفون چاہیے۔ آڈیو آپ کی ڈیوائس پر رہتی ہے۔';

  @override
  String get micOffTitle => 'مائیکروفون بند ہے';

  @override
  String get micOffBody =>
      'Convora کے لیے مائیکروفون بلاک ہے۔ اسے ترتیبات میں آن کریں، پھر ریکارڈنگ شروع کرنے کے لیے واپس آئیں۔';

  @override
  String get errorTitle => 'کچھ غلط ہو گیا';

  @override
  String get recorderStopped => 'ریکارڈر اچانک رک گیا۔';

  @override
  String get waitingForMic => 'مائیکروفون کا انتظار';

  @override
  String get notNow => 'ابھی نہیں';

  @override
  String get defaultMic => 'ڈیفالٹ مائیک';

  @override
  String micNamed(String name) {
    return 'مائیکروفون: $name';
  }

  @override
  String get chooseMic => 'مائیکروفون منتخب کریں';

  @override
  String get heroLabel => 'اے آئی کے ساتھ ریکارڈنگ اب آسان';

  @override
  String get heroLead => 'اے آئی کے ساتھ\nریکارڈنگ اب\n';

  @override
  String get heroAccent => 'آسان';

  @override
  String get recordingNow => 'ریکارڈنگ جاری';

  @override
  String get paused => 'رکی ہوئی';

  @override
  String recErrCheck(String error) {
    return 'مائیکروفون کی رسائی چیک نہیں ہو سکی ($error)۔';
  }

  @override
  String recErrStart(String error) {
    return 'ریکارڈنگ شروع نہیں ہو سکی ($error)۔';
  }

  @override
  String recErrSave(String error) {
    return 'ریکارڈنگ محفوظ نہیں ہو سکی ($error)۔';
  }

  @override
  String recErrRecorder(String error) {
    return 'ریکارڈر کی خرابی ($error)۔';
  }

  @override
  String defaultRecordingName(String date) {
    return 'ریکارڈنگ $date';
  }

  @override
  String get untitledRecording => 'بے نام ریکارڈنگ';

  @override
  String get nameThisRecording => 'اس ریکارڈنگ کا نام رکھیں';

  @override
  String get stopPreview => 'پیش نظارہ روکیں';

  @override
  String get playPreview => 'پیش نظارہ چلائیں';

  @override
  String get recordingName => 'ریکارڈنگ کا نام';

  @override
  String get summary => 'خلاصہ';

  @override
  String get summaryCopied => 'خلاصہ کاپی ہو گیا';

  @override
  String get transcriptCopied => 'ٹرانسکرپٹ کاپی ہو گیا';

  @override
  String get askAboutRecording => 'اس ریکارڈنگ کے بارے میں پوچھیں';

  @override
  String get notProcessed => 'ابھی پروسیس نہیں ہوئی۔';

  @override
  String get copySummary => 'خلاصہ کاپی کریں';

  @override
  String get keyPoints => 'اہم نکات';

  @override
  String get actionItems => 'کرنے کے کام';

  @override
  String get copyTranscript => 'ٹرانسکرپٹ کاپی کریں';

  @override
  String get noSpeechFound => '(کوئی گفتگو نہیں ملی۔)';

  @override
  String get transcribingRecording => 'آپ کی ریکارڈنگ ٹرانسکرائب ہو رہی ہے…';

  @override
  String get writingSummary => 'خلاصہ لکھا جا رہا ہے…';

  @override
  String get noAiResults => 'ابھی کوئی اے آئی نتائج نہیں۔';

  @override
  String get transcribeAndSummarize => 'ٹرانسکرائب اور خلاصہ کریں';

  @override
  String get recordingDeleted => 'یہ ریکارڈنگ حذف ہو چکی ہے۔';

  @override
  String get goBack => 'واپس جائیں';

  @override
  String get cloudBackup => 'کلاؤڈ بیک اپ';

  @override
  String get backupSynced => 'آپ کی ریکارڈنگز آپ کے اکاؤنٹ میں محفوظ ہیں';

  @override
  String get backupSyncing => 'بیک اپ ہو رہا ہے…';

  @override
  String get backupFailed => 'بیک اپ نہیں ہو سکا۔ دوبارہ کوشش کے لیے ٹیپ کریں۔';

  @override
  String get backupOff => 'بند';

  @override
  String get downloadingAudio => 'آڈیو ڈاؤن لوڈ ہو رہی ہے';

  @override
  String get audioDownloadFailed =>
      'آڈیو ڈاؤن لوڈ نہیں ہو سکی۔ اپنا کنکشن چیک کریں۔';

  @override
  String get statusRewriting => 'تبدیل ہو رہا ہے…';

  @override
  String get rewritingTranscript => 'ٹرانسکرپٹ تبدیل ہو رہا ہے…';

  @override
  String get transcriptScript => 'ٹرانسکرپٹ کی تحریر';

  @override
  String get transcriptScriptDetail => 'ٹرانسکرپٹ اور خلاصے کس طرح لکھے جائیں۔';

  @override
  String get scriptAsSpoken => 'جیسا بولا گیا';

  @override
  String get scriptAsSpokenDetail => 'جیسا آواز سے متن بنا';

  @override
  String get scriptRomanUrdu => 'رومن اردو';

  @override
  String get scriptRomanUrduDetail =>
      'انگریزی حروف میں اردو، جیسے \"kal meeting 3 baje hai\"';

  @override
  String get scriptUrdu => 'اردو رسم الخط';

  @override
  String get scriptUrduDetail => 'اردو حروف میں، چاہے ہندی سمجھی گئی ہو';

  @override
  String get scriptEnglish => 'انگریزی (ترجمہ)';

  @override
  String get scriptEnglishDetail => 'انگریزی میں ترجمہ';

  @override
  String voiceNoteName(String date) {
    return 'وائس نوٹ · $date';
  }

  @override
  String get importedVoiceNote => 'وائس نوٹ شامل ہو گیا۔ ٹرانسکرائب ہو رہا ہے…';

  @override
  String get unsupportedAudio =>
      'Convora یہ فائل نہیں کھول سکتا۔ کوئی آڈیو فائل، وائس نوٹ یا ویڈیو شیئر کریں۔';

  @override
  String widgetRecordingsSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ویجیٹ کی $count ریکارڈنگز شامل ہو گئیں۔ ٹرانسکرائب ہو رہی ہیں…',
      one: 'ویجیٹ کی ریکارڈنگ شامل ہو گئی۔ ٹرانسکرائب ہو رہی ہے…',
    );
    return '$_temp0';
  }

  @override
  String get importFailed => 'یہ فائل شامل نہیں ہو سکی۔';

  @override
  String get showOriginal => 'اصل';

  @override
  String get showConverted => 'تبدیل شدہ';

  @override
  String get translateToEnglish => 'انگریزی میں ترجمہ کریں';

  @override
  String get translating => 'انگریزی میں ترجمہ ہو رہا ہے…';

  @override
  String get showEnglish => 'انگریزی';

  @override
  String get translateFailed => 'ترجمہ نہیں ہو سکا۔ دوبارہ کوشش کریں۔';

  @override
  String get transcribeAgain => 'دوبارہ ٹرانسکرائب کریں';

  @override
  String get whichLanguageSpoken => 'کون سی زبان بولی گئی تھی؟';

  @override
  String get bgRecordingTitle => 'ریکارڈنگ جاری ہے';

  @override
  String get bgPausedTitle => 'رکی ہوئی ہے';

  @override
  String get bgStop => 'روکیں';

  @override
  String bgWorkingMany(int count) {
    return '$count ریکارڈنگز پر کام جاری ہے';
  }

  @override
  String get bgSheetTitle => 'فون لاک ہونے پر بھی ریکارڈنگ جاری رکھیں';

  @override
  String get bgSheetBody =>
      'نوٹیفیکیشنز اور بیٹری کے بغیر پابندی استعمال کی اجازت دیں، تاکہ اسکرین بند ہونے پر بھی Convora ریکارڈ اور ٹرانسکرائب کرتا رہے۔ کام کے دوران روکنے کے بٹن کے ساتھ ایک نوٹیفیکیشن نظر آئے گا۔';

  @override
  String get bgAllow => 'اجازت دیں';

  @override
  String get bgSetting => 'فون لاک ہونے پر ریکارڈنگ';

  @override
  String get bgSettingOn =>
      'اجازت ہے۔ کچھ فونز میں بیٹری سیٹنگز میں Convora کو \"کوئی پابندی نہیں\" پر بھی رکھنا پڑتا ہے۔';

  @override
  String get bgSettingOff =>
      'اجازت نہیں: اسکرین بند ہونے پر ریکارڈنگ رک جاتی ہے۔ اجازت کے لیے ٹیپ کریں۔';

  @override
  String get bgPause => 'وقفہ';

  @override
  String get bgResume => 'جاری رکھیں';

  @override
  String get bgTranscribingTitle => 'ٹرانسکرائب ہو رہا ہے';

  @override
  String get bgSummarizingTitle => 'خلاصہ بن رہا ہے';

  @override
  String get bgConvertingTitle => 'تبدیل ہو رہا ہے';

  @override
  String get todosTitle => 'کرنے کے کام';

  @override
  String todosOpenCount(int count) {
    return '$count کام باقی ہیں';
  }

  @override
  String get todosEmpty =>
      'ابھی کوئی کام نہیں۔\nآپ کی ریکارڈنگز کے کام یہاں نظر آئیں گے۔';

  @override
  String get todosOverdue => 'تاخیر ہو چکی';

  @override
  String get todosToday => 'آج';

  @override
  String get todosUpcoming => 'آنے والے';

  @override
  String get todosNoDate => 'کوئی تاریخ نہیں';

  @override
  String todosDone(int count) {
    return 'مکمل ($count)';
  }

  @override
  String get dueToday => 'آج';

  @override
  String get dueTomorrow => 'کل';

  @override
  String dayAndTime(String day, String time) {
    return '$day، $time';
  }

  @override
  String get markDone => 'مکمل کریں';

  @override
  String get markNotDone => 'نامکمل کریں';

  @override
  String get setReminder => 'یاد دہانی لگائیں';

  @override
  String get changeReminder => 'یاد دہانی بدلیں';

  @override
  String get removeReminder => 'یاد دہانی ہٹائیں';

  @override
  String reminderAt(String when) {
    return 'یاد دہانی: $when';
  }

  @override
  String reminderSet(String when) {
    return 'آپ کو $when یاد دلایا جائے گا۔';
  }

  @override
  String get reminderInPast => 'ایسا وقت چنیں جو ابھی گزرا نہ ہو۔';

  @override
  String get remindersBlocked =>
      'Convora کے نوٹیفیکیشنز بند ہیں، اس لیے یاد دہانی نہیں ہو سکتی۔ ترتیبات میں انہیں آن کریں۔';

  @override
  String reminderFrom(String name) {
    return '\"$name\" سے';
  }

  @override
  String get remindersChannel => 'یاد دہانیاں';

  @override
  String fromRecording(String name) {
    return '$name سے';
  }

  @override
  String get tabCalendar => 'کیلنڈر';

  @override
  String get previousMonth => 'پچھلا مہینہ';

  @override
  String get nextMonth => 'اگلا مہینہ';

  @override
  String calendarDay(String day, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count کام',
      zero: 'کوئی کام نہیں',
    );
    return '$day، $_temp0';
  }

  @override
  String get calendarEmptyDay => 'اس دن کچھ نہیں۔';

  @override
  String calendarNoDate(int count) {
    return 'بغیر تاریخ ($count)';
  }

  @override
  String get addTodo => 'کام شامل کریں';

  @override
  String get todoHint => 'آپ کو کیا کرنا ہے؟';

  @override
  String get addTime => 'وقت شامل کریں';

  @override
  String get removeTime => 'وقت ہٹائیں';

  @override
  String get addedByYou => 'آپ نے شامل کیا';

  @override
  String get deleteTodo => 'کام حذف کریں';

  @override
  String get todoDeleted => 'کام حذف ہو گیا۔';

  @override
  String get undo => 'واپس لیں';

  @override
  String reminderBody(String when, String source) {
    return '$when · $source';
  }

  @override
  String get sectionReminders => 'یاد دہانیاں';

  @override
  String get autoReminders => 'خودکار یاد دہانیاں';

  @override
  String get autoRemindersDetail =>
      'تاریخ والے کام وقت سے پہلے یاد دلاتے ہیں، اور اگر وقت نہ ہو تو اس دن صبح 9 بجے۔';

  @override
  String get reminderLead => 'کتنا پہلے یاد دلائیں';

  @override
  String leadMinutes(int minutes) {
    return '$minutes منٹ پہلے';
  }

  @override
  String get leadHour => '1 گھنٹہ پہلے';

  @override
  String get searchHint => 'ریکارڈنگز میں تلاش کریں';

  @override
  String get clearSearch => 'تلاش صاف کریں';

  @override
  String searchNoResults(String query) {
    return '\"$query\" سے کوئی ریکارڈنگ نہیں ملی۔';
  }

  @override
  String get foundInTranscript => 'ٹرانسکرپٹ میں ملا';

  @override
  String get foundInSummary => 'خلاصے میں ملا';

  @override
  String get foundInTodos => 'کاموں میں ملا';

  @override
  String get foundInName => 'نام میں ملا';

  @override
  String matchOf(int current, int total) {
    return '$total میں سے $current';
  }

  @override
  String get previousMatch => 'پچھلا نتیجہ';

  @override
  String get nextMatch => 'اگلا نتیجہ';

  @override
  String get filterAll => 'سب';

  @override
  String get starred => 'ستارے والی';

  @override
  String get star => 'ستارہ لگائیں';

  @override
  String get unstar => 'ستارہ ہٹائیں';

  @override
  String get foldersMenu => 'فولڈرز';

  @override
  String get manageFolders => 'فولڈرز کا انتظام';

  @override
  String get noFoldersYet =>
      'ابھی کوئی فولڈر نہیں۔ ریکارڈنگز ترتیب دینے کے لیے ایک بنائیں۔';

  @override
  String folderCreated(String name) {
    return 'فولڈر “$name” بن گیا';
  }

  @override
  String get renameRecording => 'ریکارڈنگ کا نام بدلیں';

  @override
  String get folderLabel => 'فولڈر';

  @override
  String get recordingRemoved => 'ریکارڈنگ ڈیلیٹ ہو گئی';

  @override
  String get deleteAction => 'ڈیلیٹ';

  @override
  String get moveToFolder => 'فولڈر میں رکھیں';

  @override
  String get newFolder => 'نیا فولڈر';

  @override
  String get noFolder => 'کوئی فولڈر نہیں';

  @override
  String get folderName => 'فولڈر کا نام';

  @override
  String get renameFolder => 'فولڈر کا نام بدلیں';

  @override
  String get removeFolder => 'فولڈر ہٹائیں';

  @override
  String removeFolderBody(String name) {
    return '\"$name\" کی ریکارڈنگز رہیں گی، بس کسی فولڈر میں نہیں ہوں گی۔';
  }

  @override
  String get create => 'بنائیں';

  @override
  String get rename => 'نام بدلیں';

  @override
  String get remove => 'ہٹائیں';

  @override
  String get deleteRecording => 'ریکارڈنگ حذف کریں';

  @override
  String movedToFolder(String name) {
    return '$name میں رکھ دی گئی۔';
  }

  @override
  String get folderEmpty => 'اس فولڈر میں ابھی کچھ نہیں۔';

  @override
  String get starredEmpty =>
      'ابھی کوئی ستارے والی ریکارڈنگ نہیں۔ کسی پر ستارہ لگائیں تاکہ وہ یہاں جلدی ملے۔';

  @override
  String get recordingActions => 'مزید اختیارات';

  @override
  String playFrom(String time) {
    return '$time سے چلائیں';
  }

  @override
  String get tapLineToPlay => 'کوئی لائن چلانے کے لیے اسے ٹیپ کریں۔';

  @override
  String get exportShare => 'ایکسپورٹ یا شیئر کریں';

  @override
  String get exportInclude => 'شامل کریں';

  @override
  String get exportBoth => 'دونوں';

  @override
  String get exportFormat => 'فارمیٹ';

  @override
  String get formatPdf => 'PDF';

  @override
  String get formatWord => 'Word';

  @override
  String get formatText => 'ٹیکسٹ';

  @override
  String get share => 'شیئر کریں';

  @override
  String get shareAudio => 'آڈیو شیئر کریں';

  @override
  String get saveAudio => 'آڈیو فائلز میں محفوظ کریں';

  @override
  String get audioSaved => 'آڈیو آپ کی فائلز میں محفوظ ہو گئی۔';

  @override
  String get audioSaveFailed => 'آڈیو محفوظ نہیں ہو سکی۔ دوبارہ کوشش کریں۔';

  @override
  String get exportFailed => 'فائل نہیں بن سکی۔ دوبارہ کوشش کریں۔';

  @override
  String get sectionSecurity => 'حفاظت';

  @override
  String get appLock => 'ایپ لاک';

  @override
  String get appLockDetail =>
      'Convora کھلنے پر فنگر پرنٹ، چہرہ یا اسکرین لاک مانگیں۔';

  @override
  String get lockedTitle => 'Convora لاک ہے';

  @override
  String get lockedBody => 'ان لاک کرنے تک آپ کی ریکارڈنگز محفوظ رہیں گی۔';

  @override
  String get unlock => 'ان لاک کریں';

  @override
  String get unlockReason => 'Convora ان لاک کریں';

  @override
  String get confirmLockReason =>
      'ایپ لاک آن کرنے کے لیے تصدیق کریں کہ یہ آپ ہیں';

  @override
  String get needScreenLock => 'پہلے اپنے فون پر اسکرین لاک لگائیں۔';

  @override
  String get skipBack10 => '10 سیکنڈ پیچھے';

  @override
  String get skipForward10 => '10 سیکنڈ آگے';

  @override
  String playbackSpeedLabel(String speed) {
    return 'چلانے کی رفتار $speed';
  }

  @override
  String get seekLabel => 'ریکارڈنگ میں مقام';

  @override
  String get markMoment => 'نشان لگائیں';

  @override
  String get markMomentHint => 'اس لمحے پر نشان لگائیں';

  @override
  String marksCount(int count) {
    return '$count نشانات';
  }

  @override
  String get marksTitle => 'نشان زدہ لمحات';

  @override
  String playFromMark(String time) {
    return '$time سے چلائیں';
  }

  @override
  String get exactAlarmTitle => 'یاد دہانیاں بالکل وقت پر چاہییں؟';

  @override
  String get exactAlarmBody =>
      'اینڈرائیڈ یاد دہانیوں کو کئی منٹ روک سکتا ہے۔ Convora کو الارم اور یاد دہانیاں سیٹ کرنے کی اجازت دیں تاکہ وہ ٹھیک وقت پر آئیں۔';

  @override
  String get allowAction => 'اجازت دیں';

  @override
  String get remindersOnTime => 'وقت پر یاد دہانیاں';

  @override
  String get remindersOnTimeOff =>
      'بند: یاد دہانیاں چند منٹ دیر سے آ سکتی ہیں۔ اجازت کے لیے ٹیپ کریں۔';

  @override
  String get reminderPassed =>
      'یہ وقت گزر چکا ہے، اس لیے یاد دہانی نہیں آئے گی۔';

  @override
  String get remindersOffNote => 'خودکار یاد دہانیاں سیٹنگز میں بند ہیں۔';

  @override
  String reminderFailed(String reason) {
    return 'یاد دہانی سیٹ نہیں ہو سکی: $reason';
  }

  @override
  String get checkReminders => 'یاد دہانیاں جانچیں';

  @override
  String get checkRemindersHint =>
      'دیکھیں کیا چیز یاد دہانی کو آنے سے روک سکتی ہے';

  @override
  String get notificationsStatus => 'اطلاعات';

  @override
  String get notificationsOn => 'اجازت ہے';

  @override
  String get notificationsOff => 'بند: یاد دہانیاں نظر نہیں آ سکتیں';

  @override
  String get exactStatus => 'الارم اور یاد دہانیاں';

  @override
  String get exactOn => 'وقت پر';

  @override
  String get exactOff => 'اجازت نہیں: یاد دہانیاں دیر سے آ سکتی ہیں';

  @override
  String waitingReminders(int count) {
    return '$count یاد دہانیاں منتظر';
  }

  @override
  String nextReminder(String title, String when) {
    return 'اگلی: $title، $when';
  }

  @override
  String get lastReminderError => 'آخری مسئلہ';

  @override
  String get timeZoneLabel => 'ٹائم زون';

  @override
  String get repeatAction => 'دہرائیں';

  @override
  String get repeatNone => 'نہیں دہرایا جاتا';

  @override
  String get repeatDaily => 'ہر روز';

  @override
  String get repeatWeekdays => 'ہر کام کے دن';

  @override
  String get repeatWeekly => 'ہر ہفتے';

  @override
  String get repeatMonthly => 'ہر مہینے';

  @override
  String repeatNext(String when) {
    return 'ہو گیا۔ اگلی بار: $when';
  }

  @override
  String get morningSummary => 'صبح کا خلاصہ';

  @override
  String morningSummaryDetail(String time) {
    return '$time بجے، دن کے کاموں کی فہرست، جن دنوں کچھ طے ہو۔';
  }

  @override
  String morningTitle(int count) {
    return 'آج: $count کام';
  }

  @override
  String morningMore(int count) {
    return '+$count مزید';
  }

  @override
  String get morningSummaryTime => 'صبح کے خلاصے کا وقت';

  @override
  String get notesTab => 'نوٹس';

  @override
  String get noteStyleMinutes => 'میٹنگ کی کارروائی';

  @override
  String get noteStyleLecture => 'لیکچر نوٹس';

  @override
  String get noteStyleStudy => 'مطالعہ گائیڈ';

  @override
  String get noteStyleEmail => 'ای میل خلاصہ';

  @override
  String get noteMinutesHint =>
      'کون موجود تھا، کیا بات ہوئی اور طے ہوا، اور کون کیا کب تک کرے گا۔';

  @override
  String get noteLectureHint =>
      'ہر موضوع ترتیب سے، تعریفوں، مثالوں اور اہم نکات کے ساتھ۔';

  @override
  String get noteStudyHint =>
      'خلاصہ، اہم اصطلاحات، ممکنہ سوالات اور خود کو جانچنے کے لیے فلیش کارڈز۔';

  @override
  String get noteEmailHint =>
      'جو طے ہوا اور آگے کیا ہوگا، اس کی مختصر، بھیجنے کے لیے تیار ای میل۔';

  @override
  String get makeNotes => 'نوٹس بنائیں';

  @override
  String get makingNotes => 'آپ کے نوٹس لکھے جا رہے ہیں…';

  @override
  String get remakeNotes => 'دوبارہ بنائیں';

  @override
  String get copyNotes => 'کاپی کریں';

  @override
  String get notesCopied => 'نوٹس کاپی ہو گئے';

  @override
  String get notesNeedTranscript =>
      'ریکارڈنگ کی ٹرانسکرپٹ بننے کے بعد نوٹس بنائے جا سکتے ہیں۔';

  @override
  String get flashcardsTitle => 'فلیش کارڈز';

  @override
  String get tapToReveal => 'جواب دیکھنے کے لیے ٹیپ کریں';

  @override
  String get questionShort => 'س';

  @override
  String get answerShort => 'ج';

  @override
  String get addFiles => 'وائس نوٹ، تصاویر یا فائلیں شامل کریں';

  @override
  String get attachPhotos => 'تصاویر اور اسکرین شاٹس';

  @override
  String get attachCamera => 'تصویر کھینچیں';

  @override
  String get attachDocument => 'دستاویز (PDF یا ٹیکسٹ)';

  @override
  String get attachToWhich => 'کس ریکارڈنگ میں شامل کریں؟';

  @override
  String attachedTo(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '“$name” میں $count فائلیں شامل ہو گئیں',
      one: '“$name” میں 1 فائل شامل ہو گئی',
    );
    return '$_temp0';
  }

  @override
  String attachSkipped(int count) {
    return 'کچھ فائلیں شامل نہیں ہوئیں۔ تصاویر، PDF اور ٹیکسٹ فائلیں چلتی ہیں، آپ کے پلان میں ہر ریکارڈنگ میں $count تک۔';
  }

  @override
  String attachmentsFull(int count) {
    return 'اس ریکارڈنگ میں پہلے ہی $count فائلیں ہیں، جو آپ کے پلان کی حد ہے۔';
  }

  @override
  String get attachmentsTitle => 'تصاویر اور فائلیں';

  @override
  String get attachmentsHint =>
      'جب آپ نوٹس بناتے ہیں یا اس ریکارڈنگ کے بارے میں پوچھتے ہیں تو AI انہیں ٹرانسکرپٹ کے ساتھ پڑھتا ہے۔ یہ اسی فون پر رہتی ہیں۔';

  @override
  String get addFile => 'شامل کریں';

  @override
  String get removeFile => 'ہٹائیں';

  @override
  String get openFile => 'کھولیں';

  @override
  String removeFileConfirm(String name) {
    return '“$name” کو اس ریکارڈنگ سے ہٹا دیں؟';
  }

  @override
  String get fileMissing => 'یہ فائل اب فون پر نہیں ہے۔';

  @override
  String get seePlans => 'پلانز دیکھیں';

  @override
  String get plansTitle => 'پلانز';

  @override
  String get planSection => 'آپ کا پلان';

  @override
  String get planFree => 'فری';

  @override
  String get planPro => 'پرو';

  @override
  String get planUltra => 'الٹرا';

  @override
  String get billingMonthly => 'ماہانہ';

  @override
  String get billingYearly => 'سالانہ';

  @override
  String pricePerMonth(String price) {
    return '$price ماہانہ';
  }

  @override
  String pricePerYear(String price) {
    return '$price سالانہ';
  }

  @override
  String get priceFree => 'مفت';

  @override
  String trialBadge(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days دن مفت آزمائش',
      one: '1 دن مفت آزمائش',
    );
    return '$_temp0';
  }

  @override
  String get currentPlan => 'آپ کا موجودہ پلان';

  @override
  String choosePlan(String plan) {
    return '$plan حاصل کریں';
  }

  @override
  String get startTrial => 'مفت آزمائش شروع کریں';

  @override
  String get restorePurchases => 'خریداریاں بحال کریں';

  @override
  String get manageSubscription => 'سبسکرپشن کا انتظام';

  @override
  String get plansNotOnSale =>
      'پلانز Convora کے Google Play ورژن میں دستیاب ہوں گے۔';

  @override
  String purchaseDone(String plan) {
    return 'اب آپ $plan پر ہیں۔ شکریہ!';
  }

  @override
  String get purchasePending =>
      'شکریہ! آپ کا پلان تھوڑی دیر میں اپ ڈیٹ ہو جائے گا۔';

  @override
  String get purchaseFailed =>
      'خریداری مکمل نہیں ہوئی۔ براہ کرم دوبارہ کوشش کریں۔';

  @override
  String get restoreDone => 'خریداریاں چیک ہو گئیں۔ آپ کا پلان اپ ٹو ڈیٹ ہے۔';

  @override
  String get featRecording => 'فون پر لامحدود ریکارڈنگ';

  @override
  String featTranscriptions(int count, int minutes) {
    return 'ماہانہ $count ٹرانسکرپشنز، ہر ایک $minutes منٹ تک';
  }

  @override
  String featMinutes(String count, int minutes) {
    return 'ماہانہ $count منٹ ٹرانسکرپشن، ہر ریکارڈنگ $minutes منٹ تک';
  }

  @override
  String featMessages(String count) {
    return 'ماہانہ $count AI پیغامات (چیٹ کے سوال اور نوٹس)';
  }

  @override
  String get featSummaries => 'خلاصے، کرنے کے کام اور نوٹس کے انداز';

  @override
  String featFiles(int count) {
    return 'ہر ریکارڈنگ میں $count تصاویر یا فائلیں';
  }

  @override
  String get featBackupText => 'ٹرانسکرپٹس، خلاصوں اور نوٹس کا کلاؤڈ بیک اپ';

  @override
  String get featBackupAll => 'آڈیو سمیت کلاؤڈ بیک اپ';

  @override
  String get featBeta => 'نئے فیچرز سب سے پہلے';

  @override
  String planRenews(String date) {
    return '$date کو تجدید یا ختم ہوگا';
  }

  @override
  String get planUnknown =>
      'آپ کا پلان لوڈ نہیں ہو سکا۔ بعد میں دوبارہ کوشش کریں۔';

  @override
  String usageTranscriptions(int used, int limit) {
    return 'ٹرانسکرپشنز: $limit میں سے $used';
  }

  @override
  String usageMinutes(int used, String limit) {
    return 'ٹرانسکرپشن منٹ: $limit میں سے $used';
  }

  @override
  String usageMessages(int used, String limit) {
    return 'AI پیغامات: $limit میں سے $used';
  }

  @override
  String get limitTranscriptions =>
      'آپ اس مہینے کی ٹرانسکرپشنز استعمال کر چکے ہیں۔';

  @override
  String get limitMinutes =>
      'آپ اس مہینے کے ٹرانسکرپشن منٹ استعمال کر چکے ہیں۔';

  @override
  String get limitLength => 'یہ ریکارڈنگ آپ کے پلان کی حد سے لمبی ہے۔';

  @override
  String get limitMessages => 'آپ اس مہینے کے AI پیغامات استعمال کر چکے ہیں۔';

  @override
  String get limitFiles => 'آپ کا پلان ہر ریکارڈنگ میں کم فائلیں پڑھتا ہے۔';

  @override
  String get limitBackup => 'کلاؤڈ بیک اپ پرو اور الٹرا کے ساتھ ملتا ہے۔';

  @override
  String get limitSummaries => 'آپ اس مہینے کے AI خلاصے استعمال کر چکے ہیں۔';

  @override
  String get limitRewrites =>
      'آپ اس مہینے کی ٹرانسکرپٹ تبدیلیاں اور ترجمے استعمال کر چکے ہیں۔';

  @override
  String limitUpgrade(String reason) {
    return '$reason مزید کے لیے پلانز دیکھیں۔';
  }

  @override
  String get backupTextOnly =>
      'ٹرانسکرپٹس اور نوٹس کا بیک اپ ہو رہا ہے۔ آڈیو بیک اپ الٹرا کے ساتھ ملتا ہے۔';

  @override
  String get deleteDataFailed =>
      'آپ کا ڈیٹا ڈیلیٹ نہیں ہو سکا، اس لیے آپ کا اکاؤنٹ برقرار رکھا گیا۔ اپنا کنکشن چیک کر کے دوبارہ کوشش کریں۔';

  @override
  String get deleteKeepsSubscription =>
      'اکاؤنٹ ڈیلیٹ کرنے سے آپ کی سبسکرپشن منسوخ نہیں ہوتی۔ دوبارہ چارج ہونے سے بچنے کے لیے پہلے Google Play میں اسے منسوخ کریں۔';

  @override
  String subscriptionTermsTrial(int days, String price) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days دن مفت',
      one: '1 دن مفت',
    );
    return '$_temp0، پھر $price۔ منسوخ کرنے تک خود بخود تجدید ہوتی ہے۔ چارج سے بچنے کے لیے آزمائش ختم ہونے سے کم از کم 24 گھنٹے پہلے کسی بھی وقت Google Play میں منسوخ کریں۔';
  }

  @override
  String subscriptionTerms(String price) {
    return '$price۔ Google Play میں منسوخ کرنے تک خود بخود تجدید ہوتی ہے۔';
  }

  @override
  String get lengthNote =>
      'معیاری کوالٹی میں تقریباً 50 منٹ (اعلیٰ میں 25) سے لمبی ریکارڈنگز ٹرانسکرائب کرنے کے لیے بہت بڑی ہوتی ہیں۔';

  @override
  String get trialReminderTitle => 'آپ کی Convora آزمائش جلد ختم ہو رہی ہے';

  @override
  String get trialReminderBody =>
      'آپ کی مفت آزمائش 2 دن میں ختم ہو جائے گی۔ اگر آپ نے Google Play میں منسوخ نہ کیا تو تب چارج کیا جائے گا۔';

  @override
  String get aiLabel => 'اے آئی سے بنایا گیا۔ اس میں غلطیاں ہو سکتی ہیں۔';

  @override
  String get reportAi => 'رپورٹ کریں';

  @override
  String get reportAiTitle => 'اس اے آئی مواد کی رپورٹ کریں؟';

  @override
  String get reportAiBody =>
      'اگر اے آئی نے کچھ نقصان دہ، ناگوار یا غلط لکھا ہے تو ہم اس کا جائزہ لیں گے۔ رپورٹ کیا گیا متن جائزے کے لیے Convora کو بھیجا جاتا ہے۔';

  @override
  String get reportSent => 'شکریہ۔ ہم اس کا جائزہ لیں گے۔';

  @override
  String get reportFailed =>
      'رپورٹ نہیں بھیجی جا سکی۔ بعد میں دوبارہ کوشش کریں۔';

  @override
  String get consentTitle => 'دوسروں کو ریکارڈ کر رہے ہیں؟';

  @override
  String get consentBody =>
      'پہلے ان سے پوچھ لیں۔ کئی جگہوں پر گفتگو ریکارڈ کرنے سے پہلے سب کی رضامندی ضروری ہوتی ہے۔ اپنے علاقے کے قانون پر عمل کرنا آپ کی ذمہ داری ہے۔';

  @override
  String get consentOk => 'سمجھ گیا';

  @override
  String get licenses => 'اوپن سورس لائسنس';

  @override
  String get phoneAudioRestart =>
      'ریکارڈنگ دوبارہ شروع ہوگی۔ اب تک کی ریکارڈنگ ضائع ہو جائے گی۔';

  @override
  String get phoneAudioDeclined => 'صرف آپ کا مائیک ریکارڈ ہو رہا ہے';

  @override
  String get recordFrom => 'ریکارڈ کریں';

  @override
  String recordFromNamed(String source) {
    return 'ریکارڈ کریں: $source';
  }

  @override
  String get sourceMic => 'مائیک';

  @override
  String get sourcePhoneAndMic => 'فون + مائیک';

  @override
  String get sourcePhone => 'صرف فون';

  @override
  String get startAction => 'شروع کریں';

  @override
  String get applyAction => 'لاگو کریں';

  @override
  String get recordPhoneAudio => 'فون کی آواز ریکارڈ کریں';

  @override
  String get recordPhoneAudioHint =>
      'ویڈیوز، موسیقی اور زیادہ تر ایپس۔ آواز سیدھی فون سے لی جاتی ہے، اس لیے کمرے کا شور نہیں آتا۔';

  @override
  String get recordMicrophone => 'مائیک ریکارڈ کریں';

  @override
  String get recordMicrophoneHint => 'آپ کی آواز اور آپ کے آس پاس کا ماحول۔';

  @override
  String get reduceRoomNoise => 'کمرے کا شور کم کریں';

  @override
  String get reduceRoomNoiseHint => 'جب تک آپ بولیں نہیں، مائیک خاموش رہتا ہے۔';

  @override
  String get iphonePhoneAudioNote =>
      'iPhone ایپس کو دوسری ایپس کی آواز ریکارڈ کرنے نہیں دیتا، اس لیے Convora مائیک سے ریکارڈ کرتا ہے۔';

  @override
  String get reduceRoomNoiseIphoneHint =>
      'پس منظر کا شور کم کرنے کے لیے iPhone کی آواز کی پروسیسنگ استعمال کرتا ہے۔ قریب سے ایک آواز کے لیے بہترین؛ لیکچر یا پورے کمرے کے لیے اسے بند کریں۔';

  @override
  String get phoneAudioAllowNote =>
      'Android ہر بار اپنی “ابھی شروع کریں” اسکرین پر اجازت مانگتا ہے۔';

  @override
  String get micOnlyNote =>
      'صرف مائیک ریکارڈ ہوتا ہے۔ کمرے کے شور کے بغیر ویڈیوز اور ایپس ریکارڈ کرنے کے لیے فون کی آواز آن کریں۔';

  @override
  String get checkForUpdates => 'اپ ڈیٹس چیک کریں';

  @override
  String get updateChecking => 'چیک ہو رہا ہے…';

  @override
  String get updateUpToDate => 'آپ کے پاس تازہ ترین ورژن ہے';

  @override
  String updateAvailableShort(String version) {
    return 'اپ ڈیٹ دستیاب ہے: $version';
  }

  @override
  String get updateAvailableTitle => 'اپ ڈیٹ دستیاب ہے';

  @override
  String updateAvailableBody(String version, int build, String size) {
    return 'Convora $version (بلڈ $build) تیار ہے۔ یہ $size کا ڈاؤن لوڈ ہے اور اسی ورژن کے اوپر انسٹال ہوتا ہے۔ آپ کی ریکارڈنگز محفوظ رہتی ہیں۔';
  }

  @override
  String get updateNow => 'اپ ڈیٹ کریں';

  @override
  String get updateLater => 'بعد میں';

  @override
  String updateDownloading(int percent) {
    return 'ڈاؤن لوڈ ہو رہا ہے $percent%';
  }

  @override
  String get updateCheckFailed =>
      'اپ ڈیٹس چیک نہیں ہو سکیں۔ اپنا کنکشن چیک کریں۔';

  @override
  String get updateDownloadFailed =>
      'اپ ڈیٹ ڈاؤن لوڈ نہیں ہو سکی۔ دوبارہ کوشش کریں۔';

  @override
  String get updateAllowTitle => 'Convora کو اپ ڈیٹس انسٹال کرنے دیں';

  @override
  String get updateAllowBody =>
      'Android یہ اجازت ایک بار مانگتا ہے۔ “اس ذریعہ سے اجازت دیں” آن کریں، پھر واپس آ کر دوبارہ اپ ڈیٹ پر ٹیپ کریں۔';

  @override
  String versionBuild(String version, int build) {
    return 'ورژن $version (بلڈ $build)';
  }

  @override
  String get phoneAudioCallsNote =>
      'Android پر WhatsApp، Zoom اور Meet جیسی کالز اور میٹنگ ایپس کو دوسری ایپس ریکارڈ نہیں کر سکتیں۔ میٹنگ محفوظ کرنے کے لیے اسی کی ریکارڈنگ استعمال کریں اور فائل Convora میں شیئر کریں۔';

  @override
  String get muteMic => 'مائیک بند کریں';

  @override
  String get unmuteMic => 'مائیک کھولیں';

  @override
  String get callActiveBanner =>
      'کال یا میٹنگ جاری ہے۔ Android دوسری ایپس کو کالز سننے نہیں دیتا، اس لیے اس کے ختم ہونے تک Convora خاموشی ریکارڈ کر سکتا ہے۔ میٹنگ محفوظ کرنے کے لیے Zoom یا Meet کی اپنی ریکارڈنگ استعمال کریں اور فائل Convora میں شیئر کریں۔';

  @override
  String get voiceNoteFromFiles => 'وائس نوٹ، آڈیو یا ویڈیو فائل';

  @override
  String get addVoiceNote => 'وائس نوٹ شامل کریں';

  @override
  String get historyAddVoiceNote => 'فائلز سے وائس نوٹ یا ویڈیو شامل کریں';

  @override
  String transcribingVoiceNote(String name) {
    return '$name ٹرانسکرائب ہو رہا ہے…';
  }

  @override
  String get voiceNoteReady =>
      'تیار ہے۔ اس وائس نوٹ کے بارے میں کچھ بھی پوچھیں۔';

  @override
  String get voiceNoteFailed =>
      'وائس نوٹ ٹرانسکرائب نہیں ہو سکا۔ دوبارہ کوشش کے لیے اسے ہسٹری میں کھولیں۔';

  @override
  String get pickedNotAudio =>
      'یہ آڈیو یا ویڈیو فائل نہیں ہے۔ کوئی وائس نوٹ، آڈیو یا ویڈیو فائل چنیں۔';

  @override
  String get chatNothingVoiceHint =>
      'یا اپنی فائلز سے کوئی وائس نوٹ شامل کریں، جیسے WhatsApp سے محفوظ کیا ہوا۔';

  @override
  String get updateRequiredTitle => 'Convora اپ ڈیٹ کریں';

  @override
  String updateRequiredBody(String version, String size) {
    return 'ورژن $version ($size) تیار ہے۔ Convora استعمال جاری رکھنے کے لیے اپ ڈیٹ کریں۔ آپ کی ریکارڈنگز آپ کے فون پر ہی رہیں گی۔';
  }

  @override
  String get whatsNew => 'نیا کیا ہے';

  @override
  String get updateFailedRetry =>
      'اپ ڈیٹ ڈاؤن لوڈ نہیں ہو سکی۔ اپنا کنکشن چیک کر کے دوبارہ کوشش کریں۔';

  @override
  String videoName(String date) {
    return 'ویڈیو · $date';
  }

  @override
  String get importedVideo => 'ویڈیو شامل ہو گئی۔ ٹرانسکرائب ہو رہی ہے…';

  @override
  String get videoFrames => 'ویڈیو سے';

  @override
  String videoFrameAt(String time) {
    return '$time پر منظر';
  }

  @override
  String get chatHistory => 'چیٹس';

  @override
  String get chatHistoryButton => 'چیٹ ہسٹری';

  @override
  String get searchChats => 'چیٹس میں تلاش کریں';

  @override
  String get chatsPinned => 'پن کی ہوئی';

  @override
  String get chatsToday => 'آج';

  @override
  String get chatsYesterday => 'کل';

  @override
  String get chatsWeek => 'پچھلے 7 دن';

  @override
  String get chatsOlder => 'پرانی';

  @override
  String get chatsEmpty =>
      'ابھی کوئی چیٹ نہیں۔ آپ کی گفتگو یہاں محفوظ رہتی ہے۔';

  @override
  String get chatsNoMatch => 'کوئی چیٹ نہیں ملی۔';

  @override
  String get untitledChat => 'بے عنوان چیٹ';

  @override
  String get renameChat => 'چیٹ کا نام بدلیں';

  @override
  String get chatName => 'چیٹ کا نام';

  @override
  String get pinChat => 'پن کریں';

  @override
  String get unpinChat => 'پن ہٹائیں';

  @override
  String get deleteChat => 'چیٹ حذف کریں';

  @override
  String get chatDeleted => 'چیٹ حذف ہو گئی';

  @override
  String get openChat => 'ابھی کھلی ہے';

  @override
  String statusOnPhone(int percent) {
    return 'اسی فون پر لکھا جا رہا ہے · $percent%';
  }

  @override
  String transcribingOnPhone(int percent) {
    return 'انٹرنیٹ کے بغیر، اسی فون پر لکھا جا رہا ہے · $percent%';
  }

  @override
  String get summaryWaiting =>
      'متن تیار ہے۔ انٹرنیٹ واپس آنے پر خلاصہ خود ہی شامل ہو جائے گا۔';

  @override
  String get sectionOffline => 'آف لائن موڈ';

  @override
  String get offlineTitle => 'انٹرنیٹ کے بغیر متن بنائیں';

  @override
  String offlineBody(String size) {
    return 'صرف ایک بار $size کا ڈاؤن لوڈ۔ پھر اردو اور انگریزی کی آف لائن ریکارڈنگز کا متن اسی فون پر بنے گا۔ خلاصے، AI چیٹ اور دوسری زبانوں کے لیے انٹرنیٹ پھر بھی چاہیے۔';
  }

  @override
  String get offlinePlan =>
      'یہ پرو اور الٹرا میں شامل ہے۔ انٹرنیٹ کے بغیر کی گئی اردو اور انگریزی ریکارڈنگز کا متن آپ کے فون پر بنتا ہے۔';

  @override
  String get offlinePlanUnknown =>
      'آپ کا پلان معلوم نہیں ہو سکا۔ انٹرنیٹ آنے پر دوبارہ کوشش کریں۔';

  @override
  String get featOffline => 'انٹرنیٹ کے بغیر، آپ کے فون پر متن';

  @override
  String get offlineReady =>
      'تیار ہے۔ اردو اور انگریزی کی آف لائن ریکارڈنگز کا متن اسی فون پر بنتا ہے۔ خلاصے، AI چیٹ اور دوسری زبانوں کے لیے انٹرنیٹ پھر بھی چاہیے۔';

  @override
  String offlineDownloading(String done, String size) {
    return 'ڈاؤن لوڈ ہو رہا ہے: $size میں سے $done';
  }

  @override
  String get offlineChecking => 'ڈاؤن لوڈ کی جانچ ہو رہی ہے…';

  @override
  String offlinePaused(String done, String size) {
    return 'ڈاؤن لوڈ $size میں سے $done پر رک گیا';
  }

  @override
  String get offlineContinue => 'جاری رکھیں';

  @override
  String get offlineTooSmall =>
      'اس فون میں اس کے لیے کافی میموری نہیں۔ تقریباً 4 GB درکار ہے۔';

  @override
  String offlineNoSpace(String size) {
    return 'خالی جگہ کم ہے۔ تقریباً $size خالی کریں اور دوبارہ کوشش کریں۔';
  }

  @override
  String get offlineMobileTitle => 'موبائل ڈیٹا استعمال کریں؟';

  @override
  String offlineMobileBody(String size) {
    return 'آپ وائی فائی پر نہیں ہیں۔ ڈاؤن لوڈ $size کا ہے۔';
  }

  @override
  String get offlineDownload => 'ڈاؤن لوڈ کریں';

  @override
  String get offlineDelete => 'ڈاؤن لوڈ حذف کریں';

  @override
  String offlineDeleteBody(String size) {
    return '$size جگہ خالی ہوگی۔ آپ اسے کبھی بھی دوبارہ ڈاؤن لوڈ کر سکتے ہیں۔';
  }

  @override
  String offlineLastRun(String sound, String took) {
    return 'پچھلی بار: $sound کی آواز میں $took لگے';
  }

  @override
  String get bgDownloadingOffline => 'آف لائن موڈ ڈاؤن لوڈ ہو رہا ہے';

  @override
  String get voiceMessage => 'صوتی پیغام';

  @override
  String get voiceListening => 'سن رہا ہے…';

  @override
  String get voiceTranscribing => 'آپ کا پیغام سمجھا جا رہا ہے…';

  @override
  String get voiceAnswering => 'جواب دیا جا رہا ہے…';

  @override
  String get voiceNothingHeard =>
      'آواز سمجھ نہیں آئی۔ فون کے تھوڑا قریب ہو کر دوبارہ کوشش کریں۔';

  @override
  String get voiceMicNeeded =>
      'صوتی پیغام کے لیے Convora کو آپ کے مائیکروفون کی ضرورت ہے۔';

  @override
  String get voiceMicOff =>
      'Convora کے لیے مائیکروفون بند ہے۔ صوتی پیغام بھیجنے کے لیے اسے سیٹنگز میں آن کریں۔';
}
