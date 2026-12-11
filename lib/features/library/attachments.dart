import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// What an attached file is, which decides how the AI reads it.
enum AttachmentKind { image, pdf, text }

/// The most files one recording can hold on any plan; see
/// `attachmentLimitProvider` for the user's own.
const int maxAttachments = 10;

/// The largest file of each kind that can be attached. Images are shrunk
/// when picked, so this is only hit by unusual ones.
int maxAttachmentBytes(AttachmentKind kind) => switch (kind) {
  AttachmentKind.image => 5 * 1024 * 1024,
  AttachmentKind.pdf => 10 * 1024 * 1024,
  AttachmentKind.text => 400 * 1024,
};

/// The kind and media type a file name's extension stands for, or null
/// when the file can't be attached.
({AttachmentKind kind, String mediaType})? attachmentType(String fileName) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'jpg' || 'jpeg' => (kind: AttachmentKind.image, mediaType: 'image/jpeg'),
    'png' => (kind: AttachmentKind.image, mediaType: 'image/png'),
    'webp' => (kind: AttachmentKind.image, mediaType: 'image/webp'),
    'gif' => (kind: AttachmentKind.image, mediaType: 'image/gif'),
    'pdf' => (kind: AttachmentKind.pdf, mediaType: 'application/pdf'),
    'txt' ||
    'md' ||
    'csv' => (kind: AttachmentKind.text, mediaType: 'text/plain'),
    _ => null,
  };
}

/// Extensions the document picker offers.
const documentExtensions = ['pdf', 'txt', 'md', 'csv'];

/// A photo, screenshot or document kept with a recording.
@immutable
class Attachment {
  const new({
    required this.id,
    required this.name,
    required this.kind,
    required this.mediaType,
    required this.file,
    required this.bytes,
    required this.addedAt,
  });

  /// Null when [json] isn't a usable attachment.
  static Attachment? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final id = json['id'];
    final name = json['name'];
    final file = json['file'];
    final kind = AttachmentKind.values.asNameMap()[json['kind']];
    final mediaType = json['mediaType'];
    if (id is! String ||
        name is! String ||
        file is! String ||
        kind == null ||
        mediaType is! String) {
      return null;
    }
    return Attachment(
      id: id,
      name: name,
      kind: kind,
      mediaType: mediaType,
      file: file,
      bytes: json['bytes'] as int? ?? 0,
      addedAt: DateTime.fromMillisecondsSinceEpoch(
        json['addedAtMs'] as int? ?? 0,
        isUtc: true,
      ).toLocal(),
    );
  }

  final String id;

  /// The file's name as the user picked it.
  final String name;
  final AttachmentKind kind;
  final String mediaType;

  /// The stored file's name in the attachments folder.
  final String file;

  /// The file's size.
  final int bytes;
  final DateTime addedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'mediaType': mediaType,
    'file': file,
    'bytes': bytes,
    'addedAtMs': addedAt.toUtc().millisecondsSinceEpoch,
  };

  @override
  bool operator ==(Object other) =>
      other is Attachment &&
      other.id == id &&
      other.name == name &&
      other.kind == kind &&
      other.mediaType == mediaType &&
      other.file == file &&
      other.bytes == bytes &&
      other.addedAt == addedAt;

  @override
  int get hashCode =>
      Object.hash(id, name, kind, mediaType, file, bytes, addedAt);
}

/// Reads saved attachments, skipping bad entries.
List<Attachment> parseAttachments(Object? json) => [
  if (json is List)
    for (final item in json) ?Attachment.fromJson(item),
];

/// Where attachment files are kept on this device.
abstract interface class AttachmentFiles {
  /// Stores [bytes] under a new name ending in `.[ext]`; returns the name.
  Future<String> save(Uint8List bytes, String ext);

  /// The stored file's contents, or null when it's gone.
  Future<Uint8List?> read(String file);

  /// The stored file's full path, to show or share it; null on web.
  Future<String?> path(String file);

  Future<void> delete(String file);
}

/// `attachments/` in the app documents folder.
class DiskAttachmentFiles implements AttachmentFiles {
  Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/attachments');
  }

  var _count = 0;

  @override
  Future<String> save(Uint8List bytes, String ext) async {
    final dir = await _dir();
    await dir.create(recursive: true);
    final name = '${DateTime.now().microsecondsSinceEpoch}_${_count++}.$ext';
    await File('${dir.path}/$name').writeAsBytes(bytes, flush: true);
    return name;
  }

  @override
  Future<Uint8List?> read(String file) async {
    final f = File('${(await _dir()).path}/$file');
    return f.existsSync() ? await f.readAsBytes() : null;
  }

  @override
  Future<String?> path(String file) async => '${(await _dir()).path}/$file';

  @override
  Future<void> delete(String file) async {
    final f = File('${(await _dir()).path}/$file');
    if (f.existsSync()) await f.delete();
  }
}

