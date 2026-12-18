import 'dart:ui' show TextRange;

import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter/foundation.dart';

/// Where in a recording a search found its first match.
enum SearchField { name, summary, todos, transcript }

/// Text folded for matching, with each folded unit's index in the original.
typedef Folded = ({String text, List<int> source});

/// Arabic and Urdu marks that don't change a word: harakat, the superscript
/// alef, Quranic marks and tatweel.
bool _ignored(int unit) =>
    (unit >= 0x064B && unit <= 0x065F) ||
    unit == 0x0670 ||
    (unit >= 0x06D6 && unit <= 0x06ED) ||
    unit == 0x0640;

/// Letters typed differently on Arabic and Urdu keyboards, folded to one.
const _fold = {
  0x0623: 0x0627, // أ → ا
  0x0625: 0x0627, // إ → ا
  0x0622: 0x0627, // آ → ا
  0x064A: 0x06CC, // ي → ی
  0x0649: 0x06CC, // ى → ی
  0x0643: 0x06A9, // ك → ک
  0x06C1: 0x0647, // ہ → ه
  0x0629: 0x0647, // ة → ه
};

/// Lowercases [text], drops diacritics and folds letter variants, keeping
/// where each unit came from so matches map back to the original.
Folded normalizeForSearch(String text) {
  final out = StringBuffer();
  final source = <int>[];
  for (var i = 0; i < text.length; i++) {
    final unit = text.codeUnitAt(i);
    if (_ignored(unit)) continue;
    final folded = _fold[unit];
    final lower = folded != null
        ? String.fromCharCode(folded)
        : text[i].toLowerCase();
    out.write(lower);
    for (var j = 0; j < lower.length; j++) {
      source.add(i);
    }
  }
  return (text: out.toString(), source: source);
}

/// The words of [query], folded; empty when it's too short to search.
List<String> queryWords(String query) {
  final words = [
    for (final w in normalizeForSearch(query).text.split(RegExp(r'\s+')))
      if (w.isNotEmpty) w,
  ];
  if (words.join().length < 2) return const [];
  return words;
}

/// Every place a word of [query] appears in [text], in order and merged
/// where they overlap.
List<TextRange> findMatches(String text, String query) =>
    _matches(text, queryWords(query));

List<TextRange> _matches(String text, List<String> words) {
  if (words.isEmpty || text.isEmpty) return const [];
  final folded = normalizeForSearch(text);
  final found = <TextRange>[];
  for (final w in words) {
    var from = 0;
    while (true) {
      final at = folded.text.indexOf(w, from);
      if (at < 0) break;
      final end = at + w.length;
      found.add(
        TextRange(start: folded.source[at], end: folded.source[end - 1] + 1),
      );
      from = end;
    }
  }
  found.sort((a, b) => a.start.compareTo(b.start));
  final merged = <TextRange>[];
  for (final r in found) {
    if (merged.isNotEmpty && r.start <= merged.last.end) {
      final last = merged.removeLast();
      merged.add(
        TextRange(start: last.start, end: r.end > last.end ? r.end : last.end),
      );
    } else {
      merged.add(r);
    }
  }
  return merged;
}

/// One recording that matches a search.
@immutable
class SearchHit {
  const new({
    required this.recording,
    required this.field,
    required this.snippet,
    required this.ranges,
    required this.matches,
  });

  final Recording recording;

  /// Where the first match is.
  final SearchField field;

  /// Text around the first match, with "…" where it was cut.
  final String snippet;

  /// The matches within [snippet].
  final List<TextRange> ranges;

  /// How many matches the recording has in all.
  final int matches;
}

/// The texts searched in a recording, field by field.
List<(SearchField, String)> _fields(Recording r) {
  final s = r.summary;
  return [
    (SearchField.name, r.name),
    if (s != null && s.title.isNotEmpty) (SearchField.name, s.title),
    if (s != null) ...[
      (SearchField.summary, s.overview),
      (SearchField.summary, s.keyPoints.join(' · ')),
      (SearchField.todos, [for (final a in s.actionItems) a.text].join(' · ')),
    ],
    if (r.transcript case final t?) (SearchField.transcript, t),
    if (r.originalTranscript case final t?) (SearchField.transcript, t),
    if (r.translation case final t?) (SearchField.transcript, t),
  ];
}

/// Recordings in which every word of [query] appears, best first: matches
/// in the name or title, then more matches, then newer.
List<SearchHit> searchRecordings(List<Recording> recordings, String query) {
  final words = queryWords(query);
  if (words.isEmpty) return const [];
  final hits = <SearchHit>[];
  for (final r in recordings) {
    final fields = _fields(r);
    final all = normalizeForSearch(fields.map((f) => f.$2).join('\n')).text;
    if (!words.every(all.contains)) continue;
    SearchHit? hit;
    var total = 0;
    for (final (field, text) in fields) {
      final ranges = _matches(text, words);
      total += ranges.length;
      if (hit == null && ranges.isNotEmpty) {
        final (snippet, inSnippet) = _snippet(text, ranges);
        hit = SearchHit(
          recording: r,
          field: field,
          snippet: snippet,
          ranges: inSnippet,
          matches: 0,
        );
      }
    }
    if (hit == null) continue;
    hits.add(
      SearchHit(
        recording: r,
        field: hit.field,
        snippet: hit.snippet,
        ranges: hit.ranges,
        matches: total,
      ),
    );
  }
  hits.sort((a, b) {
    final byField = (a.field == SearchField.name ? 0 : 1).compareTo(
      b.field == SearchField.name ? 0 : 1,
    );
    if (byField != 0) return byField;
    final byCount = b.matches.compareTo(a.matches);
    if (byCount != 0) return byCount;
    return b.recording.createdAt.compareTo(a.recording.createdAt);
  });
  return hits;
}

/// About [context] characters either side of the first match, cut at a
/// space, on one line.
(String, List<TextRange>) _snippet(
  String text,
  List<TextRange> ranges, {
  int context = 40,
}) {
  final first = ranges.first;
  var start = first.start - context;
  var end = first.end + context;
  if (start <= 0) {
    start = 0;
  } else {
    final space = text.indexOf(' ', start);
    if (space >= 0 && space < first.start) start = space + 1;
  }
  if (end >= text.length) {
    end = text.length;
  } else {
    final space = text.lastIndexOf(' ', end);
    if (space > first.end) end = space;
  }
  final lead = start > 0 ? '…' : '';
  final tail = end < text.length ? '…' : '';
  final body = text.substring(start, end).replaceAll('\n', ' ');
  final shift = lead.length - start;
  return (
    '$lead$body$tail',
    [
      for (final r in ranges)
        if (r.start >= start && r.end <= end)
          TextRange(start: r.start + shift, end: r.end + shift),
    ],
  );
}
