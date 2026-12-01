import 'package:contracts/contracts.dart';
import 'package:follow/follow.dart';
import 'package:quran_text/quran_text.dart';
import 'package:test/test.dart';
import 'package:testing/testing.dart';

void main() {
  test('DEC01 QA1 repeated word in a new acoustic window is new', () {
    final stable =
        StableWords(normalizer: Normalizer.builtIn, confirmations: 1);
    RecognitionResult result(int start, bool last) => RecognitionResult(
          sessionId: 'audit',
          segmentId: 1,
          isFinal: last,
          text: 'sample',
          tokens: [AsrToken(text: 'sample', startMs: start + 100)],
          audioStartMs: start,
          audioEndMs: start + 500,
          decodeMs: 0,
          info: scriptedRecognizerInfo,
        );
    final taken = [
      ...stable.accept(result(0, false)),
      ...stable.accept(result(1000, false)),
    ];
    expect(taken.map((t) => t.atMs), [100, 1100]);
  });
}
