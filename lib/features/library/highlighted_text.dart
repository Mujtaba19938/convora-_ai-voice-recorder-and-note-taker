import 'package:convora/theme/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// [text] with [ranges] picked out: bold on a brand tint, so the match
/// isn't marked by colour alone.
List<InlineSpan> highlightSpans(
  BuildContext context,
  String text,
  List<TextRange> ranges, {
  int? current,
}) {
  final tokens = AppTokens.of(context);
  final spans = <InlineSpan>[];
  var at = 0;
  for (final (i, r) in ranges.indexed) {
    if (r.start < at || r.end > text.length) continue;
    if (r.start > at) spans.add(TextSpan(text: text.substring(at, r.start)));
    spans.add(
      TextSpan(
        text: text.substring(r.start, r.end),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          backgroundColor: tokens.brand.withValues(
            alpha: i == current ? 0.45 : 0.18,
          ),
        ),
      ),
    );
    at = r.end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return spans;
}

/// A [Text] with search matches highlighted; plain when [ranges] is empty.
class HighlightedText extends StatelessWidget {
  const new(this.text, {this.ranges = const [], this.style, super.key});

  final String text;
  final List<TextRange> ranges;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (ranges.isEmpty) return Text(text, style: style);
    return Text.rich(
      TextSpan(children: highlightSpans(context, text, ranges)),
      style: style,
    );
  }
}
