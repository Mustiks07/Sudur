import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_capture/src/audio_capture_config.dart';
import 'package:contracts/contracts.dart';

/// One complete signal-quality window.
final class SignalQualityReading {
  /// Creates a quality reading.
  const SignalQualityReading({
    required this.level,
    required this.dbfs,
    required this.clippedRatio,
    required this.endSample,
    required this.sinceSample,
  });

  /// Classified condition.
  final SignalQualityLevel level;

  /// Full-window RMS level.
  final double dbfs;

  /// Saturated sample fraction.
  final double clippedRatio;

  /// Absolute end sample of this window.
  final int endSample;

  /// Absolute beginning of the bad stretch.
  ///
  /// Null for [SignalQualityLevel.ok].
  final int? sinceSample;
}

/// Streaming RMS, clipping, quiet-speech, and non-speech-noise estimator.
final class SignalQualityEstimator {
  /// Creates an empty estimator.
  SignalQualityEstimator(this._config);

  final AudioCaptureConfig _config;
  var _windowSamples = 0;
  var _windowSquareSum = 0.0;
  var _clippedSamples = 0;
  var _speechSamples = 0;
  var _speechSquareSum = 0.0;
  var _silenceSamples = 0;
  var _silenceSquareSum = 0.0;
  var _processedSamples = 0;
  var _quietHoldMs = 0;
  var _noisyHoldMs = 0;
  var _activityRunMs = 0;
  var _blockSamples = 0;
  var _blockSquareSum = 0.0;
  double? _quietestBlock;
  final List<double> _recentLevels = [];

  /// Adds samples labelled by the VAD and returns any completed windows.
  List<SignalQualityReading> add(
    Float32List samples, {
    required bool isSpeech,
  }) {
    final readings = <SignalQualityReading>[];
    final target = _config.sampleRate * _config.signalWindowMs ~/ 1000;
    var sourceOffset = 0;
    while (sourceOffset < samples.length) {
      final remaining = target - _windowSamples;
      final take = math.min(remaining, samples.length - sourceOffset);
      for (var index = 0; index < take; index++) {
        final sample = samples[sourceOffset + index];
        final square = sample * sample;
        _windowSquareSum += square;
        _addToBlock(square);
        if (sample.abs() >= 32767 / 32768) {
          _clippedSamples++;
        }
        if (isSpeech) {
          _speechSamples++;
          _speechSquareSum += square;
        } else {
          _silenceSamples++;
          _silenceSquareSum += square;
        }
      }
      _windowSamples += take;
      _processedSamples += take;
      sourceOffset += take;
      if (_windowSamples == target) {
        readings.add(_finishWindow());
      }
    }
    return readings;
  }

  /// Clears statistics while continuing at absolute [startSample].
  void reset({int startSample = 0}) {
    _windowSamples = 0;
    _windowSquareSum = 0;
    _clippedSamples = 0;
    _speechSamples = 0;
    _speechSquareSum = 0;
    _silenceSamples = 0;
    _silenceSquareSum = 0;
    _processedSamples = startSample;
    _quietHoldMs = 0;
    _noisyHoldMs = 0;
    _activityRunMs = 0;
    _blockSamples = 0;
    _blockSquareSum = 0;
    _quietestBlock = null;
    _recentLevels.clear();
  }

  /// Mean square of the quietest capture frame of the window: the floor is
  /// what the room sounds like between syllables and words, which a whole
  /// window of reading never shows (QA11, cold start without a pause).
  void _addToBlock(double square) {
    _blockSquareSum += square;
    _blockSamples++;
    if (_blockSamples < _config.sampleRate * _config.captureFrameMs ~/ 1000) {
      return;
    }
    final meanSquare = _blockSquareSum / _blockSamples;
    final quietest = _quietestBlock;
    // Digital silence (a muted or starting microphone) is no noise floor.
    if (meanSquare > 0 && (quietest == null || meanSquare < quietest)) {
      _quietestBlock = meanSquare;
    }
    _blockSamples = 0;
    _blockSquareSum = 0;
  }

