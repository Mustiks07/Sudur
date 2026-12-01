import 'dart:io';
import 'dart:isolate';

import 'package:contracts/contracts.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_text/quran_text.dart';
import 'package:session/session.dart';
import 'package:sudur/config/prototype_real_session.dart';
import 'package:testing/testing.dart';

// Review AUD-10: the parameters of the model package reach the real
// session — the production worker factory, only the recognizer scripted.
void main() {
  final content = File('../packages/testing/fixtures/content_p582_583.json')
      .readAsStringSync();
  final normalizerJson = File(
    '../packages/testing/fixtures/models/normalizer.abdou.json',
  ).readAsStringSync();
  final normalizer = switch (Normalizer.fromJson(normalizerJson)) {
    Ok(:final value) => value,
    Error(:final error) => throw error,
  };
  final quran = InMemoryQuranText(
    words: switch (ContentJsonSource(content).loadWords()) {
      Ok(:final value) => value,
      Error(:final error) => throw error,
    },
    normalizers: [normalizer],
    params: SearchParams.defaults,
  );
  final words = quran.words
      .where((w) => w.key.surah == 78 && w.key.ayah >= 12 && w.key.ayah <= 14)
      .toList();
  final skipped = words[4];

  /// Reads 78:12–14 skipping one word in a session built by the real
  /// factory from [thresholdsJson].
  Future<({List<SessionEvent> events, SessionFinished finished})> read(
    String thresholdsJson,
  ) async {
    final diagnostics = ReceivePort();
    addTearDown(diagnostics.close);
    final recognizer = FakeSpeechRecognizer(
      const [],
      info: scriptedRecognizerInfo,
    );
    final session =
        buildPrototypeSessionWorker(FakeSessionAudioSource(), <String, Object?>{
          'contentJson': content,
          'normalizerJson': normalizerJson,
          'thresholdsJson': thresholdsJson,
          'modelDirectory': '/verified/model',
          'textVersion': 'fixture',
          'rulesVersion': 'test-rules',
          'sessionId': 'aud-10',
          'diagnosticPort': diagnostics.sendPort,
        }, createRecognizer: (_) => recognizer)
        // The factory builds a ReadingSession.
        as ReadingSession;
    addTearDown(session.dispose);
    final events = <SessionEvent>[];
    session.events.listen(events.add);
    await session.execute(
      StartSession(
        fromWordKey: words.first.key,
        toWordKey: words.last.key,
        mode: SessionMode.recall,
        behavior: SessionBehavior.gentle,
      ),
    );
    (RecognitionScript(sessionId: 'aud-10')..segment([
          for (final w in words)
            if (w != skipped) quran.searchKey(w.key, normalizer.id).value,
        ]))
        .results
        .forEach(recognizer.emit);
    await session.execute(const Stop());
    return (
      events: events,
      finished: events.whereType<SessionFinished>().single,
    );
  }

  SessionWordOutcome outcomeOf(SessionFinished finished, Word word) =>
      finished.words.singleWhere((w) => w.wordKey == word.key).outcome;

  test(
    'AUD-10: a check value from thresholds.json changes the result',
    () async {
      final defaults = await read('{}');
      final changed = await read('{"confirmContextWords": 30}');

      expect(outcomeOf(defaults.finished, skipped), SessionWordOutcome.error);
      // Too little context after the skip to confirm it with 30 words.
      expect(
        outcomeOf(changed.finished, skipped),
        isNot(SessionWordOutcome.error),
      );
    },
  );

  test(
    'AUD-10: a follow value from thresholds.json changes the result',
    () async {
      final defaults = await read('{}');
      final changed = await read('{"maxSkip": 0}');

      int revealed(List<SessionEvent> events) =>
          events.whereType<WordRevealed>().length;
      expect(revealed(changed.events), lessThan(revealed(defaults.events)));
    },
  );

  test('AUD-10: events carry the hash of the exact parameters used', () async {
    const thresholds = '{"maxSkip": 4}';
    final run = await read(thresholds);
    final hash = crypto.sha256.convert(thresholds.codeUnits);

    final started = run.events.whereType<SessionStarted>().single;
    expect(started.versions.rulesVersion, 'test-rules+thresholds-sha256:$hash');
    for (final check in run.events.whereType<CheckEvent>()) {
      expect(check.versions.rulesVersion, started.versions.rulesVersion);
    }
  });

  test('AUD-10: broken parameters stop the session, no silent defaults', () {
    for (final broken in ['[]', '{"maxSkip": "four"}', 'not json']) {
      expect(
        () => SessionParamsSnapshot.parse(broken, rulesVersion: 'r'),
        throwsA(
          isA<PrototypeRealSessionException>().having(
            (e) => e.code,
            'code',
            'invalidThresholds',
          ),
        ),
        reason: broken,
      );
    }
  });
}
