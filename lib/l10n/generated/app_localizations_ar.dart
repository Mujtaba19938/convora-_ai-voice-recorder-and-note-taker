// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get back => 'رجوع';

  @override
  String get cancel => 'إلغاء';

  @override
  String get save => 'حفظ';

  @override
  String get continueAction => 'متابعة';

  @override
  String get openSettings => 'فتح الإعدادات';

  @override
  String get tryAgain => 'حاول مرة أخرى';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get stop => 'إيقاف';

  @override
  String get play => 'تشغيل';

  @override
  String get close => 'إغلاق';

  @override
  String get send => 'إرسال';

  @override
  String get somethingWentWrong => 'حدث خطأ ما.';

  @override
  String get password => 'كلمة المرور';

  @override
  String get enterPassword => 'أدخل كلمة المرور';

  @override
  String termsAgree(String terms, String privacy) {
    return 'بالمتابعة، فإنك توافق على $terms و$privacy.';
  }

  @override
  String get termsOfUse => 'شروط الاستخدام';

  @override
  String get privacyPolicy => 'سياسة الخصوصية';

  @override
  String get openOnWeb => 'افتح على الويب';

  @override
  String get deleteAccountHelp => 'حذف حسابك';

  @override
  String get linkFailed => 'تعذّر فتح الصفحة. تحقّق من المتصفح وحاول مرة أخرى.';

  @override
  String working(String label) {
    return '$label، جارٍ التنفيذ';
  }

  @override
  String minutesShort(int minutes) {
    return '$minutes د';
  }

  @override
  String get tabRecord => 'تسجيل';

  @override
  String get tabHistory => 'السجل';

  @override
  String get tabAi => 'الذكاء الاصطناعي';

  @override
  String get tabSettings => 'الإعدادات';

  @override
  String get statusTranscribing => 'جارٍ النسخ…';

  @override
  String get statusSummarizing => 'جارٍ التلخيص…';

  @override
  String get statusDone => 'الملخص جاهز';

  @override
  String get statusFailed => 'فشلت المعالجة';

  @override
  String get statusWaiting => 'بانتظار الإنترنت';

  @override
  String get waitingForInternet =>
      'تسجيلك محفوظ على هذا الهاتف. سيُنسخ ويُلخَّص تلقائيًا عند عودة الاتصال بالإنترنت.';

  @override
  String get tryNow => 'جرّب الآن';

  @override
  String get redoOffline => 'لا يوجد اتصال بالإنترنت. لم يتغيّر النص.';

  @override
  String get historyEmpty =>
      'لا توجد تسجيلات بعد.\nاضغط على الميكروفون في تبويب التسجيل للبدء.';

  @override
  String get goodMorning => 'صباح الخير،';

  @override
  String get goodAfternoon => 'طاب يومك،';

  @override
  String get goodEvening => 'مساء الخير،';

  @override
  String get notifications => 'الإشعارات';

  @override
  String get welcomeToConvora => 'مرحبًا بك في Convora';

  @override
  String get profile => 'الملف الشخصي';

  @override
  String profileNamed(String name) {
    return 'الملف الشخصي، $name';
  }

  @override
  String get startRecording => 'ابدأ التسجيل';

  @override
  String get tapToStart => 'اضغط للبدء';

  @override
  String get weeklyActivity => 'نشاطك الأسبوعي';

  @override
  String get statRecordings => 'تسجيلات';

  @override
  String get statRecorded => 'مدة التسجيل';

  @override
  String get summaries => 'الملخصات';

  @override
  String get newChat => 'محادثة جديدة';

  @override
  String get chat => 'محادثة';

  @override
  String get summariesEmpty => 'سجّل شيئًا وسيقوم Convora بنسخه وتلخيصه.';

  @override
  String get allRecordings => 'كل التسجيلات';

  @override
  String get chooseScope => 'اختر ما تريد السؤال عنه';

  @override
  String askingAbout(String scope) {
    return 'السؤال عن: $scope';
  }

  @override
  String get askAbout => 'اسأل عن';

  @override
  String withTranscripts(int count) {
    return '$count مع نصوص';
  }

  @override
  String get suggestLastRecording => 'النقاط الرئيسية من آخر تسجيل لي';

  @override
  String get suggestThisWeek => 'النقاط الرئيسية من هذا الأسبوع';

  @override
  String get suggestMyActions => 'اذكر المهام المطلوبة مني';

  @override
  String get suggestMostTalked => 'ما أكثر ما تحدثت عنه؟';

  @override
  String get suggestThisRecording => 'النقاط الرئيسية من هذا التسجيل';

  @override
  String get suggestActions => 'اذكر المهام المطلوبة';

  @override
  String get suggestThreeBullets => 'لخّصه في 3 نقاط';

  @override
  String get suggestOpenQuestions => 'ما الأسئلة التي بقيت دون إجابة؟';

  @override
  String get chatEmptyTitle => 'اسأل عن تسجيلاتك';

  @override
  String get chatNothingTitle => 'سجّل شيئًا أولًا';

  @override
  String get chatEmptyBody =>
      'احصل على النقاط الرئيسية، واعرف ما تم الاتفاق عليه، أو استخرج المهام. الإجابات من تسجيلاتك فقط.';

  @override
  String get chatNothingBody => 'بعد نسخ أي تسجيل، يمكنك السؤال عنه هنا.';

  @override
  String get youAsked => 'سألت';

  @override
  String get answerCopied => 'تم نسخ الإجابة';

  @override
  String get copyAnswer => 'نسخ الإجابة';

  @override
  String get readingRecordings => 'جارٍ قراءة تسجيلاتك…';

  @override
  String get nothingToAsk => 'لا يوجد ما تسأل عنه بعد';

  @override
  String get errAiNotConfigured =>
      'لم يتم إعداد الذكاء الاصطناعي بعد. أضف مفاتيح API إلى خادم Convora.';

  @override
  String get errTooLong => 'هذا التسجيل أطول من أن يُنسخ.';

  @override
  String get errTooMuch =>
      'المحتوى أكبر من أن يُقرأ دفعة واحدة. اسأل عن تسجيل واحد.';

  @override
  String get errNetwork => 'تعذّر الوصول إلى الخدمة. تحقق من اتصالك.';

  @override
  String get errSignedOut => 'يرجى تسجيل الدخول مجددًا.';

  @override
  String get errRefused => 'لم يتمكن الذكاء الاصطناعي من المساعدة في هذا.';

  @override
  String get errAiFailed => 'فشل الطلب. حاول مرة أخرى.';

  @override
  String get errTranscribeFailed => 'فشل النسخ. حاول مرة أخرى.';

  @override
  String get errLimit => 'تم بلوغ الحد، حاول مرة أخرى بعد قليل.';

  @override
  String get errNoSpeech => 'لم يُعثر على كلام في هذا التسجيل.';

  @override
  String get errSomethingTryAgain => 'حدث خطأ ما. حاول مرة أخرى.';

  @override
  String get errInterrupted => 'توقّفت المعالجة.';

  @override
  String get authWrongCredentials =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.';

  @override
  String get authEmailInUse =>
      'يوجد حساب بهذا البريد الإلكتروني بالفعل. سجّل الدخول بدلًا من ذلك.';

  @override
  String get authWeakPassword => 'اختر كلمة مرور أطول (8 أحرف على الأقل).';

  @override
  String get authInvalidEmail => 'يبدو أن عنوان البريد الإلكتروني غير صحيح.';

  @override
  String get authTooManyAttempts =>
      'محاولات كثيرة. انتظر دقيقة ثم حاول مرة أخرى.';

  @override
  String get authNetwork => 'لا يوجد اتصال. تحقق من الإنترنت وحاول مرة أخرى.';

  @override
  String get authCancelled => 'تم إلغاء تسجيل الدخول.';

  @override
  String get authUseOtherMethod =>
      'لهذا البريد حساب بكلمة مرور بالفعل. سجّل الدخول بكلمة المرور.';

  @override
  String get authGoogleUnavailable =>
      'تسجيل الدخول عبر Google غير متاح على هذا الجهاز.';

  @override
  String get authNotConfigured => 'تسجيل الدخول غير مُعَدّ في هذا الإصدار بعد.';

  @override
  String authUnknown(String detail) {
    return 'تعذّر تسجيل دخولك$detail. حاول مرة أخرى.';
  }

  @override
  String get enterName => 'أدخل اسمك';

  @override
  String get enterValidEmail => 'أدخل بريدًا إلكترونيًا صحيحًا';

  @override
  String get useAtLeast8 => 'استخدم 8 أحرف على الأقل';

  @override
  String get enterEmailFirst => 'أدخل بريدك الإلكتروني أعلاه أولًا.';

  @override
  String resetSent(String email) {
    return 'إذا كان لـ $email حساب، فسيصلك رابط إعادة التعيين.';
  }

  @override
  String get createAccountTitle => 'أنشئ\nحسابك.';

  @override
  String get welcomeBackTitle => 'مرحبًا\nبعودتك.';

  @override
  String get signUpBody =>
      'أنشئ حسابًا لتبقى تسجيلاتك ونصوصها وملخصاتها مرتبطة بك.';

  @override
  String get logInBody => 'سجّل الدخول لتكمل من حيث توقفت.';

  @override
  String get signUp => 'إنشاء حساب';

  @override
  String get logIn => 'تسجيل الدخول';

  @override
  String get nameField => 'الاسم';

  @override
  String get emailField => 'البريد الإلكتروني';

  @override
  String get atLeast8 => '8 أحرف على الأقل';

  @override
  String get hidePassword => 'إخفاء كلمة المرور';

  @override
  String get showPassword => 'إظهار كلمة المرور';

  @override
  String get forgotPassword => 'نسيت كلمة المرور؟';

  @override
  String get createAccount => 'إنشاء حساب';

  @override
  String get orDivider => 'أو';

  @override
  String get continueWithApple => 'المتابعة باستخدام Apple';

  @override
  String get appleComingSoon =>
      'تسجيل الدخول باستخدام Apple قادم قريبًا. استخدم Google أو البريد الإلكتروني حاليًا.';

  @override
  String get continueWithGoogle => 'المتابعة باستخدام Google';

  @override
  String get voiceRecording => 'تسجيل صوتي';

  @override
  String get welcomeHeadline => 'كل كلمة\nتُلتقط بعناية';

  @override
  String get welcomeBody =>
      'نصوص وملخصات ومهام من كل اجتماع ومحاضرة وملاحظة صوتية.';

  @override
  String get getStarted => 'ابدأ الآن';

  @override
  String get alreadyHaveAccount => 'لديّ حساب بالفعل';

  @override
  String get exampleSummaryLabel => 'ملخص تجريبي: اجتماع الفريق اليومي، 3 مهام';

  @override
  String get exampleTitle => 'اجتماع الفريق اليومي';

  @override
  String get exampleActions => '3 مهام';

  @override
  String get exampleItemShip => 'الإطلاق يوم الجمعة';

  @override
  String get exampleItemNotes => 'ملاحظات الإصدار';

  @override
  String get exampleTranscriptLabel => 'نص تجريبي';

  @override
  String get transcript => 'النص';

  @override
  String get exampleQuote =>
      '«حسنًا، النسخة التجريبية جاهزة. لنطلقها يوم الجمعة ونكتب ملاحظات الإصدار غدًا.»';

  @override
  String get allowMicrophone => 'السماح بالميكروفون';

  @override
  String get maybeLater => 'ربما لاحقًا';

  @override
  String stepOf(int step, int total) {
    return 'الخطوة $step من $total';
  }

  @override
  String get skip => 'تخطٍّ';

  @override
  String get useCasesTitle => 'ما الذي ستسجّله\nأكثر؟';

  @override
  String get useCasesBody =>
      'اختر كل ما ينطبق. سنكيّف قوالب الملخصات والمفردات وفقًا لذلك.';

  @override
  String get styleTitle => 'كيف تريد\nأن تكون الملخصات؟';

  @override
  String get styleBody => 'يمكنك تغيير ذلك في أي وقت من الإعدادات.';

  @override
  String get micAllowed => 'تم السماح بالميكروفون. أنت جاهز للتسجيل.';

  @override
  String get micNotAllowed =>
      'لم يُسمح بذلك. سيطلب Convora الإذن مجددًا عند التسجيل.';

  @override
  String get micBlocked => 'الميكروفون محظور. فعّله من إعدادات النظام.';

  @override
  String get micPrivacy =>
      'يُستخدم أثناء التسجيل فقط. يبقى الصوت على هاتفك حتى تطلب ملخصًا.';

  @override
  String get micTitle => 'دع Convora\nيسمعك.';

  @override
  String get micBody =>
      'يحتاج Convora إلى الميكروفون لتسجيل الاجتماعات والمحاضرات والملاحظات.';

  @override
  String get qualityStandard => 'عادية';

  @override
  String get qualityStandardDetail =>
      'نحو 0.5 ميغابايت في الدقيقة. الأفضل للكلام. حتى ~50 دقيقة للذكاء الاصطناعي.';

  @override
  String get qualityHigh => 'عالية';

  @override
  String get qualityHighDetail =>
      'نحو 1 ميغابايت في الدقيقة. حتى 25 دقيقة تقريبًا للمعالجة.';

  @override
  String get useMeetings => 'الاجتماعات';

  @override
  String get useMeetingsDetail => 'مكالمات الفريق واللقاءات';

  @override
  String get useLectures => 'المحاضرات';

  @override
  String get useLecturesDetail => 'الدروس والندوات';

  @override
  String get useInterviews => 'المقابلات';

  @override
  String get useInterviewsDetail => 'الأبحاث والتوظيف';

  @override
  String get useVoiceNotes => 'الملاحظات الصوتية';

  @override
  String get useVoiceNotesDetail => 'أفكار أثناء التنقل';

  @override
  String get usePodcasts => 'البودكاست';

  @override
  String get usePodcastsDetail => 'المحتوى والبرامج';

  @override
  String get useSalesCalls => 'مكالمات المبيعات';

  @override
  String get useSalesCallsDetail => 'العروض والصفقات';

  @override
  String get styleBalanced => 'متوازن';

  @override
  String get styleBalancedDetail => 'نظرة عامة ونقاط رئيسية ومهام.';

  @override
  String get styleBrief => 'موجز';

  @override
  String get styleBriefDetail => 'بضعة أسطر. الخلاصة فقط.';

  @override
  String get styleDetailed => 'مفصّل';

  @override
  String get styleDetailedDetail => 'نظرة أشمل ونقاط رئيسية أكثر.';

  @override
  String get styleActionFocused => 'يركّز على المهام';

  @override
  String get styleActionFocusedDetail =>
      'القرارات والمسؤولون والخطوات التالية أولًا.';

  @override
  String get deleteAllTitle => 'حذف كل التسجيلات؟';

  @override
  String deleteAllBody(int count) {
    return 'سيؤدي هذا إلى حذف التسجيلات ($count) نهائيًا مع الصوت والنصوص والملخصات، من هذا الجهاز ومن نسختك الاحتياطية السحابية.';
  }

  @override
  String get deleteAll => 'حذف الكل';

  @override
  String get allDeleted => 'تم حذف كل التسجيلات';

  @override
  String get summaryStyle => 'نمط الملخص';

  @override
  String get signOutTitle => 'تسجيل الخروج؟';

  @override
  String get signOutBody =>
      'تبقى تسجيلاتك على هذا الجهاز وفي نسختك الاحتياطية السحابية. سجّل الدخول مجددًا لمواصلة استخدام Convora.';

  @override
  String get signOut => 'تسجيل الخروج';

  @override
  String get accountDeleted => 'تم حذف الحساب';

  @override
  String get signedInAs => 'تم تسجيل الدخول باسم';

  @override
  String get yourName => 'اسمك';

  @override
  String get notSet => 'غير محدد';

  @override
  String get deleteAccount => 'حذف الحساب';

  @override
  String get deleteAccountSubtitle =>
      'يزيل حسابك والتسجيلات الموجودة على هذا الجهاز.';

  @override
  String get autoProcess => 'النسخ والتلخيص تلقائيًا';

  @override
  String get autoProcessBody =>
      'مباشرة بعد الحفظ. عند إيقافه، ابدأه من صفحة التسجيل.';

  @override
  String get privacyTitle => 'كيف تُعالَج بياناتك';

  @override
  String get privacyBody =>
      'يقوم Groq بنسخ صوتك ويكتب Claude الملخصات والإجابات. أثناء تسجيل دخولك، تُنسخ التسجيلات احتياطيًا إلى حسابك حتى تحذفها. بلا إعلانات، وبيانات الاستخدام فقط إذا وافقت.';

  @override
  String get crashReports => 'إرسال تقارير الأعطال';

  @override
  String get crashReportsBody =>
      'عندما يتعطل Convora، يخبرنا هذا بما حدث وعلى أي هاتف. لا تتضمن التقارير أبدًا تسجيلاتك أو نصوصك أو ملاحظاتك.';

  @override
  String get usageTitle => 'هل تساعد في تحسين Convora؟';

  @override
  String get usageBody =>
      'شارك الميزات التي تستخدمها وأين تحدث المشكلات، لنعرف ما يجب إصلاحه أولًا.';

  @override
  String get usageNever =>
      'لا تتضمن أبدًا تسجيلاتك أو نصوصك أو ملاحظاتك أو محادثاتك أو اسمك أو بريدك الإلكتروني.';

  @override
  String get usageRandom => 'ترتبط بمعرّف عشوائي، وليس بحسابك.';

  @override
  String get usageChange => 'يمكنك تغيير رأيك في أي وقت من الإعدادات.';

  @override
  String get usageYes => 'نعم، شارك';

  @override
  String get usageNo => 'لا، شكرًا';

  @override
  String get shareUsage => 'مشاركة بيانات الاستخدام';

  @override
  String get shareUsageBody =>
      'الميزات التي تستخدمها وأين تحدث المشكلات، مرتبطة بمعرّف عشوائي. ولا تشمل أبدًا تسجيلاتك أو نصوصك أو ملاحظاتك.';

  @override
  String get sectionLanguage => 'اللغة';

  @override
  String get appLanguage => 'لغة التطبيق';

  @override
  String get phoneLanguage => 'لغة الهاتف';

  @override
  String get spokenLanguage => 'اللغة التي تتحدث بها';

  @override
  String get spokenLanguageBody =>
      'تُستخدم لنسخ تسجيلاتك. اختيارها يجعل النصوص أدق.';

  @override
  String get detectAutomatically => 'اكتشاف تلقائي';

  @override
  String get sectionAppearance => 'المظهر';

  @override
  String get sectionRecording => 'التسجيل';

  @override
  String get audioQuality => 'جودة الصوت';

  @override
  String get sectionStorage => 'التخزين';

  @override
  String recordingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تسجيل',
      few: '$count تسجيلات',
      two: 'تسجيلان',
      one: 'تسجيل واحد',
      zero: 'لا توجد تسجيلات',
    );
    return '$_temp0';
  }

  @override
  String audioSize(String size) {
    return '$size من الصوت';
  }

  @override
  String get sizeError => 'تعذّرت قراءة الحجم';

  @override
  String get measuring => 'جارٍ القياس…';

  @override
  String get deleteAllRecordings => 'حذف كل التسجيلات';

  @override
  String get sectionAbout => 'حول';

  @override
  String version(String version) {
    return 'الإصدار $version';
  }

  @override
  String get micAllowedShort => 'مسموح';

  @override
  String get micNotYet => 'غير مسموح بعد. سيطلب Convora الإذن عند التسجيل.';

  @override
  String get micBlockedShort => 'محظور. فعّله من إعدادات النظام.';

  @override
  String get checking => 'جارٍ التحقق…';

  @override
  String get micBrowser => 'يديره المتصفح';

  @override
  String get microphone => 'الميكروفون';

  @override
  String get darkMode => 'الوضع الداكن';

  @override
  String get on => 'مفعّل';

  @override
  String get off => 'متوقف';

  @override
  String get nameHint => 'يظهر في تبويب التسجيل';

  @override
  String get deleteAccountWarning =>
      'سيؤدي هذا إلى حذف حسابك في Convora وكل تسجيل ونص وملخص نهائيًا، من هذا الجهاز ومن نسختك الاحتياطية السحابية.';

  @override
  String get confirmWithPassword => 'أدخل كلمة المرور للتأكيد.';

  @override
  String get confirmWithGoogle => 'اختر حساب Google للتأكيد.';

  @override
  String get deleteAccountTitle => 'حذف حسابك؟';

  @override
  String get deleting => 'جارٍ الحذف…';

  @override
  String get switchMicTitle => 'تبديل الميكروفون؟';

  @override
  String switchMicBody(String device) {
    return 'سيُعاد بدء التسجيل باستخدام $device. وسيتم تجاهل ما سُجّل حتى الآن.';
  }

  @override
  String get keepCurrent => 'الإبقاء على الحالي';

  @override
  String get switchAction => 'تبديل';

  @override
  String elapsed(String time) {
    return 'المدة $time';
  }

  @override
  String get pause => 'إيقاف مؤقت';

  @override
  String get resume => 'استئناف';

  @override
  String get micNeededTitle => 'مطلوب الوصول إلى الميكروفون';

  @override
  String get micNeededBody =>
      'يحتاج Convora إلى الميكروفون للتسجيل. يبقى الصوت على جهازك.';

  @override
  String get micOffTitle => 'الميكروفون متوقف';

  @override
  String get micOffBody =>
      'الوصول إلى الميكروفون محظور لـ Convora. فعّله من الإعدادات، ثم عُد لبدء التسجيل.';

  @override
  String get errorTitle => 'حدث خطأ ما';

  @override
  String get recorderStopped => 'توقّف المسجّل بشكل غير متوقع.';

  @override
  String get waitingForMic => 'في انتظار الميكروفون';

  @override
  String get notNow => 'ليس الآن';

  @override
  String get defaultMic => 'الميكروفون الافتراضي';

  @override
  String micNamed(String name) {
    return 'الميكروفون: $name';
  }

  @override
  String get chooseMic => 'اختر الميكروفون';

  @override
  String get heroLabel => 'تسجيل بالذكاء الاصطناعي ببساطة';

  @override
  String get heroLead => 'تسجيل\nبالذكاء الاصطناعي\n';

  @override
  String get heroAccent => 'ببساطة';

  @override
  String get recordingNow => 'جارٍ التسجيل';

  @override
  String get paused => 'متوقف مؤقتًا';

  @override
  String recErrCheck(String error) {
    return 'تعذّر التحقق من الوصول إلى الميكروفون ($error).';
  }

  @override
  String recErrStart(String error) {
    return 'تعذّر بدء التسجيل ($error).';
  }

  @override
  String recErrSave(String error) {
    return 'تعذّر حفظ التسجيل ($error).';
  }

  @override
  String recErrRecorder(String error) {
    return 'خطأ في المسجّل ($error).';
  }

  @override
  String defaultRecordingName(String date) {
    return 'تسجيل $date';
  }

  @override
  String get untitledRecording => 'تسجيل بلا عنوان';

  @override
  String get nameThisRecording => 'سمِّ هذا التسجيل';

  @override
  String get stopPreview => 'إيقاف المعاينة';

  @override
  String get playPreview => 'تشغيل المعاينة';

  @override
  String get recordingName => 'اسم التسجيل';

  @override
  String get summary => 'الملخص';

  @override
  String get summaryCopied => 'تم نسخ الملخص';

  @override
  String get transcriptCopied => 'تم نسخ النص';

  @override
  String get askAboutRecording => 'اسأل عن هذا التسجيل';

  @override
  String get notProcessed => 'لم تتم المعالجة بعد.';

  @override
  String get copySummary => 'نسخ الملخص';

  @override
  String get keyPoints => 'النقاط الرئيسية';

  @override
  String get actionItems => 'المهام المطلوبة';

  @override
  String get copyTranscript => 'نسخ النص';

  @override
  String get noSpeechFound => '(لم يُعثر على كلام.)';

  @override
  String get transcribingRecording => 'جارٍ نسخ تسجيلك…';

  @override
  String get writingSummary => 'جارٍ كتابة الملخص…';

  @override
  String get noAiResults => 'لا توجد نتائج بعد.';

  @override
  String get transcribeAndSummarize => 'النسخ والتلخيص';

  @override
  String get recordingDeleted => 'تم حذف هذا التسجيل.';

  @override
  String get goBack => 'رجوع';

  @override
  String get cloudBackup => 'النسخ الاحتياطي السحابي';

  @override
  String get backupSynced => 'تسجيلاتك محفوظة في حسابك';

  @override
  String get backupSyncing => 'جارٍ النسخ الاحتياطي…';

  @override
  String get backupFailed => 'تعذّر النسخ الاحتياطي. اضغط للمحاولة مرة أخرى.';

  @override
  String get backupOff => 'متوقف';

  @override
  String get downloadingAudio => 'جارٍ تنزيل الصوت';

  @override
  String get audioDownloadFailed => 'تعذّر تنزيل الصوت. تحقّق من اتصالك.';

  @override
  String get statusRewriting => 'جارٍ التحويل…';

  @override
  String get rewritingTranscript => 'جارٍ تحويل النص…';

  @override
  String get transcriptScript => 'كتابة النص';

  @override
  String get transcriptScriptDetail => 'طريقة كتابة النصوص والملخصات.';

  @override
  String get scriptAsSpoken => 'كما قيل';

  @override
  String get scriptAsSpokenDetail => 'كما يلتقطه التعرّف على الكلام';

  @override
  String get scriptRomanUrdu => 'الأردية بالحروف اللاتينية';

  @override
  String get scriptRomanUrduDetail =>
      'الأردية بحروف لاتينية، مثل \"kal meeting 3 baje hai\"';

  @override
  String get scriptUrdu => 'الأردية بالخط العربي';

  @override
  String get scriptUrduDetail => 'الأردية بحروفها، حتى لو التُقطت كهندية';

  @override
  String get scriptEnglish => 'الإنجليزية (مترجمة)';

  @override
  String get scriptEnglishDetail => 'مترجمة إلى الإنجليزية';

  @override
  String voiceNoteName(String date) {
    return 'رسالة صوتية · $date';
  }

  @override
  String get importedVoiceNote => 'تمت إضافة الرسالة الصوتية. جارٍ النسخ…';

  @override
  String get unsupportedAudio =>
      'لا يمكن لـ Convora فتح هذا الملف. شارك ملفًا صوتيًا أو رسالة صوتية أو فيديو.';

  @override
  String widgetRecordingsSaved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تمت إضافة $count تسجيل من الأداة. جارٍ النسخ…',
      few: 'تمت إضافة $count تسجيلات من الأداة. جارٍ النسخ…',
      two: 'تمت إضافة تسجيلين من الأداة. جارٍ النسخ…',
      one: 'تمت إضافة تسجيل من الأداة. جارٍ النسخ…',
    );
    return '$_temp0';
  }

  @override
  String get importFailed => 'تعذّرت إضافة هذا الملف.';

  @override
  String get showOriginal => 'الأصل';

  @override
  String get showConverted => 'المحوَّل';

  @override
  String get translateToEnglish => 'ترجمة إلى الإنجليزية';

  @override
  String get translating => 'جارٍ الترجمة إلى الإنجليزية…';

  @override
  String get showEnglish => 'الإنجليزية';

  @override
  String get translateFailed => 'تعذّرت الترجمة. حاول مرة أخرى.';

  @override
  String get transcribeAgain => 'إعادة النسخ';

  @override
  String get whichLanguageSpoken => 'ما اللغة المستخدمة في التسجيل؟';

  @override
  String get bgRecordingTitle => 'جارٍ التسجيل';

  @override
  String get bgPausedTitle => 'متوقف مؤقتًا';

  @override
  String get bgStop => 'إيقاف';

  @override
  String bgWorkingMany(int count) {
    return 'جارٍ العمل على $count تسجيلات';
  }

  @override
  String get bgSheetTitle => 'واصل التسجيل عند قفل هاتفك';

  @override
  String get bgSheetBody =>
      'اسمح بالإشعارات وباستخدام البطارية دون قيود، ليواصل Convora التسجيل والنسخ والشاشة مطفأة. أثناء العمل سيظهر إشعار فيه زر إيقاف.';

  @override
  String get bgAllow => 'السماح';

  @override
  String get bgSetting => 'التسجيل والهاتف مقفل';

  @override
  String get bgSettingOn =>
      'مسموح. بعض الهواتف تحتاج أيضًا ضبط Convora على \"بلا قيود\" في إعدادات البطارية.';

  @override
  String get bgSettingOff =>
      'غير مسموح: يتوقف التسجيل عند إطفاء الشاشة. اضغط للسماح.';

  @override
  String get bgPause => 'إيقاف مؤقت';

  @override
  String get bgResume => 'متابعة';

  @override
  String get bgTranscribingTitle => 'جارٍ النسخ';

  @override
  String get bgSummarizingTitle => 'جارٍ التلخيص';

  @override
  String get bgConvertingTitle => 'جارٍ التحويل';

  @override
  String get todosTitle => 'المهام';

  @override
  String todosOpenCount(int count) {
    return '$count مهام مفتوحة';
  }

  @override
  String get todosEmpty => 'لا مهام بعد.\nستظهر هنا المهام من تسجيلاتك.';

  @override
  String get todosOverdue => 'متأخرة';

  @override
  String get todosToday => 'اليوم';

  @override
  String get todosUpcoming => 'القادمة';

  @override
  String get todosNoDate => 'بلا تاريخ';

  @override
  String todosDone(int count) {
    return 'المنجزة ($count)';
  }

  @override
  String get dueToday => 'اليوم';

  @override
  String get dueTomorrow => 'غدًا';

  @override
  String dayAndTime(String day, String time) {
    return '$day، $time';
  }

  @override
  String get markDone => 'وضع علامة كمنجزة';

  @override
  String get markNotDone => 'إلغاء علامة الإنجاز';

  @override
  String get setReminder => 'ضبط تذكير';

  @override
  String get changeReminder => 'تغيير التذكير';

  @override
  String get removeReminder => 'إزالة التذكير';

  @override
  String reminderAt(String when) {
    return 'تذكير: $when';
  }

  @override
  String reminderSet(String when) {
    return 'سأذكّرك $when.';
  }

  @override
  String get reminderInPast => 'اختر وقتًا لم يمضِ بعد.';

  @override
  String get remindersBlocked =>
      'الإشعارات متوقفة لـ Convora، فلا يمكنه تذكيرك. فعّلها من الإعدادات.';

  @override
  String reminderFrom(String name) {
    return 'من \"$name\"';
  }

  @override
  String get remindersChannel => 'التذكيرات';

  @override
  String fromRecording(String name) {
    return 'من $name';
  }

  @override
  String get tabCalendar => 'التقويم';

  @override
  String get previousMonth => 'الشهر السابق';

  @override
  String get nextMonth => 'الشهر التالي';

  @override
  String calendarDay(String day, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مهمة',
      many: '$count مهمة',
      few: '$count مهام',
      two: 'مهمتان',
      one: 'مهمة واحدة',
      zero: 'لا مهام',
    );
    return '$day، $_temp0';
  }

  @override
  String get calendarEmptyDay => 'لا شيء في هذا اليوم.';

  @override
  String calendarNoDate(int count) {
    return 'بلا تاريخ ($count)';
  }

  @override
  String get addTodo => 'إضافة مهمة';

  @override
  String get todoHint => 'ماذا تريد أن تفعل؟';

  @override
  String get addTime => 'إضافة وقت';

  @override
  String get removeTime => 'إزالة الوقت';

  @override
  String get addedByYou => 'أضفتها أنت';

  @override
  String get deleteTodo => 'حذف المهمة';

  @override
  String get todoDeleted => 'حُذفت المهمة.';

  @override
  String get undo => 'تراجع';

  @override
  String reminderBody(String when, String source) {
    return '$when · $source';
  }

  @override
  String get sectionReminders => 'التذكيرات';

  @override
  String get autoReminders => 'تذكيرات تلقائية';

  @override
  String get autoRemindersDetail =>
      'تذكّرك المهام ذات التاريخ قبل موعدها، أو في التاسعة صباحًا من يومها إن لم يكن لها وقت.';

  @override
  String get reminderLead => 'ذكّرني قبل';

  @override
  String leadMinutes(int minutes) {
    return 'قبل $minutes دقيقة';
  }

  @override
  String get leadHour => 'قبل ساعة';

  @override
  String get searchHint => 'ابحث في التسجيلات';

  @override
  String get clearSearch => 'مسح البحث';

  @override
  String searchNoResults(String query) {
    return 'لا توجد تسجيلات تطابق \"$query\".';
  }

  @override
  String get foundInTranscript => 'وُجد في النص';

  @override
  String get foundInSummary => 'وُجد في الملخص';

  @override
  String get foundInTodos => 'وُجد في المهام';

  @override
  String get foundInName => 'وُجد في الاسم';

  @override
  String matchOf(int current, int total) {
    return '$current من $total';
  }

  @override
  String get previousMatch => 'النتيجة السابقة';

  @override
  String get nextMatch => 'النتيجة التالية';

  @override
  String get filterAll => 'الكل';

  @override
  String get starred => 'المميّزة بنجمة';

  @override
  String get star => 'تمييز بنجمة';

  @override
  String get unstar => 'إزالة النجمة';

  @override
  String get foldersMenu => 'المجلدات';

  @override
  String get manageFolders => 'إدارة المجلدات';

  @override
  String get noFoldersYet => 'لا توجد مجلدات بعد. أنشئ مجلدًا لترتيب تسجيلاتك.';

  @override
  String folderCreated(String name) {
    return 'تم إنشاء المجلد “$name”';
  }

  @override
  String get renameRecording => 'إعادة تسمية التسجيل';

  @override
  String get folderLabel => 'المجلد';

  @override
  String get recordingRemoved => 'تم حذف التسجيل';

  @override
  String get deleteAction => 'حذف';

  @override
  String get moveToFolder => 'نقل إلى مجلد';

  @override
  String get newFolder => 'مجلد جديد';

  @override
  String get noFolder => 'بلا مجلد';

  @override
  String get folderName => 'اسم المجلد';

  @override
  String get renameFolder => 'إعادة تسمية المجلد';

  @override
  String get removeFolder => 'إزالة المجلد';

  @override
  String removeFolderBody(String name) {
    return 'ستبقى التسجيلات في \"$name\"، لكنها لن تكون في مجلد.';
  }

  @override
  String get create => 'إنشاء';

  @override
  String get rename => 'إعادة تسمية';

  @override
  String get remove => 'إزالة';

  @override
  String get deleteRecording => 'حذف التسجيل';

  @override
  String movedToFolder(String name) {
    return 'نُقل إلى $name.';
  }

  @override
  String get folderEmpty => 'لا شيء في هذا المجلد بعد.';

  @override
  String get starredEmpty =>
      'لا توجد تسجيلات مميّزة بعد. ميّز تسجيلًا بنجمة لتجده هنا بسرعة.';

  @override
  String get recordingActions => 'إجراءات أخرى';

  @override
  String playFrom(String time) {
    return 'تشغيل من $time';
  }

  @override
  String get tapLineToPlay => 'اضغط على سطر لتشغيله.';

  @override
  String get exportShare => 'تصدير أو مشاركة';

  @override
  String get exportInclude => 'تضمين';

  @override
  String get exportBoth => 'كلاهما';

  @override
  String get exportFormat => 'الصيغة';

  @override
  String get formatPdf => 'PDF';

  @override
  String get formatWord => 'Word';

  @override
  String get formatText => 'نص';

  @override
  String get share => 'مشاركة';

  @override
  String get shareAudio => 'مشاركة الصوت';

  @override
  String get saveAudio => 'حفظ الصوت في الملفات';

  @override
  String get audioSaved => 'تم حفظ الصوت في ملفاتك.';

  @override
  String get audioSaveFailed => 'تعذّر حفظ الصوت. حاول مرة أخرى.';

  @override
  String get exportFailed => 'تعذّر إنشاء الملف. حاول مرة أخرى.';

  @override
  String get sectionSecurity => 'الأمان';

  @override
  String get appLock => 'قفل التطبيق';

  @override
  String get appLockDetail =>
      'اطلب بصمتك أو وجهك أو قفل الشاشة عند فتح Convora.';

  @override
  String get lockedTitle => 'Convora مقفل';

  @override
  String get lockedBody => 'تبقى تسجيلاتك خاصة حتى تفتح القفل.';

  @override
  String get unlock => 'فتح القفل';

  @override
  String get unlockReason => 'افتح Convora';

  @override
  String get confirmLockReason => 'أكّد هويتك لتشغيل قفل التطبيق';

  @override
  String get needScreenLock => 'اضبط قفل الشاشة على هاتفك أولًا.';

  @override
  String get skipBack10 => 'رجوع 10 ثوانٍ';

  @override
  String get skipForward10 => 'تقديم 10 ثوانٍ';

  @override
  String playbackSpeedLabel(String speed) {
    return 'سرعة التشغيل $speed';
  }

  @override
  String get seekLabel => 'الموضع في التسجيل';

  @override
  String get markMoment => 'علامة';

  @override
  String get markMomentHint => 'ضع علامة على هذه اللحظة';

  @override
  String marksCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count علامة',
      few: '$count علامات',
      two: 'علامتان',
      one: 'علامة واحدة',
      zero: 'لا علامات',
    );
    return '$_temp0';
  }

  @override
  String get marksTitle => 'اللحظات المعلَّمة';

  @override
  String playFromMark(String time) {
    return 'تشغيل من $time';
  }

  @override
  String get exactAlarmTitle => 'هل تريد التذكيرات في وقتها تمامًا؟';

  @override
  String get exactAlarmBody =>
      'قد يؤخّر أندرويد التذكيرات بضع دقائق. اسمح لـ Convora بضبط المنبّهات والتذكيرات لتصل في موعدها تمامًا.';

  @override
  String get allowAction => 'السماح';

  @override
  String get remindersOnTime => 'تذكيرات في موعدها';

  @override
  String get remindersOnTimeOff =>
      'متوقف: قد تتأخر التذكيرات بضع دقائق. انقر للسماح.';

  @override
  String get reminderPassed => 'لقد مضى هذا الوقت، لذا لا يوجد تذكير.';

  @override
  String get remindersOffNote => 'التذكيرات التلقائية متوقفة في الإعدادات.';

  @override
  String reminderFailed(String reason) {
    return 'تعذّر ضبط التذكير: $reason';
  }

  @override
  String get checkReminders => 'فحص التذكيرات';

  @override
  String get checkRemindersHint => 'اعرف ما قد يمنع وصول التذكير';

  @override
  String get notificationsStatus => 'الإشعارات';

  @override
  String get notificationsOn => 'مسموح بها';

  @override
  String get notificationsOff => 'متوقفة: لا يمكن عرض التذكيرات';

  @override
  String get exactStatus => 'المنبّهات والتذكيرات';

  @override
  String get exactOn => 'في موعدها';

  @override
  String get exactOff => 'غير مسموح: قد تتأخر التذكيرات';

  @override
  String waitingReminders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تذكيرًا منتظرًا',
      few: '$count تذكيرات منتظرة',
      two: 'تذكيران منتظران',
      one: 'تذكير واحد منتظر',
      zero: 'لا تذكيرات منتظرة',
    );
    return '$_temp0';
  }

  @override
  String nextReminder(String title, String when) {
    return 'التالي: $title، $when';
  }

  @override
  String get lastReminderError => 'آخر مشكلة';

  @override
  String get timeZoneLabel => 'المنطقة الزمنية';

  @override
  String get repeatAction => 'تكرار';

  @override
  String get repeatNone => 'بلا تكرار';

  @override
  String get repeatDaily => 'كل يوم';

  @override
  String get repeatWeekdays => 'كل يوم عمل';

  @override
  String get repeatWeekly => 'كل أسبوع';

  @override
  String get repeatMonthly => 'كل شهر';

  @override
  String repeatNext(String when) {
    return 'تم. التالي: $when';
  }

  @override
  String get morningSummary => 'ملخص الصباح';

  @override
  String morningSummaryDetail(String time) {
    return 'في $time، قائمة بمهام اليوم، في الأيام التي فيها شيء مخطط.';
  }

  @override
  String morningTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'اليوم: $count مهمة',
      few: 'اليوم: $count مهام',
      two: 'اليوم: مهمتان',
      one: 'اليوم: مهمة واحدة',
    );
    return '$_temp0';
  }

  @override
  String morningMore(int count) {
    return '+$count أخرى';
  }

  @override
  String get morningSummaryTime => 'وقت ملخص الصباح';

  @override
  String get notesTab => 'ملاحظات';

  @override
  String get noteStyleMinutes => 'محضر الاجتماع';

  @override
  String get noteStyleLecture => 'ملاحظات المحاضرة';

  @override
  String get noteStyleStudy => 'دليل المذاكرة';

  @override
  String get noteStyleEmail => 'رسالة ملخّصة';

  @override
  String get noteMinutesHint => 'من حضر، وما نوقش وتقرّر، ومن يفعل ماذا ومتى.';

  @override
  String get noteLectureHint =>
      'كل موضوع بالترتيب، مع التعريفات والأمثلة وأهم الخلاصات.';

  @override
  String get noteStudyHint =>
      'ملخص ومصطلحات أساسية وأسئلة محتملة وبطاقات لاختبار نفسك.';

  @override
  String get noteEmailHint =>
      'رسالة قصيرة جاهزة للإرسال بما تقرّر وما سيحدث بعد ذلك.';

  @override
  String get makeNotes => 'إنشاء الملاحظات';

  @override
  String get makingNotes => 'جارٍ كتابة ملاحظاتك…';

  @override
  String get remakeNotes => 'إنشاء من جديد';

  @override
  String get copyNotes => 'نسخ';

  @override
  String get notesCopied => 'نُسخت الملاحظات';

  @override
  String get notesNeedTranscript =>
      'يمكن إنشاء الملاحظات بعد أن يصبح للتسجيل نص مكتوب.';

  @override
  String get flashcardsTitle => 'بطاقات المذاكرة';

  @override
  String get tapToReveal => 'انقر لرؤية الإجابة';

  @override
  String get questionShort => 'س';

  @override
  String get answerShort => 'ج';

  @override
  String get addFiles => 'أضف رسالة صوتية أو صورًا أو ملفات';

  @override
  String get attachPhotos => 'الصور ولقطات الشاشة';

  @override
  String get attachCamera => 'التقط صورة';

  @override
  String get attachDocument => 'مستند (PDF أو نص)';

  @override
  String get attachToWhich => 'إلى أي تسجيل تريد الإضافة؟';

  @override
  String attachedTo(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'أُضيفت $count ملفات إلى «$name»',
      one: 'أُضيف ملف واحد إلى «$name»',
    );
    return '$_temp0';
  }

  @override
  String attachSkipped(int count) {
    return 'لم تُضف بعض الملفات. تعمل الصور وملفات PDF والنصوص، حتى $count لكل تسجيل في خطتك.';
  }

  @override
  String attachmentsFull(int count) {
    return 'هذا التسجيل فيه $count ملفات بالفعل، وهو الحد الأقصى في خطتك.';
  }

  @override
  String get attachmentsTitle => 'الصور والملفات';

  @override
  String get attachmentsHint =>
      'يقرأها الذكاء الاصطناعي مع النص عند إنشاء الملاحظات أو السؤال عن هذا التسجيل. تبقى على هذا الهاتف.';

  @override
  String get addFile => 'إضافة';

  @override
  String get removeFile => 'إزالة';

  @override
  String get openFile => 'فتح';

  @override
  String removeFileConfirm(String name) {
    return 'إزالة «$name» من هذا التسجيل؟';
  }

  @override
  String get fileMissing => 'لم يعد هذا الملف على الهاتف.';

  @override
  String get seePlans => 'عرض الخطط';

  @override
  String get plansTitle => 'الخطط';

  @override
  String get planSection => 'خطتك';

  @override
  String get planFree => 'مجاني';

  @override
  String get planPro => 'Pro';

  @override
  String get planUltra => 'Ultra';

  @override
  String get billingMonthly => 'شهري';

  @override
  String get billingYearly => 'سنوي';

  @override
  String pricePerMonth(String price) {
    return '$price شهريًا';
  }

  @override
  String pricePerYear(String price) {
    return '$price سنويًا';
  }

  @override
  String get priceFree => 'مجاني';

  @override
  String trialBadge(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'تجربة مجانية لمدة $days يومًا',
      few: 'تجربة مجانية لمدة $days أيام',
      two: 'تجربة مجانية ليومين',
      one: 'تجربة مجانية ليوم واحد',
    );
    return '$_temp0';
  }

  @override
  String get currentPlan => 'خطتك الحالية';

  @override
  String choosePlan(String plan) {
    return 'احصل على $plan';
  }

  @override
  String get startTrial => 'ابدأ التجربة المجانية';

  @override
  String get restorePurchases => 'استعادة المشتريات';

  @override
  String get manageSubscription => 'إدارة الاشتراك';

  @override
  String get plansNotOnSale => 'تتوفر الخطط في إصدار Convora على Google Play.';

  @override
  String purchaseDone(String plan) {
    return 'أنت الآن على $plan. شكرًا لك!';
  }

  @override
  String get purchasePending => 'شكرًا لك! ستُحدَّث خطتك بعد لحظات.';

  @override
  String get purchaseFailed =>
      'لم تكتمل عملية الشراء. يُرجى المحاولة مرة أخرى.';

  @override
  String get restoreDone => 'تم التحقق من المشتريات. خطتك محدَّثة.';

  @override
  String get featRecording => 'تسجيل غير محدود على هاتفك';

  @override
  String featTranscriptions(int count, int minutes) {
    return '$count عملية تفريغ شهريًا، حتى $minutes دقيقة لكل منها';
  }

  @override
  String featMinutes(String count, int minutes) {
    return '$count دقيقة تفريغ شهريًا، حتى $minutes دقيقة للتسجيل';
  }

  @override
  String featMessages(String count) {
    return '$count رسالة ذكاء اصطناعي شهريًا (أسئلة المحادثة والملاحظات)';
  }

  @override
  String get featSummaries => 'الملخصات والمهام وأنماط الملاحظات';

  @override
  String featFiles(int count) {
    return '$count صور أو ملفات لكل تسجيل';
  }

  @override
  String get featBackupText => 'نسخ احتياطي سحابي للنصوص والملخصات والملاحظات';

  @override
  String get featBackupAll => 'نسخ احتياطي سحابي يشمل الصوت';

  @override
  String get featBeta => 'الميزات الجديدة قبل الجميع';

  @override
  String planRenews(String date) {
    return 'يتجدد أو ينتهي في $date';
  }

  @override
  String get planUnknown => 'تعذّر تحميل خطتك. حاول لاحقًا.';

  @override
  String usageTranscriptions(int used, int limit) {
    return 'عمليات التفريغ: $used من $limit';
  }

  @override
  String usageMinutes(int used, String limit) {
    return 'دقائق التفريغ: $used من $limit';
  }

  @override
  String usageMessages(int used, String limit) {
    return 'رسائل الذكاء الاصطناعي: $used من $limit';
  }

  @override
  String get limitTranscriptions => 'لقد استخدمت عمليات التفريغ لهذا الشهر.';

  @override
  String get limitMinutes => 'لقد استخدمت دقائق التفريغ لهذا الشهر.';

  @override
  String get limitLength => 'هذا التسجيل أطول مما تسمح به خطتك للتفريغ.';

  @override
  String get limitMessages => 'لقد استخدمت رسائل الذكاء الاصطناعي لهذا الشهر.';

  @override
  String get limitFiles => 'خطتك تقرأ ملفات أقل لكل تسجيل.';

  @override
  String get limitBackup => 'النسخ الاحتياطي السحابي متاح مع Pro وUltra.';

  @override
  String get limitSummaries =>
      'لقد استخدمت ملخصات الذكاء الاصطناعي لهذا الشهر.';

  @override
  String get limitRewrites =>
      'لقد استخدمت تحويلات النصوص والترجمات لهذا الشهر.';

  @override
  String limitUpgrade(String reason) {
    return '$reason اطّلع على الخطط للمزيد.';
  }

  @override
  String get backupTextOnly =>
      'يُنسخ احتياطيًا النص والملاحظات. النسخ الاحتياطي للصوت متاح مع Ultra.';

  @override
  String get deleteDataFailed =>
      'تعذّر حذف بياناتك، لذلك أُبقي حسابك. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String get deleteKeepsSubscription =>
      'حذف حسابك لا يلغي اشتراكك. ألغِه أولًا من Google Play حتى لا تُحاسَب مرة أخرى.';

  @override
  String subscriptionTermsTrial(int days, String price) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days يومًا مجانًا',
      few: '$days أيام مجانًا',
      two: 'يومان مجانًا',
      one: 'يوم واحد مجانًا',
    );
    return '$_temp0، ثم $price. يتجدد تلقائيًا حتى تلغيه. ألغِه في أي وقت من Google Play قبل انتهاء التجربة بـ24 ساعة على الأقل لتجنّب الدفع.';
  }

  @override
  String subscriptionTerms(String price) {
    return '$price. يتجدد تلقائيًا حتى تلغيه من Google Play.';
  }

  @override
  String get lengthNote =>
      'التسجيلات الأطول من نحو 50 دقيقة بالجودة العادية (25 بالعالية) أكبر من أن تُفرَّغ.';

  @override
  String get trialReminderTitle => 'تجربتك في Convora تنتهي قريبًا';

  @override
  String get trialReminderBody =>
      'تنتهي تجربتك المجانية بعد يومين. ستُحاسَب حينها ما لم تلغِ الاشتراك من Google Play.';

  @override
  String get aiLabel => 'من إنشاء الذكاء الاصطناعي. قد يخطئ.';

  @override
  String get reportAi => 'إبلاغ';

  @override
  String get reportAiTitle => 'الإبلاغ عن هذا المحتوى؟';

  @override
  String get reportAiBody =>
      'إذا كتب الذكاء الاصطناعي شيئًا ضارًا أو مسيئًا أو خاطئًا فسنراجعه. يُرسَل النص الذي تبلغ عنه إلى Convora للمراجعة.';

  @override
  String get reportSent => 'شكرًا. سنراجع الأمر.';

  @override
  String get reportFailed => 'تعذّر إرسال البلاغ. حاول لاحقًا.';

  @override
  String get consentTitle => 'تسجّل أشخاصًا آخرين؟';

  @override
  String get consentBody =>
      'اسألهم أولًا. في أماكن كثيرة يجب أن يوافق كل المشاركين في المحادثة قبل تسجيلها. أنت مسؤول عن الالتزام بالقانون حيث تكون.';

  @override
  String get consentOk => 'فهمت';

  @override
  String get licenses => 'تراخيص المصادر المفتوحة';

  @override
  String get phoneAudioRestart =>
      'سيبدأ التسجيل من جديد. وسيتم تجاهل ما سُجّل حتى الآن.';

  @override
  String get phoneAudioDeclined => 'يُسجَّل الميكروفون فقط';

  @override
  String get recordFrom => 'التسجيل من';

  @override
  String recordFromNamed(String source) {
    return 'التسجيل من: $source';
  }

  @override
  String get sourceMic => 'الميكروفون';

  @override
  String get sourcePhoneAndMic => 'الهاتف + الميكروفون';

  @override
  String get sourcePhone => 'الهاتف فقط';

  @override
  String get startAction => 'ابدأ';

  @override
  String get applyAction => 'تطبيق';

  @override
  String get recordPhoneAudio => 'تسجيل صوت الهاتف';

  @override
  String get recordPhoneAudioHint =>
      'الفيديو والموسيقى ومعظم التطبيقات. يُؤخذ الصوت من الهاتف مباشرة، فلا تدخل ضوضاء الغرفة.';

  @override
  String get recordMicrophone => 'تسجيل الميكروفون';

  @override
  String get recordMicrophoneHint => 'صوتك والغرفة من حولك.';

  @override
  String get reduceRoomNoise => 'تقليل ضوضاء الغرفة';

  @override
  String get reduceRoomNoiseHint => 'يبقى الميكروفون صامتًا حتى تتكلم.';

  @override
  String get iphonePhoneAudioNote =>
      'لا يسمح iPhone للتطبيقات بتسجيل صوت التطبيقات الأخرى، لذا يسجّل Convora من الميكروفون.';

  @override
  String get reduceRoomNoiseIphoneHint =>
      'يستخدم معالجة الصوت في iPhone لتقليل الضوضاء في الخلفية. الأفضل لصوت واحد قريب؛ أوقفه للمحاضرات أو لغرفة كاملة.';

  @override
  String get phoneAudioAllowNote =>
      'يطلب Android إذنك في كل مرة، على شاشته «البدء الآن».';

  @override
  String get micOnlyNote =>
      'يسجّل الميكروفون فقط. شغّل صوت الهاتف لتسجيل الفيديو والتطبيقات دون صوت الغرفة.';

  @override
  String get checkForUpdates => 'التحقق من التحديثات';

  @override
  String get updateChecking => 'جارٍ التحقق…';

  @override
  String get updateUpToDate => 'لديك أحدث إصدار';

  @override
  String updateAvailableShort(String version) {
    return 'يتوفر تحديث: $version';
  }

  @override
  String get updateAvailableTitle => 'يتوفر تحديث';

  @override
  String updateAvailableBody(String version, int build, String size) {
    return 'Convora $version (الإصدار $build) جاهز. حجم التنزيل $size ويُثبَّت فوق هذا الإصدار. تبقى تسجيلاتك كما هي.';
  }

  @override
  String get updateNow => 'تحديث';

  @override
  String get updateLater => 'لاحقًا';

  @override
  String updateDownloading(int percent) {
    return 'جارٍ التنزيل $percent%';
  }

  @override
  String get updateCheckFailed => 'تعذّر التحقق من التحديثات. تحقّق من اتصالك.';

  @override
  String get updateDownloadFailed => 'تعذّر تنزيل التحديث. حاول مرة أخرى.';

  @override
  String get updateAllowTitle => 'اسمح لـConvora بتثبيت التحديثات';

  @override
  String get updateAllowBody =>
      'يطلب Android هذا مرة واحدة. فعّل “السماح من هذا المصدر”، ثم عُد وانقر على تحديث مرة أخرى.';

  @override
  String versionBuild(String version, int build) {
    return 'الإصدار $version (البناء $build)';
  }

  @override
  String get phoneAudioCallsNote =>
      'لا يمكن للتطبيقات الأخرى على Android تسجيل المكالمات وتطبيقات الاجتماعات مثل WhatsApp وZoom وMeet. لحفظ اجتماع، استخدم تسجيله الخاص وشارك الملف مع Convora.';

  @override
  String get muteMic => 'كتم الميكروفون';

  @override
  String get unmuteMic => 'إلغاء كتم الميكروفون';

  @override
  String get callActiveBanner =>
      'هناك مكالمة أو اجتماع جارٍ. لا يسمح Android للتطبيقات الأخرى بسماع المكالمات، لذا قد يسجّل Convora صمتًا حتى ينتهي. لحفظ اجتماع، استخدم تسجيل Zoom أو Meet الخاص وشارك الملف مع Convora.';

  @override
  String get voiceNoteFromFiles => 'رسالة صوتية أو ملف صوتي أو فيديو';

  @override
  String get addVoiceNote => 'أضف رسالة صوتية';

  @override
  String get historyAddVoiceNote => 'أضف رسالة صوتية أو فيديو من الملفات';

  @override
  String transcribingVoiceNote(String name) {
    return 'جارٍ نسخ $name…';
  }

  @override
  String get voiceNoteReady => 'جاهزة. اسأل أي شيء عن هذه الرسالة الصوتية.';

  @override
  String get voiceNoteFailed =>
      'تعذّر نسخ الرسالة الصوتية. افتحها في السجل لإعادة المحاولة.';

  @override
  String get pickedNotAudio =>
      'هذا ليس ملفًا صوتيًا أو فيديو. اختر رسالة صوتية أو ملفًا صوتيًا أو فيديو.';

  @override
  String get chatNothingVoiceHint =>
      'أو أضف رسالة صوتية من ملفاتك، مثل رسالة محفوظة من WhatsApp.';

  @override
  String get updateRequiredTitle => 'حدّث Convora';

  @override
  String updateRequiredBody(String version, String size) {
    return 'الإصدار $version ($size) جاهز. حدّث لمواصلة استخدام Convora. تبقى تسجيلاتك على هاتفك.';
  }

  @override
  String get whatsNew => 'ما الجديد';

  @override
  String get updateFailedRetry =>
      'تعذّر تنزيل التحديث. تحقّق من اتصالك وحاول مرة أخرى.';

  @override
  String videoName(String date) {
    return 'فيديو · $date';
  }

  @override
  String get importedVideo => 'تمت إضافة الفيديو. جارٍ النسخ…';

  @override
  String get videoFrames => 'من الفيديو';

  @override
  String videoFrameAt(String time) {
    return 'لقطة عند $time';
  }

  @override
  String get chatHistory => 'المحادثات';

  @override
  String get chatHistoryButton => 'سجل المحادثات';

  @override
  String get searchChats => 'ابحث في المحادثات';

  @override
  String get chatsPinned => 'المثبّتة';

  @override
  String get chatsToday => 'اليوم';

  @override
  String get chatsYesterday => 'أمس';

  @override
  String get chatsWeek => 'آخر 7 أيام';

  @override
  String get chatsOlder => 'أقدم';

  @override
  String get chatsEmpty => 'لا توجد محادثات بعد. تُحفظ محادثاتك هنا.';

  @override
  String get chatsNoMatch => 'لا توجد محادثات مطابقة.';

  @override
  String get untitledChat => 'محادثة بلا عنوان';

  @override
  String get renameChat => 'إعادة تسمية المحادثة';

  @override
  String get chatName => 'اسم المحادثة';

  @override
  String get pinChat => 'تثبيت';

  @override
  String get unpinChat => 'إلغاء التثبيت';

  @override
  String get deleteChat => 'حذف المحادثة';

  @override
  String get chatDeleted => 'تم حذف المحادثة';

  @override
  String get openChat => 'مفتوحة الآن';

  @override
  String statusOnPhone(int percent) {
    return 'جارٍ التفريغ على هذا الهاتف · $percent%';
  }

  @override
  String transcribingOnPhone(int percent) {
    return 'جارٍ التفريغ على هذا الهاتف بدون إنترنت · $percent%';
  }

  @override
  String get summaryWaiting =>
      'تم التفريغ. سيُضاف الملخص تلقائيًا عند عودة الاتصال بالإنترنت.';

  @override
  String get sectionOffline => 'الوضع بدون إنترنت';

  @override
  String get offlineTitle => 'التفريغ بدون إنترنت';

  @override
  String offlineBody(String size) {
    return 'تنزيل واحد بحجم $size. بعدها تُفرَّغ التسجيلات بالأردية والإنجليزية على هذا الهاتف عند عدم وجود إنترنت. الملخصات ومحادثة الذكاء الاصطناعي واللغات الأخرى، ومنها العربية، ما زالت تحتاج إلى الإنترنت.';
  }

  @override
  String get offlinePlan =>
      'متاح في Pro وUltra. تُفرَّغ التسجيلات بالأردية والإنجليزية التي تتم بدون إنترنت على هاتفك.';

  @override
  String get offlinePlanUnknown =>
      'تعذّر التحقق من خطتك. حاول مجددًا عند الاتصال بالإنترنت.';

  @override
  String get featOffline => 'التفريغ بدون إنترنت على هاتفك';

  @override
  String get offlineReady =>
      'جاهز. تُفرَّغ التسجيلات بالأردية والإنجليزية على هذا الهاتف عند عدم وجود إنترنت. الملخصات ومحادثة الذكاء الاصطناعي واللغات الأخرى، ومنها العربية، ما زالت تحتاج إلى الإنترنت.';

  @override
  String offlineDownloading(String done, String size) {
    return 'جارٍ التنزيل: $done من $size';
  }

  @override
  String get offlineChecking => 'جارٍ التحقق من التنزيل…';

  @override
  String offlinePaused(String done, String size) {
    return 'توقف التنزيل عند $done من $size';
  }

  @override
  String get offlineContinue => 'متابعة';

  @override
  String get offlineTooSmall =>
      'ذاكرة هذا الهاتف لا تكفي. يلزم حوالي 4 غيغابايت.';

  @override
  String offlineNoSpace(String size) {
    return 'لا توجد مساحة كافية. وفّر حوالي $size ثم حاول مرة أخرى.';
  }

  @override
  String get offlineMobileTitle => 'استخدام بيانات الهاتف؟';

  @override
  String offlineMobileBody(String size) {
    return 'أنت غير متصل بشبكة Wi-Fi. حجم التنزيل $size.';
  }

  @override
  String get offlineDownload => 'تنزيل';

  @override
  String get offlineDelete => 'حذف التنزيل';

  @override
  String offlineDeleteBody(String size) {
    return 'يوفّر $size. يمكنك تنزيله مرة أخرى في أي وقت.';
  }

  @override
  String offlineLastRun(String sound, String took) {
    return 'آخر مرة: استغرق تسجيل مدته $sound زمنًا قدره $took';
  }

  @override
  String get bgDownloadingOffline => 'جارٍ تنزيل الوضع بدون إنترنت';

  @override
  String get voiceMessage => 'رسالة صوتية';

  @override
  String get voiceListening => 'جارٍ الاستماع…';

  @override
  String get voiceTranscribing => 'جارٍ فهم رسالتك…';

  @override
  String get voiceAnswering => 'جارٍ الرد…';

  @override
  String get voiceNothingHeard =>
      'لم نسمعك جيدًا. حاول مرة أخرى واقترب قليلًا من الهاتف.';

  @override
  String get voiceMicNeeded => 'يحتاج Convora إلى الميكروفون للرسائل الصوتية.';

  @override
  String get voiceMicOff =>
      'الوصول إلى الميكروفون محظور على Convora. فعّله من الإعدادات لإرسال رسائل صوتية.';
}
