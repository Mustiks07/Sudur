import 'dart:async';

import 'package:asr_sherpa/asr_sherpa.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:mushaf_view/mushaf_view.dart';
import 'package:session/session.dart';
import 'package:sudur/config/e01_config.dart';
import 'package:sudur/config/prototype_real_session.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/repositories/app_user_repository.dart';
import 'package:sudur/data/repositories/reading_repository.dart';
import 'package:sudur/data/services/device_service.dart';
import 'package:sudur/data/services/prototype_session.dart';

// The class names keep the view model easy to scan.
// ignore_for_file: unnecessary_type_name_in_constructor
// ignore_for_file: prefer_initializing_formals

/// Why a reading is paused (13.3: the pause says its reason).
enum PauseReason {
  /// The reader pressed pause.
  user,

  /// The app went to the background: a call, another app, a locked screen.
  background,
}

/// States of the reading screen (docs/tz 13.3, 10.6).
enum ReadState {
  /// Preparing the passage and the session.
  preparing,

  /// Ready: choose a mode and start.
  ready,

  /// The session is starting.
  starting,

  /// Listening; words appear.
  listening,

  /// Paused.
  paused,

  /// «Закончить» pressed: waiting for the result and writing it.
  finishing,

  /// The result is written; the screen shows «Разбор» (13.4).
  finished,

  /// Something prevents reading (see [ReadViewModel.error]).
  error,
}

/// Why reading with voice is not possible (docs/tz 13.3).
enum ReadError {
  /// No microphone access.
  micDenied,

  /// The model is not downloaded.
  modelMissing,

  /// The phone cannot recognize in time.
  deviceTooSlow,

  /// No network for the text.
  network,

  /// Anything else.
  other,
}

/// Reading modes (docs/tz ЭЧ-01).
enum ReadMode {
  /// Text visible, the current word is highlighted.
  supported,

  /// Text hidden, words appear on their places.
  recall,

  /// Text hidden, nothing appears until «Закончить».
  test,
}

/// Filter of the event list in «Разбор» (РБ-01).
enum ReviewFilter {
  /// Every event.
  all,

  /// Confirmed mistakes.
  errors,

  /// Mistakes the reader corrected.
  corrections,

  /// Places that could not be checked.
  unverified,
}

/// Summary of a read passage (РБ-05).
final class ReviewSummary {
  /// Creates the summary.
  const ReviewSummary({
    required this.independent,
    required this.withHints,
    required this.errors,
    required this.unverified,
  });

  /// Words read without help.
  final int independent;

  /// Words opened by a hint.
  final int withHints;

  /// Words with a confirmed mistake.
  final int errors;

  /// Words that could not be checked.
  final int unverified;
}

/// Sound indicator dot (docs/tz 13.3).
enum SoundIndicator {
  /// Green: speech is heard.
  hearing,

  /// Grey: silence.
  silence,

  /// Yellow: too quiet, noisy or clipping.
  poor,
}

/// State and commands of the reading screen (docs/tz 13.3, 2.4).
final class ReadViewModel extends ChangeNotifier {
  /// Creates the view model.
  ReadViewModel({
    required ReadingRepository reading,
    required AppUserRepository user,
    required PrototypeReadingSessionFactory sessionFactory,
    required DeviceService device,
    DateTime Function()? now,
    E01Config config = const E01Config(),
  }) : _reading = reading,
       _user = user,
       _sessionFactory = sessionFactory,
       _device = device,
       _now = now ?? DateTime.now,
       _config = config;

  final E01Config _config;
  Timer? _checkpointTimer;

  final ReadingRepository _reading;
  final AppUserRepository _user;
  final PrototypeReadingSessionFactory _sessionFactory;
  final DeviceService _device;
  final DateTime Function() _now;
  var _screenOn = false;

  PrototypeReadingSession? _session;
  StreamSubscription<SessionEvent>? _events;
  StreamSubscription<Exception>? _failures;
  StreamSubscription<PrototypeSessionDiagnostic>? _diagnostics;

  // «Слышу» means speech is being picked out, not only that the level is
  // fine: with a good level and no speech segment the dot stays grey
  // (AUD-14).
  var _signalOk = true;
  var _speechOpen = false;

  ReadingVersions? _versions;

  // Words heard in this reading, whatever is shown (review N33.1).
  final Set<WordKey> _heard = {};

