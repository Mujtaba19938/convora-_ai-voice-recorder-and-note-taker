import 'dart:async';

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/core/config.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/core/widgets/theme_reveal.dart';
import 'package:convora/features/auth/auth_service.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Current microphone access, re-read whenever Settings is opened.
final FutureProvider<MicPermission?> micStatusProvider =
    FutureProvider.autoDispose<MicPermission?>(
      (ref) => ref.read(recorderServiceProvider).checkPermission(),
    );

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
    if (state == AppLifecycleState.resumed) ref.invalidate(micStatusProvider);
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
        title: const Text('Delete all recordings?'),
        content: Text(
          'This permanently deletes $count '
          '${count == 1 ? 'recording' : 'recordings'}, with their audio, '
          'transcripts and summaries.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: AppTokens.of(context).recordDot,
            ),
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    unawaited(ref.read(playbackServiceProvider).stop());
    ref.read(recordingsProvider.notifier).removeAll();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('All recordings deleted')));
  }

  Future<void> _pickStyle(SummaryStyle current) async {
    final picked = await showDialog<SummaryStyle>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Summary style'),
        children: [
          RadioGroup<SummaryStyle>(
            groupValue: current,
            onChanged: (s) => Navigator.of(context).pop(s),
            child: Column(
              children: [
                for (final s in SummaryStyle.values)
                  RadioListTile<SummaryStyle>(
                    value: s,
                    title: Text(s.label),
                    subtitle: Text(s.detail),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    if (picked != null && mounted) {
      ref.read(settingsProvider.notifier).setSummaryStyle(picked);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Your recordings stay on this device. Sign in again to keep using '
          'Convora.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _deleteAccount() async {
    final auth = ref.read(authServiceProvider);
    final playback = ref.read(playbackServiceProvider);
    final recordings = ref.read(recordingsProvider.notifier);
    final settings = ref.read(settingsProvider.notifier);
    final needsPassword = ref.read(authProvider)?.hasPassword ?? true;
    final deleted = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteAccountDialog(
        needsPassword: needsPassword,
        onDelete: (password) async {
          await auth.deleteAccount(password);
          unawaited(playback.stop());
          recordings.removeAll();
          settings.reset();
        },
      ),
    );
    if (deleted == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Account deleted')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final settings = ref.watch(settingsProvider);
    final user = ref.watch(authProvider);
    final controller = ref.read(settingsProvider.notifier);
    final count = ref.watch(recordingsProvider.select((r) => r.length));
    final usage = ref.watch(storageUsageProvider);
    final mic = ref.watch(micStatusProvider);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          Space.xl,
          Space.lg,
          120 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Semantics(
            header: true,
            child: Text('Settings', style: text.headlineMedium),
          ),
          const SizedBox(height: Space.lg),

          const _SectionTitle('Profile'),
          _Card(
            children: [
              if (user != null) ...[
                ListTile(
                  leading: const Icon(Icons.mail_outline_rounded),
                  title: const Text('Signed in as'),
                  subtitle: Text(user.email),
                ),
                const _Divider(),
              ],
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('Your name'),
                subtitle: Text(
                  settings.userName.isEmpty ? 'Not set' : settings.userName,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(_editName()),
              ),
              if (user != null) ...[
                const _Divider(),
                ListTile(
                  leading: const Icon(Icons.logout_rounded),
                  title: const Text('Sign out'),
                  onTap: () => unawaited(_signOut()),
                ),
                const _Divider(),
                ListTile(
                  leading: Icon(
                    Icons.person_remove_outlined,
                    color: tokens.recordDot,
                  ),
                  title: Text(
                    'Delete account',
                    style: TextStyle(color: tokens.recordDot),
                  ),
                  subtitle: const Text(
                    'Removes your account and the recordings on this device.',
                  ),
                  onTap: () => unawaited(_deleteAccount()),
                ),
              ],
            ],
          ),

          const _SectionTitle('AI'),
          _Card(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.auto_awesome),
                title: const Text('Transcribe & summarize automatically'),
                subtitle: const Text(
                  'Right after you save. When off, start it from a '
                  "recording's page.",
                ),
                value: settings.autoProcess,
                activeThumbColor: tokens.brand,
                onChanged: (v) => controller.setAutoProcess(enabled: v),
              ),
              const _Divider(),
              ListTile(
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Summary style'),
                subtitle: Text(settings.summaryStyle.label),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(_pickStyle(settings.summaryStyle)),
              ),
              const _Divider(),
              const ListTile(
                leading: Icon(Icons.shield_outlined),
                title: Text('How your audio is handled'),
                subtitle: Text(
                  "Audio goes to Convora's server only to be processed: "
                  'Groq transcribes it and Claude writes the summary. '
                  'Nothing is kept on the server; recordings, transcripts '
                  'and summaries stay on this device.',
                ),
                isThreeLine: true,
              ),
            ],
          ),

          const _SectionTitle('Appearance'),
          const _Card(children: [_DarkModeTile()]),

          const _SectionTitle('Recording'),
          _Card(
            children: [
              Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Audio quality', style: text.titleSmall),
                    const SizedBox(height: Space.sm),
                    SegmentedButton<AudioQuality>(
                      showSelectedIcon: false,
                      segments: [
                        for (final q in AudioQuality.values)
                          ButtonSegment(value: q, label: Text(q.label)),
                      ],
                      selected: {settings.audioQuality},
                      onSelectionChanged: (s) =>
                          controller.setAudioQuality(s.first),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      settings.audioQuality.detail,
                      style: text.bodySmall?.copyWith(color: tokens.inkMuted),
                    ),
                  ],
                ),
              ),
              const _Divider(),
              _MicTile(status: mic),
            ],
          ),

          const _SectionTitle('Storage'),
          _Card(
            children: [
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(
                  '$count ${count == 1 ? 'recording' : 'recordings'}',
                ),
                subtitle: Text(switch (usage) {
                  AsyncData(:final value) => '${formatBytes(value)} of audio',
                  AsyncError() => "Couldn't read the size",
                  _ => 'Measuring…',
                }),
              ),
              const _Divider(),
              ListTile(
                enabled: count > 0,
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: count > 0 ? tokens.recordDot : null,
                ),
                title: Text(
                  'Delete all recordings',
                  style: TextStyle(color: count > 0 ? tokens.recordDot : null),
                ),
                onTap: () => unawaited(_deleteAll(count)),
              ),
            ],
          ),

          const _SectionTitle('About'),
          const _Card(
            children: [
              ListTile(
                leading: Icon(Icons.info_outline_rounded),
                title: Text('Convora'),
                subtitle: Text('Version ${AppConfig.appVersion}'),
              ),
            ],
          ),
        ],
      ),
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
    final (String label, IconData icon, bool ok) = switch (value) {
      MicPermission.granted => ('Allowed', Icons.mic_none_rounded, true),
      MicPermission.denied => (
        'Not allowed yet. Convora asks when you record.',
        Icons.mic_off_outlined,
        false,
      ),
      MicPermission.permanentlyDenied => (
        'Blocked. Turn it on in system settings.',
        Icons.mic_off_outlined,
        false,
      ),
      null when status.isLoading => ('Checking…', Icons.mic_none_rounded, true),
      null => ('Managed by your browser', Icons.mic_none_rounded, true),
    };
    return ListTile(
      leading: Icon(icon, color: ok ? null : tokens.recordDot),
      title: const Text('Microphone'),
      subtitle: Text(label),
      trailing: value == null || value == MicPermission.granted
          ? null
          : TextButton(
              onPressed: () =>
                  unawaited(ref.read(recorderServiceProvider).openSettings()),
              child: const Text('Open settings'),
            ),
    );
  }
}

