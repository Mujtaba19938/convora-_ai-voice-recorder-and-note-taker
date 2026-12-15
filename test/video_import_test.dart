import 'dart:convert';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/chat_controller.dart';
import 'package:convora/features/library/audio_import.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:convora/features/library/styled_notes.dart';
import 'package:convora/features/library/video_frames.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  RecordingsRepository repo() => container.read(recordingsProvider.notifier);
  AudioImporter importer() => container.read(audioImporterProvider);

  setUp(() {
    fakes = Fakes();
    container = ProviderContainer(overrides: fakes.overrides);
    addTearDown(container.dispose);
    container.read(recordingsProvider);
  });

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await pumpEventQueue();
    }
  }

  group('when to take stills', () {
    test('about one a minute, between 4 and 12, mid-stretch', () {
      expect(videoFrameTimes(Duration.zero), isEmpty);
      expect(videoFrameTimes(const Duration(seconds: 40)), [
        const Duration(seconds: 5),
        const Duration(seconds: 15),
        const Duration(seconds: 25),
        const Duration(seconds: 35),
      ]);
      expect(videoFrameTimes(const Duration(minutes: 9)), hasLength(9));
      final hour = videoFrameTimes(const Duration(hours: 1));
      expect(hour, hasLength(maxVideoFrames));
      expect(hour.first, const Duration(milliseconds: 150000));
      expect(hour.last, lessThan(const Duration(hours: 1)));
    });

    test('MP4, MOV and video types count as possible videos', () {
      expect(maybeVideo(const SharedFile('/c/clip.MOV')), isTrue);
      expect(maybeVideo(const SharedFile('/c/lecture.mp4')), isTrue);
      expect(
        maybeVideo(const SharedFile('/c/x', mimeType: 'video/3gpp')),
        isTrue,
      );
      expect(maybeVideo(const SharedFile('/c/note.m4a')), isFalse);
      expect(maybeVideo(const SharedFile('/c/PTT.opus')), isFalse);
    });
  });

  group('a shared video', () {
    test('keeps its sound and stills, then is transcribed and summarized '
        'with them', () async {
      fakes.video.length = const Duration(minutes: 5);
      final result = await importer().import(
        const SharedFile('/cache/lecture.mp4', mimeType: 'video/mp4'),
      );
      expect(result, isA<Imported>().having((r) => r.video, 'video', isTrue));
      final id = (result as Imported).id;
      await settle();

      final r = repo().byId(id)!;
      expect(r.video, isTrue);
      expect(r.name, startsWith('Video'));
      expect(r.duration, const Duration(minutes: 5));
      expect(r.filePath, endsWith('.m4a'));
      expect(fakes.video.audioOuts, [r.filePath]);
      expect(r.frames.map((f) => f.at), videoFrameTimes(r.duration));
      expect(fakes.files.files, hasLength(5));
      // The stills go to the AI with the transcript.
      expect(fakes.ai.calls, ['transcribe:${r.filePath}', 'summarize']);
      final sent = fakes.ai.summarizedFrames.single;
      expect(sent.map((f) => f.at), r.frames.map((f) => f.at));
      expect(sent.first.jpeg, [0xFF, 0xD8, 30]);
      expect(r.aiStatus, AiStatus.done);
    });

    test('without sound: the stills alone are summarized', () async {
      fakes.video.hasAudio = false;
      final result = await importer().import(
        const SharedFile('/cache/screen.mp4', mimeType: 'video/mp4'),
      );
      final id = (result as Imported).id;
      await settle();
      final r = repo().byId(id)!;
      expect(r.filePath, isNull);
      expect(r.transcript, '');
      expect(fakes.video.audioOuts, isEmpty);
      expect(fakes.ai.calls, ['summarize']);
      expect(fakes.ai.summarized.single, '');
      expect(fakes.ai.summarizedFrames.single, hasLength(4));
      expect(r.aiStatus, AiStatus.done);
    });

    test('an MP4 with no picture is an audio file', () async {
      fakes.video.hasVideo = false;
      final result = await importer().import(const SharedFile('/c/song.mp4'));
      final r = repo().byId((result as Imported).id)!;
      expect(result.video, isFalse);
      expect(r.video, isFalse);
      expect(r.frames, isEmpty);
      expect(r.filePath, endsWith('.mp4'));
    });

    test("a video that can't be read is turned down", () async {
      fakes.video.readable = false;
      final result = await importer().import(
        const SharedFile('/c/broken.mov', mimeType: 'video/quicktime'),
      );
      expect(result, isA<ImportUnsupported>());
      expect(repo().state, isEmpty);
    });

    test("when the sound can't be taken, nothing is added", () async {
      fakes.video.audioFails = true;
      final result = await importer().import(
        const SharedFile('/c/clip.mp4', mimeType: 'video/mp4'),
      );
      expect(result, isA<ImportFailed>());
      expect(repo().state, isEmpty);
      expect(fakes.store.deletedAudio, hasLength(1));
    });
  });

  group('the stills', () {
    Future<String> importVideo() async {
      final result = await importer().import(
        const SharedFile('/c/talk.mp4', mimeType: 'video/mp4'),
      );
      await settle();
      return (result as Imported).id;
    }

    test('go with notes and with a chat about the recording', () async {
      final id = await importVideo();
      await container
          .read(noteMakerProvider.notifier)
          .make(id, NoteStyle.lecture);
      expect(fakes.ai.noteRequests.single.frames, hasLength(4));

      container.read(chatProvider.notifier).focusOn(id);
      container.read(chatProvider.notifier).send('What was shown?');
      await settle();
      expect(fakes.ai.chatRequests.single.frames, hasLength(4));
    });

    test('are saved on the recording but stay off the backup', () async {
      final id = await importVideo();
      final r = repo().byId(id)!;
      final json = r.toJson();
      expect(json['video'], isTrue);
      expect(json['frames'], hasLength(4));
      final back = Recording.fromJson(
        jsonDecode(jsonEncode(json)) as Map<String, Object?>,
      );
      expect(back.frames, r.frames);
      expect(back.video, isTrue);
      expect(r.toCloudJson().containsKey('frames'), isFalse);
      expect(r.toCloudJson()['video'], isTrue);
    });

    test('are deleted with the recording', () async {
      final id = await importVideo();
      expect(fakes.files.files, hasLength(4));
      repo().remove(id);
      await settle();
      expect(fakes.files.files, isEmpty);
    });

    test('are sent as the server expects', () {
      final json = aiFramesJson([
        (at: const Duration(milliseconds: 65500), jpeg: utf8.encode('jpg')),
      ]);
      expect(json, [
        {'atSec': 65.5, 'data': base64Encode(utf8.encode('jpg'))},
      ]);
    });
  });

  test('a plain voice note still works as before', () async {
    final result = await importer().import(
      const SharedFile('/cache/PTT.opus', mimeType: 'audio/ogg'),
    );
    expect(result, isA<Imported>().having((r) => r.video, 'video', isFalse));
    expect(fakes.video.audioOuts, isEmpty);
    await settle();
    expect(fakes.ai.summarizedFrames.single, isEmpty);
  });
}
