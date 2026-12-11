import 'dart:async';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/todo_widgets.dart';
import 'package:convora/features/reminders/todos.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the sheet for typing in a to-do on [day]; returns where it was
/// added, or null when cancelled.
Future<ManualTodoRef?> showAddTodoSheet(
  BuildContext context, {
  required DateTime day,
}) => showModalBottomSheet<ManualTodoRef>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => AddTodoSheet(day: day),
);

/// A text field, the day, an optional time, and Save.
class AddTodoSheet extends ConsumerStatefulWidget {
  const new({required this.day, super.key});

  final DateTime day;

  @override
  ConsumerState<AddTodoSheet> createState() => _AddTodoSheetState();
}

class _AddTodoSheetState extends ConsumerState<AddTodoSheet> {
  final _text = TextEditingController();
  late DateTime _day = DateTime(
    widget.day.year,
    widget.day.month,
    widget.day.day,
  );
  TimeOfDay? _time;
  Repeat _repeat = Repeat.none;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _canSave => _text.text.trim().isNotEmpty;

  Future<void> _pickDay() async {
    final now = ref.read(clockProvider)();
    final first = DateTime(now.year - 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(first) ? first : _day,
      firstDate: first,
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null && mounted) setState(() => _time = picked);
  }

  Future<void> _pickRepeat() async {
    final l = context.l10n;
    final picked = await showModalBottomSheet<Repeat>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in Repeat.values)
              ListTile(
                leading: Icon(
                  r == _repeat ? Icons.check_rounded : null,
                  color: AppTokens.of(sheet).brand,
                ),
                title: Text(repeatLabel(l, r)),
                selected: r == _repeat,
                onTap: () => Navigator.pop(sheet, r),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _repeat = picked);
  }

  void _save() {
    if (!_canSave) return;
    final time = _time;
    final due = time == null
        ? _day
        : DateTime(_day.year, _day.month, _day.day, time.hour, time.minute);
    final added = ref
        .read(todoActionsProvider)
        .add(
          ActionItem(
            text: _text.text.trim(),
            due: due,
            dueHasTime: time != null,
            repeat: _repeat,
          ),
        );
    Navigator.pop(context, added);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final time = _time;

    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: Space.lg,
        end: Space.lg,
        bottom: MediaQuery.viewInsetsOf(context).bottom + Space.lg,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(l.addTodo, style: text.titleMedium),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _text,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(hintText: l.todoHint),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                ActionChip(
                  avatar: Icon(Icons.event_outlined, color: tokens.brand),
                  label: Text(formatDate(l, DateFormat.MMMEd, _day)),
                  onPressed: () => unawaited(_pickDay()),
                ),
                if (time == null)
                  ActionChip(
                    avatar: Icon(Icons.schedule_rounded, color: tokens.brand),
                    label: Text(l.addTime),
                    onPressed: () => unawaited(_pickTime()),
                  )
                else
                  InputChip(
                    avatar: Icon(Icons.schedule_rounded, color: tokens.brand),
                    label: Text(
                      formatDate(
                        l,
                        DateFormat.jm,
                        DateTime(2000, 1, 1, time.hour, time.minute),
                      ),
                    ),
                    onPressed: () => unawaited(_pickTime()),
                    deleteButtonTooltipMessage: l.removeTime,
                    onDeleted: () => setState(() => _time = null),
                  ),
                ActionChip(
                  avatar: Icon(Icons.repeat_rounded, color: tokens.brand),
                  label: Text(
                    _repeat == Repeat.none
                        ? l.repeatAction
                        : repeatLabel(l, _repeat),
                  ),
                  onPressed: () => unawaited(_pickRepeat()),
                ),
              ],
            ),
            const SizedBox(height: Space.lg),
            FilledButton(
              onPressed: _canSave ? _save : null,
              style: FilledButton.styleFrom(
                backgroundColor: tokens.brand,
                minimumSize: const Size.fromHeight(kMinTap),
              ),
              child: Text(l.save),
            ),
          ],
        ),
      ),
    );
  }
}
