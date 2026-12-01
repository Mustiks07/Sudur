import 'dart:io';

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_view/mushaf_view.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/services/model_release.dart';
import 'package:sudur/ui/read/view_models/read_view_model.dart';

import '../../../test_helpers/fake_app_user_repository.dart';
import '../../reading/test_helpers.dart';
import '../read_test_helpers.dart';

// Review AUD-01 (QA7): the release mode comes from the model package's
// eval.json; a model that did not pass the evaluation announces no
// mistakes in the working build.
void main() {
  group('the installed model → gate (owner decision 01.12.2026)', () {
    late Directory model;
    setUp(() => model = Directory.systemTemp.createTempSync('sudur-eval'));
    tearDown(() => model.deleteSync(recursive: true));

    test('a prototype package: review goes to self-check, no rating', () async {
      File(
        '${model.path}/eval.json',
      ).writeAsStringSync('{"status": "notEvaluated", "stage": "prototype"}');
      final gate = await releaseGateOf(model.path, experimental: false);
      expect(gate.mode, ReleaseMode.d);
      expect(gate.reviewsWithVoice, isFalse);
      expect(gate.ratesReading, isFalse);
    });

    test('an evaluated model of these rules: review with voice', () async {
      File('${model.path}/eval.json').writeAsStringSync(
        '{"status": "evaluated", "rulesVersion": "$readingRulesVersion", '
        '"releaseMode": "В"}',
      );
      final gate = await releaseGateOf(model.path, experimental: false);
      expect(gate.mode, ReleaseMode.c);
      expect(gate.reviewsWithVoice, isTrue);
      expect(gate.ratesReading, isTrue);
    });

    test('no eval.json is mode Г; the development build keeps voice', () async {
      final gate = await releaseGateOf(model.path, experimental: false);
      expect(gate.mode, ReleaseMode.d);
      final dev = await releaseGateOf(model.path, experimental: true);
      expect(dev.reviewsWithVoice, isTrue);
      expect(dev.ratesReading, isTrue);
    });
  });

  group('eval.json → release mode', () {
    const rules = 'tz-12.4-v1';

    test('the prototype package (not evaluated) is mode Г', () {
      // What the app writes for a package it assembles itself.
      const prototype = '''
      {
        "status": "notEvaluated",
        "stage": "prototype",
        "reason": "not yet measured",
        "groups": {}
      }''';
      expect(releaseModeOf(prototype, rulesVersion: rules), ReleaseMode.d);
    });

    test('an evaluation of these rules gives its mode', () {
      String evaluated(String letter, {String rulesVersion = rules}) =>
          '{"status": "evaluated", "rulesVersion": "$rulesVersion", '
          '"releaseMode": "$letter"}';
      expect(releaseModeOf(evaluated('А'), rulesVersion: rules), ReleaseMode.a);
      expect(releaseModeOf(evaluated('Б'), rulesVersion: rules), ReleaseMode.b);
      expect(releaseModeOf(evaluated('В'), rulesVersion: rules), ReleaseMode.c);
      expect(releaseModeOf(evaluated('Г'), rulesVersion: rules), ReleaseMode.d);
      // An evaluation of other rules says nothing about these.
      expect(
        releaseModeOf(evaluated('А', rulesVersion: 'old'), rulesVersion: rules),
        ReleaseMode.d,
      );
      expect(releaseModeOf('not json', rulesVersion: rules), ReleaseMode.d);
    });
  });

  group('working build, model not evaluated (mode Г)', () {
    late FakeAppUserRepository user;
    late ManualPrototypeSessionFactory sessions;
    late ReadViewModel viewModel;

    setUp(() async {
      user = FakeAppUserRepository();
      sessions = ManualPrototypeSessionFactory();
      viewModel = ReadViewModel(
        reading: FakeReadingRepository(release: ReleaseGate.closed),
        user: user,
        sessionFactory: sessions,
        device: FakeDevice(),
      );
      await viewModel.open(from: w1, to: w3, stepId: 'step-1');
    });

    tearDown(() => viewModel.dispose());

    test('QA7 / AUD-01: a prototype package announces no mistakes', () async {
      expect(viewModel.announcesMistakes, isFalse);
      await viewModel.start();
      sessions.session.emit(
        check('c1', w2, kind: CheckKind.omission, state: CheckState.confirmed),
      );
      expect(viewModel.wordStates[w2], isNot(MushafWordState.error));
      expect(viewModel.reviewChecks, isEmpty);

      final finishing = viewModel.finish();
      sessions.session.emit(
        const SessionFinished(
          sessionId: 's',
          atMs: 100,
          words: [
            SessionWordResult(wordKey: w1, outcome: SessionWordOutcome.read),
            SessionWordResult(wordKey: w2, outcome: SessionWordOutcome.error),
            SessionWordResult(wordKey: w3, outcome: SessionWordOutcome.read),
          ],
          eventIds: ['c1'],
          durationMs: 100,
          audioWasSuitable: true,
        ),
      );
      await finishing;

      final result = user.readings.single;
      // Reading on the visible text gives the plan no rating (13.2).
      expect(result.rated, isFalse);
      // No automatic mistake goes into the plan: the word could not be
      // checked, and no check event is written.
      expect(result.checks, isEmpty);
      expect(
        result.words.singleWhere((w) => w.wordKey == w2).outcome,
        SessionWordOutcome.unverified,
      );
      expect(viewModel.wordStates[w2], isNot(MushafWordState.error));
      expect(viewModel.summary.errors, 0);
    });

    test('QA7 / AUD-01: visible text only, no strict behavior', () async {
      expect(viewModel.mode, ReadMode.supported);
      expect(viewModel.strict, isFalse);
      viewModel
        ..setMode(ReadMode.recall)
        ..setStrict(value: true);
      expect(viewModel.mode, ReadMode.supported);
      expect(viewModel.strict, isFalse);
      expect(viewModel.experimentLabel, isFalse);

      await viewModel.start();
      final started = sessions.session.commands
          .whereType<StartSession>()
          .single;
      expect(started.behavior, SessionBehavior.gentle);
      expect(started.mode, SessionMode.supported);
    });
  });

  test(
    'development build: everything available, marked as experiment',
    () async {
      final sessions = ManualPrototypeSessionFactory();
      final viewModel = ReadViewModel(
        reading: FakeReadingRepository(
          release: const ReleaseGate(mode: ReleaseMode.d, experimental: true),
        ),
        user: FakeAppUserRepository(),
        sessionFactory: sessions,
        device: FakeDevice(),
      );
      addTearDown(viewModel.dispose);
      await viewModel.open(from: w1, to: w3);

      expect(viewModel.experimentLabel, isTrue);
      expect(viewModel.announcesMistakes, isTrue);
      viewModel
        ..setMode(ReadMode.recall)
        ..setStrict(value: true);
      expect(viewModel.mode, ReadMode.recall);
      expect(viewModel.strict, isTrue);
      await viewModel.start();
      sessions.session.emit(
        check('c1', w2, kind: CheckKind.omission, state: CheckState.confirmed),
      );
      expect(viewModel.wordStates[w2], MushafWordState.error);
    },
  );
}
