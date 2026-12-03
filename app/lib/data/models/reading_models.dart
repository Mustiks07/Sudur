import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:mushaf_view/mushaf_view.dart';
import 'package:sudur/data/services/prototype_session.dart';

// The class names keep the immutable models easy to scan.
// ignore_for_file: unnecessary_type_name_in_constructor

/// One word of the canonical text, as the content has it.
final class ReadingWord {
  /// Creates the word.
  const ReadingWord({required this.key, required this.text});

  /// Place in the Quran.
  final WordKey key;

  /// Canonical text, unchanged (never written in code).
  final String text;
}

/// One ayah of a passage for the plain text view.
final class ReadingAyah {
  /// Creates the ayah.
  ReadingAyah({
    required this.surah,
    required this.ayah,
    required List<ReadingWord> words,
  }) : words = List.unmodifiable(words);

  /// Surah number.
  final int surah;

  /// Ayah number.
  final int ayah;

  /// Words in reading order.
  final List<ReadingWord> words;
}

/// Limits of the reading screen that come with the model package
/// (docs/tz 12.4, «Проверка»).
final class ReadingLimits {
  /// Creates the limits.
  const ReadingLimits({
    required this.stuckWordTries,
    required this.strictMaxFails,
    required this.strictMaxWaitMs,
  });

  /// Tries over a hidden word before «Открыть без штрафа» (ЭЧ-12).
  final int stuckWordTries;

  /// Failed tries in strict mode before «Подсказать?» (ЭЧ-05).
  final int strictMaxFails;

  /// Wait in strict mode before «Подсказать?» (ЭЧ-05).
  final int strictMaxWaitMs;
}

/// Everything the reading screen needs for one passage.
final class ReadingPassage {
  /// Creates the passage.
  ReadingPassage({
    required this.from,
    required this.to,
    required List<ReadingAyah> ayahs,
    required this.session,
    required this.limits,
    this.pages,
    this.fontFamilies = const {},
    this.release = ReleaseGate.closed,
  }) : ayahs = List.unmodifiable(ayahs);

  /// First word.
  final WordKey from;

  /// Last word, inclusive.
  final WordKey to;

  /// The passage as text, always available (temporary text view for pages
  /// without layout).
  final List<ReadingAyah> ayahs;

  /// Mushaf pages when the passage is on pages with layout (582–583 in the
  /// prototype, ADR 0002); `null` otherwise.
  final List<MushafPageData>? pages;

  /// Runtime font family per page of [pages].
  final Map<int, String> fontFamilies;

  /// Inputs of a voice session; `null` when the model is not downloaded.
  final PrototypeSessionConfiguration? session;

  /// Limits from the model package; `null` without a model.
  final ReadingLimits? limits;

  /// What the model's evaluation allows (docs/tz 5.3, review AUD-01).
  final ReleaseGate release;

  /// Words of the passage in reading order.
  List<WordKey> get words => [
    for (final ayah in ayahs)
      for (final word in ayah.words) word.key,
  ];
}

/// Release mode by the result of the model's evaluation (docs/tz 5.3).
enum ReleaseMode {
  /// А: every threshold passed — checking while reading, gentle and strict.
  a,

  /// Б: precision and false alarms fine, recall lower — checking, no
  /// strict behavior.
  b,

  /// В: precision or false alarms not fine — following and self-check;
  /// the app announces no mistakes.
  c,

  /// Г: following failed too, or the model was never evaluated — reading
  /// with support on the visible text and self-check.
  d,
}

/// What the reading screen may do with a model (review AUD-01): the
/// release mode from the model package's `eval.json`, and whether this is
/// the development build, where everything stays available as an
/// experiment with an explicit label.
@immutable
final class ReleaseGate {
  /// Creates a gate.
  const ReleaseGate({required this.mode, this.experimental = false});

  /// No evaluation: mode Г, no experiment.
  static const ReleaseGate closed = ReleaseGate(mode: ReleaseMode.d);

  /// Release mode by the evaluation.
  final ReleaseMode mode;

  /// Development build: everything available, marked as an experiment.
  final bool experimental;

  /// Whether mistakes are announced and affect the plan (А, Б).
  bool get announcesMistakes =>
      experimental || mode == ReleaseMode.a || mode == ReleaseMode.b;

  /// Whether review steps of «Сегодня» are read with voice: in Г they go
  /// straight to self-check (13.2, owner decision 01.12.2026).
  bool get reviewsWithVoice => experimental || mode != ReleaseMode.d;