  void _onDiagnostic(PrototypeSessionDiagnostic diagnostic) {
    switch (diagnostic.kind) {
      case PrototypeDiagnosticKind.segmentOpened:
        _speechOpen = true;
      case PrototypeDiagnosticKind.segmentClosed:
        _speechOpen = false;
      case PrototypeDiagnosticKind.recognitionPartial ||
          PrototypeDiagnosticKind.recognitionFinal:
        return;
      case PrototypeDiagnosticKind.checkpoint:
        // What the session heard, also in «test myself» where nothing is
        // revealed (review N33.1). A paused reading keeps it at once.
        if (_heard.containsAll(diagnostic.heardWords)) return;
        _heard.addAll(diagnostic.heardWords);
        if (_state == ReadState.paused) unawaited(_checkpoint());
        return;
    }
    _updateSound();
    if (!_disposed) notifyListeners();
  }

  void _updateSound() {
    _sound = !_signalOk
        ? SoundIndicator.poor
        : _speechOpen
        ? SoundIndicator.hearing
        : SoundIndicator.silence;
  }

  // Settles with the final event, or with null when the session failed,
  // stopped with an error or the screen closed (review F33.7).
  Completer<SessionFinished?>? _finished;
  Timer? _strictTimer;
  DateTime? _startedAt;
  String? _stepId;
  var _disposed = false;

  /// Step of “Today” being read, if any.
  String? get stepId => _stepId;

  /// A step of an exercise (13.5): its mode is set and cannot change.
  bool get exercise => _fixedMode != null;
  ReadMode? _fixedMode;

  /// Current state.
  ReadState get state => _state;
  ReadState _state = ReadState.preparing;

  /// Why reading is not possible, in [ReadState.error].
  ReadError? get error => _error;
  ReadError? _error;

  /// The prepared passage.
  ReadingPassage? get passage => _passage;
  ReadingPassage? _passage;

  /// Chosen mode; changes only before the start.
  ReadMode get mode => _mode;
  ReadMode _mode = ReadMode.recall;

  /// Strict behavior (ЭЧ-05); changes only before the start.
  bool get strict => _strict;

  ReleaseGate get _release => _passage?.release ?? ReleaseGate.closed;

  /// Whether mistakes are announced and go into the plan: only when the
  /// model's evaluation allows it (docs/tz 5.3, review AUD-01).
  bool get announcesMistakes => _release.announcesMistakes;

  /// Whether strict behavior may be chosen (release mode А).
  bool get strictAvailable => _release.strictAllowed;

  /// Whether reading with hidden text may be chosen (not in mode Г).
  bool get hiddenTextAvailable => _release.hiddenTextAllowed;

  /// Development build with a model not evaluated for mode А: the screen
  /// says «experiment, no evaluation».
  bool get experimentLabel => _release.showsExperimentLabel;
  var _strict = false;

  /// Whether the first word of the passage stays visible (ЭЧ-13).
  bool get showFirstWord => _showFirstWord;
  var _showFirstWord = true;

  /// Model download progress, 0–1, while downloading.
  double? get downloadProgress => _downloadProgress;
  double? _downloadProgress;

  /// Sound indicator.
  SoundIndicator get sound => _sound;
  SoundIndicator _sound = SoundIndicator.silence;

  /// A hidden word read several times without opening (ЭЧ-12): the screen
  /// offers «Открыть без штрафа» over it.
  WordKey? get stuckWord => _stuckWord;
  WordKey? _stuckWord;

  /// Strict mode after a mistake: the word to read again.
  WordKey? get strictWord => _strictWord;
  WordKey? _strictWord;

  /// Strict mode: the reader is stuck, offer a hint (ЭЧ-05).
  bool get offerHint => _offerHint;
  var _offerHint = false;

  /// The result written for the passage, after [ReadState.finished].
  ReadingResult? get result => _result;
  ReadingResult? _result;
  RecordedReading? _recorded;

  /// Plan unit the written reading was for, if any.
  String? get unitId => _recorded?.unitId;

  /// Counts of the summary (РБ-05).
  ReviewSummary get summary {
    final words = _currentWords;
    var independent = 0;
    var hinted = 0;
    var errors = 0;
    var unverified = 0;
    for (final word in words) {
      if (_unlocked.contains(word.wordKey)) {
        unverified++;
        continue;
      }
      switch (word.outcome) {
        case SessionWordOutcome.read || SessionWordOutcome.corrected:
          independent++;
        case SessionWordOutcome.readWithHint:
          hinted++;
        case SessionWordOutcome.error:
          errors++;
        case SessionWordOutcome.unverified || SessionWordOutcome.notRead:
          unverified++;
      }
    }
    return ReviewSummary(
      independent: independent,
      withHints: hinted,
      errors: errors,
      unverified: unverified,
    );
  }

