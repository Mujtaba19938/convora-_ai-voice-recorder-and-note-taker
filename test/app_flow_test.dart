import 'package:convora/app.dart';
import 'package:convora/features/home/home_screen.dart';
import 'package:convora/features/recording/audio_level_source.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  late ManualAudioLevelSource source;
  late FakeClock clock;

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          audioLevelSourceProvider.overrideWithValue(source),
          clockProvider.overrideWithValue(clock.call),
        ],
        child: const ConvoraApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    source = ManualAudioLevelSource();
    clock = FakeClock(DateTime(2026, 12, 8, 21, 40));
  });

  test('greeting follows the time of day', () {
    expect(HomeTab.greetingFor(DateTime(2026, 1, 1, 8)), 'Good morning,');
    expect(HomeTab.greetingFor(DateTime(2026, 1, 1, 14)), 'Good afternoon,');
    expect(HomeTab.greetingFor(DateTime(2026, 1, 1, 21)), 'Good evening,');
  });

  testWidgets('home shows greeting, CTA and empty weekly activity', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('Good evening,'), findsOneWidget);
    expect(find.text('Alex Smith'), findsOneWidget);
    expect(find.text('Tap to start'), findsOneWidget);
    expect(find.text('Your Weekly Activity'), findsOneWidget);
    expect(find.text('0m'), findsOneWidget);
    expect(find.bySemanticsLabel('Start recording'), findsOneWidget);
  });

  testWidgets('record → pause → stop → save updates weekly activity', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.bySemanticsLabel('Start recording'));
    await tester.pumpAndSettle();

    expect(find.text('Recording'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);

    clock.advance(const Duration(minutes: 2, seconds: 30));
    source.emit(0.6);
    await tester.pump();
    expect(find.text('02:30'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(find.text('Name This Recording'), findsOneWidget);
    expect(find.text('00:02:30'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Team standup');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // Back on home with updated stats.
    expect(find.text('Alex Smith'), findsOneWidget);
    expect(find.text('2m'), findsOneWidget);
    expect(find.bySemanticsLabel('1 Recording'), findsOneWidget);

    // And the recording is listed in History.
    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();
    expect(find.text('Team standup'), findsOneWidget);
  });

  testWidgets('closing the save sheet returns to a paused recording', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('Start recording'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pumpAndSettle();

    expect(find.text('Name This Recording'), findsNothing);
    expect(find.text('Paused'), findsOneWidget);
  });
}