  /// Whether a reading gives the plan a rating: not without an evaluated
  /// check in Г (13.2).
  bool get ratesReading => experimental || mode != ReleaseMode.d;

  /// Whether strict behavior is offered (А only).
  bool get strictAllowed => experimental || mode == ReleaseMode.a;

  /// Whether reading with hidden text is offered: it relies on following,
  /// which failed in Г.
  bool get hiddenTextAllowed => experimental || mode != ReleaseMode.d;

  /// Whether the screen shows «experiment, no evaluation».
  bool get showsExperimentLabel => experimental && mode != ReleaseMode.a;
}

/// Where a written reading is stored: ids for later actions in «Разбор».
final class RecordedReading {
  /// Creates the record.
  RecordedReading({
    required this.sessionId,
    required Map<String, String> eventIds,
    this.unitId,
  }) : eventIds = Map.unmodifiable(eventIds);

  /// Stored session id.
  final String sessionId;

  /// Stored check event id by the event id of the session.
  final Map<String, String> eventIds;

  /// Plan unit the reading was for, if any.
  final String? unitId;
}

/// How a passage was read, as the screen saw it; written by
/// `AppUserRepository.recordReading` (docs/tz НФ-21, ПЛ-12).
final class ReadingResult {
  /// Creates the result.
  ReadingResult({
    required this.from,
    required this.to,
    required this.mode,
    required this.behavior,
    required this.startedAt,
    required this.duration,
    required List<SessionWordResult> words,
    required Map<HintKind, int> hints,
    required List<CheckEvent> checks,
    required Set<WordKey> unlocked,
    this.stepId,
    this.rated = true,
    this.completesStep = false,
    this.versions,
  }) : words = List.unmodifiable(words),
       hints = Map.unmodifiable(hints),
       checks = List.unmodifiable(checks),
       unlocked = Set.unmodifiable(unlocked);

  /// Step of “Today” that was read, if any.
  final String? stepId;

  /// Whether the reading gives the plan a rating: false for reading on the
  /// visible text without an evaluated check (mode Г, 13.2).
  final bool rated;

  /// Model, rules (with the hash of the exact thresholds) and text the
  /// session ran with, from `SessionStarted`: kept with every attempt, also
  /// a clean one with no check event (review N46.2).
  final ReadingVersions? versions;

  /// Whether this reading finishes its «Сегодня» step: written together
  /// with the reading, so a crash before «Дальше» does not reopen the step
  /// (review N33.4, Q20). A partial reading («Назад», a checkpoint) does
  /// not.
  final bool completesStep;

  /// First word of the passage.
  final WordKey from;

  /// Last word of the passage.
  final WordKey to;

  /// Reading mode.
  final SessionMode mode;

  /// Mistake handling.
  final SessionBehavior behavior;

  /// When reading started.
  final DateTime startedAt;

  /// How long it took.
  final Duration duration;

  /// Outcome of every word (from `SessionFinished`).
  final List<SessionWordResult> words;

  /// Hints taken, by kind.
  final Map<HintKind, int> hints;

  /// Check events in their final state, with text as recognized (ПО-13).
  final List<CheckEvent> checks;

  /// Words opened with «Открыть без штрафа» (ЭЧ-12): not a hint, not an
  /// error; they count as “could not check”.
  final Set<WordKey> unlocked;

  /// A checkpoint of an unfinished reading (docs/tz 10.6, НФ-21): only
  /// structure, never what was heard and never audio.
  Map<String, Object?> toCheckpointJson() => {
    'stepId': stepId,
    'from': _key(from),
    'to': _key(to),
    'mode': mode.name,
    'behavior': behavior.name,
    'startedAt': startedAt.toUtc().millisecondsSinceEpoch,
    'durationMs': duration.inMilliseconds,
    'words': [
      for (final w in words) [_key(w.wordKey), w.outcome.name],
    ],
    'hints': {for (final e in hints.entries) e.key.name: e.value},
    'checks': [
      for (final c in checks)
        {
          'eventId': c.eventId,
          'atMs': c.atMs,
          'kind': c.kind.name,
          'state': c.state.name,
          'words': [for (final w in c.words) _key(w)],
          'jumpTo': c.jumpTo == null ? null : _key(c.jumpTo!),
          'audioStartMs': c.audioStartMs,
          'audioEndMs': c.audioEndMs,
          'versions': [
            c.versions.modelId,
            c.versions.modelVersion,
            c.versions.rulesVersion,
            c.versions.textVersion,
          ],
        },
    ],
    'unlocked': [for (final w in unlocked) _key(w)],
    'rated': rated,
    if (versions case final v?)
      'versions': [v.modelId, v.modelVersion, v.rulesVersion, v.textVersion],
  };

