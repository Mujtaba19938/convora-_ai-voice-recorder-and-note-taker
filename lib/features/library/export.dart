// The .docx parts are XML split over lines, joined with no space between.
// ignore_for_file: missing_whitespace_between_adjacent_strings
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/l10n/generated/app_localizations.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

/// What goes into an export.
enum ExportContent { summary, transcript, both }

/// The file an export is written as.
enum ExportFormat {
  pdf('pdf', 'application/pdf'),
  word(
    'docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ),
  text('txt', 'text/plain');

  new(this.extension, this.mimeType);

  final String extension;
  final String mimeType;
}

/// One piece of an exported document.
sealed class ExportBlock {
  const new(this.text);

  final String text;
}

class ExportHeading extends ExportBlock {
  const new(super.text);
}

class ExportParagraph extends ExportBlock {
  const new(super.text);
}

class ExportBullet extends ExportBlock {
  const new(super.text);
}

class ExportTodo extends ExportBlock {
  const new(super.text, {required this.done});

  final bool done;
}

/// A recording laid out for export, before it's a PDF, Word or text file.
@immutable
class ExportDocument {
  const new({
    required this.title,
    required this.subtitle,
    required this.blocks,
  });

  final String title;

  /// The date and length, under the title.
  final String subtitle;
  final List<ExportBlock> blocks;
}

/// Lays out [recording]'s [content]. [subtitle] is its date and length,
/// already formatted for the reader.
ExportDocument buildExportDocument(
  Recording recording,
  ExportContent content,
  AppLocalizations l, {
  required String subtitle,
}) {
  final summary = recording.summary;
  final title = recording.displayTitle;
  final blocks = <ExportBlock>[];
  if (content != ExportContent.transcript && summary != null) {
    if (content == ExportContent.both) blocks.add(ExportHeading(l.summary));
    if (summary.overview.trim().isNotEmpty) {
      blocks.add(ExportParagraph(summary.overview.trim()));
    }
    if (summary.keyPoints.isNotEmpty) {
      blocks.add(ExportHeading(l.keyPoints));
      for (final p in summary.keyPoints) {
        blocks.add(ExportBullet(p));
      }
    }
    if (summary.actionItems.isNotEmpty) {
      blocks.add(ExportHeading(l.todosTitle));
      for (final t in summary.actionItems) {
        blocks.add(ExportTodo(t.text, done: t.done));
      }
    }
  }
  final transcript = recording.transcript?.trim() ?? '';
  if (content != ExportContent.summary && transcript.isNotEmpty) {
    blocks.add(ExportHeading(l.transcript));
    for (final line in transcript.split('\n')) {
      if (line.trim().isNotEmpty) blocks.add(ExportParagraph(line.trim()));
    }
  }
  return ExportDocument(title: title, subtitle: subtitle, blocks: blocks);
}

final _arabicScript = RegExp('[؀-ۿݐ-ݿࢠ-ࣿﭐ-﷿ﹰ-﻿]');
final _latin = RegExp('[A-Za-z]');

/// Whether [text] reads right to left: its first letter is Arabic script
/// (Urdu or Arabic).
bool isRtlText(String text) {
  for (final rune in text.runes) {
    final c = String.fromCharCode(rune);
    if (_arabicScript.hasMatch(c)) return true;
    if (_latin.hasMatch(c)) return false;
  }
  return false;
}

/// A name the file systems on both ends accept, from [name].
String exportFileName(String name, ExportFormat format) =>
    '${safeFileName(name)}.${format.extension}';

/// [name] without the characters file names can't have, cut to fit.
String safeFileName(String name) {
  final safe = name
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final cut = safe.length > 60 ? safe.substring(0, 60).trim() : safe;
  return cut.isEmpty ? 'Convora' : cut;
}

/// The document as plain text.
String exportText(ExportDocument doc) {
  final out = StringBuffer()
    ..writeln(doc.title)
    ..writeln(doc.subtitle);
  for (final b in doc.blocks) {
    switch (b) {
      case ExportHeading():
        out
          ..writeln()
          ..writeln(b.text.toUpperCase());
      case ExportParagraph():
        out
          ..writeln()
          ..writeln(b.text);
      case ExportBullet():
        out.writeln('• ${b.text}');
      case ExportTodo():
        out.writeln('${b.done ? '☑' : '☐'} ${b.text}');
    }
  }
  return out.toString();
}

String _xml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// The document as a Word (.docx) file.
Uint8List exportDocx(ExportDocument doc) {
  String para(
    String text, {
    int size = 22,
    bool bold = false,
    String? color,
    int after = 120,
    String? prefix,
  }) {
    final rtl = isRtlText(text);
    final run = StringBuffer('<w:rPr>');
    if (bold) run.write('<w:b/><w:bCs/>');
    if (color != null) run.write('<w:color w:val="$color"/>');
    run.write('<w:sz w:val="$size"/><w:szCs w:val="$size"/>');
    if (rtl) run.write('<w:rtl/>');
    run.write('</w:rPr>');
    return '<w:p><w:pPr>${rtl ? '<w:bidi/>' : ''}'
        '<w:spacing w:after="$after"/></w:pPr>'
        '<w:r>$run<w:t xml:space="preserve">'
        '${_xml('${prefix ?? ''}$text')}</w:t></w:r></w:p>';
  }

  final body = StringBuffer()
    ..write(para(doc.title, size: 36, bold: true, color: '2F5D4E', after: 60))
    ..write(para(doc.subtitle, size: 20, color: '6B6B6B', after: 240));
  for (final b in doc.blocks) {
    body.write(switch (b) {
      ExportHeading() => para(b.text, size: 26, bold: true, after: 80),
      ExportParagraph() => para(b.text),
      ExportBullet() => para(b.text, prefix: '• ', after: 60),
      ExportTodo() => para(b.text, prefix: b.done ? '☑ ' : '☐ ', after: 60),
    });
  }

  const ns = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  final document =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="$ns"><w:body>$body'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134"'
      ' w:header="0" w:footer="0" w:gutter="0"/></w:sectPr>'
      '</w:body></w:document>';
  const types =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/'
      'content-types">'
      '<Default Extension="rels" ContentType="application/'
      'vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/'
      'vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '</Types>';
  const rels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/'
      'relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/'
      'officeDocument/2006/relationships/officeDocument"'
      ' Target="word/document.xml"/>'
      '</Relationships>';
  final archive = Archive()
    ..addFile(ArchiveFile.string('[Content_Types].xml', types))
    ..addFile(ArchiveFile.string('_rels/.rels', rels))
    ..addFile(ArchiveFile.bytes('word/document.xml', utf8.encode(document)));
  return ZipEncoder().encodeBytes(archive);
}

/// The fonts a PDF export uses: Outfit for Latin text, Noto Naskh Arabic
/// for Urdu and Arabic.
@immutable
class ExportFonts {
  const new({
    required this.regular,
    required this.bold,
    required this.arabic,
    required this.arabicBold,
  });

