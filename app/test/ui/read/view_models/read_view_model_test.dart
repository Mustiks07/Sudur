import 'dart:typed_data';

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_view/mushaf_view.dart';
import 'package:sudur/config/prototype_real_session.dart';
import 'package:sudur/data/services/device_service.dart';
import 'package:sudur/data/services/prototype_session.dart';
import 'package:sudur/ui/read/view_models/read_view_model.dart';

import '../../../test_helpers/fake_app_user_repository.dart';
import '../../reading/test_helpers.dart';
import '../read_test_helpers.dart';

void main() {
  late FakeReadingRepository reading;
  late FakeAppUserRepository user;
  late ManualPrototypeSessionFactory sessions;
  late ReadViewModel viewModel;
  late FakeDevice device;

  setUp(() async {
    reading = FakeReadingRepository();
    user = FakeAppUserRepository();
    sessions = ManualPrototypeSessionFactory();
    device = FakeDevice();
    viewModel = ReadViewModel(
      reading: reading,
      user: user,
      sessionFactory: sessions,
      device: device,
    );
    await viewModel.open(from: w1, to: w3, stepId: 'step-1');
  });

  tearDown(() => viewModel.dispose());

  test('REVIEW R33 finishing settles when the session worker fails', () async {
    await viewModel.start();
    var settled = false;
    final finishing = viewModel.finish().then((_) => settled = true);
    sessions.session.emitFailure(Exception('worker-exited'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(viewModel.state, ReadState.error);
    expect(
      settled,
      isTrue,
      reason: 'The Stop waiter must be cancelled on failure.',
    );
    await finishing;
  });

  test(
    'REVIEW R33 position tracking must not reveal a word in test mode',
    () async {
      viewModel.setMode(ReadMode.test);
      await viewModel.start();
      sessions.session.emit(at(w2));
      expect(viewModel.wordStates[w2], MushafWordState.hidden);
    },
  );

  test('REVIEW R33 first-letter hint must not reveal the whole word', () async {
    await viewModel.start();
    sessions.session.emit(
      const HintGiven(
        sessionId: 's',
        atMs: 10,
        kind: HintKind.firstLetter,
        wordKey: w2,
      ),
    );
    expect(
      viewModel.wordStates[w2],
      isNot(MushafWordState.revealedByHint),
      reason: 'The view paints the entire canonical word for this state.',
    );
  });

  test('a first-letter hint is listed until the word opens', () async {
    await viewModel.start();
    sessions.session.emit(
      const HintGiven(
        sessionId: 's',
        atMs: 10,
        kind: HintKind.firstLetter,
        wordKey: w2,
      ),
    );
    expect(viewModel.letterHints, {w2});
    sessions.session.emit(
      const WordRevealed(
        sessionId: 's',
        atMs: 20,
        word: w2,
        reason: RevealReason.heard,
      ),
    );
    expect(viewModel.letterHints, isEmpty);
  });

  test('a Stop that fails ends «Закончить» with the error', () async {
    await viewModel.start();
    sessions.session.stopResult = const Result<void>.error(
      FormatException('stop failed'),
    );
    await viewModel.finish().timeout(const Duration(seconds: 1));
    expect(viewModel.state, ReadState.error);
  });

  test('a pause keeps the reading so far; «Закончить» drops the copy '
      '(docs/tz 10.6, ЭЧ-07)', () async {
    await viewModel.start();
    sessions.session.emit(
      const WordRevealed(
        sessionId: 's',
        atMs: 10,
        word: w2,
        reason: RevealReason.heard,
      ),
    );
    await viewModel.appInBackground();
    expect(viewModel.state, ReadState.paused);
    expect(viewModel.pauseReason, PauseReason.background);
    final kept = user.checkpoint;
    expect(kept, isNotNull);
    final outcomes = {for (final w in kept!.words) w.wordKey: w.outcome};
    expect(outcomes[w2], SessionWordOutcome.read);
    expect(outcomes[w3], SessionWordOutcome.notRead);

    await viewModel.resume();
    final finishing = viewModel.finish();
    sessions.session.emit(
      const SessionFinished(
        sessionId: 's',
        atMs: 100,
        words: [
          SessionWordResult(wordKey: w1, outcome: SessionWordOutcome.read),
          SessionWordResult(wordKey: w2, outcome: SessionWordOutcome.read),
          SessionWordResult(wordKey: w3, outcome: SessionWordOutcome.read),
        ],
        eventIds: [],
        durationMs: 100,
        audioWasSuitable: true,
      ),
    );
    await finishing;
    expect(user.checkpoint, isNull);
  });

  test('AUD-14: «слышу» only while speech is picked out, not for a good '
      'level alone', () async {
    await viewModel.start();
    sessions.session.emit(
      const SignalQuality(
        sessionId: 's',
        atMs: 10,
        level: SignalQualityLevel.ok,
      ),
    );
    expect(viewModel.sound, SoundIndicator.silence);
    sessions.session.emitDiagnostic(
      const PrototypeSessionDiagnostic(PrototypeDiagnosticKind.segmentOpened),
    );
    expect(viewModel.sound, SoundIndicator.hearing);
    sessions.session.emitDiagnostic(
      const PrototypeSessionDiagnostic(PrototypeDiagnosticKind.segmentClosed),
    );
    expect(viewModel.sound, SoundIndicator.silence);
  });

  test(
    'REVIEW R34 no speech must not pass the learning or exercise check',
    () async {
      await viewModel.start();
      final finishing = viewModel.finish();
      sessions.session.emit(
        const SessionFinished(
          sessionId: 's',
          atMs: 100,
          words: [
            SessionWordResult(wordKey: w1, outcome: SessionWordOutcome.notRead),
            SessionWordResult(wordKey: w2, outcome: SessionWordOutcome.notRead),
            SessionWordResult(wordKey: w3, outcome: SessionWordOutcome.notRead),
          ],
          eventIds: [],
          durationMs: 100,
          audioWasSuitable: false,
        ),
      );
      await finishing;
      expect(viewModel.cleanWithoutHints, isFalse);
      expect(viewModel.clean, isFalse);
    },
  );

  test('review F34.1: where playing would write a file, «Послушать себя» '
      'is off', () async {
    device.playsFromMemory = false;
    await viewModel.start();
    sessions.session
      ..emit(check('c1', w2, state: CheckState.confirmed))
      ..snippets['c1'] = ReviewAudio(
        samples: Float32List.fromList([0, 0.5]),
        sampleRate: 16000,
      );
    final finishing = viewModel.finish();
    sessions.session.emit(finishedEvent());
    await finishing;
    expect(viewModel.listeningUnavailableHere, isTrue);
    expect(viewModel.canListenToSelf('c1'), isFalse);
  });

  test(
    'REVIEW R36 downloading a model must preserve an exercise fixed mode',
    () async {
      reading.voice = false;
      await viewModel.open(from: w1, to: w3, mode: ReadMode.test);
      await viewModel.downloadModel();
      expect(viewModel.exercise, isTrue);
      expect(viewModel.mode, ReadMode.test);
    },
  );

  test(
    'recall hides all but the first word; support shows all (ЭЧ-01, 13)',
    () {
      expect(viewModel.state, ReadState.ready);
      expect(viewModel.wordStates[w1], MushafWordState.normal);
      expect(viewModel.wordStates[w2], MushafWordState.hidden);

      viewModel.setMode(ReadMode.supported);
      expect(viewModel.wordStates.values.toSet(), {MushafWordState.normal});

      viewModel
        ..setMode(ReadMode.test)
        ..setShowFirstWord(value: false);
      expect(viewModel.wordStates[w1], MushafWordState.hidden);
    },
  );

  test('no model: modelMissing, then download prepares again', () async {
    reading.voice = false;
    await viewModel.open(from: w1, to: w3);
    expect(viewModel.state, ReadState.error);
    expect(viewModel.error, ReadError.modelMissing);

    await viewModel.downloadModel();
    expect(reading.downloads, 1);
    expect(viewModel.state, ReadState.ready);
  });

  test('start sends the mode and behavior; heard words appear', () async {
    viewModel.setStrict(value: true);
    await viewModel.start();
    final start = sessions.session.commands.whereType<StartSession>().single;
    expect(start.mode, SessionMode.recall);
    expect(start.behavior, SessionBehavior.strict);
    expect(viewModel.state, ReadState.listening);

    sessions.session.emit(revealed(w2));
    expect(viewModel.wordStates[w2], MushafWordState.correct);
  });

  test('in “test myself” nothing appears until the end', () async {
    viewModel.setMode(ReadMode.test);
    await viewModel.start();
    sessions.session
      ..emit(revealed(w2))
      ..emit(check('c', w3));
    expect(viewModel.wordStates[w2], MushafWordState.hidden);
    expect(viewModel.wordStates[w3], MushafWordState.hidden);
  });

  test('the hint ladder goes letter, word, next ayah, ayah (ЭЧ-04)', () async {
    await viewModel.start();
    for (var i = 0; i < 5; i++) {
      await viewModel.hint();
    }
    expect(
      sessions.session.commands.whereType<RequestHint>().map((h) => h.kind),
      [
        HintKind.firstLetter,
        HintKind.word,
        HintKind.nextAyahStart,
        HintKind.wholeAyah,
        HintKind.wholeAyah,
      ],
    );
    sessions.session.emit(revealed(w2));
    await viewModel.hint();
    expect(
      sessions.session.commands.whereType<RequestHint>().last.kind,
      HintKind.firstLetter,
      reason: 'the ladder starts again after a word opened',
    );
  });

  test(
    'a word that does not open is offered without penalty (ЭЧ-12)',
    () async {
      await viewModel.start();
      sessions.session
        ..emit(ok)
        ..emit(at(w2))
        ..emit(at(w2));
      expect(viewModel.stuckWord, isNull);
      sessions.session.emit(at(w2));
      expect(viewModel.stuckWord, w2);

      viewModel.unlockStuckWord();
      expect(viewModel.wordStates[w2], MushafWordState.notHeard);
      expect(viewModel.stuckWord, isNull);
    },
  );

  test('with a poor signal no unlock is offered', () async {
    await viewModel.start();
    sessions.session.emit(
      const SignalQuality(
        sessionId: 's',
        atMs: 1,
        level: SignalQualityLevel.noisy,
      ),
    );
    for (var i = 0; i < 4; i++) {
      sessions.session.emit(at(w2));
    }
    expect(viewModel.stuckWord, isNull);
    expect(viewModel.sound, SoundIndicator.poor);
  });

  test('strict: read again, then a hint is offered (ЭЧ-05)', () async {
    viewModel.setStrict(value: true);
    await viewModel.start();
    sessions.session.emit(check('a', w2));
    expect(viewModel.strictWord, w2);
    expect(viewModel.offerHint, isFalse);
    sessions.session.emit(check('b', w2));
    expect(viewModel.offerHint, isTrue);

    sessions.session.emit(revealed(w2));
    expect(viewModel.strictWord, isNull);
    expect(viewModel.offerHint, isFalse);
  });

  test(
    'finish writes the attempt with checks, hints and unlocked words',
    () async {
      await viewModel.start();
      await viewModel.hint();
      sessions.session
        ..emit(ok)
        ..emit(check('c1', w2))
        ..emit(
          const CheckStateChanged(
            sessionId: 's',
            atMs: 20,
            eventId: 'c1',
            from: CheckState.preliminary,
            to: CheckState.confirmed,
            reason: 'context',
          ),
        )
        ..emit(at(w3))
        ..emit(at(w3))
        ..emit(at(w3));
      viewModel.unlockStuckWord();

      final finishing = viewModel.finish();
      expect(viewModel.state, ReadState.finishing);
      expect(sessions.session.stops, 1);
      sessions.session.emit(finishedEvent());
      await finishing;

      expect(viewModel.state, ReadState.finished);
      final result = user.readings.single;
      expect(result.stepId, 'step-1');
      expect(result.mode, SessionMode.recall);
      expect(result.hints, {HintKind.firstLetter: 1});
      expect(result.checks.single.state, CheckState.confirmed);
      expect(result.checks.single.heardText, 'heard-test');
      expect(result.unlocked, {w3});
      expect(viewModel.wordStates[w3], MushafWordState.notHeard);
    },
  );

  test('review: summary, filter, and the marks of test mode', () async {
    viewModel.setMode(ReadMode.test);
    await viewModel.start();
    sessions.session
      ..emit(check('a', w2, state: CheckState.confirmed))
      ..emit(check('b', w3, state: CheckState.corrected));
    expect(viewModel.wordStates[w2], MushafWordState.hidden);
    final finishing = viewModel.finish();
    sessions.session.emit(
      const SessionFinished(
        sessionId: 's',
        atMs: 100,
        words: [
          SessionWordResult(wordKey: w1, outcome: SessionWordOutcome.read),
          SessionWordResult(wordKey: w2, outcome: SessionWordOutcome.error),
          SessionWordResult(wordKey: w3, outcome: SessionWordOutcome.corrected),
        ],
        eventIds: ['a', 'b'],
        durationMs: 100,
        audioWasSuitable: true,
      ),
    );
    await finishing;

    expect(viewModel.state, ReadState.finished);
    expect(viewModel.wordStates[w2], MushafWordState.error);
    expect(viewModel.clean, isFalse);
    final summary = viewModel.summary;
    expect((summary.independent, summary.withHints, summary.errors), (2, 0, 1));
    viewModel.setReviewFilter(ReviewFilter.corrections);
    expect(viewModel.reviewChecks.map((c) => c.eventId), ['b']);
    viewModel.setReviewFilter(ReviewFilter.errors);
    expect(viewModel.reviewChecks.map((c) => c.eventId), ['a']);

    await viewModel.dispute('a');
    expect(user.disputed, [('stored-a', 'unit-1')]);
    expect(viewModel.reviewChecks, isEmpty, reason: 'no longer confirmed');
  });

  test('ЭЧ-09: the screen stays on only while reading', () async {
    expect(device.screenOn, isFalse);
    await viewModel.start();
    expect(device.screenOn, isTrue);
    final finishing = viewModel.finish();
    sessions.session.emit(finishedEvent());
    await finishing;
    expect(device.screenOn, isFalse);
  });

  test(
    'ЗВ-02, ЗВ-07: own audio is played from memory and dropped on leave',
    () async {
      await viewModel.start();
      sessions.session
        ..emit(check('c1', w2, state: CheckState.confirmed))
        ..snippets['c1'] = ReviewAudio(
          samples: Float32List.fromList([0, 0.5, -0.5]),
          sampleRate: 16000,
        );
      final finishing = viewModel.finish();
      sessions.session.emit(finishedEvent());
      await finishing;

      expect(viewModel.canListenToSelf('c1'), isTrue);
      expect(viewModel.canListenToSelf('other'), isFalse);
      await viewModel.listenToSelf('c1');
      expect(device.played.single.samples, hasLength(3));

      await viewModel.shareSummary('summary');
      expect(device.shared, ['summary']);

      viewModel.closeReview();
      expect(sessions.session.reviewsClosed, 1);
      // The player and its copy of the audio are dropped (N34.4).
      expect(device.releases, 1);
      expect(viewModel.canListenToSelf('c1'), isFalse);
    },
  );

  test('a WAV in memory: 16-bit mono PCM with the right header', () {
    final wav = wavBytes(
      ReviewAudio(samples: Float32List.fromList([0, 1, -1]), sampleRate: 16000),
    );
    expect(wav, hasLength(44 + 3 * 2));
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    final data = ByteData.sublistView(wav);
    expect(data.getUint32(24, Endian.little), 16000);
    expect(data.getInt16(46, Endian.little), 32767);
    expect(data.getInt16(48, Endian.little), -32767);
  });

  test('microphone denied is shown as micDenied', () async {
    await viewModel.start();
    sessions.session.emitFailure(
      const PrototypeRealSessionException('micDenied', 'denied'),
    );
    expect(viewModel.state, ReadState.error);
    expect(viewModel.error, ReadError.micDenied);
    expect(device.screenOn, isFalse);
    await viewModel.openSettings();
    expect(device.settingsOpened, 1);
  });

  test('Q19 / F33.6: «Продолжить с места остановки» starts at the kept '
      'word; the words before stay open', () async {
    user.resumeAt = w2;
    await viewModel.open(from: w1, to: w3, stepId: 'step-1');
    expect(viewModel.resumeAt, w2);

    viewModel.continueFromStop();
    expect(viewModel.resumeAt, isNull);
    expect(viewModel.continueFrom, w2);
    expect(viewModel.wordStates[w1], MushafWordState.correct);

    await viewModel.start();
    final started = sessions.session.commands.whereType<StartSession>().single;
    expect(started.fromWordKey, w2);
    expect(started.toWordKey, w3);

    final finishing = viewModel.finish();
    sessions.session.emit(
      const SessionFinished(
        sessionId: 's',
        atMs: 100,
        words: [
          SessionWordResult(wordKey: w2, outcome: SessionWordOutcome.read),
          SessionWordResult(wordKey: w3, outcome: SessionWordOutcome.read),
        ],
        eventIds: [],
        durationMs: 100,
        audioWasSuitable: true,
      ),
    );
    await finishing;
    // Only the continued part is written: the first part was written last
    // time and is not rated twice.
    expect(user.readings.single.from, w2);
  });

  test('Q19 / F33.6: without a kept place the reading starts at the '
      'beginning', () async {
    expect(viewModel.resumeAt, isNull);
    await viewModel.start();
    final started = sessions.session.commands.whereType<StartSession>().single;
    expect(started.fromWordKey, w1);
  });

  test(
    'N46.2: the versions of SessionStarted go with a clean reading',
    () async {
      await viewModel.start();
      sessions.session.emit(
        const SessionStarted(
          sessionId: 's',
          atMs: 0,
          fromWordKey: w1,
          toWordKey: w3,
          mode: SessionMode.recall,
          versions: versions,
        ),
      );
      final finishing = viewModel.finish();
      sessions.session.emit(finishedEvent());
      await finishing;
      final result = user.readings.single;
      expect(result.checks, isEmpty);
      expect(result.versions, versions);
    },
  );

  test('T49.1: the phone not keeping up keeps the reading so far and shows '
      'deviceTooSlow', () async {
    await viewModel.start();
    sessions.session.emit(revealed(w1));
    sessions.session.emitFailure(
      const PrototypeRealSessionException('deviceTooSlow', 'overloaded'),
    );
    await Future<void>.delayed(Duration.zero);
    expect(viewModel.state, ReadState.error);
    expect(viewModel.error, ReadError.deviceTooSlow);
    expect(user.checkpoint, isNotNull);
  });
}
