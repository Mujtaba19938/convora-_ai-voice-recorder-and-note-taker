import 'dart:async';

import 'package:convora/features/ai/ai_models.dart';
import 'package:convora/features/ai/ai_processor.dart';
import 'package:convora/features/library/recordings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Fakes fakes;
  late ProviderContainer container;

  RecordingsRepository repo() => container.read(recordingsProvider.notifier);
  AiProcessor processor() => container.read(aiProcessorProvider.notifier);
  Recording only() => container.read(recordingsProvider).single;

  setUp(() {
    fakes = Fakes();
    container = ProviderContainer(overrides: fakes.overrides);
    addTearDown(container.dispose);
    container.read(recordingsProvider);
  });

  String addOne() => repo().add(
    name: 'Standup',
    duration: const Duration(minutes: 3),
    filePath: '/a.m4a',
  );

  test('goes transcribing → summarizing → done and saves both', () async {
    final id = addOne();
    final gate = fakes.ai.gate = Completer<void>();
    final run = processor().process(id);

    await Future<void>.delayed(Duration.zero);
    expect(only().aiStatus, AiStatus.transcribing);
    expect(container.read(aiProcessorProvider), {id});

    gate.complete();
    await run;
    expect(only().aiStatus, AiStatus.done);
    expect(only().transcript, 'We agreed to ship the beta on Friday.');
    expect(only().summary?.keyPoints, ['Beta ships Friday']);
    expect(only().aiError, isNull);
    expect(container.read(aiProcessorProvider), isEmpty);

    await repo().flush();
    expect(fakes.store.saved.single.summary?.title, 'Beta launch plan');
  });

  test('a transcription failure is saved on the recording', () async {
    final id = addOne();
    fakes.ai.transcribeError = const AiNotConfigured();
    await processor().process(id);

    expect(only().aiStatus, AiStatus.failed);
    expect(only().aiError, contains("isn't set up"));
    expect(only().transcript, isNull);
  });

  test('a summary failure keeps the transcript; retry skips it', () async {
    final id = addOne();
    fakes.ai.summarizeError = const AiServerFailure('Summary failed.');
    await processor().process(id);
    expect(only().aiStatus, AiStatus.failed);
    expect(only().transcript, isNotNull);

    await processor().process(id);
    expect(only().aiStatus, AiStatus.done);
    expect(fakes.ai.calls, ['transcribe:/a.m4a', 'summarize', 'summarize']);
  });

  test('empty speech fails without calling the summarizer', () async {
    final id = addOne();
    fakes.ai.transcript = '  ';
    await processor().process(id);

    expect(only().aiStatus, AiStatus.failed);
    expect(only().aiError, 'No speech was found in this recording.');
    expect(fakes.ai.calls, ['transcribe:/a.m4a']);
  });

  test('a second call while running does nothing', () async {
    final id = addOne();
    final gate = fakes.ai.gate = Completer<void>();
    final first = processor().process(id);
    final second = processor().process(id);
    gate.complete();
    await Future.wait([first, second]);

    expect(fakes.ai.calls, ['transcribe:/a.m4a', 'summarize']);
  });

  test('a recording deleted mid-run is not resurrected', () async {
    final id = addOne();
    final gate = fakes.ai.gate = Completer<void>();
    final run = processor().process(id);
    await Future<void>.delayed(Duration.zero);
    repo().remove(id);
    gate.complete();
    await run;

    expect(container.read(recordingsProvider), isEmpty);
  });
}