/// The Dark mode switch. Flipping it plays the circular reveal from where
/// the user touched.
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
        : box.localToGlobal(box.size.centerRight(Offset.zero));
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
      child: SwitchListTile(
        secondary: Icon(
          dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
        ),
        title: const Text('Dark mode'),
        subtitle: Text(dark ? 'On' : 'Off'),
        value: dark,
        onChanged: (v) => _toggle(enabled: v),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const new(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.xs, Space.lg, 0, Space.sm),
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
      title: const Text('Your name'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.name],
        maxLength: 40,
        onSubmitted: (_) => _save(),
        decoration: const InputDecoration(hintText: 'Shown on the Record tab'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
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
  const new({required this.needsPassword, required this.onDelete});

  /// False for Google accounts, which confirm by picking the account again.
  final bool needsPassword;

  /// Throws [AuthFailure] when deleting fails.
  final Future<void> Function(String? password) onDelete;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  static const _warning =
      'This permanently deletes your Convora account and every recording, '
      'transcript and summary on this device.';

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
      setState(() => _error = 'Enter your password');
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
          _error = e is AuthCancelled ? null : e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final red = AppTokens.of(context).recordDot;
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.needsPassword
                ? '$_warning Enter your password to confirm.'
                : '$_warning Pick your Google account to confirm.',
          ),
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
                labelText: 'Password',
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
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _busy ? null : () => unawaited(_delete()),
          style: TextButton.styleFrom(foregroundColor: red),
          child: Text(_busy ? 'Deleting…' : 'Delete account'),
        ),
      ],
    );
  }
}
