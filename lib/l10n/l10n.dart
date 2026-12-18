import 'dart:ui';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/generated/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:convora/l10n/generated/app_localizations.dart';

extension L10nContext on BuildContext {
  /// The app's strings in the current language.
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// The locale the user picked, or null to follow the phone.
final appLocaleProvider = Provider<Locale?>((ref) {
  final code = ref.watch(settingsProvider.select((s) => s.appLanguage)).code;
  return code == null ? null : Locale(code);
});

/// The language the phone asks for, when it is one the app has.
final deviceLocaleProvider = Provider<Locale>((ref) {
  for (final locale in PlatformDispatcher.instance.locales) {
    for (final supported in AppLocalizations.supportedLocales) {
      if (supported.languageCode == locale.languageCode) return supported;
    }
  }
  return const Locale('en');
});

/// Strings for code that runs outside a widget, such as error messages
/// saved on a recording.
final l10nProvider = Provider<AppLocalizations>(
  (ref) => lookupAppLocalizations(
    ref.watch(appLocaleProvider) ?? ref.watch(deviceLocaleProvider),
  ),
);

extension AudioQualityText on AudioQuality {
  String label(AppLocalizations l) => switch (this) {
    AudioQuality.standard => l.qualityStandard,
    AudioQuality.high => l.qualityHigh,
  };

  String detail(AppLocalizations l) => switch (this) {
    AudioQuality.standard => l.qualityStandardDetail,
    AudioQuality.high => l.qualityHighDetail,
  };
}

extension UseCaseText on UseCase {
  String label(AppLocalizations l) => switch (this) {
    UseCase.meetings => l.useMeetings,
    UseCase.lectures => l.useLectures,
    UseCase.interviews => l.useInterviews,
    UseCase.voiceNotes => l.useVoiceNotes,
    UseCase.podcasts => l.usePodcasts,
    UseCase.salesCalls => l.useSalesCalls,
  };

  String detail(AppLocalizations l) => switch (this) {
    UseCase.meetings => l.useMeetingsDetail,
    UseCase.lectures => l.useLecturesDetail,
    UseCase.interviews => l.useInterviewsDetail,
    UseCase.voiceNotes => l.useVoiceNotesDetail,
    UseCase.podcasts => l.usePodcastsDetail,
    UseCase.salesCalls => l.useSalesCallsDetail,
  };
}

extension SummaryStyleText on SummaryStyle {
  String label(AppLocalizations l) => switch (this) {
    SummaryStyle.balanced => l.styleBalanced,
    SummaryStyle.brief => l.styleBrief,
    SummaryStyle.detailed => l.styleDetailed,
    SummaryStyle.actionFocused => l.styleActionFocused,
  };

  String detail(AppLocalizations l) => switch (this) {
    SummaryStyle.balanced => l.styleBalancedDetail,
    SummaryStyle.brief => l.styleBriefDetail,
    SummaryStyle.detailed => l.styleDetailedDetail,
    SummaryStyle.actionFocused => l.styleActionFocusedDetail,
  };
}

extension AppLanguageText on AppLanguage {
  /// "Phone's language" for [AppLanguage.system], else the native name.
  String label(AppLocalizations l) =>
      this == AppLanguage.system ? l.phoneLanguage : nativeName;
}

extension SpokenLanguageText on SpokenLanguage {
  String label(AppLocalizations l) =>
      this == SpokenLanguage.auto ? l.detectAutomatically : nativeName;
}

extension TranscriptScriptText on TranscriptScript {
  String label(AppLocalizations l) => switch (this) {
    TranscriptScript.asSpoken => l.scriptAsSpoken,
    TranscriptScript.romanUrdu => l.scriptRomanUrdu,
    TranscriptScript.urdu => l.scriptUrdu,
    TranscriptScript.english => l.scriptEnglish,
  };

  String detail(AppLocalizations l) => switch (this) {
    TranscriptScript.asSpoken => l.scriptAsSpokenDetail,
    TranscriptScript.romanUrdu => l.scriptRomanUrduDetail,
    TranscriptScript.urdu => l.scriptUrduDetail,
    TranscriptScript.english => l.scriptEnglishDetail,
  };
}

extension AiFailureText on AiFailure {
  /// The failure in the user's language. Server messages have no
  /// translation, so outside English they fall back by error code.
  String localized(AppLocalizations l) => switch (this) {
    AiNotConfigured() => l.errAiNotConfigured,
    AiTooLong() => l.errTooLong,
    AiNetworkFailure() => l.errNetwork,
    AiPlanLimit(:final limit) => l.limitUpgrade(limit.localized(l)),
    AiServerFailure(:final code, :final message) => switch (code) {
      _ when l.localeName == 'en' => message,
      'signed_out' => l.errSignedOut,
      'too_large' => l.errTooMuch,
      'refused' => l.errRefused,
      'stt_failed' => l.errTranscribeFailed,
      'rate_limited' => l.errLimit,
      _ => l.errAiFailed,
    },
  };
}

extension PlanLimitText on PlanLimitKind {
  /// What ran out, in the user's language.
  String localized(AppLocalizations l) => switch (this) {
    PlanLimitKind.transcriptions => l.limitTranscriptions,
    PlanLimitKind.minutes => l.limitMinutes,
    PlanLimitKind.length => l.limitLength,
    PlanLimitKind.messages => l.limitMessages,
    PlanLimitKind.files => l.limitFiles,
    PlanLimitKind.backup => l.limitBackup,
    PlanLimitKind.summaries => l.limitSummaries,
    PlanLimitKind.rewrites => l.limitRewrites,
  };
}

extension PlanName on Plan {
  String localized(AppLocalizations l) => switch (this) {
    Plan.free => l.planFree,
    Plan.pro => l.planPro,
    Plan.ultra => l.planUltra,
  };
}

extension AuthFailureText on AuthFailure {
  String localized(AppLocalizations l) => switch (this) {
    AuthWrongCredentials() => l.authWrongCredentials,
    AuthEmailInUse() => l.authEmailInUse,
    AuthWeakPassword() => l.authWeakPassword,
    AuthInvalidEmail() => l.authInvalidEmail,
    AuthTooManyAttempts() => l.authTooManyAttempts,
    AuthNetworkFailure() => l.authNetwork,
    AuthCancelled() => l.authCancelled,
    AuthUseOtherMethod() => l.authUseOtherMethod,
    AuthGoogleUnavailable() => l.authGoogleUnavailable,
    AuthNotConfigured() => l.authNotConfigured,
    AuthUnknownFailure(:final code) => l.authUnknown(
      code.isEmpty ? '' : ' ($code)',
    ),
  };
}

/// A recording's saved AI error in the current language. Errors saved by
/// older versions were English text; the ones the app wrote itself are
/// translated, anything else is shown as saved.
String aiErrorText(AppLocalizations l, String? saved) => switch (saved) {
  null => l.somethingWentWrong,
  'Interrupted.' => l.errInterrupted,
  'No speech was found in this recording.' => l.errNoSpeech,
  'Something went wrong. Try again.' => l.errSomethingTryAgain,
  _ => saved,
};