  /// Reads [toCheckpointJson]; throws [FormatException] on anything else.
  /// The `!` and casts below may fail on a damaged checkpoint: every such
  /// failure becomes that [FormatException].
  static ReadingResult fromCheckpointJson(Map<String, Object?> json) {
    try {
      final checks = json['checks']! as List<Object?>;
      final versions = json['versions'] as List<Object?>?;
      return ReadingResult(
        versions: versions == null
            ? null
            : ReadingVersions(
                modelId: versions[0]! as String,
                modelVersion: versions[1]! as String,
                rulesVersion: versions[2]! as String,
                textVersion: versions[3]! as String,
              ),
        stepId: json['stepId'] as String?,
        // Checkpoints written before 01.12.2026 were all rated.
        rated: json['rated'] as bool? ?? true,
        from: _parseKey(json['from']),
        to: _parseKey(json['to']),
        mode: SessionMode.values.byName(json['mode']! as String),
        behavior: SessionBehavior.values.byName(json['behavior']! as String),
        startedAt: DateTime.fromMillisecondsSinceEpoch(
          json['startedAt']! as int,
          isUtc: true,
        ),
        duration: Duration(milliseconds: json['durationMs']! as int),
        words: [
          for (final pair
              in (json['words']! as List<Object?>).cast<List<Object?>>())
            SessionWordResult(
              wordKey: _parseKey(pair[0]),
              outcome: SessionWordOutcome.values.byName(pair[1]! as String),
            ),
        ],
        hints: {
          for (final e in (json['hints']! as Map<String, Object?>).entries)
            HintKind.values.byName(e.key): e.value! as int,
        },
        checks: [
          for (final raw in checks) _check(raw! as Map<String, Object?>),
        ],
        unlocked: {
          for (final w in json['unlocked']! as List<Object?>) _parseKey(w),
        },
      );
    } on Object catch (e) {
      throw FormatException('Reading checkpoint: $e');
    }
  }

  static CheckEvent _check(Map<String, Object?> c) {
    final versions = c['versions']! as List<Object?>;
    return CheckEvent(
      sessionId: 'checkpoint',
      atMs: c['atMs']! as int,
      eventId: c['eventId']! as String,
      kind: CheckKind.values.byName(c['kind']! as String),
      state: CheckState.values.byName(c['state']! as String),
      words: [for (final w in c['words']! as List<Object?>) _parseKey(w)],
      expectedText: '',
      // Never kept on disk (review F33.4).
      heardText: '',
      jumpTo: c['jumpTo'] == null ? null : _parseKey(c['jumpTo']),
      audioStartMs: c['audioStartMs']! as int,
      audioEndMs: c['audioEndMs']! as int,
      versions: ReadingVersions(
        modelId: versions[0]! as String,
        modelVersion: versions[1]! as String,
        rulesVersion: versions[2]! as String,
        textVersion: versions[3]! as String,
      ),
    );
  }

  static String _key(WordKey key) => '${key.surah}:${key.ayah}:${key.word}';

  static WordKey _parseKey(Object? raw) {
    final parts = (raw! as String).split(':').map(int.parse).toList();
    return WordKey(parts[0], parts[1], parts[2]);
  }
}

/// Answer of a self-check (docs/tz 13.7, СП-01).
enum SelfCheckAnswer {
  /// «Вспомнил».
  remembered,

  /// «С трудом».
  withDifficulty,

  /// «Не вспомнил».
  forgotten,
}

/// A passage checked without voice (СП-01…03).
final class SelfCheckResult {
  /// Creates the result.
  const SelfCheckResult({
    required this.from,
    required this.to,
    required this.answer,
    required this.startedAt,
    required this.duration,
    this.stepId,
  });

  /// Step of “Today”, if any.
  final String? stepId;

  /// First word.
  final WordKey from;

  /// Last word.
  final WordKey to;

  /// How it went.
  final SelfCheckAnswer answer;

  /// When the check started.
  final DateTime startedAt;

  /// How long it took.
  final Duration duration;
}

/// Kinds of steps in learning a new passage (docs/tz ЗН-01, ЗН-03).
enum LearnStepKind {
  /// «Послушайте чтеца» — unavailable until reciter audio is licensed.
  listen,

  /// «Прочитайте по тексту».
  supported,

