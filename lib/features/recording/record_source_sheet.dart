import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// The short name of [source], as on the recorder's chip and in Settings.
String recordSourceLabel(AppLocalizations l, RecordSource source) =>
    switch (source) {
      RecordSource.mic => l.sourceMic,
      RecordSource.phoneAndMic => l.sourcePhoneAndMic,
      RecordSource.phone => l.sourcePhone,
    };

/// What the "Record from" sheet settled on.
typedef RecordSourceChoice = ({RecordSource source, bool reduceNoise});

/// Opens the "Record from" sheet, like Android's own screen recorder: one
/// switch for the phone's sound, one for the microphone. Null if dismissed.
///
/// [restarts] says a recording is under way, so a change starts it over;
/// [firstTime] labels the button Start, before anything is recorded;
/// [inSettings] labels it Save, for the next recording.
Future<RecordSourceChoice?> showRecordSourceSheet(
  BuildContext context, {
  required RecordSource source,
  required bool reduceNoise,
  bool restarts = false,
  bool firstTime = false,
  bool inSettings = false,
}) => showModalBottomSheet<RecordSourceChoice>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => RecordSourceSheet(
    source: source,
    reduceNoise: reduceNoise,
    restarts: restarts,
    firstTime: firstTime,
    inSettings: inSettings,
  ),
);

/// Two switches that map onto [RecordSource]: phone audio, the mic, or
/// both; never neither. With both on, "Reduce room noise" keeps the mic
/// silent between words.
class RecordSourceSheet extends StatefulWidget {
  const new({
    required this.source,
    required this.reduceNoise,
    this.restarts = false,
    this.firstTime = false,
    this.inSettings = false,
    super.key,
  });

  final RecordSource source;
  final bool reduceNoise;
  final bool restarts;
  final bool firstTime;
  final bool inSettings;

  @override
  State<RecordSourceSheet> createState() => _RecordSourceSheetState();
}

/// The source the two switches describe; at least one is always on.
@visibleForTesting
RecordSource sourceFor({required bool phone, required bool mic}) =>
    switch ((phone, mic)) {
      (true, true) => RecordSource.phoneAndMic,
      (true, false) => RecordSource.phone,
      _ => RecordSource.mic,
    };

class _RecordSourceSheetState extends State<RecordSourceSheet> {
  late bool _phone = widget.source.isPhone;
  late bool _mic = widget.source != RecordSource.phone;
  late bool _reduceNoise = widget.reduceNoise;

  RecordSource get _source => sourceFor(phone: _phone, mic: _mic);

  /// Whether pressing the button would start the recording over: only
  /// when what is recorded changes.
  bool get _changes =>
      _source != widget.source ||
      (_source == RecordSource.phoneAndMic &&
          _reduceNoise != widget.reduceNoise);

  // Turning one off while the other is off turns the other back on, as on
  // Android's screen recorder: something has to be recorded.
  void _setPhone(bool on) => setState(() {
    _phone = on;
    if (!on && !_mic) _mic = true;
  });

  void _setMic(bool on) => setState(() {
    _mic = on;
    if (!on && !_phone) _phone = true;
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final both = _phone && _mic;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(l.recordFrom, style: text.titleLarge),
            ),
            const SizedBox(height: Space.md),
            Material(
              color: tokens.surfaceCard,
              borderRadius: BorderRadius.circular(Radii.md),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _Switch(
                    icon: Icons.smartphone_rounded,
                    title: l.recordPhoneAudio,
                    subtitle: l.recordPhoneAudioHint,
                    value: _phone,
                    onChanged: _setPhone,
                  ),
                  _Switch(
                    icon: Icons.mic_rounded,
                    title: l.recordMicrophone,
                    subtitle: l.recordMicrophoneHint,
                    value: _mic,
                    onChanged: _setMic,
                  ),
                  if (both)
                    _Switch(
                      icon: Icons.graphic_eq_rounded,
                      title: l.reduceRoomNoise,
                      subtitle: l.reduceRoomNoiseHint,
                      value: _reduceNoise,
                      onChanged: (v) => setState(() => _reduceNoise = v),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            _Note(
              icon: Icons.info_outline_rounded,
              text: _phone
                  ? '${l.phoneAudioCallsNote} ${l.phoneAudioAllowNote}'
                  : l.micOnlyNote,
            ),
            if (widget.restarts && _changes) ...[
              const SizedBox(height: Space.sm),
              _Note(icon: Icons.restart_alt_rounded, text: l.phoneAudioRestart),
            ],
            const SizedBox(height: Space.lg),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context)
                      .pop((source: _source, reduceNoise: _reduceNoise)),
              // The recorder's own button style, readable in dark mode too.
              style: FilledButton.styleFrom(
                backgroundColor: tokens.inkButton,
                foregroundColor: tokens.onInkButton,
                minimumSize: const Size.fromHeight(50),
                shape: const StadiumBorder(),
                textStyle: text.labelLarge,
              ),
              child: Text(
                widget.inSettings
                    ? l.save
                    : widget.firstTime || !widget.restarts
                    ? l.startAction
                    : l.applyAction,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return SwitchListTile.adaptive(
      secondary: Icon(icon, color: tokens.ink),
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      activeThumbColor: tokens.brand,
      onChanged: onChanged,
    );
  }
}

class _Note extends StatelessWidget {
  const new({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: tokens.inkMuted),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: tokens.inkMuted),
          ),
        ),
      ],
    );
  }
}
