import 'package:contracts/contracts.dart';
import 'package:eval/eval.dart';
import 'package:test/test.dart';

import 'metrics_test.dart' as fixture;

void main() {
  test('AUD-05: no observed words and no decisions are not zero refusals', () {
    final counts = fixture.count(
      fixture.annotation({1: WordStatus.correct, 2: WordStatus.correct}),
      events: const [],
    );
    expect(
      Metric.refusalRate.valueIn(counts),
      isNot(0),
      reason:
          'Missing observations must be explicit: unavailable or unverified.',
    );
  });
  test('AUD-06: one annotated omission cannot generate two true positives', () {
    final counts = fixture.count(
      fixture.annotation({1: WordStatus.correct, 2: WordStatus.omitted}),
      events: [
        fixture.event(
          CheckKind.omission,
          CheckState.confirmed,
          [2],
          id: 'first',
        ),
        fixture.event(
          CheckKind.omission,
          CheckState.confirmed,
          [2],
          id: 'duplicate',
        ),
      ],
    );
    expect(
      counts.confirmedTrue,
      1,
      reason: 'Match detections one-to-one to annotated error occurrences.',
    );
  });
}
