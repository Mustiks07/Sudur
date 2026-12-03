import 'package:check/check.dart';
import 'package:contracts/contracts.dart';
import 'package:eval/src/annotation.dart';
import 'package:meta/meta.dart';

/// The self-correction window of check (docs/tz 12.4: `selfCorrectionMs`,
/// `selfCorrectionWords`). A correction inside it should have made the
/// event `corrected`; a later one is a new attempt (docs/tz 10.5).
@immutable
final class CorrectionWindow {
  /// Creates a window.
  const CorrectionWindow({required this.words, required this.ms});

  /// The window [params] check runs with.
  factory CorrectionWindow.of(CheckParams params) => CorrectionWindow(
        words: params.selfCorrectionWords,
        ms: params.selfCorrectionMs,
      );

  /// The window of check's built-in parameters.
  static final CorrectionWindow defaults = CorrectionWindow.of(
    CheckParams.defaults,
  );

  /// Words after the mistake within which a correction counts.
  final int words;

  /// Milliseconds after the mistake within which a correction counts.
  final int ms;

  /// Whether the self-correction of [word] came inside the window. A word
  /// without correction timing is taken as corrected at once.
  bool contains(AnnotatedWord word) =>
      (word.correctionAfterWords ?? 0) <= words &&
      (word.correctionAfterMs ?? 0) <= ms;
}

/// What following and checking produced for one recording.
@immutable
final class RecordingOutcome {
  /// Creates an outcome.
  RecordingOutcome({
    required this.revealed,
    this.checkEvents,
    List<WordKey>? openings,
  }) : openings = openings ?? List.unmodifiable(revealed);

  /// Words revealed because they were heard.
  final Set<WordKey> revealed;

  /// Every opening in the order it happened (review AUD-06): a word opened
  /// again shows up again, which [revealed] hides.
  final List<WordKey> openings;

  /// All check events in order, or `null` if checking did not run (then
  /// check metrics have no data).
  final List<CheckEvent>? checkEvents;
}

/// Kinds of check events that are reading mistakes (docs/tz ПО-01).
const Set<CheckKind> mistakeKinds = {
  CheckKind.omission,
  CheckKind.substitution,
  CheckKind.insertion,
  CheckKind.jump,
};

/// Numerators and denominators of the docs/tz 5.3 metrics for a set of
/// recordings. Counts add up, so metrics of any group, and of bootstrap
/// samples, come from summed counts.
@immutable
final class Counts {
  /// Creates counts; every field defaults to zero.
  const Counts({
    this.readCleanly = 0,
    this.revealedReadCleanly = 0,
    this.revealed = 0,
    this.revealedNotRead = 0,
    this.hasCheck = false,
    this.confirmed = 0,
    this.confirmedTrue = 0,
    this.omitted = 0,
    this.omittedFound = 0,
    this.substituted = 0,
    this.substitutedFound = 0,
    this.normalWords = 0,
    this.normalUnverified = 0,
    this.selfCorrected = 0,
    this.selfCorrectedFound = 0,
    this.duplicateConfirmed = 0,
    this.normalSpoken = 0,
    this.normalObserved = 0,
    this.repeatedOpenings = 0,
  });

  /// Sum of many counts; the sum of none has check data vacuously.
  factory Counts.sum(Iterable<Counts> all) =>
      all.fold(const Counts(hasCheck: true), (a, b) => a + b);

