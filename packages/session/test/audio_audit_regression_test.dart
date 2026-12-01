// Astra's regression test, kept as written (AUD-03).
// ignore_for_file: require_trailing_commas

import 'dart:async';
import 'dart:io';

import 'package:contracts/contracts.dart';
import 'package:quran_text/quran_text.dart';
import 'package:session/session.dart';
import 'package:test/test.dart';
import 'package:testing/testing.dart';

void main() {
  test('AUD-03: an exact repetition is not an error in the session result',
      () async {
    final words = switch (ContentJsonSource(
            File('../testing/fixtures/content_p582_583.json')
                .readAsStringSync())
        .loadWords()) {
      Ok(:final value) => value,
      Error(:final error) => throw error,
    };
    final quran = InMemoryQuranText(
        words: words,
        normalizers: [Normalizer.builtIn],
        params: SearchParams.defaults);
    final passage =
        words.where((w) => w.key.surah == 78 && w.key.ayah == 1).toList();
    final tokens = passage
        .map((w) => quran.searchKey(w.key, Normalizer.builtIn.id).value)
        .toList();
    final recognizer =
        FakeSpeechRecognizer(const [], info: scriptedRecognizerInfo);
    final session = ReadingSession(
      recognizer: recognizer,
      audioSource: FakeSessionAudioSource(),
      text: quran,
      normalizer: Normalizer.builtIn,
      versions: const ReadingVersions(
          modelId: 'fake',
          modelVersion: '0',
          rulesVersion: 'audit',
          textVersion: 'canon'),
      modelDirectory: '/unused',
      createSessionId: () => 'audit',
    );
    final events = <SessionEvent>[];
    session.events.listen(events.add);
    await session.execute(StartSession(
        fromWordKey: passage.first.key,
        toWordKey: passage.last.key,
        mode: SessionMode.recall,
        behavior: SessionBehavior.gentle));
    final script = RecognitionScript(sessionId: 'audit')
      ..segment(tokens)
      ..segment(tokens);
    script.results.forEach(recognizer.emit);
    await Future<void>.delayed(Duration.zero);
    await session.execute(const Stop());
    await Future<void>.delayed(Duration.zero);
    final result = events.whereType<SessionFinished>().single;
    await session.dispose();
    expect(
        events
            .whereType<CheckEvent>()
            .where((e) => e.kind == CheckKind.repetition),
        isNotEmpty);
    expect(result.words.where((w) => w.outcome == SessionWordOutcome.error),
        isEmpty,
        reason: 'ПО-01: repetition is an observation, not a reading mistake.');
  });
}
