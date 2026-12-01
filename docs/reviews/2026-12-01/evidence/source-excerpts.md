## N24.1 packages/content/lib/src/app_config.dart:414
```
411:       case Ok(:final value):
412:         // Accepts that started meanwhile, too: their checks never wait on
413:         // a write, so waiting for them cannot block.
414:         final running = {...earlier, ..._checking}..remove(checked.future);
415:         for (final other in await Future.wait(running)) {
416:           if (other != null && other.issuedAt.isAfter(value.issuedAt)) {
417:             return ConfigState(
418:               now.config,
419:               now.source,
420:               verified: now.verified,
421:               refused: ConfigException(
422:                 ManifestProblem.outdated,
423:                 'issued ${value.issuedAt}, a newer file is being accepted',
424:               ),
425:               storeError: now.storeError,
426:             );
427:           }
428:         }
429:         switch (await _guard(() => _store.write(source))) {
```

## N24.2 packages/content/lib/src/config_schema.dart:60
```
57: /// Sections of the config file and their parameters (docs/tz 12.4 without
58: /// the model thresholds, which ship with the model, РС-02). The limits are
59: /// sanity bounds: a value outside is a broken file, not a tuning.
60: const Map<String, List<ParamSpec>> configSchema = {
61:   'audio': [
62:     ParamSpec('ringBufferSec', ParamKind.integer, 30, min: 1, max: 300),
63:     ParamSpec('preRollMs', ParamKind.integer, 300, min: 0, max: 5000),
64:     ParamSpec('postRollMs', ParamKind.integer, 300, min: 0, max: 5000),
65:     ParamSpec(
66:       'segmentEndPauseMs',
67:       ParamKind.integer,
68:       300,
69:       min: 100,
70:       max: 10000,
71:     ),
72:     ParamSpec(
73:       'maxSegmentMs',
74:       ParamKind.integer,
75:       15000,
```

## N28.1 packages/storage/lib/src/data_archive.dart:144
```
141: 
142:   /// Every link of [decoded] leads to a row of the archive, and every word
143:   /// range is in order; otherwise the archive is refused as a whole.
144:   void _checkReferences(Map<_TableSpec, List<Map<String, Object?>>> decoded) {
145:     List<Map<String, Object?>> rows(String table) =>
146:         decoded.entries.firstWhere((e) => e.key.name == table).value;
147:     Set<Object?> keys(String table, String column) =>
148:         {for (final row in rows(table)) row[column]};
149:     for (final table in decoded.keys) {
150:       final primary = _primaryKeys[table.name];
151:       if (primary == null) continue;
152:       final seen = <String>{};
153:       for (final row in rows(table.name)) {
154:         final key = [for (final column in primary) row[column]].join('\u0000');
155:         if (!seen.add(key)) {
156:           throw FormatException('Duplicate row in ${table.name}.json.');
157:         }
158:       }
159:     }
```

## N29.1 app/lib/data/models/failure_reason.dart:16
```
13:     // A file error: only the OS code, the path may name the user.
14:     FileSystemException(:final osError) =>
15:       osError == null ? '' : 'os error ${osError.errorCode}',
16:     _ => _firstLine(error.toString()),
17:   };
18:   final reason = detail.isEmpty || detail == type ? type : '$type: $detail';
19:   return reason.length <= _maxReasonLength
20:       ? reason
21:       : reason.substring(0, _maxReasonLength);
22: }
23: 
24: /// The first line of [text] without a database statement or its values.
25: String _firstLine(String text) {
26:   var line = text.split('\n').first.trim();
27:   for (final marker in const ['Causing statement', 'parameters:', 'args:']) {
28:     final at = line.indexOf(marker);
29:     if (at >= 0) line = line.substring(0, at).trim();
30:   }
31:   // A path of the phone may contain a name; keep only its last part.
```

