import 'package:convora/app.dart';
import 'package:convora/core/widgets/adaptive.dart';
import 'package:convora/core/widgets/glass.dart';
import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/l10n/l10n.dart';
import 'package:convora/theme/app_theme.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Runs [body] as on iPhone.
void testIphone(String description, WidgetTesterCallback body) => testWidgets(
  description,
  body,
  variant: TargetPlatformVariant.only(TargetPlatform.iOS),
);

Recording rec(String id, {String? folder}) => Recording(
  id: id,
  name: 'Recording $id',
  duration: const Duration(minutes: 1),
  createdAt: DateTime(2026, 12, 8, 21, 40),
  summary: AiSummary(title: 'Title $id', overview: 'About $id'),
  aiStatus: AiStatus.done,
  folder: folder,
  filePath: '/fake/$id.m4a',
);

void main() {
  late Fakes fakes;

  setUp(() {
    fakes = Fakes();
    fakes.store.saved = [rec('r1', folder: 'Work'), rec('r2')];
  });

  Future<void> pumpApp(WidgetTester tester, {String? tab}) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(overrides: fakes.overrides, child: const ConvoraApp()),
    );
    await tester.pumpAndSettle();
    if (tab != null) {
      await tester.tap(find.bySemanticsLabel(tab));
      await tester.pumpAndSettle();
    }
  }

  Recording saved(String id) => fakes.store.saved.firstWhere((r) => r.id == id);

  testIphone('a long-press opens an iOS action sheet with Cancel', (
    tester,
  ) async {
    await pumpApp(tester, tab: 'History');
    await tester.longPress(find.text('Title r2'));
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoActionSheet), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Star'), findsOneWidget);
    expect(find.text('Rename recording'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoActionSheet), findsNothing);
    expect(saved('r2').starred, isFalse);
  });

  testIphone('rename uses an iOS alert with an iOS text field', (tester) async {
    await pumpApp(tester, tab: 'History');
    await tester.longPress(find.text('Title r2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename recording'));
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    await tester.enterText(find.byType(CupertinoTextField), 'Client call');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();

    expect(saved('r2').name, 'Client call');
    expect(find.byType(CupertinoAlertDialog), findsNothing);
  });

  group('surfaces', () {
    // A blur is redone on every frame that something moves under it.
    Future<void> expectNoBlur(WidgetTester tester) async {
      await pumpApp(tester);
      for (final tab in ['Record', 'History', 'Calendar', 'AI', 'Settings']) {
        await tester.tap(find.bySemanticsLabel(tab).last);
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsNothing, reason: tab);
        expect(find.byType(ShaderMask), findsNothing, reason: tab);
      }
    }

    testWidgets('nothing on the tabs is blurred on Android', expectNoBlur);
    testIphone('nothing on the tabs is blurred on iPhone', expectNoBlur);

    testWidgets('Increase Contrast makes the controls opaque', (tester) async {
      Future<Color> fill({required bool contrast}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(highContrast: contrast),
              child: const GlassSurface(
                role: GlassRole.controls,
                child: Text('Pill'),
              ),
            ),
          ),
        );
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byType(GlassSurface),
            matching: find.byType(DecoratedBox),
          ),
        );
        return (box.decoration as BoxDecoration).color!;
      }

      expect((await fill(contrast: false)).a, lessThan(1));
      expect((await fill(contrast: true)).a, 1);
    });
  });

  testWidgets('no text is underlined on any tab, sheet or alert', (
    tester,
  ) async {
    void expectPlain(String where) {
      for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
        text.text.visitChildren((span) {
          expect(
            span.style?.decoration ?? TextDecoration.none,
            TextDecoration.none,
            reason: '$where: ${text.text.toPlainText()}',
          );
          return true;
        });
      }
    }

    await pumpApp(tester);
    for (final tab in ['Record', 'History', 'Calendar', 'AI', 'Settings']) {
      await tester.tap(find.bySemanticsLabel(tab).last);
      await tester.pumpAndSettle();
      expectPlain(tab);
    }
    await tester.tap(find.text('Your name'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expectPlain('alert');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Your name'), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Summary style'));
    await tester.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsOneWidget);
    expectPlain('choices');
  });

  testIphone('Android-only settings stay hidden', (tester) async {
    await pumpApp(tester, tab: 'Settings');
    await tester.scrollUntilVisible(
      find.text('Open-source licences'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Check for updates'), findsNothing);
  });

  group('showAppDialog', () {
    Future<Object?> open(WidgetTester tester, {required bool apple}) async {
      Object? result = 'unset';
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            platform: apple ? TargetPlatform.iOS : TargetPlatform.android,
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showAppDialog<bool>(
                  context,
                  title: 'Remove folder?',
                  message: 'Recordings stay.',
                  choices: const [
                    DialogChoice('Cancel', false),
                    DialogChoice('Remove', true, destructive: true),
                  ],
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('is an iOS alert on Apple platforms, Cancel first', (
      tester,
    ) async {
      await open(tester, apple: true);
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      final actions = tester
          .widgetList<CupertinoDialogAction>(find.byType(CupertinoDialogAction))
          .toList();
      expect((actions.first.child as Text).data, 'Cancel');
      expect(actions.last.isDestructiveAction, isTrue);
    });

    testWidgets('stays a Material dialog on Android', (tester) async {
      await open(tester, apple: false);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(CupertinoAlertDialog), findsNothing);
    });
  });

  group('showChoiceSheet', () {
    Future<String?> pick(
      WidgetTester tester, {
      required bool apple,
      required String choice,
    }) async {
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            platform: apple ? TargetPlatform.iOS : TargetPlatform.android,
          ),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showChoiceSheet<String>(
                  context,
                  choices: const [
                    SheetChoice('Keep', 'keep', selected: true),
                    SheetChoice('Delete', 'delete', destructive: true),
                  ],
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      if (apple) {
        expect(find.byType(CupertinoActionSheet), findsOneWidget);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      } else {
        expect(find.byType(ListTile), findsNWidgets(2));
      }
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('returns the picked value on iPhone', (tester) async {
      expect(await pick(tester, apple: true, choice: 'Delete'), 'delete');
    });

    testWidgets('returns null when cancelled on iPhone', (tester) async {
      expect(await pick(tester, apple: true, choice: 'Cancel'), isNull);
    });

    testWidgets('returns the picked value on Android', (tester) async {
      expect(await pick(tester, apple: false, choice: 'Keep'), 'keep');
    });
  });
}
