import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudur/ui/read/view_models/read_view_model.dart';

import '../../../test_helpers/fake_app_user_repository.dart';
import '../../reading/test_helpers.dart';
import '../read_test_helpers.dart';

void main() {
  test('DEC01 R33 background during microphone startup stays paused', () async {
    final sessions = ManualPrototypeSessionFactory();
    final vm = ReadViewModel(
      reading: FakeReadingRepository(),
      user: FakeAppUserRepository(),
      sessionFactory: sessions,
      device: FakeDevice(),
    );
    addTearDown(vm.dispose);
    await vm.open(from: w1, to: w3);
    final starting = vm.start();
    final pending = Completer<Result<void>>();
    sessions.session.startResult = pending;
    await Future<void>.delayed(Duration.zero);
    await vm.appInBackground();
    pending.complete(const Result.ok(null));
    await starting;
    expect(vm.state, isNot(ReadState.listening));
  });
  for (final mode in [ReadMode.recall, ReadMode.test]) {
    test('DEC01 R33 checkpoint preserves heard word in ${mode.name}', () async {
      final user = FakeAppUserRepository();
      final sessions = ManualPrototypeSessionFactory();
      final vm = ReadViewModel(
        reading: FakeReadingRepository(),
        user: user,
        sessionFactory: sessions,
        device: FakeDevice(),
      );
      addTearDown(vm.dispose);
      await vm.open(from: w1, to: w3);
      vm.setMode(mode);
      await vm.start();
      sessions.session.emit(revealed(w2));
      await vm.pause();
      expect(
        user.checkpoint?.words.singleWhere((w) => w.wordKey == w2).outcome,
        SessionWordOutcome.read,
      );
    });
  }
  test('DEC01 R34 disputed mistake disappears from summary errors', () async {
    final sessions = ManualPrototypeSessionFactory();
    final vm = ReadViewModel(
      reading: FakeReadingRepository(),
      user: FakeAppUserRepository(),
      sessionFactory: sessions,
      device: FakeDevice(),
    );
    addTearDown(vm.dispose);
    await vm.open(from: w1, to: w3);
    await vm.start();
    sessions.session.emit(
      check('c1', w2, kind: CheckKind.omission, state: CheckState.confirmed),
    );
    final finishing = vm.finish();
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
    await vm.dispute('c1');
    expect(vm.summary.errors, 0);
    expect(vm.summary.unverified, 1);
  });
  test(
    'DEC01 R34 self correction cannot pass a clean learning check',
    () async {
      final user = FakeAppUserRepository();
      final sessions = ManualPrototypeSessionFactory();
      final vm = ReadViewModel(
        reading: FakeReadingRepository(),
        user: user,
        sessionFactory: sessions,
        device: FakeDevice(),
      );
      addTearDown(vm.dispose);
      await vm.open(from: w1, to: w3);
      vm.setMode(ReadMode.test);
      await vm.start();
      final finishing = vm.finish();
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
      expect(vm.cleanWithoutHints, isFalse);
    },
  );
}
