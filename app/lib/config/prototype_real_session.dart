import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:asr_sherpa/asr_sherpa.dart';
import 'package:audio_capture/audio_capture.dart' as audio;
import 'package:check/check.dart';
import 'package:content/content.dart' as content;
import 'package:contracts/contracts.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:follow/follow.dart';
import 'package:quran_text/quran_text.dart';
import 'package:session/session.dart';
import 'package:sudur/data/services/prototype_session.dart';

/// Creates the isolate bridge used by a production prototype session.
///
/// The seam keeps lifecycle races deterministic in tests while production uses
/// [ReadingSessionIsolate.spawn].
typedef PrototypeSessionIsolateSpawner =
    Future<Result<ReadingSessionIsolate>> Function({
      required SessionIsolateWorkerFactory factory,
      required SessionAudioSource audioSource,
      Object? configuration,
    });

Future<Result<ReadingSessionIsolate>> _spawnReadingSessionIsolate({
  required SessionIsolateWorkerFactory factory,
  required SessionAudioSource audioSource,
  Object? configuration,
}) => ReadingSessionIsolate.spawn(
  factory: factory,
  audioSource: audioSource,
  configuration: configuration,
);

/// Builds production prototype sessions.
///
/// Scripted sessions remain available to tests through their separate factory.
final class RealPrototypeReadingSessionFactory
    implements PrototypeReadingSessionFactory {
  /// Creates the production factory.
  new({this.spawner = _spawnReadingSessionIsolate});

  /// Isolate lifecycle seam used by regression tests.
  final PrototypeSessionIsolateSpawner spawner;
  var _nextSession = 1;

  @override
  PrototypeReadingSession create(PrototypeSessionConfiguration configuration) =>
      _RealPrototypeReadingSession(
        configuration,
        sessionId: 'prototype-${_nextSession++}',
        spawner: spawner,
      );
}

final class _RealPrototypeReadingSession implements PrototypeReadingSession {
  new(this._configuration, {required this.sessionId, required this._spawner});

  final PrototypeSessionConfiguration _configuration;
  final String sessionId;
  final PrototypeSessionIsolateSpawner _spawner;
  final StreamController<SessionEvent> _events =
      StreamController<SessionEvent>.broadcast(sync: true);
  final StreamController<Exception> _failures =
      StreamController<Exception>.broadcast(sync: true);
  final StreamController<PrototypeSessionDiagnostic> _diagnostics =
      StreamController<PrototypeSessionDiagnostic>.broadcast(sync: true);

  PrototypeSessionInput _input = const PrototypeMicrophoneInput();
  ReadingSessionIsolate? _isolate;
  Future<Result<ReadingSessionIsolate>>? _spawnResult;
  StreamSubscription<SessionEvent>? _eventSubscription;
  StreamSubscription<ReadingSessionState>? _stateSubscription;
  StreamSubscription<SessionIsolateFailure>? _failureSubscription;
  ReceivePort? _diagnosticPort;
  StreamSubscription<Object?>? _diagnosticSubscription;
  var _disposed = false;

  @override
  Stream<SessionEvent> get events => _events.stream;

  @override
  Stream<Exception> get failures => _failures.stream;

  @override
  Stream<PrototypeSessionDiagnostic> get diagnostics => _diagnostics.stream;

  @override
  Future<void> configureInput(PrototypeSessionInput input) async {
    if (_isolate != null || _spawnResult != null) {
      throw const PrototypeRealSessionException(
        'alreadyStarted',
        'The input cannot change after the session worker starts.',
      );
    }
    _input = input;
  }

  @override
  Future<Result<void>> execute(SessionCommand command) async {
    if (_disposed) {
      return const Result<void>.error(
        PrototypeRealSessionException(
          'disposed',
          'The prototype session is disposed.',
        ),
      );
    }
    var isolate = _isolate;
    if (isolate == null) {
      if (command is! StartSession) {
        return const Result<void>.error(
          PrototypeRealSessionException(
            'notStarted',
            'Start the session before sending this command.',
          ),
        );
      }
      final spawned = await (_spawnResult ??= _spawn());
      switch (spawned) {
        case Error<ReadingSessionIsolate>(:final error):
          return Result<void>.error(error);
        case Ok<ReadingSessionIsolate>(:final value):
          isolate = value;
      }
    }
    return await isolate.execute(command);
  }

