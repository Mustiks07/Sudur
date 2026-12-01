import 'dart:math';
import 'dart:typed_data';

import 'package:audio_capture/audio_capture.dart';
import 'package:audio_capture/src/audio_pipeline.dart';
import 'package:audio_capture/src/segment_stream_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// The value of sample [i]: speech that dips every 3.7 s, so the
/// segmenter finds quiet places to cut; the value tells its own index.
double _sample(int i) {
  final quiet = (i ~/ 370) % 10 == 9;
  final mark = (i % 997) / 997;
  return quiet ? 0.0005 + mark * 0.0001 : 0.2 + mark * 0.1;
}

void main() {
  test(
      'QA4 / AUD-07: on continuous speech longer than 15 s each closed '
      'segment is exactly the audio decoded for it, with no audio decoded '
      'twice or lost between segments', () {
    const config = AudioCaptureConfig(sampleRate: 1000);
    final pipeline = AudioPipeline(config);
    final planner = SegmentStreamPlanner();
    const frameSamples = 40;
    const totalSamples = 40000; // 40 s of reading without a pause.
    final sent = <({int start, int end})>[];
    final closed = <StreamClose>[];
    final decoded = <List<({int start, int end})>>[];
    for (var start = 0; start < totalSamples; start += frameSamples) {
      final frame = Float32List.fromList([
        for (var i = start; i < start + frameSamples; i++) _sample(i),
      ]);
      final output = pipeline.processFrame(frame, isSpeech: true);
      for (final step in planner.plan(output, frame)) {
        switch (step) {
          case StreamOpen():
            expect(sent, isEmpty);
          case StreamAudio(:final samples, :final start, :final end):
            expect(samples, hasLength(end - start));
            for (var k = 0; k < samples.length; k += 7) {
              expect(samples[k], closeTo(_sample(start + k), 1e-6));
            }
            sent.add((start: start, end: end));
          case final StreamClose close:
            closed.add(close);
            decoded.add([...sent]);
            sent.clear();
        }
      }
    }
    expect(closed.length, greaterThanOrEqualTo(2));
    for (final (i, close) in closed.indexed) {
      final ranges = decoded[i];
      // The segment for review is exactly what the recognizer decoded …
      expect(ranges, isNotEmpty);
      expect(close.start, ranges.first.start);
      expect(close.end, ranges.last.end);
      for (var k = 1; k < ranges.length; k++) {
        expect(ranges[k].start, ranges[k - 1].end);
      }
      expect(close.samples, hasLength(close.end - close.start));
      for (var k = 0; k < close.samples.length; k += 7) {
        expect(close.samples[k], closeTo(_sample(close.start + k), 1e-6));
      }
      // … it never ends before the segmenter's cut (audio sent is not
      // taken back) and stays a bounded segment.
      expect(close.end, greaterThanOrEqualTo(close.segment.boundary.audioEnd));
      expect(
        close.end - close.start,
        lessThanOrEqualTo(
          config.maxSegmentMs + max(config.preRollMs, 0) + frameSamples,
        ),
      );
      // The next segment continues where this one ended: nothing decoded
      // twice, nothing lost in continuous speech.
      if (i > 0) expect(close.start, closed[i - 1].end);
    }
  });
}
