import 'dart:typed_data';

import 'package:audio_capture/src/audio_pipeline.dart';

/// One thing the stream sends to the recognizer for a pipeline output.
sealed class SegmentStreamStep {
  const SegmentStreamStep();
}

/// A stream segment opens at [atSample].
final class StreamOpen extends SegmentStreamStep {
  /// Creates the step.
  const StreamOpen(this.atSample);

  /// Where the speech of the segment was detected.
  final int atSample;
}

/// Audio of the open segment: samples [start]–[end] of the session.
final class StreamAudio extends SegmentStreamStep {
  /// Creates the step.
  const StreamAudio(this.samples, this.start, this.end);

  /// The samples, exactly [start]–[end].
  final Float32List samples;

  /// First sample.
  final int start;

  /// Sample after the last one.
  final int end;
}

/// The open segment ends: [samples] are exactly the audio sent for it,
/// [start]–[end] — what the recognizer decoded, nothing else.
final class StreamClose extends SegmentStreamStep {
  /// Creates the step.
  const StreamClose(this.start, this.end, this.samples, this.segment);

  /// First decoded sample.
  final int start;

  /// Sample after the last decoded one; the final result ends here.
  final int end;

  /// The decoded audio of the segment.
  final Float32List samples;

  /// The segmenter's own boundaries (its quiet cut may lie in audio that
  /// was already sent).
  final ProcessedSegment segment;
}

/// Decides what the streaming recognizer gets (review AUD-07): one
/// boundary contract — a segment is exactly the audio that was sent for
/// it. Audio sent is never taken back, so when the segmenter chooses a
/// quiet cut in audio already sent, the segment ends at the last sent
/// sample; when it lies ahead, at the cut. The next segment starts no
/// earlier than where the previous one ended: no audio is decoded twice.
final class SegmentStreamPlanner {
  bool _open = false;
  int _decodedEnd = 0;
  final List<StreamAudio> _sent = [];

  /// Whether a stream segment is open.
  bool get isOpen => _open;

  /// The steps for one [output] of the pipeline and its [frame].
  List<SegmentStreamStep> plan(AudioPipelineOutput output, Float32List frame) {
    final steps = <SegmentStreamStep>[];
    final openedAt = output.openedAtSample;
    if (!output.wasSegmentOpen && openedAt != null && !_open) {
      steps.add(_openAt(openedAt));
    }
    final streamed = _open && output.wasSegmentOpen;
    final cut = output.segments.isEmpty || !streamed
        ? null
        : output.segments.first.boundary.audioEnd;
    if (streamed) {
      final end = cut == null
          ? output.frameEnd
          : cut.clamp(output.frameStart, output.frameEnd);
      _send(steps, frame, output.frameStart, end);
    }
    for (final segment in output.segments) {
      steps.add(_close(segment));
    }
    final openedSamples = output.openedSamples;
    final openedAudioStart = output.openedAudioStartSample;
    if (output.isSegmentOpen &&
        openedAt != null &&
        openedSamples != null &&
        openedAudioStart != null) {
      if (!_open) steps.add(_openAt(openedAt));
      _send(steps, openedSamples, openedAudioStart, output.frameEnd);
    }
    return steps;
  }

  StreamOpen _openAt(int atSample) {
    _open = true;
    _sent.clear();
    return StreamOpen(atSample);
  }

  /// Sends [samples] that begin at [start], up to [end], skipping what was
  /// already decoded.
  void _send(
    List<SegmentStreamStep> steps,
    Float32List samples,
    int start,
    int end,
  ) {
    final from = start < _decodedEnd ? _decodedEnd : start;
    if (end <= from) return;
    final step = StreamAudio(
      Float32List.sublistView(samples, from - start, end - start),
      from,
      end,
    );
    _sent.add(step);
    _decodedEnd = end;
    steps.add(step);
  }

  /// Closes the open segment with what the pipeline flushed at the end of
  /// the recording, under the same contract as [plan].
  StreamClose close(ProcessedSegment segment) => _close(segment);

  /// Forgets the open segment; with [preserveTimeline] false the sample
  /// timeline starts again from zero.
  void reset({bool preserveTimeline = false}) {
    _open = false;
    _sent.clear();
    if (!preserveTimeline) _decodedEnd = 0;
  }

  StreamClose _close(ProcessedSegment segment) {
    final close = _sent.isEmpty
        ? StreamClose(
            segment.boundary.audioStart,
            segment.boundary.audioEnd,
            segment.samples,
            segment,
          )
        : StreamClose(
            _sent.first.start,
            _sent.last.end,
            Float32List.fromList([for (final s in _sent) ...s.samples]),
            segment,
          );
    _sent.clear();
    _open = false;
    return close;
  }
}