## N33.1 app/lib/ui/read/view_models/read_view_model.dart:591
```
588: 
589:   /// The reading so far as a result: words passed count as their marks
590:   /// show, the rest as not read.
591:   ReadingResult? _partial() {
592:     final passage = _passage;
593:     final startedAt = _startedAt;
594:     if (passage == null || startedAt == null) return null;
595:     return ReadingResult(
596:       stepId: _stepId,
597:       from: passage.from,
598:       to: passage.to,
599:       mode: _sessionMode,
600:       behavior: _strict ? SessionBehavior.strict : SessionBehavior.gentle,
601:       startedAt: startedAt,
602:       duration: _now().difference(startedAt),
603:       words: [
604:         for (final word in passage.words)
605:           SessionWordResult(
606:             wordKey: word,
```

## N33.2 app/lib/ui/read/view_models/read_view_model.dart:581
```
578: 
579:   /// The app went to the background (a call, another app): the reading
580:   /// pauses and is kept, and the pause says why (ЗВ-05, ЭЧ-07).
581:   Future<void> appInBackground() => pause(reason: PauseReason.background);
582: 
583:   SessionMode get _sessionMode => switch (_mode) {
584:     ReadMode.supported => SessionMode.supported,
585:     ReadMode.recall => SessionMode.recall,
586:     ReadMode.test => SessionMode.test,
587:   };
588: 
589:   /// The reading so far as a result: words passed count as their marks
590:   /// show, the rest as not read.
591:   ReadingResult? _partial() {
592:     final passage = _passage;
593:     final startedAt = _startedAt;
594:     if (passage == null || startedAt == null) return null;
595:     return ReadingResult(
596:       stepId: _stepId,
```

## N33.3 app/lib/ui/read/views/passage_view.dart:58
```
55:                   if (letterHints.contains(word.key))
56:                     // First letter of the canonical word, the rest still
57:                     // transparent: the layout does not move.
58:                     Text.rich(
59:                       TextSpan(
60:                         children: [
61:                           TextSpan(
62:                             text: word.text.characters.first,
63:                             style: TextStyle(
64:                               color: theme.colorScheme.secondary,
65:                             ),
66:                           ),
67:                           TextSpan(
68:                             text: word.text.characters.skip(1).string,
69:                             style: const TextStyle(color: Colors.transparent),
70:                           ),
71:                         ],
72:                       ),
73:                       key: ValueKey('read-word-${word.key}'),
```

## N33.4 app/lib/ui/read/view_models/read_view_model.dart:722
```
719:       unlocked: _unlocked,
720:     );
721:     _keepScreenOn(on: false);
722:     final written = await _user.recordReading(result);
723:     switch (written) {
724:       case Ok(:final value):
725:         _recorded = value;
726:       case Error(:final error):
727:         _fail(_errorOf(error));
728:         return;
729:     }
730:     // «Проверяю себя» showed nothing while reading: the marks appear now.
731:     for (final check in _checks.values) {
732:       if (_announces(check)) _markCheck(check.words, check.state);
733:     }
734:     _result = result;
735:     _state = ReadState.finished;
736:     await _user.clearReadingCheckpoint();
737:     notifyListeners();
```

## N33.5 app/lib/data/repositories/app_user_repository.dart:2499
```
2496:     final storage = await _storageService.storage;
2497:     _unwrap(await storage.importData(bytes));
2498:     // An archive of an older version may carry recognized text.
2499:     await _clearHeardTextOnce(storage, force: true);
2500:     await _syncReminders(storage);
2501:     _changes?.replaced();
2502:     return true;
2503:   });
2504: 
2505:   @override
2506:   Future<Result<void>> eraseAllUserData() => _guard(() async {
2507:     final storage = await _storageService.storage;
2508:     _unwrap(await storage.eraseAll(_files));
2509:     await _files.deleteInternalCopies();
2510:     await _syncReminders(storage);
2511:     _changes?.replaced();
2512:   });
2513: 
2514:   Future<AppUserProfile> _requiredProfile(StorageService storage) async {
```

