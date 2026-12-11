import 'package:convora/core/widgets/toast.dart';
import 'package:convora/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late ToasterState toaster;

  Future<void> pump(
    WidgetTester tester, {
    TextDirection direction = TextDirection.ltr,
    bool still = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: Directionality(
            textDirection: direction,
            child: Toaster(child: child!),
          ),
        ),
        home: Builder(
          builder: (context) {
            toaster = Toaster.of(context);
            return const Scaffold(body: SizedBox.expand());
          },
        ),
      ),
    );
  }

  double tickProgress(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((p) => p.painter)
      .whereType<TickPainter>()
      .single
      .progress;

  testWidgets('drops in from the top, draws the tick, then times out', (
    tester,
  ) async {
    await pump(tester);
    ToastClosedReason? reason;
    toaster.show('Moved to Ideas.').then((r) => reason = r).ignore();
    await tester.pump();
    expect(find.text('Moved to Ideas.'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Moved to Ideas.')).dy, lessThan(120));

    await tester.pump(const Duration(milliseconds: 150));
    final early = tickProgress(tester);
    await tester.pumpAndSettle();
    expect(early, lessThan(1));
    expect(tickProgress(tester), 1);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Moved to Ideas.'), findsNothing);
    expect(reason, ToastClosedReason.timeout);
  });

  testWidgets('the action runs and closes it', (tester) async {
    await pump(tester);
    var undone = false;
    ToastClosedReason? reason;
    toaster
        .show('Deleted', actionLabel: 'Undo', onAction: () => undone = true)
        .then((r) => reason = r)
        .ignore();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(undone, isTrue);
    expect(reason, ToastClosedReason.action);
    expect(find.text('Deleted'), findsNothing);
  });

  testWidgets('a new one replaces the old', (tester) async {
    await pump(tester);
    ToastClosedReason? first;
    toaster.show('One').then((r) => first = r).ignore();
    await tester.pumpAndSettle();
    toaster.show('Two').ignore();
    await tester.pumpAndSettle();
    expect(first, ToastClosedReason.replaced);
    expect(find.text('One'), findsNothing);
    expect(find.text('Two'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('a flick up or a tap sends it away', (tester) async {
    await pump(tester);
    ToastClosedReason? reason;
    toaster.show('Swipe me').then((r) => reason = r).ignore();
    await tester.pumpAndSettle();
    await tester.drag(find.text('Swipe me'), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(reason, ToastClosedReason.dismissed);
    expect(find.text('Swipe me'), findsNothing);

    toaster.show('Tap me').ignore();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tap me'));
    await tester.pumpAndSettle();
    expect(find.text('Tap me'), findsNothing);
  });

  testWidgets('a small drag springs back', (tester) async {
    await pump(tester);
    toaster.show('Stay').ignore();
    await tester.pumpAndSettle();
    await tester.timedDrag(
      find.text('Stay'),
      const Offset(0, -36),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(find.text('Stay'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('errors get the warning badge, not a tick', (tester) async {
    await pump(tester);
    toaster.show('No connection', kind: ToastKind.error).ignore();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.priority_high_rounded), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is TickPainter,
      ),
      findsNothing,
    );
    toaster.hide();
    await tester.pumpAndSettle();
  });

  testWidgets('with reduce motion the tick is drawn at once', (tester) async {
    await pump(tester, still: true);
    toaster.show('Saved').ignore();
    await tester.pump();
    expect(tickProgress(tester), 1);
    toaster.hide();
    await tester.pump();
    expect(find.text('Saved'), findsNothing);
  });

  testWidgets('screen readers hear it', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    toaster.show('Folder created').ignore();
    await tester.pumpAndSettle();
    final node = tester.getSemantics(find.text('Folder created'));
    var n = node;
    while (!n.getSemanticsData().flagsCollection.isLiveRegion) {
      n = n.parent!;
    }
    expect(n.label, contains('Folder created'));
    toaster.hide();
    await tester.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('right to left puts the action on the left', (tester) async {
    await pump(tester, direction: TextDirection.rtl);
    toaster.show('حذف', actionLabel: 'Undo').ignore();
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.text('Undo')).dx,
      lessThan(tester.getCenter(find.text('حذف')).dx),
    );
    toaster.hide();
    await tester.pumpAndSettle();
  });
}
