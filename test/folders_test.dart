import 'package:convora/app.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

final now = DateTime(2026, 12, 8, 21, 40);

Recording rec(
  String id, {
  bool starred = false,
  String? folder,
  int minutesAgo = 0,
}) => Recording(
  id: id,
  name: 'Recording $id',
  duration: const Duration(minutes: 1),
  createdAt: now.subtract(Duration(minutes: minutesAgo)),
  summary: AiSummary(title: 'Title $id', overview: 'About $id'),
  aiStatus: AiStatus.done,
  starred: starred,
  folder: folder,
);

void main() {
  group('model', () {
    test('old saved recordings load as unstarred and in no folder', () {
      final json = rec('r1').toJson();
      expect(json.containsKey('starred'), isFalse);
      expect(json.containsKey('folder'), isFalse);
      final back = Recording.fromJson(json);
      expect(back.starred, isFalse);
      expect(back.folder, isNull);
    });

    test('star and folder survive a save and the backup', () {
      final r = rec('r1', starred: true, folder: 'Work');
      final back = Recording.fromJson(r.toJson());
      expect(back.starred, isTrue);
      expect(back.folder, 'Work');
      expect(r.toCloudJson()['starred'], isTrue);
      expect(r.toCloudJson()['folder'], 'Work');
    });

    test('a blank folder reads as none', () {
      final json = rec('r1').toJson()..['folder'] = '  ';
      expect(Recording.fromJson(json).folder, isNull);
    });
  });

  group('repository', () {
    late Fakes fakes;
    late ProviderContainer container;

    setUp(() async {
      fakes = Fakes();
      fakes.store.saved = [
        rec('r1', folder: 'Work'),
        rec('r2', folder: 'Work'),
        rec('r3', folder: 'Uni'),
        rec('r4'),
      ];
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      container.read(recordingsProvider);
      await container.read(recordingsProvider.notifier).ready;
    });

    RecordingsRepository repo() => container.read(recordingsProvider.notifier);
    Recording byId(String id) => repo().byId(id)!;

    test('folders are derived from the recordings, sorted', () {
      expect(container.read(foldersProvider), ['Uni', 'Work']);
    });

    test('star, move and take out of a folder', () {
      repo().setStarred('r4', starred: true);
      expect(byId('r4').starred, isTrue);
      repo().moveToFolder('r4', '  Home ');
      expect(byId('r4').folder, 'Home');
      repo().moveToFolder('r4', null);
      expect(byId('r4').folder, isNull);
      expect(byId('r4').starred, isTrue);
    });

    test('renaming a folder moves all its recordings', () {
      repo().renameFolder('Work', 'Office');
      expect(byId('r1').folder, 'Office');
      expect(byId('r2').folder, 'Office');
      expect(byId('r3').folder, 'Uni');
      expect(container.read(foldersProvider), ['Office', 'Uni']);
    });

    test('removing a folder keeps its recordings', () {
      repo().removeFolder('Work');
      expect(byId('r1').folder, isNull);
      expect(byId('r2').folder, isNull);
      expect(container.read(recordingsProvider), hasLength(4));
      expect(container.read(foldersProvider), ['Uni']);
    });
  });

  group('History', () {
    late Fakes fakes;

    setUp(() {
      fakes = Fakes();
      fakes.store.saved = [
        rec('r1', folder: 'Work', starred: true),
        rec('r2', folder: 'Uni', minutesAgo: 10),
        rec('r3', minutesAgo: 20),
      ];
    });

    Future<void> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('History'));
      await tester.pumpAndSettle();
    }

    testWidgets('chips filter by starred and by folder', (tester) async {
      await pumpApp(tester);
      expect(find.text('Title r3'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Starred'));
      await tester.pumpAndSettle();
      expect(find.text('Title r1'), findsOneWidget);
      expect(find.text('Title r2'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Uni'));
      await tester.pumpAndSettle();
      expect(find.text('Title r2'), findsOneWidget);
      expect(find.text('Title r1'), findsNothing);

      // Search stays inside the folder.
      await tester.enterText(find.byType(TextField), 'about');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('Title r2'), findsOneWidget);
      expect(find.text('Title r3'), findsNothing);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      expect(find.text('Title r3'), findsOneWidget);
    });

    testWidgets('no chips until something is starred or filed', (tester) async {
      fakes.store.saved = [rec('r1')];
      await pumpApp(tester);
      expect(find.byType(ChoiceChip), findsNothing);
    });

    testWidgets('long-press stars a recording and files it in a new folder', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.longPress(find.text('Title r3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Star'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Starred'), findsWidgets);

      await tester.longPress(find.text('Title r3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to folder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New folder'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Ideas');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.text('Moved to Ideas.'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Ideas'), findsOneWidget);

      final saved = fakes.store.saved.firstWhere((r) => r.id == 'r3');
      expect(saved.starred, isTrue);
      expect(saved.folder, 'Ideas');
    });

    testWidgets('long-press a folder chip to rename or remove it', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Work'));
      await tester.pumpAndSettle();
      await tester.longPress(find.widgetWithText(ChoiceChip, 'Work'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename folder'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Office');
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'Office'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Work'), findsNothing);

      await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Office'));
      await tester.pumpAndSettle();
      await tester.longPress(find.widgetWithText(ChoiceChip, 'Office'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove folder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'Office'), findsNothing);
      expect(find.text('Title r1'), findsOneWidget);
    });

    testWidgets('the recording screen stars and files too', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Title r3'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Star'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove star'), findsOneWidget);

      await tester.tap(find.byTooltip('Move to folder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Uni'));
      await tester.pumpAndSettle();
      final saved = fakes.store.saved.firstWhere((r) => r.id == 'r3');
      expect(saved.starred, isTrue);
      expect(saved.folder, 'Uni');
    });
  });
}
