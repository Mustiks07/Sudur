import 'dart:convert';
import 'dart:io';

import 'package:content/content.dart';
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
  /// A measured value as tools/eval writes it: a number over a real
  /// denominator, with its bootstrap interval over people.
  Map<String, Object?> measured(String status) => {
    'value': 1.0,
    'numerator': 10,
    'denominator': 10,
    'ciLow': 0.9,
    'ciHigh': 1.0,
    'status': status,
  };

  /// An eval.json: every 5.3 metric measured with [statuses] (pass unless
  /// given), groups judged [groupStatus]. Without [complete] it has one
  /// group only (nativeLanguage: kk), which never proves mode А; with it,
  /// every group of КЧ-08 is measured (review T48.1).
  String evalJson(
    String letter, {
    required String rules,
    Map<String, String> statuses = const {},
    String groupStatus = 'pass',
    bool withGroups = true,
    bool complete = false,
  }) {
    Map<String, Object?> group() => {
      'recordings': 3,
      'precisionStatus': groupStatus,
      'precision': measured(groupStatus),
    };
    return jsonEncode({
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
          name: measured(statuses[name] ?? 'pass'),
      },
      'groups': !withGroups
          ? <String, Object?>{}
          : complete
          ? {
              for (final MapEntry(:key, :value) in kch08RequiredGroups.entries)
                key: {for (final v in value) v: group()},
            }
          : {
              'nativeLanguage': {'kk': group()},
            },
    });
  }

  group('the installed model → gate (owner decisions 01.12.2026)', () {
    late Directory model;
    const thresholds = '{"maxSkip": 4}';
    // Latin synthetic stand-in: the gate only hashes the file.
    const normalizer = '{"name": "synthetic"}';
    String identity() =>
        rulesIdentityOf(thresholds, normalizerJson: normalizer);
    setUp(() {
      model = Directory.systemTemp.createTempSync('sudur-eval');
      File('${model.path}/thresholds.json').writeAsStringSync(thresholds);
      File('${model.path}/normalizer.json').writeAsStringSync(normalizer);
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
          .writeAsStringSync(evalJson('В', rules: identity()));
      final gate = await releaseGateOf(model.path, experimental: false);
      expect(gate.mode, ReleaseMode.c);
      expect(gate.reviewsWithVoice, isTrue);
      expect(gate.ratesReading, isTrue);
    });

    test('N48.2: changed thresholds under the same rules version fail '
        'closed', () async {
      File('${model.path}/eval.json')
          .writeAsStringSync(evalJson('А', rules: identity()));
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

    test('T46.2: an evaluation made with other recognition values or '
        'without the normalizer opens nothing', () async {
      const slower = RecognitionConfig(
        asrThreads: 2,
        partialIntervalMs: 1000,
        maxPartialWindowMs: 8000,
        deviceTestSmallMax: 0.3,
        deviceTestTinyMax: 0.6,
      );
      File('${model.path}/eval.json')
          .writeAsStringSync(evalJson('В', rules: identity()));
      expect(
        (await releaseGateOf(model.path, experimental: false)).mode,
        ReleaseMode.c,
      );
      expect(
        (await releaseGateOf(
          model.path,
          experimental: false,
          parameters: AppConfig(
            audio: AppConfig.defaults.audio,
            recognition: slower,
            plan: AppConfig.defaults.plan,
            other: AppConfig.defaults.other,
          ),
        )).mode,
        ReleaseMode.d,
      );
      File('${model.path}/normalizer.json').deleteSync();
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

    test('DEC02 R48 one subgroup cannot prove mode A', () {
      final report =
          jsonDecode(evalJson('А', rules: rules)) as Map<String, Object?>;
      report['notReleaseEvidence'] = false;
      // The fixture contains only nativeLanguage:kk, no ru/uz, sex,
      // phone class or noise groups required by 5.3 / KCh-08.
      expect(
        releaseModeOf(jsonEncode(report), rulesVersion: rules),
        isNot(ReleaseMode.a),
      );
    });

    test('T48.1: every КЧ-08 group must be measured for mode А', () {
      final full = jsonDecode(
        evalJson('А', rules: rules, complete: true),
      ) as Map<String, Object?>;
      expect(
        releaseModeOf(jsonEncode(full), rulesVersion: rules),
        ReleaseMode.a,
      );
      Map<String, Object?> copy() =>
          jsonDecode(jsonEncode(full)) as Map<String, Object?>;
      Map<String, Object?> groupsOf(Map<String, Object?> r) =>
          r['groups']! as Map<String, Object?>; // Built above.
      Map<String, Object?> metricsOf(Map<String, Object?> r) =>
          r['metrics']! as Map<String, Object?>; // Built above.
      final cases = <String, void Function(Map<String, Object?>)>{
        'a missing value of a group': (r) =>
            (groupsOf(r)['nativeLanguage']! as Map<String, Object?>).remove(
              'uz',
            ),
        'a missing group': (r) => groupsOf(r).remove('noise'),
        'a group without recordings': (r) =>
            ((groupsOf(r)['gender']! as Map<String, Object?>)['f']!
                    as Map<String, Object?>)['recordings'] =
                0,
        'a group judged pass without a measured precision': (r) =>
            ((groupsOf(r)['device']! as Map<String, Object?>)['iphone']!
                    as Map<String, Object?>)
                .remove('precision'),
        'a metric pass without a value': (r) =>
            metricsOf(r)['refusalRate'] = {'status': 'pass'},
        'a metric over an empty denominator': (r) =>
            (metricsOf(r)['omissionRecall']!
                    as Map<String, Object?>)['denominator'] =
                0,
        'a metric without its interval': (r) =>
            (metricsOf(r)['precision']! as Map<String, Object?>).remove(
              'ciLow',
            ),
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        final report = copy();
        value(report);
        expect(
          releaseModeOf(jsonEncode(report), rulesVersion: rules),
          isNot(ReleaseMode.a),
          reason: key,
        );
      }
    });

    test('T48.1: the app checks the groups tools/eval is told to measure', () {
      final config = jsonDecode(
        File('../tools/eval/config/acceptance.json').readAsStringSync(),
      ) as Map<String, Object?>;
      expect(config['groups'], kch08RequiredGroups);
    });

    test('T48.1: a pass status without data proves nothing', () {
      final report =
          jsonDecode(evalJson('В', rules: rules)) as Map<String, Object?>;
      final metrics = report['metrics']! as Map<String, Object?>; // Above.
      for (final name in metrics.keys.toList()) {
        metrics[name] = {'status': 'pass'};
      }
      expect(
        releaseModeOf(jsonEncode(report), rulesVersion: rules),
        ReleaseMode.d,
      );
    });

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
          releaseModeOf(
            evalJson(letter, rules: rules, complete: true),
            rulesVersion: rules,
          ),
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
          evalJson(
            'А',
            rules: rules,
            statuses: {'omissionRecall': 'fail'},
            complete: true,
          ),
          rulesVersion: rules,
        ),
        ReleaseMode.b,
      );
      expect(
        releaseModeOf(
          evalJson('А', rules: rules, groupStatus: 'noData', complete: true),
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

    test(
      'DEC02 R48 mode G checkpoint has no automatic error outcomes',
      () async {
        await viewModel.start();
        sessions.session.emit(
          check(
            'c1',
            w2,
            kind: CheckKind.omission,
            state: CheckState.confirmed,
          ),
        );
        await viewModel.pause();
        final checkpoint = user.checkpoint!;
        expect(checkpoint.rated, isFalse);
        expect(checkpoint.checks, isEmpty);
        expect(
          checkpoint.words.singleWhere((w) => w.wordKey == w2).outcome,
          SessionWordOutcome.unverified,
        );
      },
    );

    test(
      'DEC02 R48 mode G cannot claim an automatically clean reading',
      () async {
        await viewModel.start();
        final finishing = viewModel.finish();
        sessions.session.emit(finishedEvent());
        await finishing;
        expect(user.readings.single.rated, isFalse);
        expect(viewModel.clean, isFalse);
        expect(viewModel.cleanWithoutHints, isFalse);
      },
    );

    test('T48.2: a self-correction is no verdict either, and the reading '
        'returns no verdict to the step', () async {
      await viewModel.start();
      sessions.session.emit(check('c1', w2, state: CheckState.corrected));
      await viewModel.pause();
      expect(
        user.checkpoint!.words.singleWhere((w) => w.wordKey == w2).outcome,
        SessionWordOutcome.unverified,
      );
      await viewModel.resume();
      final finishing = viewModel.finish();
      sessions.session.emit(
        const SessionFinished(
          sessionId: 's',
          atMs: 100,
          words: [
            SessionWordResult(wordKey: w1, outcome: SessionWordOutcome.read),
            SessionWordResult(
              wordKey: w2,
              outcome: SessionWordOutcome.corrected,
            ),
            SessionWordResult(wordKey: w3, outcome: SessionWordOutcome.read),
          ],
          eventIds: [],
          durationMs: 100,
          audioWasSuitable: true,
        ),
      );
      await finishing;
      expect(
        user.readings.single.words.singleWhere((w) => w.wordKey == w2).outcome,
        SessionWordOutcome.unverified,
      );
      expect(viewModel.outcome, ReadOutcome.voiceUnchecked);
      expect(viewModel.outcome.passed, isFalse);
      expect(viewModel.outcome.finished, isTrue);
    });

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
