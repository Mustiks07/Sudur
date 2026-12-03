import 'dart:io';
import 'dart:isolate';

import 'package:asr_sherpa/asr_sherpa.dart';
import 'package:audio_capture/audio_capture.dart';
import 'package:content/content.dart' as config_package;
import 'package:contracts/contracts.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_text/quran_text.dart';
import 'package:session/session.dart';
import 'package:sudur/config/prototype_real_session.dart';
import 'package:sudur/data/services/model_release.dart';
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
  final recognizerConfigs = <SherpaRecognizerConfig>[];

  Future<({List<SessionEvent> events, SessionFinished finished})> read(
    String thresholdsJson, {
    config_package.RecognitionConfig recognition =
        config_package.RecognitionConfig.defaults,
    Map<String, Object?> extra = const {},
  }) async {
    final diagnostics = ReceivePort();
    addTearDown(diagnostics.close);
    final recognizer = FakeSpeechRecognizer(
      const [],
      info: scriptedRecognizerInfo,
    );
    final session =
        buildPrototypeSessionWorker(
          FakeSessionAudioSource(),
          <String, Object?>{
            'contentJson': content,
            'normalizerJson': normalizerJson,
            'thresholdsJson': thresholdsJson,
            'recognition': recognitionMessageOf(recognition),
            'modelDirectory': '/verified/model',
            'textVersion': 'fixture',
            'rulesVersion': 'test-rules',
            'sessionId': 'aud-10',
            'diagnosticPort': diagnostics.sendPort,
            ...extra,
          },
          createRecognizer: (_, config) {
            recognizerConfigs.add(config);
            return recognizer;
          },
        )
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
    // The thresholds hash stays first; the normalizer, recognition and
    // capture values that also ran are hashed after it (review T46.2).
    expect(
      started.versions.rulesVersion,
      startsWith('test-rules+thresholds-sha256:$hash+runtime-sha256:'),
    );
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

  test(
    "N46.1: the snapshot's recognition values reach the recognizer",
    () async {
      recognizerConfigs.clear();
      const changed = config_package.RecognitionConfig(
        asrThreads: 1,
        partialIntervalMs: 1000,
        maxPartialWindowMs: 6000,
        deviceTestSmallMax: 0.3,
        deviceTestTinyMax: 0.6,
      );
      await read('{}', recognition: changed);
      final config = recognizerConfigs.single;
      expect(config.asrThreads, 1);
      expect(config.partialIntervalMs, 1000);
      expect(config.maxPartialWindowMs, 6000);
    },
  );

  test("N46.1: the snapshot's sound values reach the capture", () {
    const changed = config_package.AudioConfig(
      ringBufferSec: 30,
      preRollMs: 300,
      postRollMs: 300,
      segmentEndPauseMs: 500,
      maxSegmentMs: 15000,
      reviewSnippetPadMs: 3000,
      quietDbfs: -42,
      noisyDbfs: -35,
      clippingRatio: 0.01,
      signalHoldMs: 3000,
      activityAboveFloorDb: 12,
      noiseFloorWindowMs: 20000,
    );
    final config = audioCaptureConfigOf(changed);
    expect(config.segmentEndPauseMs, 500);
    expect(config.activityAboveFloorDb, 12);
    expect(config.noiseFloorWindowMs, 20000);
    // Every value of the built-in 12.4 table maps onto the capture's own
    // defaults: the path changes nothing until a signed config does.
    final defaults = audioCaptureConfigOf(config_package.AudioConfig.defaults);
    expect(defaults.toMessage(), const AudioCaptureConfig().toMessage());
  });

  test(
    'DEC02 R46 runtime recognition changes invalidate rules identity',
    () async {
      final baseline = await read('{}');
      const slowerPartials = config_package.RecognitionConfig(
        asrThreads: 2,
        partialIntervalMs: 1000,
        maxPartialWindowMs: 8000,
        deviceTestSmallMax: 0.3,
        deviceTestTinyMax: 0.6,
      );
      final candidate = await read('{}', recognition: slowerPartials);
      final before = baseline.events.whereType<SessionStarted>().single;
      final after = candidate.events.whereType<SessionStarted>().single;
      expect(
        after.versions.rulesVersion,
        isNot(before.versions.rulesVersion),
        reason:
            'An evaluation of 500 ms partials '
            'does not evaluate 1000 ms partials.',
      );
    },
  );

  test('N46.1: no recognition values stop the session', () {
    expect(
      () => recognizerConfigOf(null),
      throwsA(isA<PrototypeRealSessionException>()),
    );
  });

  test('T48.1/T46.2: the release gate computes the identity the session '
      'writes (producer → consumer)', () async {
    const thresholds = '{"maxSkip": 4}';
    const parameters = config_package.AppConfig.defaults;
    final run = await read(
      thresholds,
      extra: {
        'rulesVersion': readingRulesVersion,
        'audio': audioCaptureConfigOf(parameters.audio).toMessage(),
      },
    );
    final started = run.events.whereType<SessionStarted>().single;
    expect(
      started.versions.rulesVersion,
      // The built-in values: the gate's default parameters.
      rulesIdentityOf(thresholds, normalizerJson: normalizerJson),
    );
  });
}