## N34.1 app/lib/ui/read/view_models/read_view_model.dart:336
```
333:   }
334: 
335:   /// Clean and with no hint: a step of learning or an exercise is passed.
336:   bool get cleanWithoutHints =>
337:       clean &&
338:       !_hints.values.any((n) => n > 0) &&
339:       !(_result?.words.any(
340:             (w) => w.outcome == SessionWordOutcome.readWithHint,
341:           ) ??
342:           true);
343: 
344:   var _audioSuitable = false;
345: 
346:   /// Whether the reader's own audio of [eventId] is kept (ЗВ-02).
347:   bool canListenToSelf(String eventId) =>
348:       _device.playsFromMemory && _session?.reviewSnippet(eventId) != null;
349: 
350:   /// «Послушать себя» cannot play from memory on this phone.
351:   bool get listeningUnavailableHere => !_device.playsFromMemory;
```

## N34.2 app/lib/data/repositories/app_user_repository.dart:873
```
870:         wordCount: a.words == 0 ? 1 : a.words,
871:       );
872:       plan =
873:           a.outcome == AttemptOutcome.disputed ||
874:               a.mode == StoredReadingMode.supported
875:           ? plan
876:           : _planner.applyReading(plan, attempt);
877:       // The disputed attempt is stored without its rating.
878:       if (a.outcome == AttemptOutcome.disputed) {
879:         _unwrap(await storage.attempts.replace(a));
880:       }
881:     }
882:     _unwrap(
883:       await storage.units.putState((
884:         unitId: unit.id,
885:         queue: _storedQueue(plan),
886:         memoryState: JsonObjectData.fromJson(PlanMemoryState.of(plan).toJson()),
887:         fsrsCard: JsonObjectData.fromJson(encodeFsrsCard(plan.card)),
888:         dueAt: plan.due.toUtc().millisecondsSinceEpoch,
```

## N34.3 app/lib/ui/read/view_models/read_view_model.dart:397
```
394: 
395:   /// «Не согласен» (РБ-03): the event becomes disputed, its plan unit needs a
396:   /// new check.
397:   Future<void> dispute(String eventId) async {
398:     final stored = _recorded?.eventIds[eventId];
399:     final check = _checks[eventId];
400:     if (stored == null || check == null) return;
401:     final done = await _user.disputeCheck(stored, unitId: _recorded?.unitId);
402:     if (done case Error()) return;
403:     _checks[eventId] = _withState(check, CheckState.disputed);
404:     _markCheck(check.words, CheckState.disputed);
405:     notifyListeners();
406:   }
407: 
408:   /// Hidden words whose first letter was given as a hint: the view shows
409:   /// that letter of the canonical word and nothing more.
410:   Set<WordKey> get letterHints => Set.unmodifiable(
411:     _letterHints.where((w) => _wordStates[w] == MushafWordState.hidden),
412:   );
```

## N34.4 app/lib/data/services/device_service.dart:63
```
60: 
61:   @override
62:   Future<void> stopPlaying() async {
63:     await _audioPlayer?.stop();
64:   }
65: 
66:   @override
67:   Future<void> shareText(String text) async {
68:     await SharePlus.instance.share(ShareParams(text: text));
69:   }
70: }
71: 
72: const int _bytesPerSample = 2;
73: const int _pcmMax = 32767;
74: const int _wavHeaderBytes = 44;
75: 
76: /// [audio] as a mono 16-bit PCM WAV file in memory.
77: Uint8List wavBytes(ReviewAudio audio) {
78:   final samples = audio.samples;
```

