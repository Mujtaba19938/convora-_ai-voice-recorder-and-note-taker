import 'dart:async';

import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/settings/settings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for a name; null when cancelled or left blank.
Future<String?> askName(
  BuildContext context, {
  required String title,
  required String action,
  required String label,
  String initial = '',
  int maxLength = 40,
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (context) => _NameDialog(
      title: title,
      action: action,
      label: label,
      initial: initial,
      maxLength: maxLength,
    ),
  );
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

/// Asks for a folder name; null when cancelled or left blank.
Future<String?> askFolderName(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
}) => askName(
  context,
  title: title,
  action: action,
  label: context.l10n.folderName,
  initial: initial,
);

class _NameDialog extends StatefulWidget {
  const new({
    required this.title,
    required this.action,
    required this.label,
    required this.initial,
    required this.maxLength,
  });

  final String title;
  final String action;
  final String label;
  final String initial;
  final int maxLength;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _name.text);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: widget.maxLength,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        TextButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}

// Folders live in two places: on recordings, and in Settings for folders
// the user made (which may be empty). These keep both in step.

/// Makes folder [name], or finds one that differs only in case. Returns the
/// folder's name.
String createFolder(WidgetRef ref, String name) {
  final n = name.trim();
  for (final f in ref.read(foldersProvider)) {
    if (f.toLowerCase() == n.toLowerCase()) return f;
  }
  ref.read(settingsProvider.notifier).addFolder(n);
  return n;
}

/// Renames folder [from] on its recordings and in Settings.
void renameFolderEverywhere(WidgetRef ref, String from, String to) {
  ref.read(recordingsProvider.notifier).renameFolder(from, to);
  ref.read(settingsProvider.notifier).renameFolderEntry(from, to);
}

/// Removes [folder]; its recordings stay, outside any folder.
void removeFolderEverywhere(WidgetRef ref, String folder) {
  ref.read(recordingsProvider.notifier).removeFolder(folder);
  ref.read(settingsProvider.notifier).removeFolderEntry(folder);
}

/// Asks for a new folder's name and makes it; its name, or null.
Future<String?> newFolderFlow(BuildContext context, WidgetRef ref) async {
  final l = context.l10n;
  final name = await askFolderName(
    context,
    title: l.newFolder,
    action: l.create,
  );
  if (name == null || !context.mounted) return null;
  return createFolder(ref, name);
}

/// Asks for [folder]'s new name and renames it; the name it ends up with.
Future<String> renameFolderFlow(
  BuildContext context,
  WidgetRef ref,
  String folder,
) async {
  final l = context.l10n;
  final name = await askFolderName(
    context,
    title: l.renameFolder,
    action: l.rename,
    initial: folder,
  );
  if (name == null || name == folder || !context.mounted) return folder;
  renameFolderEverywhere(ref, folder, name);
  return name;
}

/// Confirms, then removes [folder]. Whether it was removed.
Future<bool> removeFolderFlow(
  BuildContext context,
  WidgetRef ref,
  String folder,
) async {
  final l = context.l10n;
  final sure = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l.removeFolder),
      content: Text(l.removeFolderBody(folder)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l.remove),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return false;
  removeFolderEverywhere(ref, folder);
  return true;
}

/// A folder picked in [chooseFolder]: a name, or null for no folder.
typedef FolderPick = ({String? folder});