  /// Counts one recording.
  ///
  /// Words marked `unclear` are left out everywhere, and so are check events
  /// that touch them: nothing about such a word can be judged. [window]
  /// decides whether a self-correction should have been caught.
  /// [normalNoise] are the noise conditions of "recordings of normal
  /// quality" (docs/tz КЧ-06).
  /// Insertions and jumps are matched to annotated spans by time, with
  /// [timeToleranceMs] slack.
  factory Counts.of(
    Annotation annotation,
    RecordingOutcome outcome, {
    required Set<String> normalNoise,
    required int timeToleranceMs,
    CorrectionWindow? window,
  }) {
    final within = window ?? CorrectionWindow.defaults;
    final words = {
      for (final w in annotation.words)
        if (w.status != WordStatus.unclear) w.key: w,
    };
    final unclear = {
      for (final w in annotation.words)
        if (w.status == WordStatus.unclear) w.key,
    };
    final revealed = outcome.revealed.difference(unclear);
    final normal = normalNoise.contains(annotation.noise);
    // Words that were spoken aloud (all but omitted ones): something should
    // have been observed about each of them (review AUD-05).
    final spoken = [
      for (final w in words.values)
        if (w.status != WordStatus.omitted) w.key,
    ];
    final seenOpenings = <WordKey>{};
    var repeatedOpenings = 0;
    for (final key in outcome.openings) {
      if (!unclear.contains(key) && !seenOpenings.add(key)) {
        repeatedOpenings++;
      }
    }

    final counts = Counts(
      readCleanly: words.values.where((w) => w.readCleanly).length,
      revealedReadCleanly: words.values
          .where((w) => w.readCleanly && revealed.contains(w.key))
          .length,
      revealed: revealed.length,
      revealedNotRead:
          revealed.where((k) => !(words[k]?.wasRead ?? false)).length,
      normalSpoken: normal ? spoken.length : 0,
      normalObserved: normal ? spoken.where(revealed.contains).length : 0,
      repeatedOpenings: repeatedOpenings,
    );

    final events = outcome.checkEvents;
    if (events == null) return counts;

    // The last state of every event counts.
    final finals = <String, CheckEvent>{};
    for (final e in events) {
      finals[e.eventId] = e;
    }
    final judged = [
      for (final e in finals.values)
        if (!e.words.any(unclear.contains)) e,
    ];
    final confirmed = judged
        .where(
          (e) =>
              mistakeKinds.contains(e.kind) &&
              (e.state == CheckState.confirmed ||
                  e.state == CheckState.disputed),
        )
        .toList();

    bool overlaps(CheckEvent e, AnnotatedSpan s) =>
        s.startMs <= e.audioEndMs + timeToleranceMs &&
        e.audioStartMs <= s.endMs + timeToleranceMs;

    bool isTrueWord(WordKey k) => switch (words[k]) {
          null => false,
          // Corrected outside the window: a new attempt, so the confirmed
          // mistake stands (docs/tz 10.5).
          final w when w.status == WordStatus.selfCorrected =>
            !within.contains(w),
          final w => w.isMistake,
        };

    // One-to-one matching (review AUD-06, N47.2): a maximum bipartite
    // matching between confirmed events and annotated mistakes — a word
    // occurrence, or an insertion/jump span. One event finds at most one
    // mistake and one mistake is found by at most one event; an event
    // that could only find mistakes already found by others is a repeated
    // alarm, counted apart.
    final wordEvents = [
      for (final e in confirmed)
        if (e.kind == CheckKind.omission || e.kind == CheckKind.substitution)
          [
            for (final k in e.words)
              if (isTrueWord(k)) k,
          ],
    ];
    final spanEvents = [
      for (final e in confirmed)
        if (e.kind == CheckKind.insertion || e.kind == CheckKind.jump)
          [
            for (final s in e.kind == CheckKind.insertion
                ? annotation.insertions
                : annotation.jumps)
              if (overlaps(e, s)) s,
          ],
    ];
    final wordMatches = maxMatching(wordEvents);
    final spanMatches = maxMatching(spanEvents);
    final confirmedTrue = wordMatches + spanMatches;
    final duplicateConfirmed = [
          ...wordEvents,
          ...spanEvents,
        ].where((candidates) => candidates.isNotEmpty).length -
        confirmedTrue;
    // КЧ-04 counts a mistake as found only by an event of the same kind.
    final flaggedOmission = <WordKey>{
      for (final e in confirmed)
        if (e.kind == CheckKind.omission) ...e.words,
    };
    final flaggedSubstitution = <WordKey>{
      for (final e in confirmed)
        if (e.kind == CheckKind.substitution) ...e.words,
    };
    Set<WordKey> inState(CheckState state) => {
          for (final e in judged)
            if (e.state == state) ...e.words,
        };
    final unverified = inState(CheckState.unverified);
    final corrected = inState(CheckState.corrected);
    final decided = {for (final e in judged) ...e.words};

    List<AnnotatedWord> withStatus(WordStatus s) =>
        words.values.where((w) => w.status == s).toList();
    final omitted = withStatus(WordStatus.omitted);
    final substituted = withStatus(WordStatus.substituted);
    // КЧ-07: only corrections inside the window can be caught as such.
    final selfCorrected = withStatus(
      WordStatus.selfCorrected,
    ).where(within.contains).toList();

    return Counts(
      readCleanly: counts.readCleanly,
      revealedReadCleanly: counts.revealedReadCleanly,
      revealed: counts.revealed,
      revealedNotRead: counts.revealedNotRead,
      hasCheck: true,
      confirmed: confirmed.length,
      confirmedTrue: confirmedTrue,
      duplicateConfirmed: duplicateConfirmed,
      normalSpoken: counts.normalSpoken,
      normalObserved: normal
          ? spoken
              .where((k) => revealed.contains(k) || decided.contains(k))
              .length
          : 0,
      repeatedOpenings: counts.repeatedOpenings,
      omitted: omitted.length,
      omittedFound:
          omitted.where((w) => flaggedOmission.contains(w.key)).length,
      substituted: substituted.length,
      substitutedFound:
          substituted.where((w) => flaggedSubstitution.contains(w.key)).length,
      normalWords: normal ? words.length : 0,
      // A spoken word nobody decided on and nothing opened could not be
      // checked as surely as one marked unverified (review N47.1): per
      // word, so partial coverage is never zero refusals.
      normalUnverified: normal
          ? words.keys
              .where(
                (k) =>
                    unverified.contains(k) ||
                    (spoken.contains(k) &&
                        !revealed.contains(k) &&
                        !decided.contains(k)),
              )
              .length
          : 0,
      selfCorrected: selfCorrected.length,
      selfCorrectedFound:
          selfCorrected.where((w) => corrected.contains(w.key)).length,
    );
  }