  Future<Result<ReadingSessionIsolate>> _spawn() async {
    final diagnosticPort = ReceivePort();
    _diagnosticPort = diagnosticPort;
    _diagnosticSubscription = diagnosticPort.listen(_onDiagnosticMessage);
    late final PrototypeSessionAudioSource source;
    source = PrototypeSessionAudioSource(
      capture: audio.AudioCaptureService(
        sessionId: sessionId,
        config: audioCaptureConfigOf(_configuration.parameters.audio),
      ),
      input: _input,
      vadModelPath: _configuration.vadModelPath,
      expectedSessionId: sessionId,
      onDiagnostic: _diagnostics.add,
      onFileFinished: () {
        final isolate = _isolate;
        if (isolate != null) unawaited(isolate.execute(const Stop()));
      },
    );
    final spawned = await _spawner(
      factory: createPrototypeSessionWorker,
      audioSource: source,
      configuration: _workerConfiguration(
        _configuration,
        sessionId,
        diagnosticPort.sendPort,
      ),
    );
    if (spawned case Ok<ReadingSessionIsolate>(:final value)) {
      if (_disposed) {
        await value.dispose();
        return const Result<ReadingSessionIsolate>.error(
          PrototypeRealSessionException(
            'disposed',
            'The prototype session was disposed during startup.',
          ),
        );
      }
      _isolate = value;
      _eventSubscription = value.events.listen(_events.add);
      // A session ending in an error reaches the screen as a failure: an
      // overloaded recognizer stopped capture (review T49.1).
      _stateSubscription = value.states.listen((state) {
        if (state.error case final error?) {
          _failures.add(
            PrototypeRealSessionException(
              error.name,
              'The reading session stopped: ${error.name}.',
            ),
          );
        }
      });
      _failureSubscription = value.failures.listen(_failures.add);
    }
    return spawned;
  }

  void _onDiagnosticMessage(Object? message) {
    if (message case ['checkpoint', final List<Object?> heard]) {
      _diagnostics.add(
        PrototypeSessionDiagnostic(
          PrototypeDiagnosticKind.checkpoint,
          heardWords: [
            for (final key in heard)
              if (key is String) WordKey.parse(key),
          ],
        ),
      );
      return;
    }
    if (message case ['recognition', final bool isFinal, final int decodeMs]) {
      _diagnostics.add(
        PrototypeSessionDiagnostic(
          isFinal
              ? PrototypeDiagnosticKind.recognitionFinal
              : PrototypeDiagnosticKind.recognitionPartial,
          decodeMs: decodeMs,
        ),
      );
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _spawnResult;
    await _eventSubscription?.cancel();
    await _stateSubscription?.cancel();
    await _failureSubscription?.cancel();
    await _diagnosticSubscription?.cancel();
    _diagnosticPort?.close();
    await _isolate?.dispose();
    await _events.close();
    await _failures.close();
    await _diagnostics.close();
  }
}

/// Root-isolate audio source shared by live microphone and real-time WAV input.
final class PrototypeSessionAudioSource implements SessionAudioSource {
  /// Creates a source around the platform-facing capture service.
  new({
    required this._capture,
    required this._input,
    required this._vadModelPath,
    required this._expectedSessionId,
    required this._onFileFinished,
    required this._onDiagnostic,
  });

  final audio.AudioCaptureService _capture;
  final PrototypeSessionInput _input;
  final String _vadModelPath;
  final String _expectedSessionId;
  final void Function() _onFileFinished;
  final void Function(PrototypeSessionDiagnostic) _onDiagnostic;
  final audio.AudioCaptureSessionEventMapper _mapper =
      audio.AudioCaptureSessionEventMapper();
  final StreamController<Result<SessionAudioEvent>> _events =
      StreamController<Result<SessionAudioEvent>>.broadcast(sync: true);

  StreamSubscription<Result<Object>>? _subscription;
  var _started = false;
  var _disposed = false;
  var _fileFinished = false;

  @override
  Stream<Result<SessionAudioEvent>> get events => _events.stream;