  SignalQualityReading _finishWindow() {
    final dbfs = _dbfs(_windowSquareSum, _windowSamples);
    final speechDbfs = _dbfs(_speechSquareSum, _speechSamples);
    final silenceDbfs = _dbfs(_silenceSquareSum, _silenceSamples);
    final clippedRatio = _clippedSamples / _windowSamples;
    // Quiet speech the VAD heard and activity it did not pick out are one
    // condition (QA11): a stretch that alternates between them is too quiet
    // all along, so either kind keeps the same hold running.
    final quietSpeech = _speechSamples > 0 && speechDbfs < _config.quietDbfs;
    final activity = _trackActivity(silenceDbfs);
    if (quietSpeech || activity) {
      _quietHoldMs += _config.signalWindowMs;
    } else {
      _quietHoldMs = 0;
    }
    if (_silenceSamples > 0 && silenceDbfs > _config.noisyDbfs) {
      _noisyHoldMs += _config.signalWindowMs;
    } else {
      _noisyHoldMs = 0;
    }

    final level = clippedRatio > _config.clippingRatio
        ? SignalQualityLevel.clipping
        : _quietHoldMs >= _config.signalHoldMs
            ? SignalQualityLevel.tooQuiet
            : _noisyHoldMs >= _config.signalHoldMs
                ? SignalQualityLevel.noisy
                : SignalQualityLevel.ok;
    final sinceSample = switch (level) {
      SignalQualityLevel.clipping => _processedSamples - _windowSamples,
      SignalQualityLevel.tooQuiet =>
        _processedSamples - _msToSamples(_quietHoldMs),
      SignalQualityLevel.noisy =>
        _processedSamples - _msToSamples(_noisyHoldMs),
      SignalQualityLevel.ok => null,
    };
    final reading = SignalQualityReading(
      level: level,
      dbfs: dbfs,
      clippedRatio: clippedRatio,
      endSample: _processedSamples,
      sinceSample: sinceSample,
    );
    _windowSamples = 0;
    _windowSquareSum = 0;
    _clippedSamples = 0;
    _speechSamples = 0;
    _speechSquareSum = 0;
    _silenceSamples = 0;
    _silenceSquareSum = 0;
    return reading;
  }

  /// Input activity apart from the VAD (review AUD-14): a window whose
  /// part the VAD did not take as speech stands clearly above the recent
  /// noise floor — quiet or muffled speech the VAD could not pick out.
  /// Steady noise is the floor itself and never counts; loud noise is
  /// reported as noisy.
  ///
  /// QA11 (cold start, steady background, long reading):
  /// - the floor is the quietest capture frame of windows without speech
  ///   evidence, so it is known after the first window even when reading
  ///   starts at once, and a long quiet reading never becomes its own floor;
  /// - activity whose quietest frame still comes down to the floor has
  ///   pauses in it — a reading; activity that stays above the floor for
  ///   [AudioCaptureConfig.noiseFloorWindowMs] is a new steady background,
  ///   which becomes the floor.
  bool _trackActivity(double dbfs) {
    final windows = math.max(
      1,
      _config.noiseFloorWindowMs ~/ _config.signalWindowMs,
    );
    final floor = _recentLevels.isEmpty ? null : _recentLevels.reduce(math.min);
    final quietestBlock = _quietestBlock;
    _quietestBlock = null;
    final quietest = quietestBlock == null ? null : _dbfs(quietestBlock, 1);
    final active = _silenceSamples > 0 &&
        floor != null &&
        dbfs >= floor + _config.activityAboveFloorDb &&
        dbfs <= _config.noisyDbfs;
    final pauses = quietest != null &&
        floor != null &&
        quietest < floor + _config.activityAboveFloorDb;
    _activityRunMs =
        active && !pauses ? _activityRunMs + _config.signalWindowMs : 0;
    final rebase = _activityRunMs >= _config.noiseFloorWindowMs;
    if (rebase) {
      _recentLevels.clear();
      _activityRunMs = 0;
    }
    if (quietest != null && _speechSamples == 0 && (!active || rebase)) {
      _recentLevels.add(quietest);
      if (_recentLevels.length > windows) _recentLevels.removeAt(0);
    }
    return active && !rebase;
  }

  double _dbfs(double squareSum, int count) {
    if (count == 0 || squareSum == 0) {
      return -160;
    }
    final rms = math.sqrt(squareSum / count);
    return 20 * math.log(rms) / math.ln10;
  }

  int _msToSamples(int milliseconds) =>
      _config.sampleRate * milliseconds ~/ 1000;
}