  /// The words of the result as they stand now (review N34.3): a mistake
  /// the reader disputed («Не согласен») is no longer an error but a word
  /// that needs checking again; other mistakes stay.
  List<SessionWordResult> get _currentWords {
    final words = _result?.words ?? const <SessionWordResult>[];
    final confirmed = <WordKey>{};
    final disputed = <WordKey>{};
    for (final check in _checks.values) {
      if (!_isMistake(check.kind)) continue;
      if (check.state == CheckState.confirmed) confirmed.addAll(check.words);
      if (check.state == CheckState.disputed) disputed.addAll(check.words);
    }
    return [
      for (final word in words)
        if (word.outcome == SessionWordOutcome.error &&
            disputed.contains(word.wordKey) &&
            !confirmed.contains(word.wordKey))
          SessionWordResult(
            wordKey: word.wordKey,
            outcome: SessionWordOutcome.unverified,
          )
        else
          word,
    ];
  }

  /// «Прочитано чисто» (13.4) only for a reading that was checked and read
  /// on one's own: every word read (a hint at most), none corrected,
  /// disputed, skipped or unchecked, the sound good enough, no confirmed
  /// mistake. Silence is never clean (F34.2); a self-correction is «Трудно»
  /// in 3.4, not a clean reading (review N34.1).
  ///
  /// Without an evaluated check (release mode below Б) nothing is clean:
  /// no mistake could be found, so none being found proves nothing
  /// (review T48.2).
  bool get clean {
    final words = _currentWords;
    if (!announcesMistakes ||
        _result == null ||
        !_audioSuitable ||
        words.isEmpty) {
      return false;
    }
    final allRead = words.every(
      (w) => switch (w.outcome) {
        SessionWordOutcome.read || SessionWordOutcome.readWithHint => true,
        _ => false,
      },
    );
    return allRead &&
        _unlocked.isEmpty &&
        !_checks.values.any(
          (c) =>
              _announces(c) &&
              (c.state == CheckState.confirmed ||
                  c.state == CheckState.disputed),
        );
  }

  /// Clean and with no hint: a step of learning or an exercise is passed
  /// (ЗН-02, УП-07).
  bool get cleanWithoutHints =>
      clean &&
      !_hints.values.any((n) => n > 0) &&
      _currentWords.every((w) => w.outcome == SessionWordOutcome.read);

  /// What the screen returns to the one that opened it (УП-07): only a
  /// checked clean reading passes; without an evaluated check the reading
  /// has no verdict at all (review T48.2).
  ReadOutcome get outcome {
    if (!announcesMistakes) return ReadOutcome.voiceUnchecked;
    final passed = exercise ? cleanWithoutHints : clean;
    return passed ? ReadOutcome.voiceClean : ReadOutcome.voiceNotClean;
  }

  var _audioSuitable = false;

  /// Whether the reader's own audio of [eventId] is kept (ЗВ-02).
  bool canListenToSelf(String eventId) =>
      _device.playsFromMemory && _session?.reviewSnippet(eventId) != null;

  /// «Послушать себя» cannot play from memory on this phone.
  bool get listeningUnavailableHere => !_device.playsFromMemory;

  /// Stops playing the reader's own audio, e.g. before an exercise starts
  /// listening again (ЗВ-09: playback and capture never overlap).
  Future<void> stopListening() => _device.stopPlaying();

  /// «Послушать себя»: plays the kept audio of [eventId] from memory.
  Future<void> listenToSelf(String eventId) async {
    final audio = _session?.reviewSnippet(eventId);
    if (audio != null) await _device.play(audio);
  }

  /// «Поделиться итогом» (РБ-06): short [text], no voice.
  Future<void> shareSummary(String text) => _device.shareText(text);

  /// Leaving «Разбор»: kept audio is dropped (ЗВ-07).
  void closeReview() {
    // The player and its copy of the audio go, not only the sound (N34.4).
    unawaited(_device.releasePlayback());
    _session?.closeReview();
  }

  /// Filter of the event list.
  ReviewFilter get reviewFilter => _reviewFilter;
  ReviewFilter _reviewFilter = ReviewFilter.all;

  /// Changes the filter.
  void setReviewFilter(ReviewFilter value) {
    _reviewFilter = value;
    notifyListeners();
  }

  /// Events of the passage for the list, in order, filtered.
  List<CheckEvent> get reviewChecks => [
    for (final check in _checks.values)
      if ((announcesMistakes || !_isMistake(check.kind)) &&
          switch (_reviewFilter) {
            ReviewFilter.all => true,
            ReviewFilter.errors => check.state == CheckState.confirmed,
            ReviewFilter.corrections => check.state == CheckState.corrected,
            ReviewFilter.unverified => check.state == CheckState.unverified,
          })
        check,
  ];

