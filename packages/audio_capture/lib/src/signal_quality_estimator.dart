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
  var _activityHoldMs = 0;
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
    _activityHoldMs = 0;
    _recentLevels.clear();
  }

  SignalQualityReading _finishWindow() {
    final dbfs = _dbfs(_windowSquareSum, _windowSamples);
    final speechDbfs = _dbfs(_speechSquareSum, _speechSamples);
    final silenceDbfs = _dbfs(_silenceSquareSum, _silenceSamples);
    final clippedRatio = _clippedSamples / _windowSamples;
    if (_speechSamples > 0 && speechDbfs < _config.quietDbfs) {
      _quietHoldMs += _config.signalWindowMs;
    } else {
      _quietHoldMs = 0;
    }
    if (_silenceSamples > 0 && silenceDbfs > _config.noisyDbfs) {
      _noisyHoldMs += _config.signalWindowMs;
    } else {
      _noisyHoldMs = 0;
    }
    _trackActivity(dbfs);

    final level = clippedRatio > _config.clippingRatio
        ? SignalQualityLevel.clipping
        : _quietHoldMs >= _config.signalHoldMs ||
                _activityHoldMs >= _config.signalHoldMs
            ? SignalQualityLevel.tooQuiet
            : _noisyHoldMs >= _config.signalHoldMs
                ? SignalQualityLevel.noisy
                : SignalQualityLevel.ok;
    final sinceSample = switch (level) {
      SignalQualityLevel.clipping => _processedSamples - _windowSamples,
      SignalQualityLevel.tooQuiet => _processedSamples -
          _msToSamples(math.max(_quietHoldMs, _activityHoldMs)),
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

  /// Input activity apart from the VAD (review AUD-14): a window where the
  /// VAD heard no speech but the level stands clearly above the recent
  /// noise floor is something the VAD could not pick out — quiet or
  /// muffled speech. Kept for [AudioCaptureConfig.signalHoldMs], it is
  /// reported honestly as too quiet instead of a good signal. Steady noise
  /// is the floor itself and never counts; loud noise is reported as noisy.
  void _trackActivity(double dbfs) {
    final windows = math.max(
      1,
      _config.noiseFloorWindowMs ~/ _config.signalWindowMs,
    );
    final floor = _recentLevels.isEmpty ? null : _recentLevels.reduce(math.min);
    final active = _speechSamples == 0 &&
        floor != null &&
        dbfs >= floor + _config.activityAboveFloorDb &&
        dbfs <= _config.noisyDbfs;
    _activityHoldMs = active ? _activityHoldMs + _config.signalWindowMs : 0;
    // Digital silence (a muted or starting microphone) is no noise floor.
    if (_windowSquareSum > 0) {
      _recentLevels.add(dbfs);
      if (_recentLevels.length > windows) _recentLevels.removeAt(0);
    }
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
