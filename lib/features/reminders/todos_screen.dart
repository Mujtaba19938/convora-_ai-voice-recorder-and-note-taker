import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/recording/recorder_service.dart';
import 'package:convora/features/reminders/todo_widgets.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// One to-do with where it came from.
typedef TodoEntry = ({Recording recording, int index, ActionItem item});

/// Every action item across the recordings, newest recording first.
List<TodoEntry> allTodos(List<Recording> recordings) => [
  for (final r in recordings)
    for (final (i, item)
        in (r.summary?.actionItems ?? const <ActionItem>[]).indexed)
      (recording: r, index: i, item: item),
];

/// How many to-dos are still open; the Home bell's badge.
final openTodoCountProvider = Provider<int>(
  (ref) =>
      allTodos(ref.watch(recordingsProvider)).where((t) => !t.item.done).length,
);

/// Open to-dos grouped by when they're due, then the done ones.
class TodosScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<TodosScreen> createState() => _TodosScreenState();
}

class _TodosScreenState extends ConsumerState<TodosScreen> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final tokens = AppTokens.of(context);
    final now = ref.watch(clockProvider)();
    final todos = allTodos(ref.watch(recordingsProvider));

    final groups = <TodoGroup, List<TodoEntry>>{};
    for (final t in todos) {
      groups.putIfAbsent(todoGroup(t.item, now), () => []).add(t);
    }
    DateTime? when(TodoEntry t) => t.item.remindAt ?? t.item.due;
    for (final g in [TodoGroup.overdue, TodoGroup.today, TodoGroup.upcoming]) {
      groups[g]?.sort((a, b) => when(a)!.compareTo(when(b)!));
    }

    String title(TodoGroup g) => switch (g) {
      TodoGroup.overdue => l.todosOverdue,
      TodoGroup.today => l.todosToday,
      TodoGroup.upcoming => l.todosUpcoming,
      TodoGroup.noDate => l.todosNoDate,
      TodoGroup.done => l.todosDone(groups[g]?.length ?? 0),
    };

    Widget tile(TodoEntry t) => TodoTile(
      key: ValueKey('${t.recording.id}#${t.index}'),
      recordingId: t.recording.id,
      index: t.index,
      item: t.item,
      recordingName: t.recording.name,
      onOpen: () => context.push('/recording/${t.recording.id}'),
    );

    return Scaffold(
      body: GradientBackground(
        colors: tokens.homeGradient,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              Space.xxl,
            ),
            children: [
              Row(
                children: [
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: l.back,
                    onPressed: () => context.pop(),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(l.todosTitle, style: text.headlineSmall),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              if (todos.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.xxl),
                  child: Column(
                    children: [
                      Icon(
                        Icons.checklist_rounded,
                        size: 48,
                        color: tokens.inkMuted,
                      ),
                      const SizedBox(height: Space.md),
                      Text(
                        l.todosEmpty,
                        textAlign: TextAlign.center,
                        style: text.bodyMedium?.copyWith(
                          color: tokens.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              for (final g in TodoGroup.values)
                if (groups[g] case final entries? when entries.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(
                      top: Space.md,
                      bottom: Space.sm,
                    ),
                    child: g == TodoGroup.done
                        ? InkWell(
                            onTap: () => setState(() => _showDone = !_showDone),
                            child: Row(
                              children: [
                                Text(title(g), style: text.titleSmall),
                                Icon(
                                  _showDone
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                ),
                              ],
                            ),
                          )
                        : Semantics(
                            header: true,
                            child: Text(
                              title(g),
                              style: text.titleSmall?.copyWith(
                                color: g == TodoGroup.overdue
                                    ? tokens.recordDot
                                    : null,
                              ),
                            ),
                          ),
                  ),
                  if (g != TodoGroup.done || _showDone)
                    GlassSurface(
                      tint: tokens.surfaceCard.withValues(alpha: 0.85),
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.xs,
                        vertical: Space.xs,
                      ),
                      child: Column(
                        children: [for (final t in entries) tile(t)],
                      ),
                    ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}
