import 'dart:io';

import 'package:check/check.dart';
import 'package:contracts/contracts.dart';
import 'package:quran_text/quran_text.dart';
import 'package:test/test.dart';

import 'helpers.dart';

// Review QA12 (AUD-11): a similar spelling tells where the reader is, not
// that the word was said right. Heard words are search keys of the canon
// fixture; no Arabic text is typed here.
void main() {
  final strong = CheckParams.defaults.strongMatch;

  /// Another word of the canon whose key is similar enough to [w]'s to
  /// count as a strong match by spelling alone.
  String? similarCanonWord(Word w) {
    final key = heard(w);
    for (final other in quran.words) {
      final o = heard(other);
      if (o != key && similarity(o, key) >= strong) return o;
    }
    return null;
  }

  final words = ayahs(78, 6, 8);
  final index = words.indexWhere((w) => similarCanonWord(w) != null);

  test('the fixture has a word with a similar other canon word', () {
    expect(index, isNonNegative);
  });

  test(
      'QA12: another real word of the canon in its place is not confirmed '
      'correct: it stays «could not verify», never an error', () {
    final other = similarCanonWord(words[index])!; // Checked above.
    final reading = [
      for (final (i, w) in words.indexed) (w, i == index ? other : heard(w)),
    ];
    final r = runCheck(byAyah(reading), to: words.last.key);
    expect(confirmedMistakes(r.events), isEmpty);
    final event = finals(r.events).values.singleWhere(
          (e) =>
              e.words.contains(words[index].key) &&
              e.kind != CheckKind.repetition,
        );
    expect(event.state, CheckState.unverified);
    expect(event.heardText, other, reason: 'ПО-13: as heard');
  });

  test(
      'QA12: a near spelling that is no word of the canon still locates '
      'and matches as before (strongMatch is not changed)', () {
    final w = words[index];
    final near = misread(w, low: strong, high: 1);
    expect(quran.isCanonKey(SearchKey(near), normalizer.id), isFalse);
    final reading = [
      for (final (i, x) in words.indexed) (x, i == index ? near : heard(x)),
    ];
    final r = runCheck(byAyah(reading), to: words.last.key);
    expect(
      finals(r.events).values.where(
            (e) => e.words.contains(w.key) && e.kind != CheckKind.repetition,
          ),
      isEmpty,
    );
  });

  test('QA12: the canon knows its own keys only', () {
    for (final w in words) {
      expect(quran.isCanonKey(SearchKey(heard(w)), normalizer.id), isTrue);
    }
    expect(
      quran.isCanonKey(const SearchKey('not-a-canon-key'), normalizer.id),
      isFalse,
    );
  });

  test(
      'QA12 / AUD-11: 2:31:8 heard in place of 2:30:4 (whole canon, both '
      'normalizers) is not confirmed correct', () {
    final words = switch (QuranTextJsonSource(
      File('../testing/fixtures/quran_text.json').readAsStringSync(),
    ).loadWords()) {
      Ok(:final value) => value,
      Error(:final error) => throw error,
    };
    final model = switch (Normalizer.fromJson(
      File(
        '../testing/fixtures/models/normalizer.abdou.json',
      ).readAsStringSync(),
    )) {
      Ok(:final value) => value,
      Error(:final error) => throw error,
    };
    for (final rules in [normalizer, model]) {
      final canon = InMemoryQuranText(
        words: words,
        normalizers: [rules],
        params: SearchParams.defaults,
      );
      final passage = [
        for (final w in words)
          if (w.key.surah == 2 && w.key.ayah == 30) w,
      ];
      const target = WordKey(2, 30, 4);
      final other = canon.searchKey(const WordKey(2, 31, 8), rules.id).value;
      final expected = canon.searchKey(target, rules.id).value;
      expect(other, isNot(expected));
      expect(similarity(other, expected), greaterThanOrEqualTo(strong));
      final reading = [
        for (final w in passage)
          (w, w.key == target ? other : canon.searchKey(w.key, rules.id).value),
      ];
      final r = runCheck(
        byAyah(reading),
        from: passage.first.key,
        to: passage.last.key,
        text: canon,
        usingNormalizer: rules,
      );
      expect(confirmedMistakes(r.events), isEmpty, reason: rules.id.value);
      final event = finals(r.events).values.singleWhere(
            (e) => e.words.contains(target) && e.kind != CheckKind.repetition,
          );
      expect(event.state, CheckState.unverified, reason: rules.id.value);
    }
  });
}