  /// «Не согласен» (РБ-03): the event becomes disputed, its plan unit needs a
  /// new check.
  Future<void> dispute(String eventId) async {
    final stored = _recorded?.eventIds[eventId];
    final check = _checks[eventId];
    if (stored == null || check == null) return;
    final done = await _user.disputeCheck(stored, unitId: _recorded?.unitId);
    if (done case Error()) return;
    _checks[eventId] = _withState(check, CheckState.disputed);
    _markCheck(check.words, CheckState.disputed);
    notifyListeners();
  }

  /// Hidden words whose first letter was given as a hint: the view shows
  /// that letter of the canonical word and nothing more.
  Set<WordKey> get letterHints => Set.unmodifiable(
    _letterHints.where((w) => _wordStates[w] == MushafWordState.hidden),
  );
  final Set<WordKey> _letterHints = {};

  /// Visual state of every word of the passage.
  Map<WordKey, MushafWordState> get wordStates {
    final states = Map<WordKey, MushafWordState>.of(_wordStates);
    final current = _current;
    // The position marks only a word that is already visible: a hidden
    // word never shows its text because the reader reached it (review
    // F33.5, ЭЧ-01).
    if (current != null && states[current] == MushafWordState.normal) {
      states[current] = MushafWordState.current;
    }
    return Map.unmodifiable(states);
  }

  final Map<WordKey, MushafWordState> _wordStates = {};
  WordKey? _current;
  final Map<String, CheckEvent> _checks = {};
  final Map<HintKind, int> _hints = {};
  final Set<WordKey> _unlocked = {};
  var _hintStep = 0;
  WordKey? _stuckCandidate;
  var _stuckTries = 0;
  var _strictFails = 0;

  /// Prepares [from]–[to]; [stepId] is the step of “Today” being read.
  Future<void> open({
    required WordKey from,
    required WordKey to,
    String? stepId,
    ReadMode? mode,
  }) async {
    _stepId = stepId;
    _fixedMode = mode;
    _state = ReadState.preparing;
    _error = null;
    notifyListeners();
    // Defaults from the settings (13.14): strict behavior, first word.
    if (await _user.loadProfile() case Ok(value: final profile?)) {
      _strict = profile.strictBehavior;
      _showFirstWord = profile.showFirstWord;
    }
    if (mode != null) _mode = mode;
    final prepared = await _reading.prepare(from: from, to: to);
    if (_disposed) return;
    switch (prepared) {
      case Ok(:final value):
        _passage = value;
        if (value.session == null) {
          _fail(ReadError.modelMissing);
          return;
        }
        _continueFrom = null;
        // A place outside the passage (a changed text) is no place.
        _resumeAt = switch (await _user.resumePoint(from: from, to: to)) {
          Ok(value: final at?) when at != from && value.words.contains(at) =>
            at,
          _ => null,
        };
        // What the model's evaluation allows (docs/tz 5.3, AUD-01).
        if (!value.release.strictAllowed) _strict = false;
        if (!value.release.hiddenTextAllowed) _mode = ReadMode.supported;
        _resetWords();
        _state = ReadState.ready;
      case Error(:final error):
        _fail(_errorOf(error));
        return;
    }
    notifyListeners();
  }

  /// Where an earlier reading of this passage stopped (ЭЧ-07, review
  /// F33.6); «Продолжить с места остановки» starts there.
  WordKey? get resumeAt => _continueFrom == null ? _resumeAt : null;
  WordKey? _resumeAt;

  /// The word the reading starts from after «Продолжить с места».
  WordKey? get continueFrom => _continueFrom;
  WordKey? _continueFrom;

  /// «Продолжить с места остановки»: the words before the place were read
  /// last time and stay open; listening covers the rest of the passage.
  void continueFromStop() {
    final at = _resumeAt;
    if (_state != ReadState.ready || at == null) return;
    _continueFrom = at;
    _resetWords();
    notifyListeners();
  }

  /// The words this reading covers: from [continueFrom] or the start.
  List<WordKey> get _activeWords {
    final words = _passage?.words ?? const <WordKey>[];
    final at = _continueFrom;
    if (at == null) return words;
    final index = words.indexOf(at);
    return index < 0 ? words : words.sublist(index);
  }

  /// Downloads the model after `modelMissing`, then prepares again.
  Future<void> downloadModel() async {
    final passage = _passage;
    if (passage == null || _error != ReadError.modelMissing) return;
    _downloadProgress = 0;
    notifyListeners();
    final loaded = await _reading.downloadModel(
      onProgress: (progress) {
        _downloadProgress = progress.fraction;
        notifyListeners();
      },
    );
    _downloadProgress = null;
    if (loaded case Error(:final error)) {
      _fail(_errorOf(error));
      return;
    }
    // The exercise keeps its fixed mode (review F36.2).
    await open(
      from: passage.from,
      to: passage.to,
      stepId: _stepId,
      mode: _fixedMode,
    );
  }

