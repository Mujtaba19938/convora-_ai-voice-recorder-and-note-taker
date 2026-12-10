import 'dart:async';

import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for a folder name; null when cancelled or left blank.
Future<String?> askFolderName(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (context) =>
        _FolderNameDialog(title: title, action: action, initial: initial),
  );
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

class _FolderNameDialog extends StatefulWidget {
  const new({required this.title, required this.action, required this.initial});

  final String title;
  final String action;
  final String initial;

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  late final _name = TextEditingController(text: widget.initial);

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
        maxLength: 40,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: l.folderName),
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

/// Lets the user file [recording] in a folder, a new one, or none.
Future<void> pickFolder(
  BuildContext context,
  WidgetRef ref,
  Recording recording,
) async {
  final repo = ref.read(recordingsProvider.notifier);
  final folders = ref.read(foldersProvider);
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final choice = await showModalBottomSheet<_FolderChoice>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
            child: Semantics(
              header: true,
              child: Text(
                l.moveToFolder,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          for (final f in folders)
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(f),
              trailing: recording.folder == f
                  ? const Icon(Icons.check_rounded)
                  : null,
              selected: recording.folder == f,
              onTap: () => Navigator.pop(context, (folder: f, create: false)),
            ),
          ListTile(
            leading: const Icon(Icons.create_new_folder_outlined),
            title: Text(l.newFolder),
            onTap: () => Navigator.pop(context, (folder: null, create: true)),
          ),
          if (recording.folder != null)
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
  if (choice == null || !context.mounted) return;
  var folder = choice.folder;
  if (choice.create) {
    folder = await askFolderName(context, title: l.newFolder, action: l.create);
    if (folder == null) return;
  }
  repo.moveToFolder(recording.id, folder);
  if (folder != null) {
    messenger.showSnackBar(SnackBar(content: Text(l.movedToFolder(folder))));
  }
}

/// A folder picked in the sheet, or `create` for a new one.
typedef _FolderChoice = ({String? folder, bool create});

/// Star, file or delete [recording], from a long-press in History.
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
            leading: const Icon(Icons.drive_file_move_outlined),
            title: Text(l.moveToFolder),
            subtitle: recording.folder == null ? null : Text(recording.folder!),
            onTap: () => Navigator.pop(context, _Action.folder),
          ),
          ListTile(
            leading: Icon(
              Icons.delete_outline_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(
              l.deleteRecording,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            onTap: () => Navigator.pop(context, _Action.delete),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case _Action.star:
      repo.setStarred(recording.id, starred: !recording.starred);
    case _Action.folder:
      await pickFolder(context, ref, recording);
    case _Action.delete:
      repo.remove(recording.id);
    case null:
      break;
  }
}

enum _Action { star, folder, delete }

/// Rename or remove [folder], from a long-press on its filter chip.
/// Returns the folder's new name, or null when it was removed or left.
Future<String?> showFolderActions(
  BuildContext context,
  WidgetRef ref,
  String folder,
) async {
  final l = context.l10n;
  final repo = ref.read(recordingsProvider.notifier);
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
  if (action) {
    final name = await askFolderName(
      context,
      title: l.renameFolder,
      action: l.rename,
      initial: folder,
    );
    if (name == null) return folder;
    repo.renameFolder(folder, name);
    return name;
  }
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
  if (sure != true) return folder;
  repo.removeFolder(folder);
  return null;
}

/// Runs [pickFolder] without waiting, for button callbacks.
void pickFolderLater(BuildContext context, WidgetRef ref, Recording r) =>
    unawaited(pickFolder(context, ref, r));
