// QA11 lab (AUD-14): runs the production Silero VAD and AudioPipeline over
// local 16 kHz s16le PCM files and reports, per file, how much reference
// speech was segmented, how much was lost silently (no segment and a good
// quality status), false activity on speech-free controls, and the cost.
//
// Laboratory only: never part of the app. Audio is read from a private
// directory given on the command line; nothing audio-derived is written
// except time spans and counts.
//
// Usage:
//   dart run packages/audio_capture/tool/quiet_speech_lab.dart \
//     <meta.json> <silero_vad.onnx> [config-overrides.json] [asr-model-dir]
//
// With an ASR model directory it also decodes (a) the VAD segments, as the
// app does, and (b) a bounded fallback: VAD segments plus the stretches the
// estimator flagged, cut at maxSegmentMs. Recognized words are written only
// as short SHA-256 fingerprints, never as text.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audio_capture/src/audio_capture_config.dart';
import 'package:audio_capture/src/audio_pipeline.dart';
import 'package:audio_capture/src/frame_accumulator.dart';
import 'package:audio_capture/src/pcm16_converter.dart';
import 'package:audio_capture/src/vad_queue.dart';
import 'package:crypto/crypto.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

Map<String, Object?> _object(Object? value) =>
    (value! as Map).cast<String, Object?>();

typedef _Span = (int, int);

/// Total milliseconds of [spans] (sorted, non-overlapping after merge).
int _length(List<_Span> spans) =>
    spans.fold(0, (sum, span) => sum + span.$2 - span.$1);

List<_Span> _merge(List<_Span> spans) {
  final sorted = [...spans]..sort((a, b) => a.$1.compareTo(b.$1));
  final merged = <_Span>[];
  for (final span in sorted) {
    if (merged.isNotEmpty && span.$1 <= merged.last.$2) {
      final last = merged.removeLast();
      merged.add((last.$1, span.$2 > last.$2 ? span.$2 : last.$2));
    } else {
      merged.add(span);
    }
  }
  return merged;
}

List<_Span> _intersect(List<_Span> a, List<_Span> b) {
  final out = <_Span>[];
  var i = 0;
  var j = 0;
  while (i < a.length && j < b.length) {
    final start = a[i].$1 > b[j].$1 ? a[i].$1 : b[j].$1;
    final end = a[i].$2 < b[j].$2 ? a[i].$2 : b[j].$2;
    if (start < end) out.add((start, end));
    if (a[i].$2 < b[j].$2) {
      i++;
    } else {
      j++;
    }
  }
  return out;
}

String _fingerprint(String word) =>
    sha256.convert(utf8.encode(word)).toString().substring(0, 12);

List<String> _decode(
  sherpa.OfflineRecognizer recognizer,
  Float32List audio,
  List<_Span> spans,
  AudioCaptureConfig config,
) {
  final words = <String>[];
  int sample(int ms) => math.min(audio.length, ms * config.sampleRate ~/ 1000);
  for (final (start, end) in spans) {
    for (var from = start; from < end; from += config.maxSegmentMs) {
      final to = math.min(end, from + config.maxSegmentMs);
      final stream = recognizer.createStream();
      try {
        stream.acceptWaveform(
          samples: Float32List.sublistView(audio, sample(from), sample(to)),
          sampleRate: config.sampleRate,
        );
        recognizer.decode(stream);
        words.addAll(
          recognizer
              .getResult(stream)
              .text
              .split(' ')
              .where((w) => w.isNotEmpty)
              .map(_fingerprint),
        );
      } finally {
        stream.free();
      }
    }
  }
  return words;
}

