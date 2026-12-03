// Astra's regression tests, kept as written (AUD-02, AUD-04).
// ignore_for_file: lines_longer_than_80_chars, require_trailing_commas

import 'dart:io';
import 'package:contracts/contracts.dart';
import 'package:follow/follow.dart';
import 'package:quran_text/quran_text.dart';
import 'package:test/test.dart';
import 'package:testing/testing.dart';

void main() {
  test('AUD-02: a final correction must not silently lose a heard word', () {
    final stable =
        StableWords(normalizer: Normalizer.builtIn, confirmations: 2);
    final script = RecognitionScript()
      ..segmentWithPartials([
        ['a', 'x'],
        ['a', 'x'],
      ], [
        'a',
        'b',
        'c'
      ]);
    final taken = [for (final r in script.results) ...stable.accept(r)];
    expect(taken.map((t) => t.text), contains('b'),
        reason:
            'Final evidence replaces x with b; offset-only consumption loses b.');
  });
  test('AUD-04: alignment must retain distinct acoustic times within a segment',
      () {
    final words = switch (ContentJsonSource(
            File('../testing/fixtures/content_p582_583.json')
                .readAsStringSync())
        .loadWords()) {
      Ok(:final value) => value,
      Error(:final error) => throw error,
    };
    final text = InMemoryQuranText(
        words: words,
        normalizers: [Normalizer.builtIn],
        params: SearchParams.defaults);
    final passage =
        words.where((w) => w.key.surah == 78 && w.key.ayah == 1).toList();
    final heard = passage
        .map((w) => text.searchKey(w.key, Normalizer.builtIn.id).value)
        .toList();
    final follower = Follower(
        text: text,
        normalizer: Normalizer.builtIn,
        from: passage.first.key,
        to: passage.last.key,
        params: FollowParams.defaults);
    final update = follower.accept(RecognitionResult(
      sessionId: 'audit',
      segmentId: 1,
      isFinal: true,
      text: heard.join(' '),
      tokens: [
        for (var i = 0; i < heard.length; i++)
          AsrToken(text: heard[i], startMs: 100 + i * 500)
      ],
      audioStartMs: 0,
      audioEndMs: 5000,
      decodeMs: 0,
      info: scriptedRecognizerInfo,
    ));
    expect(update.path.length, greaterThanOrEqualTo(2));
    expect(update.path.first.heard.atMs, lessThan(update.path.last.heard.atMs),
        reason:
            'A 5-second segment is not a point in time for self-correction and poor-signal attribution.');
  });
}