## N36.1 app/lib/data/repositories/app_user_repository.dart:683
```
680:               check.words.isEmpty) {
681:             continue;
682:           }
683:           await _ensureHardSpot(storage, canon, profile.id, check.words, now);
684:         }
685:         return RecordedReading(
686:           sessionId: sessionId,
687:           eventIds: {
688:             for (final (i, check) in result.checks.indexed)
689:               check.eventId: eventIds[i],
690:           },
691:           unitId: await _soleUnitOf(storage, profile.id, fromIndex, toIndex),
692:         );
693:       });
694:       return _unwrap<RecordedReading>(written);
695:     },
696:   );
697: 
698:   /// The unit whose range is exactly the read range, if one is: «Не
```

## N38.1 app/lib/data/repositories/course_repository.dart:154
```
151:           );
152:         }
153:         for (final event in events) {
154:           if (event is lessons.SkillsLearned) {
155:             await _addSkills(db, event.skills, now);
156:           }
157:         }
158:       });
159:       _unwrap(written);
160:       return const Result.ok(null);
161:     } on Exception catch (error) {
162:       return Result.error(error);
163:     }
164:   }
165: 
166:   /// A passed lesson's skills become plan units (3.4: «После урока курса»).
167:   Future<void> _addSkills(
168:     storage.StorageService db,
169:     List<String> skills,
```

## N39.1 app/lib/config/e01_config.dart:17
```
14:     this.courseStages = 10,
15:     this.firstPaidStage = 4,
16:     this.maxRemindersPerDay = 2,
17:     this.reminderDaysAhead = 14,
18:     this.readingCheckpointInterval = const Duration(seconds: 30),
19:   });
20: 
21:   /// Delay before a loading skeleton is shown (spec section 13).
22:   final Duration skeletonDelay;
23: 
24:   /// Daily free voice-check allowance from the monetization specification.
25:   final Duration freeVoiceLimit;
26: 
27:   /// Initial study budget.
28:   final int defaultDailyMinutes;
29: 
30:   /// Surah of the start “Al-Fatiha” (docs/tz 13.1).
31:   final int firstSurah;
32: 
```

## N43.1 packages/follow/lib/src/stable_words.dart:171
```
168: 
169:   /// Index in [stable] right after the longest tail of the taken words that
170:   /// starts [stable]. With no overlap at all every word is new.
171:   int _overlapEnd(List<Token> stable) {
172:     final longest =
173:         _taken.length < stable.length ? _taken.length : stable.length;
174:     for (var k = longest; k > 0; k--) {
175:       var same = true;
176:       for (var t = 0; t < k && same; t++) {
177:         same = _taken[_taken.length - k + t].key == stable[t].key;
178:       }
179:       if (same) return k;
180:     }
181:     return 0;
182:   }
183: 
184:   /// Number of leading words of [current] that [previous] also has. For
185:   /// results of the same audio window this is the common prefix; when the
186:   /// window slid, the start of [current] is first aligned somewhere inside
```

## N43.2 packages/follow/lib/src/stable_words.dart:135
```
132:   /// with the taken tail (longest common subsequence), and only its words
133:   /// with no taken partner are new — a revision never doubles a word that
134:   /// was already heard, and never drops one that is new.
135:   List<Token> _revise(List<Token> stable, int from) {
136:     final old = _taken.sublist(from);
137:     final now = stable.sublist(from);
138:     final lcs = List.generate(
139:       old.length + 1,
140:       (_) => List<int>.filled(now.length + 1, 0),
141:     );
142:     for (var i = old.length - 1; i >= 0; i--) {
143:       for (var j = now.length - 1; j >= 0; j--) {
144:         lcs[i][j] = old[i].key == now[j].key
145:             ? lcs[i + 1][j + 1] + 1
146:             : (lcs[i + 1][j] > lcs[i][j + 1] ? lcs[i + 1][j] : lcs[i][j + 1]);
147:       }
148:     }
149:     final fresh = <Token>[];
150:     var i = 0;
```

