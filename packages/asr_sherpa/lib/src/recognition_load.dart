import 'dart:developer';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Monotonic microseconds shared by the isolates of the process: when a
/// request was sent and when the worker took it.
int monotonicMicros() => Timeline.now;

/// Load of the recognizer over a session (review AUD-09).
@immutable
final class AsrLoadStats {
  /// Creates the statistics.
  const AsrLoadStats({
    required this.audioMs,
    required this.decodeMs,
    required this.partials,
    required this.finals,
    required this.skippedPartials,
    required this.oldestRequestAgeMs,
    required this.p95ReadyMs,
    required this.maxLagMs,
  });

  /// Reads the statistics sent by the recognizer worker.
  factory AsrLoadStats.fromMessage(Map<String, Object?> value) {
    int field(String key) => switch (value[key]) {
          final int v => v,
          _ => throw FormatException('Load statistics lack $key.'),
        };
    return AsrLoadStats(
      audioMs: field('audioMs'),
      decodeMs: field('decodeMs'),
      partials: field('partials'),
      finals: field('finals'),
      skippedPartials: field('skippedPartials'),
      oldestRequestAgeMs: field('oldestRequestAgeMs'),
      p95ReadyMs: field('p95ReadyMs'),
      maxLagMs: field('maxLagMs'),
    );
  }

  /// Audio received.
  final int audioMs;

  /// Time spent decoding, partial and final together.
  final int decodeMs;

  /// Partial results decoded.
  final int partials;

  /// Final results decoded; a final is never skipped.
  final int finals;

  /// Partial results skipped because the recognizer was behind.
  final int skippedPartials;

  /// Longest wait of a request before the worker took it.
  final int oldestRequestAgeMs;

  /// 95th percentile of the time from a request to its result.
  final int p95ReadyMs;

  /// The wait at which the phone counts as not keeping up.
  final int maxLagMs;

  /// Decoding time per audio time over the whole session: above 1 the
  /// recognizer falls further behind with every second of speech.
  double get realTimeFactor => audioMs == 0 ? 0 : decodeMs / audioMs;

  /// «Телефон не успевает»: decoding is slower than speech, or a request
  /// waited longer than [maxLagMs].
  bool get tooSlow => realTimeFactor > 1 || oldestRequestAgeMs > maxLagMs;

  /// The statistics as a worker message.
  Map<String, Object?> toMessage() => <String, Object?>{
        'audioMs': audioMs,
        'decodeMs': decodeMs,
        'partials': partials,
        'finals': finals,
        'skippedPartials': skippedPartials,
        'oldestRequestAgeMs': oldestRequestAgeMs,
        'p95ReadyMs': p95ReadyMs,
        'maxLagMs': maxLagMs,
      };
}

/// Decides which partial results the recognizer decodes and keeps its load
/// (review AUD-09).
///
/// Requests reach the worker in order and wait while it decodes. A partial
/// whose request waited longer than one partial interval is stale: newer
/// audio is already behind it, so it is skipped and the next due request
/// decodes instead. Audio is always kept and a final always decodes the
/// whole segment, so skipping loses no speech, only intermediate results.
final class RecognitionLoad {
  /// Creates the accounting for one session.
  RecognitionLoad({required this.partialIntervalMs, required this.maxLagMs});

  /// Audio between partial results (docs/tz 12.4 `partialIntervalMs`).
  final int partialIntervalMs;

  /// The wait at which the phone counts as not keeping up.
  final int maxLagMs;

  var _audioMs = 0;
  var _decodeMs = 0;
  var _partials = 0;
  var _finals = 0;
  var _skipped = 0;
  var _oldestAgeMs = 0;
  final List<int> _readyMs = [];

  /// The worker took a request that waited [ageMs].
  void requestStarted(int ageMs) {
    _oldestAgeMs = math.max(_oldestAgeMs, ageMs);
  }

  /// [ms] of audio arrived.
  void audioReceived(int ms) => _audioMs += ms;

  /// Whether a partial that is due now is decoded, for a request that
  /// waited [ageMs]; a skipped one is counted.
  bool decodePartial({required int ageMs}) {
    if (ageMs <= partialIntervalMs) return true;
    _skipped++;
    return false;
  }

  /// A result was decoded in [decodeMs] for a request that waited [ageMs].
  void decoded({
    required int ageMs,
    required int decodeMs,
    required bool isFinal,
  }) {
    _decodeMs += decodeMs;
    _readyMs.add(ageMs + decodeMs);
    if (isFinal) {
      _finals++;
    } else {
      _partials++;
    }
  }

  /// The load so far.
  AsrLoadStats get stats {
    final sorted = [..._readyMs]..sort();
    final p95 = sorted.isEmpty
        ? 0
        : sorted[
            math.min(sorted.length - 1, (sorted.length * 95 + 99) ~/ 100 - 1)];
    return AsrLoadStats(
      audioMs: _audioMs,
      decodeMs: _decodeMs,
      partials: _partials,
      finals: _finals,
      skippedPartials: _skipped,
      oldestRequestAgeMs: _oldestAgeMs,
      p95ReadyMs: p95,
      maxLagMs: maxLagMs,
    );
  }
}
