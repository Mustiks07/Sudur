import 'package:contracts/contracts.dart';
import 'package:follow/follow.dart';
import 'package:quran_text/quran_text.dart';
import 'package:test/test.dart';
import 'package:testing/testing.dart';

List<String> texts(List<Token> tokens) => [for (final t in tokens) t.text];

void main() {
  late StableWords stable;
  setUp(
    () => stable = StableWords(
      normalizer: Normalizer.builtIn,
      confirmations: FollowParams.defaults.stableConfirmations,
    ),
  );

  List<List<String>> feed(RecognitionScript script) => [
        for (final r in script.results) texts(stable.accept(r)),
      ];

  test('a partial word is stable once two partials agree on it', () {
    final out = feed(RecognitionScript()..segment(['a', 'b', 'c']));
    expect(out, [
      <String>[],
      ['a'],
      ['b'],
      ['c'],
    ]);
  });

  test('a word that changes between partials waits for agreement', () {
    final out = feed(
      RecognitionScript()
        ..segmentWithPartials(
          [
            ['a', 'x'],
            ['a', 'b'],
            ['a', 'b', 'c'],
          ],
          ['a', 'b', 'c', 'd'],
        ),
    );
    expect(out.expand((w) => w), ['a', 'b', 'c', 'd']);
    expect(out.expand((w) => w), isNot(contains('x')));
  });

  test('the final result makes the rest stable; later results are ignored', () {
    final script = RecognitionScript()..segment(['a', 'b']);
    final results = script.results;
    final out = [for (final r in results) texts(stable.accept(r))];
    expect(out.expand((w) => w), ['a', 'b']);
    expect(stable.accept(results.last), isEmpty);
  });

  test('sliding windows are stitched by overlap', () {
    final out = feed(
      RecognitionScript()
        ..slidingSegment(['a', 'b', 'c', 'd', 'e', 'f'], windowWords: 3),
    );
    expect(out.expand((w) => w), ['a', 'b', 'c', 'd', 'e', 'f']);
  });

  test('keeps tokens as recognized next to their keys', () {
    final mark = String.fromCharCode(0x064E);
    final tokens = stable.tokenize('a$mark b');
    expect(tokens.map((t) => t.text), ['a$mark', 'b']);
    expect(tokens.map((t) => t.key), const [SearchKey('a'), SearchKey('b')]);
  });

  test('a new segment starts afresh', () {
    final script = RecognitionScript()
      ..segment(['a', 'b'])
      ..segment(['a', 'b']);
    expect(feed(script).expand((w) => w), ['a', 'b', 'a', 'b']);
  });

  test('FollowParams.fromJson keeps defaults for missing keys', () {
    final p =
        FollowParams.fromJson(const {'beamSize': 7, 'openThreshold': 0.8});
    expect(p.beamSize, 7);
    expect(p.openThreshold, 0.8);
    expect(p.maxSkip, FollowParams.defaults.maxSkip);
    expect(
      () => FollowParams.fromJson(const {'beamSize': 'x'}),
      throwsFormatException,
    );
  });

  test('scripted results carry the session and segment ids', () {
    final r = (RecognitionScript(sessionId: 's')..segment(['a'])).results;
    expect(r.map((x) => (x.sessionId, x.segmentId, x.isFinal)), [
      ('s', 1, false),
      ('s', 1, true),
    ]);
    expect(r.first, isA<RecognitionResult>());
  });

  group(
      'QA1: a later result revises taken words without losing or doubling '
      'them (AUD-02)', () {
    List<String> all(List<List<String>> partials, List<String> last) => [
          for (final r in (RecognitionScript()
                ..segmentWithPartials(partials, last))
              .results)
            ...texts(stable.accept(r)),
        ];

    test('replacement at the start of a partial', () {
      expect(
        all([
          ['x', 'b'],
          ['x', 'b'],
        ], [
          'a',
          'b',
        ]),
        ['x', 'b', 'a'],
      );
    });

    test('a deleted word is not taken twice', () {
      expect(
        all([
          ['a', 'x', 'b'],
          ['a', 'x', 'b'],
        ], [
          'a',
          'b',
        ]),
        ['a', 'x', 'b'],
      );
    });

    test('an inserted word at the start is taken', () {
      expect(
        all([
          ['b', 'c'],
          ['b', 'c'],
        ], [
          'a',
          'b',
          'c',
        ]),
        ['b', 'c', 'a'],
      );
    });

    test('the same word read again is a new word', () {
      expect(
        all([
          ['a', 'a'],
          ['a', 'a'],
        ], [
          'a',
          'a',
          'a',
        ]),
        ['a', 'a', 'a'],
      );
    });
  });

  test(
      'QA1: word times come from the tokens; without them none is guessed '
      '(AUD-04)', () {
    final timed = stable.tokenize(
      'a b',
      tokens: const [
        AsrToken(text: 'a', startMs: 100),
        AsrToken(text: 'b', startMs: 600),
      ],
    );
    expect([for (final t in timed) t.atMs], [100, 600]);
    final chars = stable.tokenize(
      'ab cd',
      tokens: const [
        AsrToken(text: 'a', startMs: 100),
        AsrToken(text: 'b', startMs: 200),
        AsrToken(text: ' ', startMs: 300),
        AsrToken(text: 'c', startMs: 400),
        AsrToken(text: 'd', startMs: 500),
      ],
    );
    expect([for (final t in chars) t.atMs], [100, 400]);
    expect([for (final t in stable.tokenize('a b')) t.atMs], [null, null]);
  });

  group('T43.1: a slid window pairs words by their own sound', () {
    RecognitionResult timed(
      int start,
      int end,
      List<(String, int)> words,
    ) =>
        RecognitionResult(
          sessionId: 's',
          segmentId: 1,
          isFinal: false,
          text: words.map((w) => w.$1).join(' '),
          tokens: [for (final (t, at) in words) AsrToken(text: t, startMs: at)],
          audioStartMs: start,
          audioEndMs: end,
          decodeMs: 0,
          info: scriptedRecognizerInfo,
        );

    late StableWords one;
    setUp(
      () => one = StableWords(normalizer: Normalizer.builtIn, confirmations: 1),
    );

    test('the same word decoded again a little later is not doubled', () {
      expect(texts(one.accept(timed(0, 4000, [('a', 1000), ('b', 2000)]))), [
        'a',
        'b',
      ]);
      // The window slid; both words are the same sound, their times moved
      // by a frame or two; one new word follows.
      expect(
        texts(
          one.accept(
            timed(500, 5000, [('a', 1040), ('b', 1960), ('c', 4500)]),
          ),
        ),
        ['c'],
      );
    });

    test('the same text again past the middle of the old word gap is new', () {
      expect(texts(one.accept(timed(0, 4000, [('a', 1000), ('b', 3000)]))), [
        'a',
        'b',
      ]);
      // «b» at 3600 is nearer to the end of the old audio than to the
      // old «b»: a repetition the earlier hypothesis had not heard yet.
      expect(
        texts(one.accept(timed(500, 5000, [('b', 3600), ('c', 4600)]))),
        ['b', 'c'],
      );
    });
  });
}