  @override
  Future<Result<void>> start(String sessionId) async {
    if (_disposed) return _failure('disposed', 'The source is disposed.');
    if (_started) return _failure('alreadyStarted', 'The source has started.');
    if (sessionId != _expectedSessionId) {
      return _failure('sessionIdMismatch', 'The session id does not match.');
    }
    _subscription = _capture.events.listen(_forward);
    final result = switch (_input) {
      PrototypeMicrophoneInput() => _capture.startMicrophone(
        vadModelPath: _vadModelPath,
        permissionExplanationShown: true,
      ),
      PrototypeWavInput(:final path) => _capture.startFile(
        vadModelPath: _vadModelPath,
        wavPath: path,
      ),
    };
    final started = await result;
    if (started case Error<void>()) {
      await _subscription?.cancel();
      _subscription = null;
      return started;
    }
    _started = true;
    return started;
  }

  void _forward(Result<Object> result) {
    switch (result) {
      case Error<Object>(:final error):
        _events.add(Result<SessionAudioEvent>.error(error));
      case Ok<Object>(:final value):
        if (value is audio.FileInputFinished && !_fileFinished) {
          _fileFinished = true;
          _onFileFinished();
        }
        final event = _mapper.map(value);
        if (event != null) {
          if (event is SessionAudioSegmentOpened) {
            _onDiagnostic(
              const PrototypeSessionDiagnostic(
                PrototypeDiagnosticKind.segmentOpened,
              ),
            );
          } else if (event is SessionAudioSegmentClosed) {
            _onDiagnostic(
              const PrototypeSessionDiagnostic(
                PrototypeDiagnosticKind.segmentClosed,
              ),
            );
          }
          _events.add(Result<SessionAudioEvent>.ok(event));
        }
    }
  }

  @override
  Future<Result<void>> pause() => switch (_input) {
    PrototypeMicrophoneInput() => _capture.notifyInterruption(
      audio.CapturePauseReason.background,
    ),
    PrototypeWavInput() => Future<Result<void>>.value(
      _failure('wavPauseUnsupported', 'WAV playback cannot be paused.'),
    ),
  };

  @override
  Future<Result<void>> resume() => switch (_input) {
    PrototypeMicrophoneInput() => _capture.resumeMicrophone(),
    PrototypeWavInput() => Future<Result<void>>.value(
      _failure('wavResumeUnsupported', 'WAV playback cannot be resumed.'),
    ),
  };

  @override
  Future<Result<void>> stop() => _capture.stop();

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _subscription?.cancel();
    await _capture.dispose();
    await _events.close();
  }

  Result<void> _failure(String code, String message) =>
      Result<void>.error(PrototypeRealSessionException(code, message));
}

/// Top-level worker factory required by [ReadingSessionIsolate].
SessionIsolateWorker createPrototypeSessionWorker(
  SessionAudioSource audioSource,
  Object? rawConfiguration,
) => buildPrototypeSessionWorker(
  audioSource,
  rawConfiguration,
  createRecognizer: (sessionId, config) =>
      SherpaCtcRecognizer(sessionId: sessionId, config: config),
);

