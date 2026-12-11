import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

/// The legal pages bundled with the app, from the `legal/` folder that is
/// also published on the web, so the in-app text and the web pages match.
enum LegalDoc {
  privacy('privacy', 'legal/privacy.html'),
  terms('terms', 'legal/terms.html'),
  deleteAccount('delete-account', 'legal/delete-account.html');

  new(this.slug, this.asset);

  /// The route segment: `/legal/<slug>`.
  final String slug;
  final String asset;

  static LegalDoc fromSlug(String? slug) =>
      values.firstWhere((d) => d.slug == slug, orElse: () => privacy);

  /// The page a link inside a legal page points to, or null for any other
  /// link (email, outside sites, the index page).
  static LegalDoc? fromHref(String href) => switch (href) {
    'privacy.html' => privacy,
    'terms.html' => terms,
    'delete-account.html' => deleteAccount,
    _ => null,
  };
}

/// A piece of text with one style.
class LegalRun {
  const new(this.text, {this.bold = false, this.italic = false, this.href});

  final String text;
  final bool bold;
  final bool italic;
  final String? href;

  LegalRun withText(String t) =>
      LegalRun(t, bold: bold, italic: italic, href: href);
}

sealed class LegalBlock {
  const new();
}

class LegalHeading extends LegalBlock {
  const new(this.level, this.text);

  /// 1 for the page title, 2 for sections, 3 for sub-sections.
  final int level;
  final String text;
}

class LegalParagraph extends LegalBlock {
  const new(this.runs, {this.muted = false});

  final List<LegalRun> runs;

  /// The "Last updated" line.
  final bool muted;

  String get text => runs.map((r) => r.text).join();
}

class LegalList extends LegalBlock {
  const new(this.items, {required this.numbered});

  final List<List<LegalRun>> items;
  final bool numbered;
}

/// A highlighted box, such as "The short version".
class LegalCard extends LegalBlock {
  const new(this.children);

  final List<LegalBlock> children;
}

/// A table; the first row holds the column names.
class LegalTable extends LegalBlock {
  const new(this.rows);

  final List<List<String>> rows;
}

/// The readable content of a legal page: what is inside `<main>`, without
/// the logo header and the footer links.
List<LegalBlock> parseLegalDocument(String source) {
  final main = html.parse(source).querySelector('main');
  if (main == null) return const [];
  return _blocks(main.nodes);
}

List<LegalBlock> _blocks(List<dom.Node> nodes) {
  final out = <LegalBlock>[];
  var loose = <dom.Node>[];
  void flushLoose() {
    final runs = _runs(loose);
    if (runs.isNotEmpty) out.add(LegalParagraph(runs));
    loose = [];
  }

  for (final node in nodes) {
    if (node is! dom.Element) {
      if (node is dom.Text) loose.add(node);
      continue;
    }
    final tag = node.localName;
    if (const {'strong', 'b', 'em', 'i', 'a', 'span', 'br'}.contains(tag)) {
      loose.add(node);
      continue;
    }
    flushLoose();
    switch (tag) {
      case 'header' || 'footer' || 'nav' || 'script' || 'style':
        break;
      case 'h1' || 'h2' || 'h3':
        final text = _clean(node.text);
        if (text.isNotEmpty) out.add(LegalHeading(int.parse(tag![1]), text));
      case 'p':
        final runs = _runs(node.nodes);
        if (runs.isNotEmpty) {
          out.add(
            LegalParagraph(runs, muted: node.classes.contains('updated')),
          );
        }
      case 'ul' || 'ol':
        final items = [
          for (final li in node.children.where((c) => c.localName == 'li'))
            _runs(li.nodes),
        ].where((r) => r.isNotEmpty).toList();
        if (items.isNotEmpty) {
          out.add(LegalList(items, numbered: tag == 'ol'));
        }
      case 'table':
        final rows = [
          for (final tr in node.querySelectorAll('tr'))
            [
              for (final cell in tr.children)
                if (cell.localName == 'td' || cell.localName == 'th')
                  _clean(cell.text),
            ],
        ].where((r) => r.isNotEmpty).toList();
        if (rows.isNotEmpty) out.add(LegalTable(rows));
      case 'div' when node.classes.contains('card'):
        final children = _blocks(node.nodes);
        if (children.isNotEmpty) out.add(LegalCard(children));
      default:
        out.addAll(_blocks(node.nodes));
    }
  }
  flushLoose();
  return out;
}

/// Inline content as styled runs, with whitespace collapsed as a browser
/// would and trimmed at both ends.
List<LegalRun> _runs(List<dom.Node> nodes) {
  final runs = <LegalRun>[];
  void walk(
    List<dom.Node> nodes, {
    bool bold = false,
    bool italic = false,
    String? href,
  }) {
    for (final n in nodes) {
      if (n is dom.Text) {
        final t = n.text.replaceAll(RegExp(r'\s+'), ' ');
        if (t.isNotEmpty) {
          runs.add(LegalRun(t, bold: bold, italic: italic, href: href));
        }
      } else if (n is dom.Element) {
        switch (n.localName) {
          case 'br':
            runs.add(LegalRun('\n', bold: bold, italic: italic, href: href));
          case 'strong' || 'b':
            walk(n.nodes, bold: true, italic: italic, href: href);
          case 'em' || 'i':
            walk(n.nodes, bold: bold, italic: true, href: href);
          case 'a':
            walk(
              n.nodes,
              bold: bold,
              italic: italic,
              href: n.attributes['href'] ?? href,
            );
          default:
            walk(n.nodes, bold: bold, italic: italic, href: href);
        }
      }
    }
  }

  walk(nodes);
  // Join neighbouring spaces and trim the ends.
  final out = <LegalRun>[];
  for (final r in runs) {
    var text = r.text;
    final prevEndsSpace =
        out.isEmpty || out.last.text.endsWith(' ') || out.last.text == '\n';
    if (prevEndsSpace) text = text.replaceFirst(RegExp('^ '), '');
    if (text.isEmpty) continue;
    out.add(r.withText(text));
  }
  while (out.isNotEmpty && out.last.text.trimRight().isEmpty) {
    out.removeLast();
  }
  if (out.isNotEmpty) {
    out[out.length - 1] = out.last.withText(out.last.text.trimRight());
  }
  return out;
}

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