/// Lets the user pick a folder, make a new one, or choose none. Null when
/// they closed the sheet.
Future<FolderPick?> chooseFolder(
  BuildContext context,
  WidgetRef ref, {
  String? current,
  String? title,
}) async {
  final folders = ref.read(foldersProvider);
  final l = context.l10n;
  final choice = await showModalBottomSheet<_FolderChoice>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: Semantics(
              header: true,
              child: Text(
                title ?? l.moveToFolder,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          for (final f in folders)
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(f),
              trailing: current == f ? const Icon(Icons.check_rounded) : null,
              selected: current == f,
              onTap: () => Navigator.pop(context, (folder: f, create: false)),
            ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: Text(l.newFolder),
            onTap: () => Navigator.pop(context, (folder: null, create: true)),
          ),
          if (current != null)
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: Text(l.noFolder),
              onTap: () =>
                  Navigator.pop(context, (folder: null, create: false)),
            ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return null;
  if (!choice.create) return (folder: choice.folder);
  final made = await newFolderFlow(context, ref);
  return made == null ? null : (folder: made);
}

/// Lets the user file [recording] in a folder, a new one, or none.
Future<void> pickFolder(
  BuildContext context,
  WidgetRef ref,
  Recording recording,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final pick = await chooseFolder(context, ref, current: recording.folder);
  if (pick == null) return;
  ref.read(recordingsProvider.notifier).moveToFolder(recording.id, pick.folder);
  if (pick.folder case final folder?) {
    messenger.showSnackBar(SnackBar(content: Text(l.movedToFolder(folder))));
  }
}

/// A folder picked in the sheet, or `create` for a new one.
typedef _FolderChoice = ({String? folder, bool create});

/// Asks for [recording]'s new name and renames it.
Future<void> renameRecording(
  BuildContext context,
  WidgetRef ref,
  Recording recording,
) async {
  final l = context.l10n;
  final name = await askName(
    context,
    title: l.renameRecording,
    action: l.rename,
    label: l.recordingName,
    initial: recording.name,
    maxLength: 80,
  );
  if (name == null || name == recording.name) return;
  ref
      .read(recordingsProvider.notifier)
      .update(recording.id, (r) => r.copyWith(name: name, named: true));
}

/// Star, rename or file [recording], from a long-press in History. Deleting
/// is a swipe.
Future<void> showRecordingActions(
  BuildContext context,
  WidgetRef ref,
  Recording recording,
) async {
  final l = context.l10n;
  final repo = ref.read(recordingsProvider.notifier);
  final action = await showModalBottomSheet<_Action>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(
              recording.starred
                  ? Icons.star_rounded
                  : Icons.star_outline_rounded,
            ),
            title: Text(recording.starred ? l.unstar : l.star),
            onTap: () => Navigator.pop(context, _Action.star),
          ),
          ListTile(
            leading: const Icon(Icons.drive_file_rename_outline_rounded),
            title: Text(l.renameRecording),
            onTap: () => Navigator.pop(context, _Action.rename),
          ),
          ListTile(
            leading: const Icon(Icons.drive_file_move_outlined),
            title: Text(l.moveToFolder),
            subtitle: recording.folder == null ? null : Text(recording.folder!),
            onTap: () => Navigator.pop(context, _Action.folder),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case _Action.star:
      repo.setStarred(recording.id, starred: !recording.starred);
    case _Action.rename:
      await renameRecording(context, ref, recording);
    case _Action.folder:
      await pickFolder(context, ref, recording);
    case null:
      break;
  }
}

enum _Action { star, rename, folder }

/// Rename or remove [folder], from a long-press on its filter chip.
/// Returns the folder's new name, or null when it was removed.
Future<String?> showFolderActions(
  BuildContext context,
  WidgetRef ref,
  String folder,
) async {
  final l = context.l10n;
  final action = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.drive_file_rename_outline_rounded),
            title: Text(l.renameFolder),
            onTap: () => Navigator.pop(context, true),
          ),
          ListTile(
            leading: const Icon(Icons.folder_off_outlined),
            title: Text(l.removeFolder),
            onTap: () => Navigator.pop(context, false),
          ),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return folder;
  if (action) return await renameFolderFlow(context, ref, folder);
  return await removeFolderFlow(context, ref, folder) ? null : folder;
}

/// The History "+" menu: make a folder, or manage them. Returns a folder
/// that was just made, so History can show it.
Future<String?> showFoldersMenu(BuildContext context, WidgetRef ref) async {
  final l = context.l10n;
  final action = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: Text(l.newFolder),
            onTap: () => Navigator.pop(context, true),
          ),
          ListTile(
            leading: const Icon(Icons.folder_copy_outlined),
            title: Text(l.manageFolders),
            onTap: () => Navigator.pop(context, false),
          ),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return null;
  if (!action) {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const _ManageFolders(),
    );
    return null;
  }
  final messenger = ScaffoldMessenger.of(context);
  final made = await newFolderFlow(context, ref);
  if (made != null) {
    messenger.showSnackBar(SnackBar(content: Text(l.folderCreated(made))));
  }
  return made;
}

/// Every folder with its count, to rename or remove.
class _ManageFolders extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final tokens = AppTokens.of(context);
    final text = Theme.of(context).textTheme;
    final folders = ref.watch(foldersProvider);
    final recordings = ref.watch(recordingsProvider);
    int count(String f) => recordings.where((r) => r.folder == f).length;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                0,
                Space.lg,
                Space.sm,
              ),
              child: Semantics(
                header: true,
                child: Text(l.manageFolders, style: text.titleMedium),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: Text(l.newFolder),
              onTap: () => unawaited(newFolderFlow(context, ref)),
            ),
            if (folders.isEmpty)
              Padding(
                padding: const EdgeInsets.all(Space.lg),
                child: Text(
                  l.noFoldersYet,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: tokens.inkMuted),
                ),
              ),
            for (final f in folders)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(f),
                subtitle: Text(l.recordingCount(count(f))),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: '${l.renameFolder}: $f',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () =>
                          unawaited(renameFolderFlow(context, ref, f)),
                    ),
                    IconButton(
                      tooltip: '${l.removeFolder}: $f',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () =>
                          unawaited(removeFolderFlow(context, ref, f)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: Space.md),
          ],
        ),
      ),
    );
  }
}

/// Runs [pickFolder] without waiting, for button callbacks.
void pickFolderLater(BuildContext context, WidgetRef ref, Recording r) =>
    unawaited(pickFolder(context, ref, r));