  /// Chooses the mode before the start.
  void setMode(ReadMode value) {
    if (_state != ReadState.ready || value == _mode || exercise) return;
    if (value != ReadMode.supported && !hiddenTextAvailable) return;
    _mode = value;
    _resetWords();
    notifyListeners();
  }

  /// Chooses strict behavior before the start.
  void setStrict({required bool value}) {
    if (_state != ReadState.ready || (value && !strictAvailable)) return;
    _strict = value;
    notifyListeners();
  }

  /// Shows or hides the first word before the start (ЭЧ-13).
  void setShowFirstWord({required bool value}) {
    if (_state != ReadState.ready) return;
    _showFirstWord = value;
    _resetWords();
    notifyListeners();
  }

  /// Starts listening.
  Future<void> start() async {
    final passage = _passage;
    final configuration = passage?.session;
    if (_state != ReadState.ready || passage == null || configuration == null) {
      return;
    }
    _state = ReadState.starting;
    notifyListeners();
    final session = _sessionFactory.create(configuration);
    _session = session;
    _events = session.events.listen(_onEvent);
    // What was read so far is kept before the error shows (review T49.1).
    _failures = session.failures.listen(_failKeeping);
    _diagnostics = session.diagnostics.listen(_onDiagnostic);
    try {
      await session.configureInput(const PrototypeMicrophoneInput());
    } on Exception catch (e) {
      _fail(_errorOf(e));
      return;
    }
    _startedAt = _now();
    final started = await session.execute(
      StartSession(
        fromWordKey: _activeWords.first,
        toWordKey: passage.to,
        mode: switch (_mode) {
          ReadMode.supported => SessionMode.supported,
          ReadMode.recall => SessionMode.recall,
          ReadMode.test => SessionMode.test,
        },
        behavior: _strict ? SessionBehavior.strict : SessionBehavior.gentle,
      ),
    );
    if (started case Error(:final error)) {
      _fail(_errorOf(error));
      return;
    }
    if (_state == ReadState.starting) _state = ReadState.listening;
    // Every 30 s the reading so far is kept (docs/tz 10.6, НФ-21).
    _checkpointTimer?.cancel();
    _checkpointTimer = Timer.periodic(
      _config.readingCheckpointInterval,
      (_) => unawaited(_checkpoint()),
    );
    // The app went to the background while the microphone was starting
    // (review N33.2): the reading pauses at once, the screen is not kept on.
    final pending = _pendingPause;
    _pendingPause = null;
    if (pending != null && _state == ReadState.listening) {
      await pause(reason: pending);
      return;
    }
    if (_state == ReadState.listening) _keepScreenOn(on: true);
    notifyListeners();
  }

  // A pause asked while the microphone was still starting.
  PauseReason? _pendingPause;

  /// Why the reading is paused, while it is.
  PauseReason get pauseReason => _pauseReason;
  PauseReason _pauseReason = PauseReason.user;

  /// The app went to the background (a call, another app): the reading
  /// pauses and is kept, and the pause says why (ЗВ-05, ЭЧ-07).
  Future<void> appInBackground() => pause(reason: PauseReason.background);

  SessionMode get _sessionMode => switch (_mode) {
    ReadMode.supported => SessionMode.supported,
    ReadMode.recall => SessionMode.recall,
    ReadMode.test => SessionMode.test,
  };

  /// The reading so far as a result, from what happened rather than from
  /// what is shown (review N33.1): in «test myself» nothing is shown yet,
  /// but heard words, mistakes and corrections are kept all the same.
  ReadingResult? _partial() {
    final passage = _passage;
    final startedAt = _startedAt;
    if (passage == null || startedAt == null) return null;
    final mistakes = <WordKey, CheckState>{};
    for (final check in _checks.values) {
      if (!_isMistake(check.kind)) continue;
      for (final word in check.words) {
        final known = mistakes[word];
        if (known == null || check.state == CheckState.confirmed) {
          mistakes[word] = check.state;
        }
      }
    }
    return ReadingResult(
      stepId: _stepId,
      from: _activeWords.first,
      to: passage.to,
      mode: _sessionMode,
      behavior: _strict ? SessionBehavior.strict : SessionBehavior.gentle,
      startedAt: startedAt,
      duration: _now().difference(startedAt),
      words: [
        for (final word in _activeWords)
          _safe(
            SessionWordResult(
              wordKey: word,
              outcome: _partialOutcome(word, mistakes[word]),
            ),
          ),
      ],
      hints: _hints,
      checks: announcesMistakes ? _checks.values.toList() : const [],
      unlocked: _unlocked,
      rated: _release.ratesReading,
      versions: _versions,
    );
  }

