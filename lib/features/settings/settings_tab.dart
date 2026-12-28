import 'dart:async';

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/core/config.dart';
import 'package:convora/core/crash_reports.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/theme_reveal.dart';
import 'package:convora/core/widgets/toast.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/background/background_work.dart';
import 'package:convora/features/billing/billing_service.dart';
import 'package:convora/features/billing/plan_summary.dart';
import 'package:convora/features/billing/plans.dart';
import 'package:convora/features/legal/legal_links.dart';
import 'package:convora/features/library/cloud_sync.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/lock/app_lock.dart';
import 'package:convora/features/offline/offline_mode.dart';
import 'package:convora/features/offline/offline_mode_section.dart';
import 'package:convora/features/recording/phone_audio.dart';
import 'package:convora/features/recording/record_source_sheet.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/manual_todos.dart';
import 'package:convora/features/reminders/reminder_check.dart';
import 'package:convora/features/reminders/reminders.dart';
import 'package:convora/features/reminders/todo_widgets.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/features/updates/updates.dart';
import 'package:convora/features/usage/usage_data.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

/// Current microphone access, re-read whenever Settings is opened.
final FutureProvider<MicPermission?> micStatusProvider =
    FutureProvider.autoDispose<MicPermission?>(
      (ref) => ref.read(recorderServiceProvider).checkPermission(),
    );

/// Scrolls the Settings list. The avatar on the Record tab uses it to
/// bring the plan and profile, at the top, back into view.
final settingsScrollProvider = Provider<ScrollController>((ref) {
  final controller = ScrollController();
  ref.onDispose(controller.dispose);
  return controller;
});

