import 'package:convora/app.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/widget_recordings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  final morning = DateTime(2026, 12, 12, 7, 30);
  final noon = DateTime(2026, 12, 12, 12);

  WidgetRecordingFile file(DateTime at) => WidgetRecordingFile(
    '/files/widget_recordings/${at.millisecondsSinceEpoch}.m4a',
    at,
  );

  setUp(() {
    fakes = Fakes();
    container = ProviderContainer(overrides: fakes.overrides);
    addTearDown(container.dispose);
    container.read(recordingsProvider);
  });

  group('widget recordings', () {
    test('finished recordings join the library, oldest first', () async {
      fakes.widgetInbox.files.addAll([file(morning), file(noon)]);

      final added = await container.read(widgetRecordingsImportProvider)();

      expect(added, 2);
      final saved = container.read(recordingsProvider);
      expect(saved.map((r) => r.createdAt), containsAll([morning, noon]));
      expect(saved.map((r) => r.name), contains('Recording Dec 12'));
      expect(saved.first.duration, const Duration(seconds: 42));
      expect(fakes.store.copies.map((c) => c.$1), [
        file(morning).path,
        file(noon).path,
      ]);
      expect(fakes.widgetInbox.removed, [file(morning).path, file(noon).path]);
      await pumpEventQueue();
      expect(fakes.ai.calls.first, 'transcribe:/imported/1.m4a');
    });

    test('nothing to pick up adds nothing', () async {
      expect(await container.read(widgetRecordingsImportProvider)(), 0);
      expect(container.read(recordingsProvider), isEmpty);
    });

    test('with auto-process off, recordings wait to be transcribed', () async {
      fakes = Fakes()..settings.saved = const AppSettings(autoProcess: false);
      container = ProviderContainer(overrides: fakes.overrides);
      addTearDown(container.dispose);
      fakes.widgetInbox.files.add(file(morning));

      await container.read(widgetRecordingsImportProvider)();
      await pumpEventQueue();

      expect(container.read(recordingsProvider), hasLength(1));
      expect(fakes.ai.calls, isEmpty);
    });

    test('only finished files named by their start time count', () {
      expect(
        parseWidgetRecordingName('/x/1797034236734.m4a'),
        DateTime.fromMillisecondsSinceEpoch(1797034236734),
      );
      expect(parseWidgetRecordingName('/x/1797034236734.m4a.part'), isNull);
      expect(parseWidgetRecordingName('/x/notes.m4a'), isNull);
    });

    testWidgets('opening the app and coming back to it picks them up', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      fakes.widgetInbox.files.add(file(morning));
      await tester.pumpWidget(
        ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Recording from the widget added. Transcribing…'),
        findsOneWidget,
      );
      expect(fakes.widgetInbox.files, isEmpty);

      // Recorded from the widget while the app was in the background.
      fakes.widgetInbox.files.add(file(noon));
      [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ].forEach(tester.binding.handleAppLifecycleStateChanged);
      await tester.pumpAndSettle();

      expect(fakes.widgetInbox.removed, hasLength(2));
      expect(fakes.store.copies, hasLength(2));
    });
  });
}