  SessionWordOutcome _partialOutcome(WordKey word, CheckState? mistake) {
    if (_unlocked.contains(word)) return SessionWordOutcome.unverified;
    switch (_wordStates[word]) {
      case MushafWordState.revealedByHint:
        return SessionWordOutcome.readWithHint;
      case MushafWordState.notHeard:
        return SessionWordOutcome.unverified;
      case _:
        break;
    }
    return switch (mistake) {
      CheckState.confirmed => SessionWordOutcome.error,
      CheckState.corrected => SessionWordOutcome.corrected,
      _
          when _heard.contains(word) ||
              _wordStates[word] == MushafWordState.correct =>
        SessionWordOutcome.read,
      _ => SessionWordOutcome.notRead,
    };
  }

  Future<void> _checkpoint() async {
    if (_state != ReadState.listening && _state != ReadState.paused) return;
    final partial = _partial();
    if (partial == null) return;
    // A failed checkpoint is not an error of the reading: the next one or
    // «Закончить» keeps it.
    await _user.saveReadingCheckpoint(partial);
  }

  /// «Открыть настройки» after micDenied (13.3).
  Future<void> openSettings() => _device.openAppSettings();

  /// ЭЧ-09: the screen stays on only while reading.
  void _keepScreenOn({required bool on}) {
    if (on == _screenOn) return;
    _screenOn = on;
    unawaited(_device.keepScreenOn(on: on));
  }

  /// Pauses listening.
  Future<void> pause({PauseReason reason = PauseReason.user}) async {
    if (_state == ReadState.starting) {
      // Applied as soon as the start finishes (review N33.2).
      _pendingPause = reason;
      return;
    }
    if (_state != ReadState.listening) return;
    if (await _session?.execute(const Pause()) case Ok()) {
      _state = ReadState.paused;
      _pauseReason = reason;
      notifyListeners();
      await _checkpoint();
    }
  }

  /// Resumes listening.
  Future<void> resume() async {
    if (_state != ReadState.paused) return;
    if (await _session?.execute(const Resume()) case Ok()) {
      _state = ReadState.listening;
      // Also after a pause that came before the screen was ever kept on.
      _keepScreenOn(on: true);
      notifyListeners();
    }
  }

  /// Next step of the hint ladder (ЭЧ-04): first letter → word → start of
  /// the next ayah → whole ayah; the ladder starts again after a word opens.
  Future<void> hint() async {
    if (_state != ReadState.listening) return;
    final kind =
        HintKind.values[_hintStep.clamp(0, HintKind.values.length - 1)];
    if (await _session?.execute(RequestHint(kind: kind)) case Ok()) {
      _hints.update(kind, (n) => n + 1, ifAbsent: () => 1);
      _hintStep++;
      _offerHint = false;
      notifyListeners();
    }
  }

  /// «Открыть без штрафа» (ЭЧ-12): opens [stuckWord] here; it counts as
  /// “could not check”, not as a hint or an error.
  void unlockStuckWord() {
    final word = _stuckWord;
    if (word == null) return;
    _unlocked.add(word);
    _wordStates[word] = MushafWordState.notHeard;
    _stuckWord = null;
    _stuckCandidate = null;
    _stuckTries = 0;
    notifyListeners();
  }

  /// «Закончить»: stops, waits for the result and writes it into the plan.
  /// With [partial] («Назад» while reading) the reading is kept but its
  /// «Сегодня» step stays open.
  Future<void> finish({bool partial = false}) async {
    if (_state != ReadState.listening && _state != ReadState.paused) return;
    _state = ReadState.finishing;
    _checkpointTimer?.cancel();
    notifyListeners();
    final finished = _finished ??= Completer<SessionFinished?>();
    final stopped = await _session?.execute(const Stop());
    if (stopped case Error(:final error)) {
      _fail(_errorOf(error));
    }
    final event = await finished.future;
    final passage = _passage;
    if (event == null || passage == null || _disposed) return;
    _audioSuitable = event.audioWasSuitable;
    final result = ReadingResult(
      completesStep: !partial,
      stepId: _stepId,
      from: _activeWords.first,
      to: passage.to,
      mode: _sessionMode,
      behavior: _strict ? SessionBehavior.strict : SessionBehavior.gentle,
      startedAt: _startedAt ?? _now(),
      duration: _now().difference(_startedAt ?? _now()),
      words: [for (final w in event.words) _safe(w)],
      hints: _hints,
      // Without an evaluated check no mistake goes into the plan.
      checks: announcesMistakes ? _checks.values.toList() : const [],
      unlocked: _unlocked,
      rated: _release.ratesReading,
      versions: _versions,
    );
    _keepScreenOn(on: false);
    final written = await _user.recordReading(result);
    switch (written) {
      case Ok(:final value):
        _recorded = value;
      case Error(:final error):
        _fail(_errorOf(error));
        return;
    }
    // «Проверяю себя» showed nothing while reading: the marks appear now.
    for (final check in _checks.values) {
      if (_announces(check)) _markCheck(check.words, check.state);
    }
    _result = result;
    _state = ReadState.finished;
    await _user.clearReadingCheckpoint();
    notifyListeners();
  }

