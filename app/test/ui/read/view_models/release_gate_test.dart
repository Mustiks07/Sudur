import 'dart:convert';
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
  /// An eval.json as tools/eval writes it: every 5.3 metric with
  /// [statuses] (pass unless given), groups judged [groupStatus].
  String evalJson(
    String letter, {
    required String rules,
    Map<String, String> statuses = const {},
    String groupStatus = 'pass',
    bool withGroups = true,
  }) => jsonEncode({
    'status': 'evaluated',
    'rulesVersion': rules,
    'releaseMode': letter,
    'metrics': {
      for (final name in const [
        'followRevealedInPlace',
        'followRevealedNotRead',
        'precision',
        'omissionRecall',
        'substitutionRecall',
        'falseAlarmsPer1000',
        'refusalRate',
        'selfCorrectionRecall',
      ])
        name: {'status': statuses[name] ?? 'pass'},
    },
    'groups': withGroups
        ? {
            'nativeLanguage': {
              'kk': {'recordings': 3, 'precisionStatus': groupStatus},
            },
          }
        : <String, Object?>{},
  });

  group('the installed model → gate (owner decisions 01.12.2026)', () {
    late Directory model;
    const thresholds = '{"maxSkip": 4}';
    setUp(() {
      model = Directory.systemTemp.createTempSync('sudur-eval');
      File('${model.path}/thresholds.json').writeAsStringSync(thresholds);
    });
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

    test('N48.2: an evaluation of exactly these thresholds counts', () async {
      File('${model.path}/eval.json')
          .writeAsStringSync(evalJson('В', rules: rulesIdentityOf(thresholds)));
      final gate = await releaseGateOf(model.path, experimental: false);
      expect(gate.mode, ReleaseMode.c);
      expect(gate.reviewsWithVoice, isTrue);
      expect(gate.ratesReading, isTrue);
    });

    test('N48.2: changed thresholds under the same rules version fail '
        'closed', () async {
      File('${model.path}/eval.json')
          .writeAsStringSync(evalJson('А', rules: rulesIdentityOf(thresholds)));
      File('${model.path}/thresholds.json').writeAsStringSync('{"maxSkip": 5}');
      final gate = await releaseGateOf(model.path, experimental: false);
      expect(gate.mode, ReleaseMode.d);
      // The bare rules version no longer opens it either.
      File('${model.path}/eval.json')
          .writeAsStringSync(evalJson('А', rules: readingRulesVersion));
      expect(
        (await releaseGateOf(model.path, experimental: false)).mode,
        ReleaseMode.d,
      );
    });

    test(
      'N48.2: no eval.json is mode Г, not an error; dev keeps voice',
      () async {
        final gate = await releaseGateOf(model.path, experimental: false);
        expect(gate.mode, ReleaseMode.d);
        final dev = await releaseGateOf(model.path, experimental: true);
        expect(dev.reviewsWithVoice, isTrue);
        expect(dev.ratesReading, isTrue);
      },
    );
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

    test('a complete evaluation of these rules gives its mode', () {
      for (final (letter, mode) in const [
        ('А', ReleaseMode.a),
        ('Б', ReleaseMode.b),
        ('В', ReleaseMode.c),
        ('Г', ReleaseMode.d),
      ]) {
        expect(
          releaseModeOf(evalJson(letter, rules: rules), rulesVersion: rules),
          mode,
        );
      }
      // An evaluation of other rules says nothing about these.
      expect(
        releaseModeOf(evalJson('А', rules: 'old'), rulesVersion: rules),
        ReleaseMode.d,
      );
      expect(releaseModeOf('not json', rulesVersion: rules), ReleaseMode.d);
    });

    test('N48.2: the claimed letter is capped by the statuses', () {
      expect(
        releaseModeOf(
          evalJson('А', rules: rules, statuses: {'omissionRecall': 'fail'}),
          rulesVersion: rules,
        ),
        ReleaseMode.b,
      );
      expect(
        releaseModeOf(
          evalJson('А', rules: rules, groupStatus: 'noData'),
          rulesVersion: rules,
        ),
        ReleaseMode.b,
      );
      expect(
        releaseModeOf(
          evalJson('А', rules: rules, statuses: {'precision': 'fail'}),
          rulesVersion: rules,
        ),
        ReleaseMode.c,
      );
      // A missing metric fails closed.
      expect(
        releaseModeOf(
          '{"status":"evaluated","rulesVersion":"$rules","releaseMode":"А",'
          '"metrics":{},"groups":{"g":{"v":{"precisionStatus":"pass"}}}}',
          rulesVersion: rules,
        ),
        ReleaseMode.d,
      );
    });

    test('N48.2: a real tools/eval report is read by the same rules '
        '(producer → consumer)', () {
      final report = jsonDecode(
        File('../tools/eval/reference/report.json').readAsStringSync(),
      ) as Map<String, Object?>;
      // The reference report predates the eval.json fields: add them as
      // tools/eval now writes them.
      final evaluated = jsonEncode({
        ...report,
        'status': 'evaluated',
        'rulesVersion': rules,
      });
      final mode = releaseModeOf(evaluated, rulesVersion: rules);
      final claimed = switch (report['releaseMode']) {
        'А' => ReleaseMode.a,
        'Б' => ReleaseMode.b,
        'В' => ReleaseMode.c,
        _ => ReleaseMode.d,
      };
      // Every metric and group is understood: the reference passes all
      // metrics but lacks some required groups, so it stays Б as it says.
      expect(claimed, ReleaseMode.b);
      expect(mode, claimed);
    });

    test('N47.3: a report marked not release evidence opens nothing', () {
      final marked = jsonEncode({
        ...jsonDecode(evalJson('А', rules: rules)) as Map<String, Object?>,
        'notReleaseEvidence': true,
      });
      expect(releaseModeOf(marked, rulesVersion: rules), ReleaseMode.d);
    });

    // Review 01.12, Astra's regression (format only).
    test('DEC01 QA7 evaluated label without group evidence fails closed', () {
      expect(
        releaseModeOf(
          '{"status":"evaluated","rulesVersion":"r","releaseMode":"А",'
          '"groups":{}}',
          rulesVersion: 'r',
        ),
        ReleaseMode.d,
      );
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