  /// Words read correctly without trouble (status correct or repeated).
  final int readCleanly;

  /// Of [readCleanly], those revealed (docs/tz КЧ-01).
  final int revealedReadCleanly;

  /// All revealed words.
  final int revealed;

  /// Revealed words that were not read: omitted, substituted, or not in the
  /// annotation at all (docs/tz КЧ-02).
  final int revealedNotRead;

  /// Whether checking ran for every counted recording.
  final bool hasCheck;

  /// Confirmed mistake events.
  final int confirmed;

  /// Of [confirmed], those at a true mistake (docs/tz КЧ-03).
  final int confirmedTrue;

  /// Omitted words.
  final int omitted;

  /// Of [omitted], those flagged by a confirmed omission.
  final int omittedFound;

  /// Substituted words.
  final int substituted;

  /// Of [substituted], those flagged by a confirmed substitution.
  final int substitutedFound;

  /// Words of recordings of normal quality.
  final int normalWords;

  /// Of [normalWords], those in an `unverified` event (docs/tz КЧ-06).
  final int normalUnverified;

  /// Self-corrected words whose correction came inside the window.
  final int selfCorrected;

  /// Of [selfCorrected], those in a `corrected` event (docs/tz КЧ-07).
  final int selfCorrectedFound;

  /// Of [confirmed], repeated alarms at a mistake another event already
  /// found (review AUD-06); they are not counted as true.
  final int duplicateConfirmed;

  /// Words spoken aloud (not omitted) in recordings of normal quality.
  final int normalSpoken;

  /// Of [normalSpoken], those with any observation: revealed, or in a
  /// check decision. The rest the pipeline never saw (review AUD-05).
  final int normalObserved;

  /// Openings of a word that was already open (review AUD-06).
  final int repeatedOpenings;

  /// Whether nothing at all was observed about spoken words: then «no
  /// refusals» would be a lie, the refusal rate has no data (AUD-05).
  bool get nothingObserved => normalSpoken > 0 && normalObserved == 0;

  /// False alarms: confirmed mistakes that are not true mistakes.
  int get falseAlarms => confirmed - confirmedTrue;

  /// Sum of two counts. Check data stays only if both have it.
  Counts operator +(Counts o) => Counts(
        readCleanly: readCleanly + o.readCleanly,
        revealedReadCleanly: revealedReadCleanly + o.revealedReadCleanly,
        revealed: revealed + o.revealed,
        revealedNotRead: revealedNotRead + o.revealedNotRead,
        hasCheck: hasCheck && o.hasCheck,
        confirmed: confirmed + o.confirmed,
        confirmedTrue: confirmedTrue + o.confirmedTrue,
        omitted: omitted + o.omitted,
        omittedFound: omittedFound + o.omittedFound,
        substituted: substituted + o.substituted,
        substitutedFound: substitutedFound + o.substitutedFound,
        normalWords: normalWords + o.normalWords,
        normalUnverified: normalUnverified + o.normalUnverified,
        selfCorrected: selfCorrected + o.selfCorrected,
        selfCorrectedFound: selfCorrectedFound + o.selfCorrectedFound,
        duplicateConfirmed: duplicateConfirmed + o.duplicateConfirmed,
        normalSpoken: normalSpoken + o.normalSpoken,
        normalObserved: normalObserved + o.normalObserved,
        repeatedOpenings: repeatedOpenings + o.repeatedOpenings,
      );
}

/// The size of a maximum matching where item i may take any one of
/// `candidates[i]` (Kuhn's augmenting paths); each candidate is taken by at
/// most one item.
int maxMatching<T>(List<List<T>> candidates) {
  final owner = <T, int>{};
  bool assign(int item, Set<T> seen) {
    for (final candidate in candidates[item]) {
      if (!seen.add(candidate)) continue;
      final current = owner[candidate];
      if (current == null || assign(current, seen)) {
        owner[candidate] = item;
        return true;
      }
    }
    return false;
  }

  var matched = 0;
  for (var item = 0; item < candidates.length; item++) {
    if (assign(item, <T>{})) matched++;
  }
  return matched;
}