  final pw.Font regular;
  final pw.Font bold;
  final pw.Font arabic;
  final pw.Font arabicBold;

  static Future<ExportFonts> load([AssetBundle? bundle]) async {
    final assets = bundle ?? rootBundle;
    Future<pw.Font> font(String name) async =>
        pw.Font.ttf(await assets.load('assets/fonts/$name.ttf'));
    return ExportFonts(
      regular: await font('Outfit-400'),
      bold: await font('Outfit-600'),
      arabic: await font('NotoNaskhArabic-Regular'),
      arabicBold: await font('NotoNaskhArabic-Bold'),
    );
  }
}

/// The document as a PDF.
Future<Uint8List> exportPdf(ExportDocument doc, ExportFonts fonts) {
  const brand = PdfColor.fromInt(0xFF2F5D4E);
  const muted = PdfColor.fromInt(0xFF6B6B6B);

  pw.Widget line(
    String text, {
    double size = 11,
    bool bold = false,
    PdfColor? color,
    double after = 6,
    String? marker,
  }) {
    final rtl = isRtlText(text);
    final direction = rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final style = pw.TextStyle(
      font: rtl
          ? (bold ? fonts.arabicBold : fonts.arabic)
          : (bold ? fonts.bold : fonts.regular),
      fontFallback: rtl
          ? [if (bold) fonts.bold else fonts.regular]
          : [if (bold) fonts.arabicBold else fonts.arabic],
      fontSize: size,
      color: color,
      lineSpacing: rtl ? 4 : 2,
    );
    final body = pw.Text(text, style: style, textDirection: direction);
    return pw.Padding(
      padding: pw.EdgeInsets.only(bottom: after),
      child: marker == null
          ? pw.Align(
              alignment: rtl ? pw.Alignment.topRight : pw.Alignment.topLeft,
              child: body,
            )
          : pw.Directionality(
              textDirection: direction,
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(
                    width: 16,
                    child: pw.Text(
                      marker,
                      style: pw.TextStyle(font: fonts.bold, fontSize: size),
                    ),
                  ),
                  pw.Expanded(child: body),
                ],
              ),
            ),
    );
  }

  final pdf = pw.Document(title: doc.title, creator: 'Convora')
    ..addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(48),
        build: (context) => [
          line(doc.title, size: 20, bold: true, color: brand, after: 2),
          line(doc.subtitle, size: 10, color: muted, after: 14),
          for (final b in doc.blocks)
            switch (b) {
              ExportHeading() => pw.Padding(
                padding: const pw.EdgeInsets.only(top: 8),
                child: line(b.text, size: 13, bold: true, color: brand),
              ),
              ExportParagraph() => line(b.text),
              ExportBullet() => line(b.text, marker: '•', after: 3),
              ExportTodo() => line(
                b.text,
                marker: b.done ? 'x' : '–',
                after: 3,
                color: b.done ? muted : null,
              ),
            },
        ],
      ),
    );
  return pdf.save();
}

