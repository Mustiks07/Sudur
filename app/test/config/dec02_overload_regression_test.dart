import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:asr_sherpa/asr_sherpa.dart';
import 'package:content/content.dart' as config;
import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:session/session.dart';
import 'package:sudur/config/prototype_real_session.dart';
import 'package:testing/testing.dart';

void main() {
  test(
    'DEC02 R49 real factory stops capture and exposes queue overload',
    () async {
      final diagnostics = ReceivePort();
      addTearDown(diagnostics.close);
      final audio = FakeSessionAudioSource();
      late SherpaCtcRecognizer recognizer;
      final session = buildPrototypeSessionWorker(
        audio,
        <String, Object?>{
          'contentJson': File(
            '../packages/testing/fixtures/content_p582_583.json',
          ).readAsStringSync(),
          'normalizerJson': File(
            '../packages/testing/fixtures/models/normalizer.abdou.json',
          ).readAsStringSync(),
          'thresholdsJson': '{}',
          'recognition': recognitionMessageOf(
            config.RecognitionConfig.defaults,
          ),
          'modelDirectory': '/test/model',
          'textVersion': 'fixture',
          'rulesVersion': 'test',
          'sessionId': 'overload',
          'diagnosticPort': diagnostics.sendPort,
        },
        createRecognizer: (id, values) => recognizer = SherpaCtcRecognizer(
          sessionId: id,
          config: values,
          workerEntrypoint: _stalledWorker,
        ),
      ) as ReadingSession;
      addTearDown(session.dispose);
      expect(
        await session.execute(
          const StartSession(
            fromWordKey: WordKey(78, 1, 1),
            toWordKey: WordKey(78, 1, 2),
            mode: SessionMode.supported,
            behavior: SessionBehavior.gentle,
          ),
        ),
        isA<Ok<void>>(),
      );
      audio.emit(const SessionAudioSegmentOpened(atMs: 0, segmentId: 1));
      for (var i = 0; i < 250; i++) {
        audio.emit(
          SessionAudioFrame(
            atMs: (i + 1) * 40,
            segmentId: 1,
            samples: Float32List(640),
            sampleRateHz: 16000,
            startMs: i * 40,
            endMs: (i + 1) * 40,
          ),
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(recognizer.overloaded, isTrue);
      expect(session.state.error, ReadingSessionError.deviceTooSlow);
      expect(audio.stopCalls + audio.pauseCalls, greaterThan(0));
    },
  );
}

void _stalledWorker(SendPort owner) {
  final requests = ReceivePort();
  owner.send(requests.sendPort);
  requests.listen((message) {
    if (message is! Map<String, Object?>) return;
    final operation = message['operation'];
    if (operation == 'acceptAudio') return;
    owner.send(<String, Object?>{
      'requestId': message['requestId'],
      'ok': true,
      'value': operation == 'load'
          ? <String, Object?>{
              'modelId': 'test/model',
              'modelVersion': '1',
              'output': 'uthmaniLettersNoDiacritics',
              'isStreaming': false,
              'hasTokenTimes': true,
            }
          : null,
    });
    if (operation == 'dispose') requests.close();
  });
}