/// Profile, AI, recording, microphone, storage and about.
class SettingsTab extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends ConsumerState<SettingsTab>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from system settings: show the new mic status.
    if (state == AppLifecycleState.resumed) {
      ref
        ..invalidate(micStatusProvider)
        ..invalidate(backgroundAllowedProvider);
    }
  }

  /// Asks for what's missing; when all is allowed, opens the app's system
  /// page for phones with their own battery savers.
  Future<void> _allowBackground() async {
    final permissions = ref.read(backgroundPermissionsProvider);
    if (await permissions.isAllowed()) {
      await permissions.openAppSettings();
    } else {
      await permissions.request();
    }
    if (mounted) ref.invalidate(backgroundAllowedProvider);
  }

  Future<void> _editName() async {
    final current = ref.read(settingsProvider).userName;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(initial: current),
    );
    if (name != null && mounted) {
      ref.read(settingsProvider.notifier).setUserName(name);
    }
  }

  Future<void> _deleteAll(int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.deleteAllTitle),
        content: Text(context.l10n.deleteAllBody(count)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: AppTokens.of(context).recordDot,
            ),
            child: Text(context.l10n.deleteAll),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    unawaited(ref.read(playbackServiceProvider).stop());
    ref.read(recordingsProvider.notifier).removeAll();
    unawaited(Toaster.of(context).show(context.l10n.allDeleted));
  }

  /// A dialog of radio choices; null when dismissed.
  Future<T?> _pick<T>({
    required String title,
    required List<T> values,
    required T current,
    required String Function(T) label,
    String Function(T)? detail,
  }) => showDialog<T>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title),
      children: [
        RadioGroup<T>(
          groupValue: current,
          onChanged: (v) => Navigator.of(context).pop(v),
          child: Column(
            children: [
              for (final v in values)
                RadioListTile<T>(
                  value: v,
                  title: Text(label(v)),
                  subtitle: detail == null ? null : Text(detail(v)),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _pickStyle(SummaryStyle current) async {
    final l = context.l10n;
    final picked = await _pick(
      title: l.summaryStyle,
      values: SummaryStyle.values,
      current: current,
      label: (s) => s.label(l),
      detail: (s) => s.detail(l),
    );
    if (picked != null && mounted) {
      ref.read(settingsProvider.notifier).setSummaryStyle(picked);
    }
  }

  Future<void> _pickAppLanguage(AppLanguage current) async {
    final l = context.l10n;
    final picked = await _pick(
      title: l.appLanguage,
      values: AppLanguage.values,
      current: current,
      label: (a) => a.label(l),
    );
    if (picked != null && mounted) {
      ref.read(settingsProvider.notifier).setAppLanguage(picked);
    }
  }

  Future<void> _pickSpokenLanguage(SpokenLanguage current) async {
    final l = context.l10n;
    final picked = await _pick(
      title: l.spokenLanguage,
      values: SpokenLanguage.values,
      current: current,
      label: (s) => s.label(l),
    );
    if (picked != null && mounted) {
      ref.read(settingsProvider.notifier).setSpokenLanguage(picked);
    }
  }

  Future<void> _pickTranscriptScript(TranscriptScript current) async {
    final l = context.l10n;
    final picked = await _pick(
      title: l.transcriptScript,
      values: TranscriptScript.values,
      current: current,
      label: (s) => s.label(l),
      detail: (s) => s.detail(l),
    );
    if (picked != null && mounted) {
      ref.read(settingsProvider.notifier).setTranscriptScript(picked);
    }
  }

  /// Opens the recorder's "Record from" sheet; the choice is used from
  /// the next recording on.
  Future<void> _pickRecordSource(AppSettings settings) async {
    final choice = await showRecordSourceSheet(
      context,
      source: settings.recordSource,
      reduceNoise: settings.reduceRoomNoise,
      inSettings: true,
    );
    if (choice == null || !mounted) return;
    ref.read(settingsProvider.notifier)
      ..markRecordSourceChosen()
      ..setReduceRoomNoise(enabled: choice.reduceNoise)
      ..setRecordSource(choice.source);
  }

  /// Turns the app lock on only once the phone's lock has let the user
  /// in; off needs nothing, as the app is already open.
  Future<void> _setAppLock({required bool enabled}) async {
    final controller = ref.read(settingsProvider.notifier);
    if (!enabled) {
      controller.setAppLock(enabled: false);
      return;
    }
    final auth = ref.read(deviceAuthProvider);
    final toast = Toaster.of(context);
    final l = context.l10n;
    if (!await auth.isAvailable()) {
      unawaited(toast.show(l.needScreenLock, kind: ToastKind.error));
      return;
    }
    final result = await auth.authenticate(l.confirmLockReason);
    if (!mounted) return;
    switch (result) {
      case AuthResult.success:
        controller.setAppLock(enabled: true);
      case AuthResult.unavailable:
        unawaited(toast.show(l.needScreenLock, kind: ToastKind.error));
      case AuthResult.failed:
        break;
    }
  }

  Future<void> _setMorningSummary({required bool enabled}) async {
    ref.read(settingsProvider.notifier).setMorningSummary(enabled: enabled);
    // Make sure it can show, the same way a to-do's reminder does.
    if (enabled) await ensureReminderWillArrive(context, ref);
  }

  Future<void> _pickMorningTime(int current) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked != null && mounted) {
      ref
          .read(settingsProvider.notifier)
          .setMorningSummaryMinutes(picked.hour * 60 + picked.minute);
    }
  }

  Future<void> _pickReminderLead(int current) async {
    final l = context.l10n;
    final picked = await _pick(
      title: l.reminderLead,
      values: AppSettings.reminderLeadChoices,
      current: current,
      label: (m) => leadLabel(l, m),
    );
    if (picked != null && mounted) {
      ref.read(settingsProvider.notifier).setReminderLead(picked);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.signOutTitle),
        content: Text(context.l10n.signOutBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.signOut),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final auth = ref.read(authServiceProvider);
    unawaited(ref.read(playbackServiceProvider).stop());
    try {
      await auth.signOut();
    } on AuthFailure catch (e) {
      if (mounted) {
        unawaited(
          Toaster.of(context)
              .show(e.localized(context.l10n), kind: ToastKind.error),
        );
      }
    }
  }

  Future<void> _deleteAccount() async {
    final auth = ref.read(authServiceProvider);
    final playback = ref.read(playbackServiceProvider);
    final recordings = ref.read(recordingsProvider.notifier);
    final settings = ref.read(settingsProvider.notifier);
    final todos = ref.read(manualTodosProvider.notifier);
    final cloud = ref.read(cloudSyncProvider);
    final needsPassword = ref.read(authProvider)?.hasPassword ?? true;
    final paid = ref.read(knownPlanProvider)?.plan.isAtLeast(Plan.pro) ?? false;
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteAccountDialog(
        needsPassword: needsPassword,
        subscribed: paid,
        onManageSubscription: () =>
            unawaited(openLegalPage(context, ref, manageSubscriptionsUrl)),
        onDelete: (password) async {
          // The server's copy goes first: if that fails, the account stays,
          // so nothing is left behind without an owner.
          await auth.deleteAccount(
            password,
            beforeDelete: cloud?.deleteAccount,
          );
          unawaited(playback.stop());
          recordings.forgetAccount();
          todos.removeAll();
          settings.reset();
        },
      ),
    );
    if (deleted == true && mounted) {
      unawaited(Toaster.of(context).show(context.l10n.accountDeleted));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final settings = ref.watch(settingsProvider);
    final crashReporter = ref.watch(crashReporterProvider);
    final usageData = ref.watch(usageDataProvider);
    final user = ref.watch(authProvider);
    final controller = ref.read(settingsProvider.notifier);
    final count = ref.watch(recordingsProvider.select((r) => r.length));
    final usage = ref.watch(storageUsageProvider);
    final backup = ref.watch(syncStatusProvider);
    final backupLevel = ref.watch(
      knownPlanProvider.select((p) => p?.limits.backup),
    );
    final mic = ref.watch(micStatusProvider);
    final offline = ref.watch(offlineModeProvider.select((o) => o.supported));
    final l = context.l10n;

    return SafeArea(
      bottom: false,
      child: ListView(
        controller: ref.watch(settingsScrollProvider),
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.xl,
          Space.lg,
          120 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Semantics(
            header: true,
            child: Text(l.tabSettings, style: text.headlineMedium),
          ),
          const SizedBox(height: Space.lg),

          if (user != null && AppConfig.hasBackend) ...[
            _SectionTitle(l.planSection),
            const _Card(children: [PlanSummary()]),
          ],

          _SectionTitle(l.profile),
          _Card(
            children: [
              if (user != null) ...[
                ListTile(
                  leading: const Icon(Icons.mail_outline_rounded),
                  title: Text(l.signedInAs),
                  subtitle: Text(user.email),
                ),
                const _Divider(),
              ],
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: Text(l.yourName),
                subtitle: Text(
                  settings.userName.isEmpty ? l.notSet : settings.userName,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(_editName()),
              ),
              if (user != null) ...[
                const _Divider(),
                ListTile(
                  leading: const Icon(Icons.logout_rounded),
                  title: Text(l.signOut),
                  onTap: () => unawaited(_signOut()),
                ),
                const _Divider(),
                ListTile(
                  leading: Icon(
                    Icons.person_remove_outlined,
                    color: tokens.recordDot,
                  ),
                  title: Text(
                    l.deleteAccount,
                    style: TextStyle(color: tokens.recordDot),
                  ),
                  subtitle: Text(l.deleteAccountSubtitle),
                  onTap: () => unawaited(_deleteAccount()),
                ),
              ],
            ],
          ),

          _SectionTitle(l.tabAi),
          _Card(
            children: [
              SwitchListTile.adaptive(
                secondary: const Icon(Icons.auto_awesome),
                title: Text(l.autoProcess),
                subtitle: Text(l.autoProcessBody),
                value: settings.autoProcess,
                activeThumbColor: tokens.brand,
                onChanged: (v) => controller.setAutoProcess(enabled: v),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.tune_rounded),
                title: Text(l.summaryStyle),
                subtitle: Text(settings.summaryStyle.label(l)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(_pickStyle(settings.summaryStyle)),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.shield_outlined),
                title: Text(l.privacyTitle),
                subtitle: Text(l.privacyBody),
                isThreeLine: true,
              ),
            ],
          ),

          if (offline) ...[
            _SectionTitle(l.sectionOffline),
            const _Card(children: [OfflineModeRows(divider: _Divider())]),
          ],

          _SectionTitle(l.sectionReminders),
          _Card(
            children: [
              SwitchListTile.adaptive(
                secondary: const Icon(Icons.notifications_active_outlined),
                title: Text(l.autoReminders),
                subtitle: Text(l.autoRemindersDetail),
                value: settings.autoReminders,
                activeThumbColor: tokens.brand,
                onChanged: (v) => controller.setAutoReminders(enabled: v),
              ),
              const _Divider(),
              ListTile(
                enabled: settings.autoReminders,
                leading: const Icon(Icons.schedule_rounded),
                title: Text(l.reminderLead),
                subtitle: Text(leadLabel(l, settings.reminderLeadMinutes)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () =>
                    unawaited(_pickReminderLead(settings.reminderLeadMinutes)),
              ),
              const _ExactRemindersTile(),
              const _Divider(),
              SwitchListTile.adaptive(
                secondary: const Icon(Icons.wb_sunny_outlined),
                title: Text(l.morningSummary),
                subtitle: Text(
                  l.morningSummaryDetail(
                    formatDate(
                      l,
                      DateFormat.jm,
                      DateTime(2000, 1, 1, 0, settings.morningSummaryMinutes),
                    ),
                  ),
                ),
                value: settings.morningSummary,
                activeThumbColor: tokens.brand,
                onChanged: (v) => unawaited(_setMorningSummary(enabled: v)),
              ),
              if (settings.morningSummary)
                ListTile(
                  leading: const Icon(Icons.alarm_outlined),
                  title: Text(l.morningSummaryTime),
                  subtitle: Text(
                    formatDate(
                      l,
                      DateFormat.jm,
                      DateTime(2000, 1, 1, 0, settings.morningSummaryMinutes),
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => unawaited(
                    _pickMorningTime(settings.morningSummaryMinutes),
                  ),
                ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: Text(l.checkReminders),
                subtitle: Text(l.checkRemindersHint),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(showReminderCheck(context)),
              ),
            ],
          ),

          if (!kIsWeb) ...[
            _SectionTitle(l.sectionSecurity),
            _Card(
              children: [
                SwitchListTile.adaptive(
                  secondary: const Icon(Icons.lock_outline_rounded),
                  title: Text(l.appLock),
                  subtitle: Text(l.appLockDetail),
                  value: settings.appLock,
                  activeThumbColor: tokens.brand,
                  onChanged: (v) => unawaited(_setAppLock(enabled: v)),
                ),
                if (crashReporter.isSupported) ...[
                  const _Divider(),
                  SwitchListTile.adaptive(
                    secondary: const Icon(Icons.bug_report_outlined),
                    title: Text(l.crashReports),
                    subtitle: Text(l.crashReportsBody),
                    value: settings.crashReports,
                    activeThumbColor: tokens.brand,
                    onChanged: (v) {
                      controller.setCrashReports(enabled: v);
                      unawaited(crashReporter.setEnabled(enabled: v));
                    },
                  ),
                ],
                if (usageData.isSupported) ...[
                  const _Divider(),
                  SwitchListTile.adaptive(
                    secondary: const Icon(Icons.insights_rounded),
                    title: Text(l.shareUsage),
                    subtitle: Text(l.shareUsageBody),
                    value: settings.shareUsage ?? false,
                    activeThumbColor: tokens.brand,
                    onChanged: (v) {
                      controller.setShareUsage(enabled: v);
                      unawaited(usageData.setEnabled(enabled: v));
                    },
                  ),
                ],
              ],
            ),
          ],

          _SectionTitle(l.sectionLanguage),
          _Card(
            children: [
              ListTile(
                leading: const Icon(Icons.translate_rounded),
                title: Text(l.appLanguage),
                subtitle: Text(settings.appLanguage.label(l)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(_pickAppLanguage(settings.appLanguage)),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.record_voice_over_outlined),
                title: Text(l.spokenLanguage),
                subtitle: Text(
                  '${settings.spokenLanguage.label(l)}\n'
                  '${l.spokenLanguageBody}',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () =>
                    unawaited(_pickSpokenLanguage(settings.spokenLanguage)),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.translate_rounded),
                title: Text(l.transcriptScript),
                subtitle: Text(
                  '${settings.transcriptScript.label(l)}\n'
                  '${l.transcriptScriptDetail}',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () =>
                    unawaited(_pickTranscriptScript(settings.transcriptScript)),
              ),
            ],
          ),

          _SectionTitle(l.sectionAppearance),
          const _Card(children: [_DarkModeTile()]),

          _SectionTitle(l.sectionRecording),
          _Card(
            children: [
              Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.audioQuality, style: text.titleSmall),
                    const SizedBox(height: Space.sm),
                    SegmentedButton<AudioQuality>(
                      showSelectedIcon: false,
                      segments: [
                        for (final q in AudioQuality.values)
                          ButtonSegment(value: q, label: Text(q.label(l))),
                      ],
                      selected: {settings.audioQuality},
                      onSelectionChanged: (s) =>
                          controller.setAudioQuality(s.first),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      settings.audioQuality.detail(l),
                      style: text.bodySmall?.copyWith(color: tokens.inkMuted),
                    ),
                  ],
                ),
              ),
              if (ref.watch(phoneAudioSupportedProvider).value ?? false) ...[
                const _Divider(),
                ListTile(
                  leading: const Icon(Icons.phone_android_rounded),
                  title: Text(l.recordFrom),
                  subtitle: Text(
                    settings.recordSource == RecordSource.phoneAndMic &&
                            settings.reduceRoomNoise
                        ? '${recordSourceLabel(l, settings.recordSource)} · '
                              '${l.reduceRoomNoise}'
                        : recordSourceLabel(l, settings.recordSource),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => unawaited(_pickRecordSource(settings)),
                ),
              ],
              const _Divider(),
              _MicTile(status: mic),
              if (ref.read(backgroundPermissionsProvider).isNeeded) ...[
                const _Divider(),
                ListTile(
                  leading: const Icon(Icons.lock_clock_outlined),
                  title: Text(l.bgSetting),
                  subtitle: Text(switch (ref.watch(backgroundAllowedProvider)) {
                    AsyncData(value: true) => l.bgSettingOn,
                    AsyncData(value: false) => l.bgSettingOff,
                    _ => '',
                  }),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => unawaited(_allowBackground()),
                ),
              ],
            ],
          ),

          _SectionTitle(l.sectionStorage),
          _Card(
            children: [
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(l.recordingCount(count)),
                subtitle: Text(switch (usage) {
                  AsyncData(:final value) => l.audioSize(formatBytes(value)),
                  AsyncError() => l.sizeError,
                  _ => l.measuring,
                }),
              ),
              const _Divider(),
              ListTile(
                leading: Icon(switch (backup) {
                  SyncStatus.failed ||
                  SyncStatus.notInPlan => Icons.cloud_off_rounded,
                  SyncStatus.syncing => Icons.cloud_upload_outlined,
                  _ => Icons.cloud_done_outlined,
                }),
                title: Text(l.cloudBackup),
                subtitle: Text(switch (backup) {
                  SyncStatus.off => l.backupOff,
                  SyncStatus.syncing => l.backupSyncing,
                  SyncStatus.synced when backupLevel == BackupLevel.text =>
                    l.backupTextOnly,
                  SyncStatus.synced => l.backupSynced,
                  SyncStatus.failed => l.backupFailed,
                  SyncStatus.notInPlan => l.limitBackup,
                }),
                trailing: backup == SyncStatus.notInPlan
                    ? const Icon(Icons.chevron_right_rounded)
                    : null,
                onTap: switch (backup) {
                  SyncStatus.failed => () => unawaited(
                    ref.read(recordingsProvider.notifier).syncNow(pull: true),
                  ),
                  SyncStatus.notInPlan => () => unawaited(
                    context.push('/plans'),
                  ),
                  _ => null,
                },
              ),
              const _Divider(),
              ListTile(
                enabled: count > 0,
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: count > 0 ? tokens.recordDot : null,
                ),
                title: Text(
                  l.deleteAllRecordings,
                  style: TextStyle(color: count > 0 ? tokens.recordDot : null),
                ),
                onTap: () => unawaited(_deleteAll(count)),
              ),
            ],
          ),

          _SectionTitle(l.sectionAbout),
          _Card(
            children: [
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('Convora'),
                subtitle: Text(
                  AppConfig.buildNumber > 0
                      ? l.versionBuild(
                          AppConfig.appVersion,
                          AppConfig.buildNumber,
                        )
                      : l.version(AppConfig.appVersion),
                ),
              ),
              if (ref.watch(selfUpdateProvider)) ...[
                const _Divider(),
                const _UpdateTile(),
              ],
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(l.privacyPolicy),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(context.push('/legal/privacy')),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(l.termsOfUse),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(context.push('/legal/terms')),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.person_remove_outlined),
                title: Text(l.deleteAccountHelp),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(context.push('/legal/delete-account')),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.code_rounded),
                title: Text(l.licenses),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Convora',
                  applicationVersion: AppConfig.appVersion,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Check for updates", with what the updater is doing.
class _UpdateTile extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final state = ref.watch(updateControllerProvider);
    final subtitle = switch (state) {
      UpdateIdle() => null,
      UpdateChecking() => l.updateChecking,
      UpdateUpToDate() => l.updateUpToDate,
      UpdateCheckFailed() => l.updateCheckFailed,
      UpdateAvailable(:final release) => l.updateAvailableShort(
        release.version,
      ),
      UpdateDownloading(:final progress) => l.updateDownloading(
        (progress * 100).round(),
      ),
    };
    final busy = state is UpdateChecking || state is UpdateDownloading;
    return ListTile(
      leading: const Icon(Icons.system_update_rounded),
      title: Text(l.checkForUpdates),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: switch (state) {
        UpdateAvailable() => FilledButton(
          onPressed: () => unawaited(startUpdate(context, ref)),
          child: Text(l.updateNow),
        ),
        UpdateDownloading(:final progress) => SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(value: progress, strokeWidth: 2.5),
        ),
        _ => null,
      },
      onTap: busy
          ? null
          // A newer build brings up the update screen by itself.
          : () =>
                unawaited(ref.read(updateControllerProvider.notifier).check()),
    );
  }
}

