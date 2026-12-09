import 'dart:async';

import 'package:convora/core/audio/playback_service.dart';
import 'package:convora/core/config.dart';
import 'package:convora/core/widgets/glass.dart';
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

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final settings = ref.watch(settingsProvider);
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
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('Your name'),
                subtitle: Text(
                  settings.userName.isEmpty ? 'Not set' : settings.userName,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => unawaited(_editName()),
              ),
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
      tint: Colors.white.withValues(alpha: 0.85),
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
