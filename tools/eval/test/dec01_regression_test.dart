import 'package:contracts/contracts.dart';
import 'package:eval/eval.dart';
import 'package:test/test.dart';
import 'metrics_test.dart' as f;

void main() {
  test('DEC01 QA6 partial coverage is not zero refusals', () {
    final counts = f.count(
      f.annotation({for (var i = 1; i <= 100; i++) i: WordStatus.correct}),
      revealed: {1},
      events: [],
    );
    expect(Metric.refusalRate.valueIn(counts), isNot(0));
  });
  test('DEC01 QA6 one detection must not consume two gold errors', () {
    final counts = f.count(
      f.annotation({
        1: WordStatus.correct,
        2: WordStatus.omitted,
        3: WordStatus.omitted,
      }),
      events: [
        f.event(
          CheckKind.omission,
          CheckState.confirmed,
          [2, 3],
          id: 'broad',
        ),
        f.event(
          CheckKind.omission,
          CheckState.confirmed,
          [3],
          id: 'specific',
        ),
      ],
    );
    expect(counts.confirmedTrue, 2);
  });
}