  void _onEvent(SessionEvent event) {
    switch (event) {
      case SessionStarted(:final versions):
        // Kept with the attempt, whatever its checks (review N46.2).
        _versions = versions;
      case PositionUpdate(:final word):
        _current = word;
        _trackStuck(word);
      case WordRevealed(:final word, :final reason):
        if (reason == RevealReason.heard) _heard.add(word);
        if (_mode != ReadMode.test) {
          _wordStates[word] = reason == RevealReason.hint
              ? MushafWordState.revealedByHint
              : MushafWordState.correct;
        }
        _hintStep = 0;
        if (word == _stuckCandidate) {
          _stuckCandidate = null;
          _stuckTries = 0;
          _stuckWord = null;
        }
        if (word == _strictWord) _clearStrict();
      case HintGiven(:final wordKey, :final kind):
        // «Первая буква» shows the first letter only; the word stays
        // hidden (review F33.5, ЭЧ-04).
        if (kind == HintKind.firstLetter) {
          _letterHints.add(wordKey);
        } else {
          _wordStates[wordKey] = MushafWordState.revealedByHint;
        }
        if (wordKey == _strictWord) _clearStrict();
      case CheckEvent():
        _checks[event.eventId] = event;
        // A repetition or a hesitation is an observation, not a mistake:
        // the word keeps its colour (AUD-03).
        if (_mode != ReadMode.test && _announces(event)) {
          _markCheck(event.words, event.state);
        }
        if (_strict && _isMistake(event.kind)) _onStrictMistake(event);
      case CheckStateChanged(:final eventId, :final to):
        final check = _checks[eventId];
        if (check != null) {
          _checks[eventId] = _withState(check, to);
          if (_mode != ReadMode.test && _announces(check)) {
            _markCheck(check.words, to);
          }
        }
      case PositionLost():
        _current = null;
      case SignalQuality(:final level):
        _signalOk = level == SignalQualityLevel.ok;
        _updateSound();
      case SessionFinished():
        _current = null;
        for (final word in event.words) {
          _wordStates[word.wordKey] = _unlocked.contains(word.wordKey)
              ? MushafWordState.notHeard
              : _stateOfOutcome(_safe(word).outcome);
        }
        final finished = _finished ??= Completer<SessionFinished?>();
        if (!finished.isCompleted) finished.complete(event);
    }
    notifyListeners();
  }

  /// ЭЧ-12: position stays on the same hidden word while it does not open.
  void _trackStuck(WordKey word) {
    final limits = _passage?.limits;
    final hidden = _wordStates[word] == MushafWordState.hidden;
    if (limits == null || !hidden || _sound == SoundIndicator.poor) return;
    if (word != _stuckCandidate) {
      _stuckCandidate = word;
      _stuckTries = 0;
    }
    _stuckTries++;
    if (_stuckTries >= limits.stuckWordTries) _stuckWord = word;
  }

  void _onStrictMistake(CheckEvent event) {
    final limits = _passage?.limits;
    if (limits == null || event.words.isEmpty) return;
    final word = event.words.first;
    if (word != _strictWord) {
      _strictWord = word;
      _strictFails = 0;
      _strictTimer?.cancel();
      _strictTimer = Timer(Duration(milliseconds: limits.strictMaxWaitMs), () {
        _offerHint = true;
        if (!_disposed) notifyListeners();
      });
    }
    _strictFails++;
    if (_strictFails >= limits.strictMaxFails) _offerHint = true;
  }

  void _clearStrict() {
    _strictTimer?.cancel();
    _strictWord = null;
    _strictFails = 0;
    _offerHint = false;
  }

  /// Whether [check] is a mistake the screen may announce.
  bool _announces(CheckEvent check) =>
      announcesMistakes && _isMistake(check.kind);

