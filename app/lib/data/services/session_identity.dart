import 'dart:convert';

import 'package:audio_capture/audio_capture.dart' as audio;
import 'package:content/content.dart' as content;
import 'package:crypto/crypto.dart' as crypto;

// What a reading session decides with, in one place for the session worker
// and the release gate (reviews T46.2, T48.1): both compute the same
// identity from the same values, so an evaluation of one set of
// parameters never opens a mode for another.

/// The identity of everything a session decides with (review T46.2): the
/// rules version, the SHA-256 of the exact thresholds, and the SHA-256 of
/// the runtime (normalizer, recognition schedule, sound parameters, as
/// canonical JSON). The release gate and evaluation compare this string;
/// any change of a parameter that changes results makes it different.
String sessionRulesIdentity({
  required String rulesVersion,
  required String thresholdsJson,
  Map<String, Object?> runtime = const {},
}) {
  final thresholds = crypto.sha256.convert(utf8.encode(thresholdsJson));
  final identity = '$rulesVersion+thresholds-sha256:$thresholds';
  if (runtime.values.every((v) => v == null)) return identity;
  final sorted = {
    for (final key in runtime.keys.toList()..sort()) key: runtime[key],
  };
  final runtimeHash = crypto.sha256.convert(utf8.encode(jsonEncode(sorted)));
  return '$identity+runtime-sha256:$runtimeHash';
}

/// Sound capture with the parameters of the session's snapshot (review
/// N46.1): the 12.4 values of the app's config, not the built-in ones of
/// the package.
audio.AudioCaptureConfig audioCaptureConfigOf(content.AudioConfig values) =>
    audio.AudioCaptureConfig(
      ringBufferSec: values.ringBufferSec,
      preRollMs: values.preRollMs,
      postRollMs: values.postRollMs,
      segmentEndPauseMs: values.segmentEndPauseMs,
      maxSegmentMs: values.maxSegmentMs,
      reviewSnippetPadMs: values.reviewSnippetPadMs,
      quietDbfs: values.quietDbfs,
      noisyDbfs: values.noisyDbfs,
      clippingRatio: values.clippingRatio,
      signalHoldMs: values.signalHoldMs,
      activityAboveFloorDb: values.activityAboveFloorDb,
      noiseFloorWindowMs: values.noiseFloorWindowMs,
    );

/// The recognition values of the snapshot, as they cross to the worker.
Map<String, Object?> recognitionMessageOf(content.RecognitionConfig values) => {
  'asrThreads': values.asrThreads,
  'partialIntervalMs': values.partialIntervalMs,
  'maxPartialWindowMs': values.maxPartialWindowMs,
};

/// The runtime part of [sessionRulesIdentity] for a session that runs with
/// [normalizerJson] and the 12.4 [parameters]: exactly the values the
/// worker receives (`normalizerJson`, `recognition`, `audio`).
Map<String, Object?> sessionRuntimeOf({
  required String normalizerJson,
  required content.AppConfig parameters,
}) => {
  'normalizer': normalizerJson,
  'recognition': recognitionMessageOf(parameters.recognition),
  'audio': audioCaptureConfigOf(parameters.audio).toMessage(),
};
