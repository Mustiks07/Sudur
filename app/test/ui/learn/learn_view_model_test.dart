import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/models/user_models.dart';
import 'package:sudur/routing/app_router.dart';
import 'package:sudur/ui/learn/view_models/learn_view_model.dart';

import '../../test_helpers/fake_app_user_repository.dart';
import '../read/read_test_helpers.dart';

LearnPlan _plan({int start = 0}) => LearnPlan(
  unitId: 'u1',
  from: w1,
  to: w3,
  startIndex: start,
  steps: const [
    LearnStep(kind: LearnStepKind.listen, from: w1, to: w3),
    LearnStep(kind: LearnStepKind.listen, from: w1, to: w3),
    LearnStep(kind: LearnStepKind.supported, from: w1, to: w3),
    LearnStep(kind: LearnStepKind.recall, from: w1, to: w3),
    LearnStep(kind: LearnStepKind.test, from: w1, to: w3),
  ],
);

void main() {
  test('REVIEW R37 failed junction check must not finish learning', () async {
    final user = FakeAppUserRepository()
      ..learn = LearnPlan(
        startIndex: 0,
        unitId: 'u1',
        from: w1,
        to: w3,
        steps: const [
          LearnStep(kind: LearnStepKind.junction, from: w1, to: w3),
        ],
      );
    final vm = LearnViewModel(user);
    await vm.open('step-1');
    await vm.stepFinished(clean: false);
    expect(vm.state, isNot(LearnState.learned));
  });

  test('review F37.1: a failed save keeps the step where it was', () async {
    final user = FakeAppUserRepository()
      ..learn = _plan(start: 2)
      ..learnSaveFails = true;
    final vm = LearnViewModel(user);
    await vm.open('step-1');
    await vm.stepFinished(clean: true);
    expect(vm.index, 2);
    expect(vm.saveFailed, isTrue);
    user.learnSaveFails = false;
    await vm.stepFinished(clean: true);
    expect(vm.index, 3);
    expect(vm.saveFailed, isFalse);
  });

  test('review F37.2: a learning that stopped midway goes on in «Заучивание» '
      'also as a review step', () {
    const step = TodayStepData(
      id: 'p1',
      kind: TodayStepKind.passage,
      reason: TodayStepReason.recentDue,
      estimatedSeconds: 60,
      unitId: 'u1',
      from: w1,
      to: w3,
      requiresVoice: true,
      selfCheck: true,
      continuesLearning: true,
    );
    expect(locationOfStep(step), startsWith('/learn'));
  });

  test('ЗН-01: listen can be skipped; recall repeats until clean; a failed '
      'check goes back to recall; then the passage is learned', () async {
    final user = FakeAppUserRepository()..learn = _plan();
    final viewModel = LearnViewModel(user);
    await viewModel.open('step-1');
    expect(viewModel.current?.kind, LearnStepKind.listen);

    await viewModel.skipListening();
    expect(viewModel.current?.kind, LearnStepKind.supported);
    await viewModel.stepFinished(clean: false);
    expect(
      viewModel.current?.kind,
      LearnStepKind.recall,
      reason: 'reading with the text always moves on',
    );

    await viewModel.stepFinished(clean: false);
    expect(viewModel.current?.kind, LearnStepKind.recall);
    await viewModel.stepFinished(clean: true);
    expect(viewModel.current?.kind, LearnStepKind.test);

    await viewModel.stepFinished(clean: false);
    expect(viewModel.current?.kind, LearnStepKind.recall);
    await viewModel.stepFinished(clean: true);
    await viewModel.stepFinished(clean: true);

    expect(viewModel.state, LearnState.learned);
    expect(user.learnProgress['u1'], 0, reason: 'nothing left to continue');
  });

  test('ЗН-04: an unfinished learning continues where it stopped', () async {
    final user = FakeAppUserRepository()..learn = _plan(start: 3);
    final viewModel = LearnViewModel(user);
    await viewModel.open('step-1');
    expect(viewModel.current?.kind, LearnStepKind.recall);

    await viewModel.stepFinished(clean: true);
    expect(user.learnProgress['u1'], 4);
  });

  test('a new passage of Today opens learning', () {
    const step = TodayStepData(
      id: 'n1',
      kind: TodayStepKind.passage,
      reason: TodayStepReason.newMaterial,
      estimatedSeconds: 60,
      unitId: 'u1',
      from: WordKey(114, 1, 1),
      to: WordKey(114, 3, 2),
      requiresVoice: true,
    );
    expect(locationOfStep(step), '/learn?step=n1');
  });
}