/// "1.2 MB"-style size.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  return '${(mb / 1024).toStringAsFixed(2)} GB';
}

class _MicTile extends ConsumerWidget {
  const new({required this.status});

  final AsyncValue<MicPermission?> status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(context);
    final value = status.value;
    final l = context.l10n;
    final (String label, IconData icon, bool ok) = switch (value) {
      MicPermission.granted => (
        l.micAllowedShort,
        Icons.mic_none_rounded,
        true,
      ),
      MicPermission.denied => (l.micNotYet, Icons.mic_off_outlined, false),
      MicPermission.permanentlyDenied => (
        l.micBlockedShort,
        Icons.mic_off_outlined,
        false,
      ),
      null when status.isLoading => (l.checking, Icons.mic_none_rounded, true),
      null => (l.micBrowser, Icons.mic_none_rounded, true),
    };
    return ListTile(
      leading: Icon(icon, color: ok ? null : tokens.recordDot),
      title: Text(l.microphone),
      subtitle: Text(label),
      trailing: value == null || value == MicPermission.granted
          ? null
          : TextButton(
              onPressed: () =>
                  unawaited(ref.read(recorderServiceProvider).openSettings()),
              child: Text(l.openSettings),
            ),
    );
  }
}

/// The Dark mode switch. Flipping it plays the circular reveal from where
/// the user touched.
/// Shown only while Android may hold reminders back: a tap opens the
/// "Alarms & reminders" setting. Checks again when the app comes back.
class _ExactRemindersTile extends ConsumerStatefulWidget {
  const new();

