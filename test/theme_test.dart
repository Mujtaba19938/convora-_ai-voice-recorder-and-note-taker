import 'package:convora/theme/app_theme.dart';
import 'package:convora/theme/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}

void main() {
  group('switches that are off', () {
    for (final (name, theme, card) in [
      ('dark', AppTheme.dark(), Palette.night700),
      ('light', AppTheme.light(), Palette.white),
    ]) {
      test('stand out from the cards in $name mode', () {
        final s = theme.switchTheme;
        final thumb = s.thumbColor!.resolve({})!;
        final outline = s.trackOutlineColor!.resolve({})!;
        expect(_contrast(thumb, card), greaterThan(3));
        expect(_contrast(outline, card), greaterThan(3));
      });
    }

    test('leave the on and disabled looks to Material', () {
      final s = AppTheme.dark().switchTheme;
      expect(s.thumbColor!.resolve({WidgetState.selected}), isNull);
      expect(s.trackColor!.resolve({WidgetState.selected}), isNull);
      expect(s.thumbColor!.resolve({WidgetState.disabled}), isNull);
    });
  });
}
