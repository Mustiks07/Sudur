import 'dart:typed_data';

import 'package:audio_capture/audio_capture.dart';
import 'package:audio_capture/src/signal_quality_estimator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const config = AudioCaptureConfig(sampleRate: 1000);

  test('reports quiet speech only after the hold duration', () {
    final estimator = SignalQualityEstimator(config);
    final quiet = Float32List.fromList(List<double>.filled(1000, 0.001));

    expect(
      estimator.add(quiet, isSpeech: true).single.level,
      SignalQualityLevel.ok,
    );
    expect(
      estimator.add(quiet, isSpeech: true).single.level,
      SignalQualityLevel.ok,
    );
    final bad = estimator.add(quiet, isSpeech: true).single;
    expect(bad.level, SignalQualityLevel.tooQuiet);
    expect(bad.sinceSample, 0);
  });

  test('reports clipping immediately', () {
    final estimator = SignalQualityEstimator(config);
    final clipped = Float32List(1000)..fillRange(0, 20, 1);

    final bad = estimator.add(clipped, isSpeech: true).single;
    expect(bad.level, SignalQualityLevel.clipping);
    expect(bad.sinceSample, 0);
  });

  test('reports persistent non-speech noise', () {
    final estimator = SignalQualityEstimator(config);
    final noise = Float32List.fromList(
      List<double>.generate(1000, (index) => index.isEven ? 0.1 : -0.1),
    );

    estimator
      ..add(noise, isSpeech: false)
      ..add(noise, isSpeech: false);
    final bad = estimator.add(noise, isSpeech: false).single;
    expect(bad.level, SignalQualityLevel.noisy);
    expect(bad.sinceSample, 0);
  });

  test('reports bad-stretch start on the preserved session timeline', () {
    final estimator = SignalQualityEstimator(config)..reset(startSample: 5000);
    final quiet = Float32List.fromList(List<double>.filled(1000, 0.001));

    estimator
      ..add(quiet, isSpeech: true)
      ..add(quiet, isSpeech: true);
    final bad = estimator.add(quiet, isSpeech: true).single;

    expect(bad.endSample, 8000);
    expect(bad.sinceSample, 5000);
  });

  group('QA4 / AUD-14: input activity the VAD does not pick out', () {
    Float32List level(double amplitude) =>
        Float32List.fromList(List<double>.filled(1000, amplitude));
    final room = level(0.000316); // about −70 dBFS
    final quietReading = level(0.00316); // about −50 dBFS, under quietDbfs

    test('lasting activity without VAD speech is too quiet, not ok', () {
      final estimator = SignalQualityEstimator(config);
      for (var i = 0; i < 2; i++) {
        expect(
          estimator.add(room, isSpeech: false).single.level,
          SignalQualityLevel.ok,
        );
      }
      expect(
        estimator.add(quietReading, isSpeech: false).single.level,
        SignalQualityLevel.ok,
      );
      expect(
        estimator.add(quietReading, isSpeech: false).single.level,
        SignalQualityLevel.ok,
      );
      final bad = estimator.add(quietReading, isSpeech: false).single;
      expect(bad.level, SignalQualityLevel.tooQuiet);
      expect(bad.sinceSample, 2000);
    });

    test('a pause in a steady room never reads as too quiet', () {
      final estimator = SignalQualityEstimator(config);
      final steady = level(0.00316);
      for (var i = 0; i < 12; i++) {
        expect(
          estimator.add(steady, isSpeech: false).single.level,
          SignalQualityLevel.ok,
        );
      }
    });

    test('a muted microphone at the start is no noise floor', () {
      final estimator = SignalQualityEstimator(config)
        ..add(Float32List(1000), isSpeech: false)
        ..add(Float32List(1000), isSpeech: false);
      for (var i = 0; i < 6; i++) {
        expect(
          estimator.add(room, isSpeech: false).single.level,
          SignalQualityLevel.ok,
        );
      }
    });

    test('speech heard by the VAD ends the activity stretch', () {
      final estimator = SignalQualityEstimator(config)
        ..add(room, isSpeech: false)
        ..add(quietReading, isSpeech: false)
        ..add(quietReading, isSpeech: false)
        ..add(level(0.05), isSpeech: true);
      expect(
        estimator.add(quietReading, isSpeech: false).single.level,
        SignalQualityLevel.ok,
      );
    });
  });

  group('QA11 / AUD-14: quiet reading from the first word and for long', () {
    Float32List level(double amplitude) =>
        Float32List.fromList(List<double>.filled(1000, amplitude));
    final room = level(0.000316); // about −70 dBFS
    final quietReading = level(0.00316); // about −50 dBFS, under quietDbfs

    /// One second of quiet reading with pauses between syllables: 40 ms
    /// frames (captureFrameMs) alternate between −50 dBFS and the room.
    final syllables = Float32List.fromList([
      for (var i = 0; i < 1000; i++)
        if ((i ~/ 40).isEven) 0.00316 else 0.000316,
    ]);
    final steadyNoise = level(0.00316); // −50 dBFS without any pause

    List<SignalQualityLevel> feed(
      SignalQualityEstimator estimator,
      Float32List window,
      int count, {
      bool isSpeech = false,
    }) =>
        [
          for (var i = 0; i < count; i++)
            estimator.add(window, isSpeech: isSpeech).single.level,
        ];

    test('quiet speech the VAD heard and activity it missed are one hold', () {
      final estimator = SignalQualityEstimator(config);
      feed(estimator, room, 2);
      expect(
        [
          estimator.add(quietReading, isSpeech: true).single.level,
          estimator.add(quietReading, isSpeech: false).single.level,
        ],
        everyElement(SignalQualityLevel.ok),
      );
      final bad = estimator.add(quietReading, isSpeech: true).single;
      expect(bad.level, SignalQualityLevel.tooQuiet);
      expect(bad.sinceSample, 2000);
    });

    test('reading at once with no pause first is found from its pauses', () {
      final estimator = SignalQualityEstimator(config);
      expect(
        feed(estimator, syllables, 3),
        everyElement(SignalQualityLevel.ok),
      );
      final bad = estimator.add(syllables, isSpeech: false).single;
      expect(bad.level, SignalQualityLevel.tooQuiet);
      expect(bad.sinceSample, 1000);
    });

    test('a quiet reading longer than the floor window stays too quiet', () {
      final estimator = SignalQualityEstimator(config);
      feed(estimator, room, 2);
      final windows = config.noiseFloorWindowMs ~/ config.signalWindowMs;
      final levels = feed(estimator, syllables, windows + 15);
      expect(
        levels.skip(2),
        everyElement(SignalQualityLevel.tooQuiet),
        reason: 'the reading must not become its own noise floor',
      );
    });

    test('a steady background that stays becomes the floor', () {
      final estimator = SignalQualityEstimator(config);
      feed(estimator, room, 2);
      final windows = config.noiseFloorWindowMs ~/ config.signalWindowMs;
      final levels = feed(estimator, steadyNoise, windows + 10);
      expect(levels[2], SignalQualityLevel.tooQuiet);
      expect(
        levels.skip(windows),
        everyElement(SignalQualityLevel.ok),
        reason: 'a fan switched on is no reading once it has lasted',
      );
    });

    test('the part of a window the VAD did not take still counts', () {
      final estimator = SignalQualityEstimator(config);
      feed(estimator, room, 2);
      final loud = Float32List.fromList(List<double>.filled(500, 0.05));
      final missed = Float32List.fromList(List<double>.filled(500, 0.00316));
      final levels = [
        for (var i = 0; i < 3; i++)
          [
            ...estimator.add(loud, isSpeech: true),
            ...estimator.add(missed, isSpeech: false),
          ].single.level,
      ];
      expect(levels.last, SignalQualityLevel.tooQuiet);
    });

    test('a quiet room and a steady fan alone are never too quiet', () {
      for (final background in [room, steadyNoise]) {
        final estimator = SignalQualityEstimator(config);
        expect(
          feed(estimator, background, 40),
          everyElement(SignalQualityLevel.ok),
        );
      }
    });
  });
}