/// [createPrototypeSessionWorker] with the recognizer as a seam, so tests
/// run the real factory with a scripted recognizer.
@visibleForTesting
SessionIsolateWorker buildPrototypeSessionWorker(
  SessionAudioSource audioSource,
  Object? rawConfiguration, {
  required SpeechRecognizer Function(
    String sessionId,
    SherpaRecognizerConfig config,
  )
  createRecognizer,
}) {
  if (rawConfiguration is! Map<String, Object?>) {
    throw const PrototypeRealSessionException(
      'invalidConfiguration',
      'The session worker configuration is invalid.',
    );
  }
  final contentJson = _requiredString(rawConfiguration, 'contentJson');
  final normalizerJson = _requiredString(rawConfiguration, 'normalizerJson');
  final sessionId = _requiredString(rawConfiguration, 'sessionId');
  final diagnosticPort = rawConfiguration['diagnosticPort'];
  if (diagnosticPort is! SendPort) {
    throw const PrototypeRealSessionException(
      'invalidConfiguration',
      'The diagnostic port is invalid.',
    );
  }
  // One snapshot of the model's parameters for the whole session (review
  // AUD-10): parsed once here, never re-read while the session runs.
  final params = SessionParamsSnapshot.parse(
    _requiredString(rawConfiguration, 'thresholdsJson'),
    rulesVersion: _requiredString(rawConfiguration, 'rulesVersion'),
    runtime: {
      'normalizer': _requiredString(rawConfiguration, 'normalizerJson'),
      'recognition': rawConfiguration['recognition'],
      'audio': rawConfiguration['audio'],
    },
  );
  // Either the prototype content (pages 582–583) or the whole-Quran text
  // (format 2, ADR 0004) for any passage.
  final loaded = rawConfiguration['wholeQuranText'] == true
      ? QuranTextJsonSource(contentJson).loadWords()
      : ContentJsonSource(contentJson).loadWords();
  final words = switch (loaded) {
    Ok(:final value) => value,
    Error(:final error) => throw error,
  };
  final normalizer = switch (Normalizer.fromJson(normalizerJson)) {
    Ok(:final value) => value,
    Error(:final error) => throw error,
  };
  final text = InMemoryQuranText(
    words: words,
    normalizers: <Normalizer>[normalizer],
    params: params.search,
  );
  return ReadingSession(
    recognizer: _DiagnosticSpeechRecognizer(
      createRecognizer(
        sessionId,
        recognizerConfigOf(rawConfiguration['recognition']),
      ),
      diagnosticPort,
    ),
    audioSource: audioSource,
    text: text,
    normalizer: normalizer,
    versions: ReadingVersions(
      modelId: 'pending',
      modelVersion: 'pending',
      rulesVersion: params.rulesVersion,
      textVersion: _requiredString(rawConfiguration, 'textVersion'),
    ),
    modelDirectory: _requiredString(rawConfiguration, 'modelDirectory'),
    createSessionId: () => sessionId,
    followParams: params.follow,
    checkParams: params.check,
    checkpointStore: _PortCheckpointStore(diagnosticPort),
  );
}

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

/// The recognizer's parameters from [recognitionMessageOf]; a missing or
/// broken message stops the session instead of using other values.
SherpaRecognizerConfig recognizerConfigOf(Object? message) {
  if (message case {
    'asrThreads': final int threads,
    'partialIntervalMs': final int partial,
    'maxPartialWindowMs': final int window,
  }) {
    return SherpaRecognizerConfig(
      asrThreads: threads,
      partialIntervalMs: partial,
      maxPartialWindowMs: window,
    );
  }
  throw const PrototypeRealSessionException(
    'invalidConfiguration',
    'The recognition parameters are invalid.',
  );
}

/// The follow, check and search parameters of one session, from the
/// model package's `thresholds.json` (review AUD-10).
@immutable
final class SessionParamsSnapshot {
  const new _({
    required this.follow,
    required this.check,
    required this.search,
    required this.sha256,
    required this.rulesVersion,
  });

  /// Validates [thresholdsJson] and takes its parameters. Throws
  /// [PrototypeRealSessionException] for a broken file: a session never
  /// silently falls back to the built-in values.
  /// [runtime] is everything else that changes what the session decides —
  /// the normalizer, the recognition schedule, the sound parameters: its
  /// hash joins the rules identity, so an evaluation of one runtime never
  /// passes for another (review T46.2).
  factory parse(
    String thresholdsJson, {
    required String rulesVersion,
    Map<String, Object?> runtime = const {},
  }) {
    try {
      final json = jsonDecode(thresholdsJson);
      if (json is! Map<String, Object?>) {
        throw const FormatException('thresholds.json is not an object.');
      }
      final follow = FollowParams.fromJson(json);
      final check = CheckParams.fromJson(json);
      final hash = crypto.sha256.convert(utf8.encode(thresholdsJson));
      return SessionParamsSnapshot._(
        follow: follow,
        check: check,
        search: SearchParams(ngramSize: follow.ngramSize),
        sha256: '$hash',
        // The parameters a session used are stored with every attempt.
        rulesVersion: sessionRulesIdentity(
          rulesVersion: rulesVersion,
          thresholdsJson: thresholdsJson,
          runtime: runtime,
        ),
      );
    } on FormatException {
      throw const PrototypeRealSessionException(
        'invalidThresholds',
        'The model parameters are invalid.',
      );
    }
  }

