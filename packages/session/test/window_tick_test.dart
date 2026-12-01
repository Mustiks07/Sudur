import 'dart:async';
import 'dart:io';

import 'package:contracts/contracts.dart';
import 'package:quran_text/quran_text.dart';
import 'package:session/session.dart';
import 'package:test/test.dart';
import 'package:testing/testing.dart';

/// A periodic timer the test fires by hand: no waiting, no sleep.
final class _ManualTimer implements Timer {
  _ManualTimer(this._onTick);
  final void Function(Timer timer) _onTick;
  var _active = true;
  var _ticks = 0;

  void fire() {
    if (!_active) return;
    _ticks++;
    _onTick(this);
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => _ticks;
}

void main() {
  test(
      'QA2 / AUD-12: in gentle mode the self-correction window closes in '
      'silence too, by the session clock', () async {
    final words = switch (ContentJsonSource(
      File('../testing/fixtures/content_p582_583.json').readAsStringSync(),
    ).loadWords()) {
      Ok(:final value) => value,
      Error(:final error) => throw error,
    };
    final quran = InMemoryQuranText(
      words: words,
      normalizers: [Normalizer.builtIn],
      params: SearchParams.defaults,
    );
    final passage = words
        .where((w) => w.key.surah == 78 && w.key.ayah >= 6 && w.key.ayah <= 9)
        .toList();
    String keyOf(Word w) => quran.searchKey(w.key, Normalizer.builtIn.id).value;
    var clock = 0;
    _ManualTimer? timer;
    final recognizer = FakeSpeechRecognizer(
      const [],
      info: scriptedRecognizerInfo,
    );
    final session = ReadingSession(
      recognizer: recognizer,
      audioSource: FakeSessionAudioSource(),
      text: quran,
      normalizer: Normalizer.builtIn,
      versions: const ReadingVersions(
        modelId: 'fake',
        modelVersion: '0',
        rulesVersion: 'qa2',
        textVersion: 'canon',
      ),
      modelDirectory: '/unused',
      createSessionId: () => 'qa2',
      elapsedMs: () => clock,
      periodicTimer: (interval, tick) => timer = _ManualTimer(tick),
    );
    final events = <SessionEvent>[];
    session.events.listen(events.add);
    await session.execute(
      StartSession(
        fromWordKey: passage.first.key,
        toWordKey: passage.last.key,
        mode: SessionMode.recall,
        behavior: SessionBehavior.gentle,
      ),
    );
    // One word is misread; the words around it are read as written.
    final heard = [
      keyOf(passage[0]),
      keyOf(passage[1]),
      keyOf(passage[2]),
      // passage[3] is read with a wrong last letter.
      // A test letter (BEH) by its code, not Quran text.
      '${keyOf(passage[3]).substring(0, keyOf(passage[3]).length - 1)}'
          '\u0628',
      for (final w in passage.skip(4).take(2)) keyOf(w),
    ];
    final script = RecognitionScript(sessionId: 'qa2')..segment(heard);
    script.results.forEach(recognizer.emit);
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    // Silence longer than the window, then the session clock ticks.
    clock = 60000;
    timer?.fire();
    await Future<void>.delayed(Duration.zero);
    final states = {
      for (final e in events.whereType<CheckEvent>()) e.eventId: e.state,
      for (final c in events.whereType<CheckStateChanged>()) c.eventId: c.to,
    };
    await session.execute(const Stop());
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await session.dispose();
    // The window was decided before Stop: by the session clock, not left
    // open until the end (a near miss is decided as «unverified»).
    expect(states, isNotEmpty);
    expect(states.values, isNot(contains(CheckState.preliminary)));
  });
}