  /// «Попробуйте вспомнить»: repeats until clean without hints.
  recall,

  /// «Проверьте себя»: one clean reading learns the passage (ЗН-02).
  test,

  /// The junction with the previous passage (ЗН-03).
  junction,

  /// Both passages in a row (ЗН-03).
  combined,
}

/// One step of learning, with its words.
final class LearnStep {
  /// Creates the step.
  const LearnStep({required this.kind, required this.from, required this.to});

  /// What to do.
  final LearnStepKind kind;

  /// First word.
  final WordKey from;

  /// Last word.
  final WordKey to;
}

/// How a new passage is learned (13.6).
final class LearnPlan {
  /// Creates the plan.
  LearnPlan({
    required this.unitId,
    required this.from,
    required this.to,
    required List<LearnStep> steps,
    required this.startIndex,
  }) : steps = List.unmodifiable(steps);

  /// The plan unit of the passage.
  final String unitId;

  /// First word of the passage.
  final WordKey from;

  /// Last word of the passage.
  final WordKey to;

  /// Steps in order.
  final List<LearnStep> steps;

  /// Where an unfinished learning continues (ЗН-04).
  final int startIndex;
}

/// Memory state of a passage (docs/tz 11.1, КП-01).
enum MemoryStatus {
  /// Not read yet.
  notStarted,

  /// «Ознакомился»: only listened or read with support.
  introduced,

  /// «С помощью»: the last attempt needed hints (or had a mistake).
  withHelp,

  /// «Самостоятельно»: the last attempt was clean.
  independent,

  /// «Подтвердил позже»: two clean attempts at least a day apart.
  confirmed,

  /// «Давно не проверял»: overdue or likely forgotten.
  stale,

  /// «Есть трудное место».
  hardSpot,
}

/// How the last check was done (КП-02).
enum LastCheckMethod {
  /// By voice.
  voice,

  /// Self-check.
  self,

  /// By a listener.
  listener,
}

/// One passage on the progress screen (КП-04).
final class PassageProgress {
  /// Creates the passage.
  const PassageProgress({
    required this.unitId,
    required this.from,
    required this.to,
    required this.status,
    required this.hints,
    required this.hardSpots,
    this.lastCheckAt,
    this.lastMethod,
  });

  /// Plan unit.
  final String unitId;

  /// First word.
  final WordKey from;

  /// Last word.
  final WordKey to;

  /// Memory state.
  final MemoryStatus status;

  /// Hints taken over all attempts.
  final int hints;

  /// Open hard spots in the passage.
  final int hardSpots;

  /// When it was last checked.
  final DateTime? lastCheckAt;

  /// How it was last checked.
  final LastCheckMethod? lastMethod;
}

/// One surah on the progress grid (13.12): no overall percent (КП-03).
final class SurahProgress {
  /// Creates the surah.
  SurahProgress({required this.surah, required List<PassageProgress> passages})
    : passages = List.unmodifiable(passages);

  /// Surah number.
  final int surah;

  /// Its passages in the plan, in order.
  final List<PassageProgress> passages;

  /// The state the grid shows: what needs attention first.
  MemoryStatus get status {
    if (passages.isEmpty) return MemoryStatus.notStarted;
    const order = [
      MemoryStatus.hardSpot,
      MemoryStatus.stale,
      MemoryStatus.withHelp,
      MemoryStatus.introduced,
      MemoryStatus.notStarted,
      MemoryStatus.independent,
      MemoryStatus.confirmed,
    ];
    return order.firstWhere((s) => passages.any((p) => p.status == s));
  }
}

/// How the reading or self-check screen ended, for the screen that opened
/// it (review F36.2): only a reading checked by voice and clean passes an
/// exercise or a learning step; a self-check is never promoted to that.
enum ReadOutcome {
  /// Left with «Назад» or without a result: the step does not move on.
  left,

  /// Read with voice, checked and clean (no hint for learning steps).
  voiceClean,

  /// Read with voice, not clean or not fully checked.
  voiceNotClean,

  /// Read with voice while the check has not passed its evaluation: no
  /// verdict either way, the step is not passed by it (review T48.2).
  voiceUnchecked,

  /// Self-check: «Вспомнил».
  selfRemembered,

  /// Self-check: «С трудом» or «Не вспомнил».
  selfNotRemembered;

  /// The step of «Сегодня» was done (anything but leaving).
  bool get finished => this != left;

  /// A clean reading checked by voice.
  bool get passed => this == voiceClean;
}