  /// Following parameters.
  final FollowParams follow;

  /// Mistake detection parameters.
  final CheckParams check;

  /// Text search parameters.
  final SearchParams search;

  /// SHA-256 of the exact `thresholds.json` the session uses.
  final String sha256;

  /// The rules version with [sha256]: what the session's events carry.
  final String rulesVersion;
}

/// Sends the session's checkpoints to the screen, which keeps them durably
/// with the reading (review N33.1): the word keys heard so far only.
final class _PortCheckpointStore implements SessionCheckpointStore {
  new(this._port);

  final SendPort _port;

  @override
  Future<Result<void>> save(SessionCheckpoint checkpoint) async {
    _port.send(<Object?>[
      'checkpoint',
      [for (final word in checkpoint.heardWords) '$word'],
    ]);
    return const Result.ok(null);
  }
}

Map<String, Object?> _workerConfiguration(
  PrototypeSessionConfiguration configuration,
  String sessionId,
  SendPort diagnosticPort,
) => <String, Object?>{
  'contentJson': configuration.contentJson,
  'wholeQuranText': configuration.wholeQuranText,
  'normalizerJson': configuration.normalizerJson,
  'thresholdsJson': configuration.thresholdsJson,
  'recognition': recognitionMessageOf(configuration.parameters.recognition),
  'audio': audioCaptureConfigOf(configuration.parameters.audio).toMessage(),
  'modelDirectory': configuration.modelDirectory,
  'textVersion': configuration.textVersion,
  'rulesVersion': configuration.rulesVersion,
  'sessionId': sessionId,
  'diagnosticPort': diagnosticPort,
};

final class _DiagnosticSpeechRecognizer implements SpeechRecognizer {
  new(this._delegate, this._diagnosticPort);

  final SpeechRecognizer _delegate;
  final SendPort _diagnosticPort;

  @override
  RecognizerInfo get info => _delegate.info;

  /// Results with their timing for diagnostics; an overload of the sherpa
  /// recognizer's queue arrives as [RecognizerOverloaded] (review T49.1),
  /// so the session stops capture instead of losing speech silently.
  @override
  Stream<RecognitionResult> get results {
    final delegate = _delegate;
    final results = delegate.results.map((result) {
      _diagnosticPort.send(<Object?>[
        'recognition',
        result.isFinal,
        result.decodeMs,
      ]);
      return result;
    });
    if (delegate is! SherpaCtcRecognizer) return results;
    final controller = StreamController<RecognitionResult>.broadcast();
    StreamSubscription<RecognitionResult>? forwarded;
    StreamSubscription<RecognizerRequestOutcome>? watched;
    controller
      ..onListen = () {
        forwarded = results.listen(
          controller.add,
          onError: controller.addError,
        );
        watched = delegate.outcomes.listen((outcome) {
          if (outcome.result case Error(
            error: SherpaRecognizerException(code: 'deviceTooSlow'),
          )) {
            controller.addError(const RecognizerOverloaded());
          }
        });
      }
      ..onCancel = () async {
        await forwarded?.cancel();
        await watched?.cancel();
      };
    return controller.stream;
  }

  @override
  Future<Result<void>> load(String modelDirectory) =>
      _delegate.load(modelDirectory);

  @override
  void acceptAudio(Float32List samples, int sampleRateHz, int startMs) =>
      _delegate.acceptAudio(samples, sampleRateHz, startMs);

  @override
  void closeSegment(int segmentId) => _delegate.closeSegment(segmentId);

  @override
  Future<void> dispose() => _delegate.dispose();
}

String _requiredString(Map<String, Object?> values, String key) {
  final value = values[key];
  if (value is String && value.isNotEmpty) return value;
  throw PrototypeRealSessionException(
    'invalidConfiguration',
    'The session worker field $key is invalid.',
  );
}

/// Safe configuration or lifecycle failure without audio or recognized text.
final class PrototypeRealSessionException implements Exception {
  /// Creates a safe failure.
  const new(this.code, this.message);

  /// Stable machine-readable code.
  final String code;

  /// Safe diagnostic text.
  final String message;

  @override
  String toString() => 'PrototypeRealSessionException($code): $message';
}