  @override
  ConsumerState<_ExactRemindersTile> createState() =>
      _ExactRemindersTileState();
}

class _ExactRemindersTileState extends ConsumerState<_ExactRemindersTile> {
  bool _exact = true;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_check()));
    unawaited(_check());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final exact = await ref.read(reminderSchedulerProvider).canBeExact();
    if (mounted && exact != _exact) setState(() => _exact = exact);
  }

  @override
  Widget build(BuildContext context) {
    if (_exact) return const SizedBox.shrink();
    final l = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _Divider(),
        ListTile(
          leading: const Icon(Icons.alarm_rounded),
          title: Text(l.remindersOnTime),
          subtitle: Text(l.remindersOnTimeOff),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () =>
              unawaited(ref.read(reminderSchedulerProvider).askForExact()),
        ),
      ],
    );
  }
}

class _DarkModeTile extends ConsumerStatefulWidget {
  const new();

  @override
  ConsumerState<_DarkModeTile> createState() => _DarkModeTileState();
}

class _DarkModeTileState extends ConsumerState<_DarkModeTile> {
  Offset? _touch;

  Offset _center() {
    if (_touch case final touch?) return touch;
    final box = context.findRenderObject() as RenderBox?;
    return box == null || !box.hasSize
        ? Offset.zero
        : box.localToGlobal(
            // The switch sits at the end of the row.
            Directionality.of(context) == TextDirection.rtl
                ? box.size.centerLeft(Offset.zero)
                : box.size.centerRight(Offset.zero),
          );
  }