Map<String, Object?> _run(
  Map<String, Object?> input,
  AudioCaptureConfig config,
  String vadPath,
  sherpa.OfflineRecognizer? recognizer,
) {
  final vad = sherpa.VoiceActivityDetector(
    config: sherpa.VadModelConfig(
      sileroVad: sherpa.SileroVadModelConfig(
        model: vadPath,
        threshold: config.vadThreshold,
        minSilenceDuration: config.vadMinSilenceMs / 1000,
        minSpeechDuration: config.vadMinSpeechMs / 1000,
        windowSize: config.vadWindowSize,
        maxSpeechDuration: config.maxSegmentMs / 1000,
      ),
      sampleRate: config.sampleRate,
      debug: false,
    ),
    bufferSizeInSeconds: config.ringBufferSec.toDouble(),
  );
  final pipeline = AudioPipeline(config);
  final frames =
      FrameAccumulator(config.sampleRate * config.captureFrameMs ~/ 1000);
  final pcm = File(input['path']! as String).readAsBytesSync();
  int ms(int sample) => sample * 1000 ~/ config.sampleRate;
  final trace = Platform.environment['LAB_TRACE'] == input['name'];
  final segments = <_Span>[];
  final audioSpans = <_Span>[];
  final flagged = <_Span>[];
  final levels = <String, int>{};
  final watch = Stopwatch()..start();
  final chunk = config.streamBufferBytes;
  for (var offset = 0; offset < pcm.length; offset += chunk) {
    final end = offset + chunk > pcm.length ? pcm.length : offset + chunk;
    final samples = pcm16ToFloat32(Uint8List.sublistView(pcm, offset, end));
    for (final frame in frames.add(samples)) {
      vad.acceptWaveform(frame);
      final output = pipeline.processFrame(frame, isSpeech: vad.isDetected());
      discardCompletedVadSegments(vad);
      for (final segment in output.segments) {
        segments.add(
          (ms(segment.boundary.speechStart), ms(segment.boundary.speechEnd)),
        );
        audioSpans.add(
          (ms(segment.boundary.audioStart), ms(segment.boundary.audioEnd)),
        );
      }
      for (final reading in output.qualityReadings) {
        levels.update(reading.level.name, (n) => n + 1, ifAbsent: () => 1);
        if (trace) {
          stderr.writeln(
            '${input['name']} ${ms(reading.endSample)} '
            '${reading.level.name} ${reading.dbfs.toStringAsFixed(1)}',
          );
        }
        final since = reading.sinceSample;
        if (since != null) {
          flagged.add((ms(since), ms(reading.endSample)));
        }
      }
    }
  }
  final last = pipeline.flush();
  if (last != null) {
    segments.add((ms(last.boundary.speechStart), ms(last.boundary.speechEnd)));
    audioSpans.add((ms(last.boundary.audioStart), ms(last.boundary.audioEnd)));
  }
  watch.stop();
  vad.free();

  final reference = _merge([
    for (final span
        in (input['speech']! as List<Object?>).cast<List<Object?>>())
      (span[0]! as int, span[1]! as int),
  ]);
  final segmented = _merge(segments);
  final honest = _merge([...segments, ...flagged]);
  final speechMs = _length(reference);
  final durationMs = input['durationMs']! as int;
  final asr = <String, Object?>{};
  if (recognizer != null) {
    final audio = pcm16ToFloat32(pcm);
    final fallback = _merge([...audioSpans, ..._merge(flagged)]);
    final decodeWatch = Stopwatch()..start();
    asr['vadWords'] = _decode(recognizer, audio, audioSpans, config);
    final vadDecodeMs = decodeWatch.elapsedMilliseconds;
    asr['fallbackWords'] = _decode(recognizer, audio, fallback, config);
    asr['vadDecodeMs'] = vadDecodeMs;
    asr['fallbackDecodeMs'] = decodeWatch.elapsedMilliseconds - vadDecodeMs;
    asr['vadAudioMs'] = _length(_merge(audioSpans));
    asr['fallbackAudioMs'] = _length(fallback);
  }
  return {
    ...asr,
    'name': input['name'],
    'kind': input['kind'],
    'durationMs': durationMs,
    'speechMs': speechMs,
    'segments': segments.length,
    'segmentedSpeechMs': _length(_intersect(reference, segmented)),
    'honestSpeechMs': _length(_intersect(reference, honest)),
    'segmentMs': _length(segmented),
    'flaggedMs': _length(_merge(flagged)),
    'levels': levels,
    'processingMsPerAudioSecond': watch.elapsedMicroseconds / durationMs,
  };
}

void main(List<String> args) {
  final inputs = (jsonDecode(File(args[0]).readAsStringSync()) as List<Object?>)
      .map(_object)
      .toList();
  final overrides = args.length > 2
      ? _object(jsonDecode(File(args[2]).readAsStringSync()))
      : const <String, Object?>{};
  final config = AudioCaptureConfig.fromMessage({
    ...const AudioCaptureConfig().toMessage(),
    ...overrides,
  });
  sherpa.initBindings();
  final recognizer = args.length > 3
      ? sherpa.OfflineRecognizer(
          sherpa.OfflineRecognizerConfig(
            model: sherpa.OfflineModelConfig(
              zipformerCtc: sherpa.OfflineZipformerCtcModelConfig(
                model: '${args[3]}/model.int8.onnx',
              ),
              tokens: '${args[3]}/tokens.txt',
              numThreads: 2,
              debug: false,
            ),
          ),
        )
      : null;
  for (final input in inputs) {
    stdout.writeln(jsonEncode(_run(input, config, args[1], recognizer)));
  }
  recognizer?.free();
  stdout.writeln(
    jsonEncode({'peakRssBytes': ProcessInfo.maxRss, 'config': overrides}),
  );
}
