import 'package:asr_sherpa/asr_sherpa.dart';
import 'package:flutter_test/flutter_test.dart';

/// Replays the real request schedule of a session on a virtual clock: a
/// frame of [frameMs] every [frameMs], segments of [segmentMs] (forced
/// cuts of continuous reading), a partial due every `partialIntervalMs` of
/// audio decoding up to `maxPartialWindowMs`, a final decoding the whole
/// segment. The worker takes requests in order; decoding `ms` of audio
/// costs `ms * costPerAudioMs`. With [skipStale] the decision is
/// [RecognitionLoad.decodePartial]; without it every due partial decodes
/// (the behavior before review AUD-09).
AsrLoadStats replay({
  required double costPerAudioMs,
  required bool skipStale,
  int speechMs = 60000,
  int segmentMs = 15000,
  int frameMs = 40,
}) {
  const config = SherpaRecognizerConfig();
  final load = RecognitionLoad(
    partialIntervalMs: config.partialIntervalMs,
    maxLagMs: config.maxPartialWindowMs,
  );
  var busyUntil = 0;
  for (var segmentStart = 0;
      segmentStart < speechMs;
      segmentStart += segmentMs) {
    var lastPartialEnd = segmentStart;
    final segmentEnd = segmentStart + segmentMs;
    for (var end = segmentStart + frameMs; end <= segmentEnd; end += frameMs) {
      // The frame ending at `end` is sent when it is captured.
      final start = end > busyUntil ? end : busyUntil;
      final age = start - end;
      load
        ..requestStarted(age)
        ..audioReceived(frameMs);
      busyUntil = start;
      final due = end - lastPartialEnd >= config.partialIntervalMs;
      if (due && (!skipStale || load.decodePartial(ageMs: age))) {
        lastPartialEnd = end;
        final window = end - segmentStart < config.maxPartialWindowMs
            ? end - segmentStart
            : config.maxPartialWindowMs;
        final cost = (window * costPerAudioMs).round();
        load.decoded(ageMs: age, decodeMs: cost, isFinal: false);
        busyUntil = start + cost;
      }
    }
    // The segment closes when its last frame is captured.
    final start = segmentEnd > busyUntil ? segmentEnd : busyUntil;
    final age = start - segmentEnd;
    load.requestStarted(age);
    final cost = (segmentMs * costPerAudioMs).round();
    load.decoded(ageMs: age, decodeMs: cost, isFinal: true);
    busyUntil = start + cost;
  }
  return load.stats;
}

void main() {
  group('QA8 / AUD-09: load on the real partial + final schedule', () {
    test(
        'a model passing the one-chunk test (RTF 0.1) fell behind with '
        'every due partial decoded', () {
      // 8 s window every 0.5 s: up to 0.8 s of decoding per 0.5 s of audio.
      final before = replay(costPerAudioMs: 0.1, skipStale: false);
      expect(before.realTimeFactor, greaterThan(1));
      expect(before.oldestRequestAgeMs, greaterThan(before.maxLagMs));
      expect(before.tooSlow, isTrue);
    });

    test('skipping stale partials keeps up and loses no final', () {
      final stats = replay(costPerAudioMs: 0.1, skipStale: true);
      expect(stats.realTimeFactor, lessThanOrEqualTo(1));
      expect(stats.oldestRequestAgeMs, lessThanOrEqualTo(stats.maxLagMs));
      expect(stats.tooSlow, isFalse);
      expect(stats.skippedPartials, greaterThan(0));
      expect(stats.partials, greaterThan(0));
      // Every segment of 60 s of reading still gets its final.
      expect(stats.finals, 4);
      expect(stats.audioMs, 60000);
      expect(stats.p95ReadyMs, lessThanOrEqualTo(stats.maxLagMs));
    });

    test('a phone slower than speech is reported as not keeping up', () {
      final stats = replay(costPerAudioMs: 1.2, skipStale: true);
      expect(stats.finals, 4);
      expect(stats.tooSlow, isTrue);
    });

    test('a fast phone decodes every partial', () {
      final stats = replay(costPerAudioMs: 0.02, skipStale: true);
      expect(stats.skippedPartials, 0);
      expect(stats.tooSlow, isFalse);
    });

    test('statistics survive the worker message', () {
      final stats = replay(costPerAudioMs: 0.1, skipStale: true);
      final copy = AsrLoadStats.fromMessage(stats.toMessage());
      expect(copy.toMessage(), stats.toMessage());
      expect(
        () => AsrLoadStats.fromMessage(const {'audioMs': 1}),
        throwsFormatException,
      );
    });
  });
}