/// Builds the export file for [doc] in [format].
Future<Uint8List> exportBytes(
  ExportDocument doc,
  ExportFormat format, {
  Future<ExportFonts> Function()? fonts,
}) async => switch (format) {
  ExportFormat.pdf => await exportPdf(doc, await (fonts ?? ExportFonts.load)()),
  ExportFormat.word => exportDocx(doc),
  ExportFormat.text => Uint8List.fromList(utf8.encode(exportText(doc))),
};

/// Hands files to the phone's share sheet.
abstract interface class ShareService {
  /// Shares [bytes] as a file called [fileName].
  Future<void> shareBytes(Uint8List bytes, String fileName, String mimeType);

  /// Shares the file at [path].
  Future<void> shareFile(String path, {String? mimeType});

  /// Asks where to save a copy of the file at [path], called [fileName].
  /// False when the person backs out.
  Future<bool> saveFile(String path, String fileName, String mimeType);
}

class SharePlusShareService implements ShareService {
  const new();

  @override
  Future<void> shareBytes(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/exports');
    // Only the latest export is kept around.
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await shareFile(file.path, mimeType: mimeType);
  }

  @override
  Future<void> shareFile(String path, {String? mimeType}) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path, mimeType: mimeType)]),
    );
  }

  @override
  Future<bool> saveFile(String path, String fileName, String mimeType) async {
    final file = XFile(path);
    // In pieces where possible: an hour of audio is a lot to hold at once.
    final saved = FilePicker.supportsSaveFileFromStream
        ? await FilePicker.saveFileFromStream(
            fileName: fileName,
            data: file.openRead(),
            mimeType: mimeType,
          )
        : await FilePicker.saveFile(
            fileName: fileName,
            bytes: await file.readAsBytes(),
            mimeType: mimeType,
          );
    return saved != null;
  }
}

/// Test double that records what was shared.
class FakeShareService implements ShareService {
  final shared = <({String name, Uint8List? bytes, String? mimeType})>[];

  @override
  Future<void> shareBytes(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async => shared.add((name: fileName, bytes: bytes, mimeType: mimeType));

  @override
  Future<void> shareFile(String path, {String? mimeType}) async =>
      shared.add((name: path, bytes: null, mimeType: mimeType));

  final saved = <({String path, String name, String mimeType})>[];

  /// What [saveFile] answers: false is backing out of the save screen.
  bool saves = true;

  @override
  Future<bool> saveFile(String path, String fileName, String mimeType) async {
    if (saves) saved.add((path: path, name: fileName, mimeType: mimeType));
    return saves;
  }
}

final shareServiceProvider = Provider<ShareService>(
  (ref) => const SharePlusShareService(),
);
