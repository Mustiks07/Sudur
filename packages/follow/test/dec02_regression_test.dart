import 'package:contracts/contracts.dart';
import 'package:follow/follow.dart';
import 'package:quran_text/quran_text.dart';
import 'package:test/test.dart';
import 'package:testing/testing.dart';

void main() {
  test('DEC02 R43 a late-recognized repetition in overlapping audio is new',
      () {
    final stable =
        StableWords(normalizer: Normalizer.builtIn, confirmations: 1);
    RecognitionResult result(int start, int end, int tokenAt) =>
        RecognitionResult(
          sessionId: 'audit',
          segmentId: 1,
          isFinal: false,
          text: 'sample',
          tokens: [AsrToken(text: 'sample', startMs: tokenAt)],
          audioStartMs: start,
          audioEndMs: end,
          decodeMs: 0,
          info: scriptedRecognizerInfo,
        );
    final taken = [
      ...stable.accept(result(0, 8000, 1000)),
      // A different occurrence was absent from the previous hypothesis.
      // Its acoustic time is inside the overlap, not past the old end.
      ...stable.accept(result(1000, 9000, 7500)),
    ];
    expect(taken.map((t) => t.atMs), [1000, 7500]);
  });
}
