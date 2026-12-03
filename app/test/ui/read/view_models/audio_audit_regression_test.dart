// Astra's regression test, kept as written (AUD-13, AUD-03).
// ignore_for_file: lines_longer_than_80_chars

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_view/mushaf_view.dart';
import 'package:sudur/ui/read/view_models/read_view_model.dart';

import '../../../test_helpers/fake_app_user_repository.dart';
import '../../reading/test_helpers.dart';
import '../read_test_helpers.dart';

void main() {
  late ReadViewModel viewModel;
  late ManualPrototypeSessionFactory sessions;
  setUp(() async {
    sessions = ManualPrototypeSessionFactory();
    viewModel = ReadViewModel(
      reading: FakeReadingRepository(),
      user: FakeAppUserRepository(),
      sessionFactory: sessions,
      device: FakeDevice(),
    );
    await viewModel.open(from: w1, to: w3);
  });
  tearDown(() => viewModel.dispose());
  for (final mode in [ReadMode.recall, ReadMode.test]) {
    test('AUD-13: a position update alone must not expose text in ${mode.name}', () async {
      viewModel.setMode(mode);
      await viewModel.start();
      sessions.session.emit(at(w2));
      expect(
        viewModel.wordStates[w2],
        MushafWordState.hidden,
        reason:
            'current is painted visibly; no WordRevealed or hint was received.',
      );
    });
  }
  test(
    'AUD-03 UI: a repetition must not repaint a correct word as error',
    () async {
      await viewModel.start();
      sessions.session
        ..emit(revealed(w2))
        ..emit(
          check(
            'repeat',
            w2,
            kind: CheckKind.repetition,
            state: CheckState.confirmed,
          ),
        );
      expect(viewModel.wordStates[w2], MushafWordState.correct);
    },
  );
}
