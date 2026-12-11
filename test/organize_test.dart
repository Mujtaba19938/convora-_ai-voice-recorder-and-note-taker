import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final now = DateTime(2026, 12, 8, 21, 40);

Recording rec(String id, {String? folder, int minutesAgo = 0}) => Recording(
  id: id,
  name: 'Recording $id',
  duration: const Duration(minutes: 1),
  createdAt: now.subtract(Duration(minutes: minutesAgo)),
  summary: AiSummary(title: 'Title $id', overview: 'About $id'),
  aiStatus: AiStatus.done,
  folder: folder,
  filePath: '/fake/$id.m4a',
);

void main() {
  late Fakes fakes;

  setUp(() {
    fakes = Fakes();
    fakes.store.saved = [
      rec('r1', folder: 'Work'),
      rec('r2', folder: 'Work', minutesAgo: 10),
      rec('r3', minutesAgo: 20),
    ];
  });

  Future<void> pumpApp(WidgetTester tester, {bool history = true}) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
    if (history) {
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
    }
  }

  Recording saved(String id) => fakes.store.saved.firstWhere((r) => r.id == id);

  Future<void> typeAndConfirm(
    WidgetTester tester,
    String text,
    String ok,
  ) async {
    await tester.enterText(find.byType(TextField).last, text);
    await tester.tap(find.text(ok).last);
    await tester.pumpAndSettle();
  }

  group('model', () {
    test('the name the user gave beats the AI title', () {
      final r = rec('r1');
      expect(r.displayTitle, 'Title r1');
      expect(r.secondaryTitle, 'Recording r1');

      final named = r.copyWith(name: 'Standup', named: true);
      expect(named.displayTitle, 'Standup');
      expect(named.secondaryTitle, 'Title r1');
      final back = Recording.fromJson(named.toJson());
      expect(back.named, isTrue);
      expect(rec('r2').toJson().containsKey('named'), isFalse);
    });

    test('empty folders are kept in settings and survive a reload', () {
      const s = AppSettings(folders: ['Ideas'], lastSaveFolder: 'Ideas');
      final back = AppSettings.fromJson(s.toJson());
      expect(back.folders, ['Ideas']);
      expect(back.lastSaveFolder, 'Ideas');
      expect(AppSettings.fromJson(const {}).folders, isEmpty);
    });
  });

  group('the + button', () {
    testWidgets('makes an empty folder that shows as a chip', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.byTooltip('Folders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New folder'));
      await tester.pumpAndSettle();
      await typeAndConfirm(tester, '  Ideas ', 'Create');

      expect(find.text('Folder “Ideas” created'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Ideas'), findsOneWidget);
      // History now shows the new, empty folder.
      expect(find.text('Title r3'), findsNothing);
      await tester.pumpAndSettle();
      expect(fakes.settings.saved.folders, ['Ideas']);
    });

    testWidgets('a folder that differs only in case is not made twice', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.byTooltip('Folders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New folder'));
      await tester.pumpAndSettle();
      await typeAndConfirm(tester, 'work', 'Create');
      expect(find.widgetWithText(ChoiceChip, 'Work'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'work'), findsNothing);
      expect(fakes.settings.saved.folders, isEmpty);
    });

    testWidgets('manage folders renames and removes', (tester) async {
      fakes.settings.saved = fakes.settings.saved.copyWith(folders: ['Empty']);
      await pumpApp(tester);
      await tester.tap(find.byTooltip('Folders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage folders'));
      await tester.pumpAndSettle();
      expect(find.text('2 recordings'), findsOneWidget); // Work
      expect(find.text('0 recordings'), findsOneWidget); // Empty

      await tester.tap(find.byTooltip('Rename folder: Work'));
      await tester.pumpAndSettle();
      await typeAndConfirm(tester, 'Office', 'Rename');
      expect(saved('r1').folder, 'Office');
      expect(saved('r2').folder, 'Office');

      await tester.tap(find.byTooltip('Rename folder: Empty'));
      await tester.pumpAndSettle();
      await typeAndConfirm(tester, 'Later', 'Rename');
      expect(fakes.settings.saved.folders, ['Later']);

      await tester.tap(find.byTooltip('Remove folder: Office'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(saved('r1').folder, isNull);
      expect(find.text('Office'), findsNothing);

      await tester.tap(find.byTooltip('Remove folder: Later'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(fakes.settings.saved.folders, isEmpty);
      expect(find.textContaining('No folders yet'), findsOneWidget);
    });
  });

  group('long-press', () {
    testWidgets('offers star, rename and move, but not delete', (tester) async {
      await pumpApp(tester);
      await tester.longPress(find.text('Title r3'));
      await tester.pumpAndSettle();
      expect(find.text('Star'), findsOneWidget);
      expect(find.text('Rename recording'), findsOneWidget);
      expect(find.text('Move to folder'), findsOneWidget);
      expect(find.text('Delete recording'), findsNothing);

      await tester.tap(find.text('Rename recording'));
      await tester.pumpAndSettle();
      await typeAndConfirm(tester, 'Client call', 'Rename');
      expect(saved('r3').name, 'Client call');
      expect(saved('r3').named, isTrue);
      // The new name leads; the AI title moves under it.
      expect(find.text('Client call'), findsOneWidget);
      expect(find.textContaining('Title r3'), findsOneWidget);
    });
  });

  testWidgets('tap the name on the recording screen to rename it', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Title r3'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recording r3'));
    await tester.pumpAndSettle();
    expect(find.text('Rename recording'), findsOneWidget);
    await typeAndConfirm(tester, 'Dentist notes', 'Rename');
    expect(saved('r3').name, 'Dentist notes');
    expect(find.text('Dentist notes'), findsOneWidget);
  });

  group('swipe to delete', () {
    Future<void> swipe(WidgetTester tester, String title) async {
      await tester.drag(find.text(title), const Offset(-500, 0));
      await tester.pumpAndSettle();
    }

    testWidgets('deletes after the Undo snackbar closes', (tester) async {
      await pumpApp(tester);
      await swipe(tester, 'Title r3');
      expect(find.text('Title r3'), findsNothing);
      expect(find.text('Recording deleted'), findsOneWidget);
      // Not yet: Undo is still on offer.
      expect(fakes.store.saved.map((r) => r.id), contains('r3'));

      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(fakes.store.saved.map((r) => r.id), isNot(contains('r3')));
      expect(fakes.store.deletedAudio, ['/fake/r3.m4a']);
    });

    testWidgets('Undo brings it back', (tester) async {
      await pumpApp(tester);
      await swipe(tester, 'Title r3');
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Title r3'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(fakes.store.saved.map((r) => r.id), contains('r3'));
      expect(fakes.store.deletedAudio, isEmpty);
    });

    testWidgets('a second swipe lets the first delete go through', (
      tester,
    ) async {
      await pumpApp(tester);
      await swipe(tester, 'Title r3');
      await swipe(tester, 'Title r2');
      await tester.pumpAndSettle();
      expect(fakes.store.saved.map((r) => r.id), isNot(contains('r3')));
      expect(fakes.store.saved.map((r) => r.id), contains('r2'));
    });

    testWidgets('works on search results', (tester) async {
      await pumpApp(tester);
      await tester.enterText(find.byType(TextField), 'about r3');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      await swipe(tester, 'Title r3');
      expect(find.text('Recording deleted'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(fakes.store.saved.map((r) => r.id), isNot(contains('r3')));
    });

    testWidgets('screen readers get a Delete action', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester);
      var node = tester.getSemantics(find.text('Title r3'));
      while (!node.getSemanticsData().hasAction(SemanticsAction.customAction)) {
        node = node.parent!;
      }
      final data = node.getSemanticsData();
      expect(
        data.customSemanticsActionIds!.map(
          (id) => CustomSemanticsAction.getAction(id)!.label,
        ),
        contains('Delete'),
      );
      node.owner!.performAction(
        node.id,
        SemanticsAction.customAction,
        data.customSemanticsActionIds!.firstWhere(
          (id) => CustomSemanticsAction.getAction(id)!.label == 'Delete',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recording deleted'), findsOneWidget);
      handle.dispose();
    });
  });

  group('save sheet', () {
    Future<void> recordAndOpenSheet(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Record'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Start recording'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
    }

    testWidgets('files the new recording in the folder picked', (tester) async {
      await pumpApp(tester, history: false);
      await recordAndOpenSheet(tester);
      expect(find.text('No folder'), findsOneWidget);

      await tester.tap(find.text('Folder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Work'));
      await tester.pumpAndSettle();
      expect(find.text('Work'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Sprint review');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final made = fakes.store.saved.firstWhere(
        (r) => r.name == 'Sprint review',
      );
      expect(made.folder, 'Work');
      expect(made.named, isTrue);
      expect(fakes.settings.saved.lastSaveFolder, 'Work');

      // The next recording starts in the same folder; a default name isn't
      // counted as the user's own.
      await recordAndOpenSheet(tester);
      expect(find.text('Work'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final second = fakes.store.saved.first;
      expect(second.folder, 'Work');
      expect(second.named, isFalse);
    });

    testWidgets('a new folder can be made from the sheet', (tester) async {
      await pumpApp(tester, history: false);
      await recordAndOpenSheet(tester);
      await tester.tap(find.text('Folder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New folder'));
      await tester.pumpAndSettle();
      await typeAndConfirm(tester, 'Podcasts', 'Create');
      expect(find.text('Podcasts'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(fakes.store.saved.first.folder, 'Podcasts');
      expect(fakes.settings.saved.folders, ['Podcasts']);
    });
  });
}