## N43.3 packages/follow/lib/src/follower.dart:75
```
72:         key: token.key,
73:         segmentId: result.segmentId,
74:         // The word's own time when the model gives it (review AUD-04).
75:         atMs: token.atMs ?? result.audioEndMs,
76:       );
77:       _heard.add(heard);
78:       _onWord(heard, out);
79:     }
80:     if (result.isFinal && !_searching) {
81:       final ambiguous = _ambiguousPositions().isNotEmpty;
82:       if (!ambiguous) _commit(out, flush: true);
83:     }
84:     return out.build();
85:   }
86: 
87:   /// Ends the session (docs/tz 10.6, `finishing`): no more words will come,
88:   /// so the rest of the best path becomes final unless the place is
89:   /// ambiguous. Words heard while the position was lost stay unaligned.
90:   FollowUpdate finish({required String sessionId, required int atMs}) {
```

## N46.1 app/lib/config/prototype_real_session.dart:142
```
139:     _diagnosticPort = diagnosticPort;
140:     _diagnosticSubscription = diagnosticPort.listen(_onDiagnosticMessage);
141:     late final PrototypeSessionAudioSource source;
142:     final capture = audio.AudioCaptureService(sessionId: sessionId);
143:     _capture = capture;
144:     source = PrototypeSessionAudioSource(
145:       capture: capture,
146:       input: _input,
147:       vadModelPath: _configuration.vadModelPath,
148:       expectedSessionId: sessionId,
149:       onDiagnostic: _diagnostics.add,
150:       onFileFinished: () {
151:         final isolate = _isolate;
152:         if (isolate != null) unawaited(isolate.execute(const Stop()));
153:       },
154:     );
155:     final spawned = await _spawner(
156:       factory: createPrototypeSessionWorker,
157:       audioSource: source,
```

## N46.2 app/lib/data/repositories/app_user_repository.dart:546
```
543:         SessionMode.test => StoredReadingMode.test,
544:       };
545:       final startedAtMs = result.startedAt.toUtc().millisecondsSinceEpoch;
546:       final versions = result.checks.isEmpty
547:           ? null
548:           : result.checks.first.versions;
549:       final written = await storage.transaction<RecordedReading>(() async {
550:         // The same result delivered again (a retry after a failure between
551:         // the commit and the next screen) is the same reading: it is not
552:         // counted twice (review F33.3).
553:         final sessions = _unwrap(
554:           await storage.sessions.listForProfile(profile.id),
555:         );
556:         final replayed = sessions
557:             .where(
558:               (s) =>
559:                   s.startedAt == startedAtMs &&
560:                   s.fromWordIndex == fromIndex &&
561:                   s.toWordIndex == toIndex &&
```

## N47.1 tools/eval/lib/src/metrics.dart:81
```
78:   double? valueIn(Counts c) {
79:     if (needsCheck && !c.hasCheck) return null;
80:     // Nothing observed is no evidence of zero refusals (review AUD-05).
81:     if (this == refusalRate && c.nothingObserved) return null;
82:     final (n, d) = ratioIn(c);
83:     if (d == 0) return null;
84:     return n / d * scale;
85:   }
86: }
87: 
88: /// A metric value with its bootstrap confidence interval.
89: @immutable
90: final class MetricValue {
91:   /// Creates a value.
92:   const MetricValue({
93:     required this.value,
94:     required this.numerator,
95:     required this.denominator,
96:     this.ciLow,
```

## N47.2 tools/eval/lib/src/counts.dart:204
```
201:       switch (e.kind) {
202:         case CheckKind.omission || CheckKind.substitution:
203:           final hits = e.words.where(isTrueWord).toList();
204:           final fresh = hits.where(usedWords.add).toList();
205:           if (fresh.isNotEmpty) {
206:             confirmedTrue++;
207:           } else if (hits.isNotEmpty) {
208:             duplicateConfirmed++;
209:           }
210:           (e.kind == CheckKind.omission ? flaggedOmission : flaggedSubstitution)
211:               .addAll(e.words);
212:         case CheckKind.insertion || CheckKind.jump:
213:           final spans = e.kind == CheckKind.insertion
214:               ? annotation.insertions
215:               : annotation.jumps;
216:           final hits = spans.where((s) => overlaps(e, s)).toList();
217:           if (hits.where(usedSpans.add).isNotEmpty) {
218:             confirmedTrue++;
219:           } else if (hits.isNotEmpty) {
```