  /// [word] as the reader may see it and as it is written: without an
  /// evaluated check neither a mistake nor a self-correction is a verdict
  /// — the word could not be checked (AUD-01, review T48.2). The same
  /// rule applies to the final result, every checkpoint and the page.
  /// What was heard is never changed (ПО-13); only the verdict is withheld.
  SessionWordResult _safe(SessionWordResult word) =>
      announcesMistakes ||
          (word.outcome != SessionWordOutcome.error &&
              word.outcome != SessionWordOutcome.corrected)
      ? word
      : SessionWordResult(
          wordKey: word.wordKey,
          outcome: SessionWordOutcome.unverified,
        );

  void _markCheck(List<WordKey> words, CheckState state) {
    final visual = switch (state) {
      CheckState.preliminary ||
      CheckState.disputed => MushafWordState.possibleError,
      CheckState.confirmed => MushafWordState.error,
      CheckState.corrected => MushafWordState.corrected,
      CheckState.unverified => MushafWordState.notHeard,
    };
    for (final word in words) {
      _wordStates[word] = visual;
    }
  }

  void _resetWords() {
    final passage = _passage;
    if (passage == null) return;
    _wordStates.clear();
    _letterHints.clear();
    final words = passage.words;
    final first = _activeWords.isEmpty ? null : _activeWords.first;
    final start = first == null ? 0 : words.indexOf(first);
    for (final (i, word) in words.indexed) {
      // Read last time: open, as it was left (ЭЧ-07).
      if (i < start) {
        _wordStates[word] = MushafWordState.correct;
        continue;
      }
      final visible =
          _mode == ReadMode.supported || (i == start && _showFirstWord);
      _wordStates[word] = visible
          ? MushafWordState.normal
          : MushafWordState.hidden;
    }
  }

  /// A failure while reading: the reading so far is kept as a checkpoint
  /// (written at the next start, without a rating for what was not read),
  /// then the error shows — for `deviceTooSlow` with self-check offered.
  void _failKeeping(Object error) {
    final reading = _state == ReadState.listening || _state == ReadState.paused;
    final partial = reading ? _partial() : null;
    _fail(_errorOf(error));
    // A failed checkpoint changes nothing: the error is already shown.
    if (partial != null) unawaited(_user.saveReadingCheckpoint(partial));
  }

  void _fail(ReadError reason) {
    _keepScreenOn(on: false);
    _checkpointTimer?.cancel();
    _settleFinish();
    _error = reason;
    _state = ReadState.error;
    if (!_disposed) notifyListeners();
  }

  /// A waiting «Закончить» ends without a result instead of waiting for
  /// ever.
  void _settleFinish() {
    final finished = _finished;
    if (finished != null && !finished.isCompleted) finished.complete(null);
  }

  @override
  void dispose() {
    _keepScreenOn(on: false);
    closeReview();
    _disposed = true;
    _checkpointTimer?.cancel();
    _settleFinish();
    _strictTimer?.cancel();
    unawaited(_events?.cancel());
    unawaited(_failures?.cancel());
    unawaited(_diagnostics?.cancel());
    unawaited(_session?.dispose());
    super.dispose();
  }
}

bool _isMistake(CheckKind kind) =>
    kind != CheckKind.repetition && kind != CheckKind.hesitation;

CheckEvent _withState(CheckEvent check, CheckState state) => CheckEvent(
  sessionId: check.sessionId,
  atMs: check.atMs,
  eventId: check.eventId,
  kind: check.kind,
  state: state,
  words: check.words,
  expectedText: check.expectedText,
  heardText: check.heardText,
  jumpTo: check.jumpTo,
  audioStartMs: check.audioStartMs,
  audioEndMs: check.audioEndMs,
  versions: check.versions,
);

MushafWordState _stateOfOutcome(SessionWordOutcome outcome) =>
    switch (outcome) {
      SessionWordOutcome.read => MushafWordState.correct,
      SessionWordOutcome.readWithHint => MushafWordState.revealedByHint,
      SessionWordOutcome.error => MushafWordState.error,
      SessionWordOutcome.corrected => MushafWordState.corrected,
      SessionWordOutcome.unverified => MushafWordState.notHeard,
      SessionWordOutcome.notRead => MushafWordState.hidden,
    };

ReadError _errorOf(Object error) {
  final code = switch (error) {
    PrototypeRealSessionException(:final code) => code,
    SessionIsolateFailure(:final code) => code,
    ReadingSessionException(:final code) => code,
    SherpaRecognizerException(:final code) => code,
    _ => '',
  };
  if (code.contains('micDenied')) return ReadError.micDenied;
  if (code.contains('deviceTooSlow')) return ReadError.deviceTooSlow;
  if (code.startsWith('model') || code.contains('ModelPackage')) {
    return ReadError.modelMissing;
  }
  if (error.toString().contains('SocketException') ||
      error.toString().contains('HttpException')) {
    return ReadError.network;
  }
  return ReadError.other;
}