  void _toggle({required bool enabled}) {
    final controller = ref.read(settingsProvider.notifier);
    unawaited(
      ThemeReveal.of(context).reveal(
        center: _center(),
        change: () => controller.setDarkMode(enabled: enabled),
      ),
    );
    _touch = null;
  }

  @override
  Widget build(BuildContext context) {
    final dark = ref.watch(settingsProvider.select((s) => s.darkMode));
    return Listener(
      onPointerDown: (e) => _touch = e.position,
      child: SwitchListTile.adaptive(
        secondary: Icon(
          dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
        ),
        title: Text(context.l10n.darkMode),
        subtitle: Text(dark ? context.l10n.on : context.l10n.off),
        value: dark,
        onChanged: (v) => _toggle(enabled: v),
      ),
    );
  }
}

/// "30 minutes before" or "1 hour before".
String leadLabel(AppLocalizations l, int minutes) =>
    minutes == 60 ? l.leadHour : l.leadMinutes(minutes);

class _SectionTitle extends StatelessWidget {
  const new(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.xs,
        Space.lg,
        0,
        Space.sm,
      ),
      child: Semantics(
        header: true,
        child: Text(
          title,
          // Ink, not muted: the lower sections sit on the dark gradient.
          style: text.labelLarge?.copyWith(color: AppTokens.of(context).ink),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const new({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      tint: AppTokens.of(context).surfaceCard.withValues(alpha: 0.85),
      radius: Radii.md,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  const new({required this.initial});

  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.yourName),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.name],
        maxLength: 40,
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(hintText: context.l10n.nameHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        TextButton(onPressed: _save, child: Text(context.l10n.save)),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    indent: Space.lg,
    endIndent: Space.lg,
    color: AppTokens.of(context).ink.withValues(alpha: 0.08),
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  const new({
    required this.needsPassword,
    required this.subscribed,
    required this.onManageSubscription,
    required this.onDelete,
  });

  /// False for Google accounts, which confirm by picking the account again.
  final bool needsPassword;

  /// Whether the user is on a paid plan, which deleting doesn't cancel.
  final bool subscribed;

  final VoidCallback onManageSubscription;

  /// Throws [AuthFailure] or [CloudSyncFailure] when deleting fails.
  final Future<void> Function(String? password) onDelete;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (widget.needsPassword && _password.text.isEmpty) {
      setState(() => _error = context.l10n.enterPassword);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await widget.onDelete(widget.needsPassword ? _password.text : null);
      // Signing out may already have taken the user to the welcome screen.
      if (mounted) navigator.pop(true);
    } on AuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e is AuthCancelled ? null : e.localized(context.l10n);
        });
      }
    } on CloudSyncFailure catch (e) {
      debugPrint('Deleting the account data failed: ${e.reason}');
      if (mounted) {
        setState(() {
          _busy = false;
          _error = context.l10n.deleteDataFailed;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final red = AppTokens.of(context).recordDot;
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.deleteAccountTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.deleteAccountWarning +
                (widget.needsPassword
                    ? ' ${l.confirmWithPassword}'
                    : ' ${l.confirmWithGoogle}'),
          ),
          if (widget.subscribed) ...[
            const SizedBox(height: Space.md),
            Text(
              l.deleteKeepsSubscription,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: widget.onManageSubscription,
                child: Text(l.manageSubscription),
              ),
            ),
          ],
          if (!widget.needsPassword && _error != null) ...[
            const SizedBox(height: Space.md),
            Text(_error!, style: TextStyle(color: red)),
          ],
          if (widget.needsPassword) ...[
            const SizedBox(height: Space.md),
            TextField(
              controller: _password,
              enabled: !_busy,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: l.password,
                errorText: _error,
              ),
              onSubmitted: (_) => unawaited(_delete()),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l.cancel),
        ),
        TextButton(
          onPressed: _busy ? null : () => unawaited(_delete()),
          style: TextButton.styleFrom(foregroundColor: red),
          child: Text(_busy ? l.deleting : l.deleteAccount),
        ),
      ],
    );
  }
}