## N47.3 tools/eval/lib/src/runner.dart:148
```
145:         );
146: 
147:   final revealed = <WordKey>{};
148:   final openings = <WordKey>[];
149:   final events = <CheckEvent>[];
150:   void take(FollowUpdate u) {
151:     for (final e in u.events) {
152:       if (e is WordRevealed && e.reason == RevealReason.heard) {
153:         revealed.add(e.word);
154:         openings.add(e.word);
155:       }
156:     }
157:     if (checker != null) {
158:       events.addAll(checker.accept(path: u.path, jumps: u.jumps).events);
159:     }
160:   }
161: 
162:   RecognitionResult? lastFinal;
163:   for (final r in results) {
```

## N48.1 app/lib/routing/app_router.dart:263
```
260:     from,
261:     to,
262:     stepId: step.id,
263:     path: step.selfCheck ? '/self' : '/read',
264:   );
265: }
266: 
267: /// The self-check (or, with [path], reading) of [from]–[to].
268: String selfCheckLocation(
269:   WordKey from,
270:   WordKey to, {
271:   String? stepId,
272:   String path = '/self',
273:   String? mode,
274: }) => Uri(
275:   path: path,
276:   queryParameters: {
277:     'from': '$from',
278:     'to': '$to',
```

## N48.2 app/lib/data/repositories/reading_repository.dart:177
```
174: /// never evaluated (`status: notEvaluated`), an evaluation of other rules,
175: /// a broken file — is mode Г.
176: @visibleForTesting
177: ReleaseMode releaseModeOf(String evalJson, {required String rulesVersion}) {
178:   final Object? json;
179:   try {
180:     json = jsonDecode(evalJson);
181:   } on FormatException {
182:     return ReleaseMode.d;
183:   }
184:   if (json
185:       case {
186:         'status': 'evaluated',
187:         'rulesVersion': final String rules,
188:         'releaseMode': final String letter,
189:       }
190:       when rules == rulesVersion) {
191:     return switch (letter) {
192:       'А' => ReleaseMode.a,
```

## N49.1 packages/asr_sherpa/lib/src/sherpa_ctc_recognizer.dart:165
```
162:       samples.offsetInBytes,
163:       samples.lengthInBytes,
164:     );
165:     _outstandingOutcomes.add(requestId);
166:     worker.send(<String, Object?>{
167:       'requestId': requestId,
168:       'operation': 'acceptAudio',
169:       'samples': TransferableTypedData.fromList(<TypedData>[bytes]),
170:       'sampleRateHz': sampleRateHz,
171:       'startMs': startMs,
172:       'sentAtUs': monotonicMicros(),
173:     });
174:   }
175: 
176:   @override
177:   void closeSegment(int segmentId) {
178:     final requestId = _nextRequestId++;
179:     final workerFailure = _workerFailure;
180:     if (workerFailure != null) {
```

## N49.2 packages/asr_sherpa/lib/src/recognition_load.dart:4
```
1: import 'dart:developer';
2: import 'dart:math' as math;
3: 
4: import 'package:flutter/foundation.dart';
5: 
6: /// Monotonic microseconds shared by the isolates of the process: when a
7: /// request was sent and when the worker took it.
8: int monotonicMicros() => Timeline.now;
9: 
10: /// Load of the recognizer over a session (review AUD-09).
11: @immutable
12: final class AsrLoadStats {
13:   /// Creates the statistics.
14:   const AsrLoadStats({
15:     required this.audioMs,
16:     required this.decodeMs,
17:     required this.partials,
18:     required this.finals,
19:     required this.skippedPartials,
```