/// Test double kept in memory.
class MemoryAttachmentFiles implements AttachmentFiles {
  final files = <String, Uint8List>{};
  var _count = 0;

  @override
  Future<String> save(Uint8List bytes, String ext) async {
    final name = 'file${_count++}.$ext';
    files[name] = bytes;
    return name;
  }

  @override
  Future<Uint8List?> read(String file) async => files[file];

  @override
  Future<String?> path(String file) async => null;

  @override
  Future<void> delete(String file) async => files.remove(file);
}

final attachmentFilesProvider = Provider<AttachmentFiles>(
  (ref) => kIsWeb ? MemoryAttachmentFiles() : DiskAttachmentFiles(),
);

/// A file the user just picked.
typedef PickedFile = ({String name, Uint8List bytes});

/// Where on the phone the user picks a file from.
enum PickSource { photos, camera, documents }

/// The phone's photo library, camera and file browser.
abstract interface class AttachmentPicker {
  /// The files picked, empty when the user backed out.
  Future<List<PickedFile>> pick(PickSource source, {required int limit});
}

class PhoneAttachmentPicker implements AttachmentPicker {
  const new();

  // Big enough to read a slide or a page; small enough to send quickly.
  static const _maxSide = 2000.0;
  static const _quality = 85;

  @override
  Future<List<PickedFile>> pick(PickSource source, {required int limit}) async {
    if (limit < 1) return const [];
    final picker = ImagePicker();
    final List<XFile> files;
    switch (source) {
      case PickSource.photos:
        files = limit == 1
            ? [
                ?await picker.pickImage(
                  source: ImageSource.gallery,
                  maxWidth: _maxSide,
                  maxHeight: _maxSide,
                  imageQuality: _quality,
                ),
              ]
            : await picker.pickMultiImage(
                maxWidth: _maxSide,
                maxHeight: _maxSide,
                imageQuality: _quality,
                limit: limit,
              );
      case PickSource.camera:
        files = [
          ?await picker.pickImage(
            source: ImageSource.camera,
            maxWidth: _maxSide,
            maxHeight: _maxSide,
            imageQuality: _quality,
          ),
        ];
      case PickSource.documents:
        final picked = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: documentExtensions,
        );
        return [
          for (final f in picked.take(limit))
            (name: f.name, bytes: await f.readAsBytes()),
        ];
    }
    return [
      for (final f in files) (name: f.name, bytes: await f.readAsBytes()),
    ];
  }
}

/// Test double that hands back [next] for any source and notes each ask.
class FakeAttachmentPicker implements AttachmentPicker {
  List<PickedFile> next = const [];
  final asked = <PickSource>[];

  @override
  Future<List<PickedFile>> pick(PickSource source, {required int limit}) async {
    asked.add(source);
    return next.take(limit).toList();
  }
}

final attachmentPickerProvider = Provider<AttachmentPicker>(
  (ref) => const PhoneAttachmentPicker(),
);

/// A file sent to the AI with a request.
typedef AiFile = ({String name, String mediaType, Uint8List bytes});

/// The most attachment bytes sent with one request.
const int maxAiFileBytes = 20 * 1024 * 1024;

/// [attachments]' contents for the AI, oldest first, while they fit in
/// [maxAiFileBytes] and the plan's [limit]; files that are gone are left
/// out.
Future<List<AiFile>> aiFiles(
  List<Attachment> attachments,
  AttachmentFiles files, {
  int limit = maxAttachments,
}) async {
  final out = <AiFile>[];
  var used = 0;
  for (final a in attachments) {
    if (used + a.bytes > maxAiFileBytes || out.length >= limit) break;
    final bytes = await files.read(a.file);
    if (bytes == null) continue;
    used += bytes.length;
    out.add((name: a.name, mediaType: a.mediaType, bytes: bytes));
  }
  return out;
}

/// [files] as the AI routes expect them.
List<Map<String, Object?>> aiFilesJson(List<AiFile> files) => [
  for (final f in files)
    {'name': f.name, 'mediaType': f.mediaType, 'data': base64Encode(f.bytes)},
];
