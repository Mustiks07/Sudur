import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lessons/lessons.dart' as lessons;
import 'package:planner/planner.dart';
import 'package:storage/storage.dart';
import 'package:sudur/config/e01_config.dart';
import 'package:sudur/data/models/canon_index.dart';
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/models/user_models.dart';
import 'package:sudur/data/repositories/app_user_repository.dart';
import 'package:sudur/data/repositories/course_repository.dart';
import 'package:sudur/data/repositories/plan_state_codec.dart';
import 'package:sudur/data/services/app_file_service.dart';
import 'package:sudur/data/services/app_planner_service.dart';
import 'package:sudur/data/services/app_storage_service.dart';
import 'package:sudur/data/services/notification_service.dart';
import 'package:sudur/data/services/prototype_asset_installer.dart';
import 'package:sudur/data/services/prototype_platform_service.dart';

import 'package:sudur/ui/start/view_models/start_view_model.dart';

import '../../test_helpers/fixture_canon.dart';

void main() {
  late StorageService storage;
  late SimulatedClock clock;
  late FixtureCanonService canon;
  late StorageAppUserRepository repository;
  late CanonIndex index;
  var nextId = 0;
  String? Function(int)? brokenId;

  setUpAll(() => index = fixtureCanon());

  setUp(() {
    storage = StorageService.memory();
    clock = SimulatedClock(DateTime.utc(2026, 11, 19, 8));
    canon = FixtureCanonService();
    nextId = 0;
    brokenId = null;
    const platform = _FakePlatform();
    repository = StorageAppUserRepository(
      storage: AppStorageService.fromStorage(storage),
      files: const AppFileService(platform),
      modelInstaller: PrototypeAssetInstaller(platform),
      canon: canon,
      planner: AppPlannerService(clock: clock, random: Random(1)),
      clock: clock,
      createId: () {
        final n = nextId++;
        return brokenId?.call(n) ??
            '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';
      },
      config: const E01Config(),
    );
  });

  tearDown(() => storage.close());

  OnboardingDraft draft({
    AppLearningPath path = AppLearningPath.restore,
    Set<int> familiar = const {78},
    AppStartPoint? startPoint,
    LetterKnowledge? letters,
  }) => OnboardingDraft(
    step: OnboardingStep.completed,
    language: AppLanguage.en,
    path: path,
    familiarSurahs: familiar,
    dailyMinutes: 10,
    downloadModelNow: false,
    startPoint: startPoint,
    letterKnowledge: letters,
  );

  Future<List<UnitData>> units() async {
    final profile = _value(await storage.profiles.list()).single;
    final list = _value(await storage.units.listForProfile(profile.id));
    return list;
  }

  test('DEC02 R33 upgrade clears legacy private export', () async {
    final root = await Directory.systemTemp.createTemp('sudur-dec02-legacy-');
    addTearDown(() => root.delete(recursive: true));
    final platform = _FakePlatform(root: root.path);
    final local = StorageAppUserRepository(
      storage: AppStorageService.fromStorage(storage),
      files: AppFileService(platform),
      modelInstaller: PrototypeAssetInstaller(platform),
      canon: canon,
      planner: AppPlannerService(clock: clock, random: Random(1)),
      clock: clock,
      createId: () =>
          '00000000-0000-4000-8000-${(nextId++).toString().padLeft(12, '0')}',
      config: const E01Config(),
    );
    _value(await local.completeOnboarding(draft()));
    final internalCopy = File('${root.path}/user-data/sudur-user-data.zip');
    await internalCopy.parent.create(recursive: true);
    // Only a synthetic marker, standing for a private export from an old build.
    await internalCopy.writeAsString('LEGACY-PRIVATE-HEARD-MARKER');
    _value(await local.loadToday());
    expect(
      internalCopy.existsSync(),
      isFalse,
      reason:
          'Privacy migration must also remove pre-existing internal exports.',
    );
  });

  test('T33.1: an older «cleared» flag does not skip the migration; it runs '
      'once, so a later export of the person stays', () async {
    final root = await Directory.systemTemp.createTemp('sudur-t33-');
    addTearDown(() => root.delete(recursive: true));
    final platform = _FakePlatform(root: root.path);
    final local = StorageAppUserRepository(
      storage: AppStorageService.fromStorage(storage),
      files: AppFileService(platform),
      modelInstaller: PrototypeAssetInstaller(platform),
      canon: canon,
      planner: AppPlannerService(clock: clock, random: Random(1)),
      clock: clock,
      createId: () =>
          '00000000-0000-4000-8000-${(nextId++).toString().padLeft(12, '0')}',
      config: const E01Config(),
    );
    _value(await local.completeOnboarding(draft()));
    // An older build already set its own flag, then crashed before
    // removing its export.
    _value(
      await storage.settings.put((
        key: 'heardTextCleared',
        value: JsonValueData.fromJson(true),
      )),
    );
    final copy = File('${root.path}/user-data/sudur-user-data.zip');
    await copy.parent.create(recursive: true);
    await copy.writeAsString('LEGACY-PRIVATE-MARKER');
    _value(await local.loadToday());
    expect(copy.existsSync(), isFalse);

    // Migrated once: an export made afterwards is not removed at start.
    await copy.parent.create(recursive: true);
    await copy.writeAsString('NEW-EXPORT');
    _value(await local.loadToday());
    expect(copy.existsSync(), isTrue);
  });

  test('REVIEW R29 erase all removes the internal export copy', () async {
    final root = await Directory.systemTemp.createTemp('sudur-review-erase-');
    addTearDown(() => root.delete(recursive: true));
    final platform = _FakePlatform(root: root.path);
    final local = StorageAppUserRepository(
      storage: AppStorageService.fromStorage(storage),
      files: AppFileService(platform),
      modelInstaller: PrototypeAssetInstaller(platform),
      canon: canon,
      planner: AppPlannerService(clock: clock, random: Random(1)),
      clock: clock,
      createId: () =>
          '00000000-0000-4000-8000-${(nextId++).toString().padLeft(12, '0')}',
      config: const E01Config(),
    );
    _value(await local.completeOnboarding(draft()));
    _value(await local.exportUserData());
    final internalCopy = File('${root.path}/user-data/sudur-user-data.zip');
    expect(internalCopy.existsSync(), isTrue);
    _value(await local.eraseAllUserData());
    expect(_value(await storage.profiles.list()), isEmpty);
    expect(
      internalCopy.existsSync(),
      isFalse,
      reason: 'Only an external copy explicitly saved by the user may remain.',
    );
  });

  test(
    'REVIEW R29 failed onboarding leaves a resumable visible step',
    () async {
      final vm = StartViewModel(repository, const E01Config());
      addTearDown(vm.dispose);
      await vm.initialize();
      await vm.chooseLanguage(AppLanguage.ru);
      await vm.choosePath(AppLearningPath.restore);
      await vm.toggleSurah(78);
      await vm.finishSurahs();
      await vm.chooseMinutes(10);
      canon.fail = true;
      await vm.chooseModel(downloadNow: false);
      expect(vm.completed, isFalse);
      final saved = _value(await repository.loadOnboardingDraft());
      expect(saved.step, isNot(OnboardingStep.completed));
    },
  );

  test(
    'REVIEW R29 no due material must not create a step with no range',
    () async {
      _value(await repository.completeOnboarding(draft()));
      for (final unit in await units()) {
        final state = _value(await storage.units.getState(unit.id))!;
        _value(
          await storage.units.putState((
            unitId: state.unitId,
            queue: UnitQueue.closed,
            memoryState: state.memoryState,
            fsrsCard: state.fsrsCard,
            dueAt: state.dueAt,
            recentSince: state.recentSince,
            lastAttemptAt: state.lastAttemptAt,
            lastMethod: state.lastMethod,
            updatedAt: state.updatedAt,
          )),
        );
      }
      final today = _value(await repository.loadToday());
      expect(
        today.steps.where(
          (s) => s.kind == TodayStepKind.passage && s.from == null,
        ),
        isEmpty,
      );
    },
  );

  test('a start that failed at the end is finished by «Повторить»', () async {
    final vm = StartViewModel(repository, const E01Config());
    addTearDown(vm.dispose);
    await vm.initialize();
    await vm.chooseLanguage(AppLanguage.ru);
    await vm.choosePath(AppLearningPath.restore);
    await vm.toggleSurah(78);
    await vm.finishSurahs();
    await vm.chooseMinutes(10);
    canon.fail = true;
    await vm.chooseModel(downloadNow: false);
    expect(vm.error, isNotNull);
    canon.fail = false;
    await vm.retry();
    expect(vm.completed, isTrue);
    expect(_value(await repository.loadProfile()), isNotNull);
  });

  test('profile, draft, and daily plan survive repository reloads', () async {
    final start = draft();
    expect(await repository.saveOnboardingDraft(start), isA<Ok<void>>());
    expect(
      await repository.completeOnboarding(start),
      isA<Ok<AppUserProfile>>(),
    );
    final first = _value(await repository.loadToday());
    final second = _value(await repository.loadToday());

    expect(second.date, first.date);
    expect(
      second.steps.map((step) => step.id),
      first.steps.map((step) => step.id),
    );
    expect(_value(await repository.loadProfile())?.language, AppLanguage.en);
    expect(
      _value(await repository.loadOnboardingDraft()).familiarSurahs,
      contains(78),
    );
  });

  test(
    'familiar surah 78 becomes its default passages (review of #29)',
    () async {
      _value(await repository.completeOnboarding(draft()));

      final created = await units();
      final passages = index.passagesOf(78);
      expect(created, hasLength(passages.length));
      expect(
        created.map((u) => (u.fromWordIndex, u.toWordIndex)),
        unorderedEquals(passages.map((p) => (p.fromWordIndex, p.toWordIndex))),
      );
      for (final unit in created) {
        expect(unit.kind, UnitKind.passage);
        expect(unit.origin, UnitOrigin.knownBefore);
        expect(unit.surah, 78);
        final state = _value(await storage.units.getState(unit.id));
        expect(state?.queue, UnitQueue.notStarted);
        expect(state?.fsrsCard, isNotNull, reason: 'the card is created once');
      }
      final cardIds = {
        for (final unit in created)
          decodeFsrsCard(
            _value(await storage.units.getState(unit.id))!.fsrsCard!.value,
          ).cardId,
      };
      expect(cardIds, hasLength(created.length), reason: 'card ids are unique');

      final today = _value(await repository.loadToday());
      expect(today.steps.where((s) => s.surah == 78), isNotEmpty);
    },
  );

  test('completing twice does not add the passages again', () async {
    _value(await repository.completeOnboarding(draft()));
    _value(await repository.completeOnboarding(draft()));
    expect(await units(), hasLength(index.passagesOf(78).length));
  });

  test('nothing familiar: the chosen start surah is planned', () async {
    _value(
      await repository.completeOnboarding(
        draft(
          path: AppLearningPath.memorize,
          familiar: const {},
          startPoint: AppStartPoint.firstSurah,
        ),
      ),
    );
    final created = await units();
    expect(created, hasLength(index.passagesOf(1).length));
    expect(created.every((u) => u.surah == 1), isTrue);
    expect(created.every((u) => u.origin == UnitOrigin.defaultOrigin), isTrue);

    final today = _value(await repository.loadToday());
    expect(today.steps, isNotEmpty);
  });

  test('the course keeps the letter answer and gets its entry skill', () async {
    _value(
      await repository.completeOnboarding(
        draft(
          path: AppLearningPath.learnReading,
          familiar: const {},
          letters: LetterKnowledge.aLittle,
        ),
      ),
    );
    final created = await units();
    expect(created.single.kind, UnitKind.skill);
    expect(canon.loads, 0, reason: 'the course needs no text');
    expect(
      _value(await storage.settings.get('letterKnowledge'))?.value.value,
      'aLittle',
    );
  });

  test(
    'no text (offline): nothing is written, the start can be retried',
    () async {
      canon.fail = true;
      final result = await repository.completeOnboarding(draft());
      expect(result, isA<Error<AppUserProfile>>());
      expect(_value(await storage.profiles.list()), isEmpty);
      expect(
        _value(await repository.loadOnboardingDraft()).step,
        isNot(OnboardingStep.completed),
      );

      canon.fail = false;
      expect(
        await repository.completeOnboarding(draft()),
        isA<Ok<AppUserProfile>>(),
      );
    },
  );

  test('a failure in the middle leaves no profile, unit or setting', () async {
    // The fourth id is not a UUID: the unit write fails after the profile
    // and the first units were written.
    brokenId = (n) => n == 3 ? 'broken' : null;
    final result = await repository.completeOnboarding(draft());
    expect(result, isA<Error<AppUserProfile>>());
    expect(_value(await storage.profiles.list()), isEmpty);
    expect(_value(await storage.settings.list()), isEmpty);
  });

  test('the FSRS card is not started again on another day', () async {
    _value(await repository.completeOnboarding(draft()));
    final unit = (await units()).first;
    final before = _value(await storage.units.getState(unit.id))!.fsrsCard;

    _value(await repository.loadToday());
    clock.advance(const Duration(days: 3));
    _value(await repository.loadToday());

    expect(_value(await storage.units.getState(unit.id))!.fsrsCard, before);
  });

  test('a unit stored without a card gets one once', () async {
    _value(await repository.completeOnboarding(draft()));
    final unit = (await units()).first;
    final state = _value(await storage.units.getState(unit.id))!;
    _value(
      await storage.units.putState((
        unitId: state.unitId,
        queue: state.queue,
        memoryState: null,
        fsrsCard: null,
        dueAt: state.dueAt,
        recentSince: null,
        lastAttemptAt: null,
        lastMethod: null,
        updatedAt: state.updatedAt,
      )),
    );

    _value(await repository.loadToday());
    final first = _value(await storage.units.getState(unit.id))!.fsrsCard;
    clock.advance(const Duration(days: 1));
    _value(await repository.loadToday());

    expect(first, isNotNull);
    expect(_value(await storage.units.getState(unit.id))!.fsrsCard, first);
  });

  test('a closed unit is not planned and stays closed', () async {
    _value(await repository.completeOnboarding(draft()));
    for (final unit in await units()) {
      final state = _value(await storage.units.getState(unit.id))!;
      _value(
        await storage.units.putState((
          unitId: state.unitId,
          queue: UnitQueue.closed,
          memoryState: state.memoryState,
          fsrsCard: state.fsrsCard,
          dueAt: state.dueAt,
          recentSince: null,
          lastAttemptAt: null,
          lastMethod: null,
          updatedAt: state.updatedAt,
        )),
      );
    }

    final today = _value(await repository.loadToday());

    expect(today.steps.where((s) => s.surah == 78), isEmpty);
    for (final unit in await units()) {
      expect(
        _value(await storage.units.getState(unit.id))!.queue,
        UnitQueue.closed,
      );
    }
  });

  test(
    'steps carry their words; started and finished steps are saved',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final today = _value(await repository.loadToday());
      final reading = today.steps.where((s) => s.surah == 78).toList();
      expect(reading, isNotEmpty);
      for (final step in reading) {
        expect(step.from?.surah, 78);
        expect(step.to?.surah, 78);
        expect(step.from!.compareTo(step.to!), lessThanOrEqualTo(0));
        // Both checked just above.
      }

      final first = today.steps.first;
      _value(await repository.startToday(first.id));
      expect(_value(await repository.loadToday()).currentStepId, first.id);

      for (final step in today.steps) {
        _value(await repository.finishTodayStep(step.id));
      }
      final done = _value(await repository.loadToday());
      expect(done.steps.every((s) => s.done), isTrue);
      expect(done.condition, TodayCondition.completed);
      expect(done.nextStep, isNull);
      expect(done.inProgress, isFalse);
    },
  );

  test('surah names: none before content is installed', () async {
    expect(_value(await repository.loadSurahNames()), isEmpty);
  });

  ReadingResult reading(
    TodayStepData step, {
    SessionMode mode = SessionMode.test,
    List<CheckEvent> checks = const [],
    Map<HintKind, int> hints = const {},
    bool rated = true,
    bool completesStep = false,
  }) {
    final words = index.passagesOf(78).first;
    return ReadingResult(
      rated: rated,
      // Every real reading carries what SessionStarted said (N46.2).
      versions: const ReadingVersions(
        modelId: 'model',
        modelVersion: '1',
        rulesVersion: 'rules+thresholds-sha256:test',
        textVersion: 't',
      ),
      completesStep: completesStep,
      stepId: step.id,
      from: step.from!,
      to: step.to!,
      // A step of surah 78 carries its words (tested above).
      mode: mode,
      behavior: SessionBehavior.gentle,
      startedAt: clock.now(),
      duration: const Duration(seconds: 30),
      words: [
        for (var i = words.fromWordIndex; i <= words.toWordIndex; i++)
          SessionWordResult(
            wordKey: index.keyOf(i),
            outcome: SessionWordOutcome.read,
          ),
      ],
      hints: hints,
      checks: checks,
      unlocked: const {},
    );
  }

  group('N33.4 / Q20: the step closes with its reading', () {
    test('a finished reading closes its step in the same write; a crash '
        'before «Дальше» does not reopen it', () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      _value(
        await repository.recordReading(reading(step, completesStep: true)),
      );
      // No finishTodayStep: the app was closed before «Дальше».
      final today = _value(await repository.loadToday());
      expect(today.steps.singleWhere((s) => s.id == step.id).done, isTrue);
    });

    test('a partial reading («Назад») leaves the step open', () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      _value(await repository.recordReading(reading(step)));
      final today = _value(await repository.loadToday());
      expect(today.steps.singleWhere((s) => s.id == step.id).done, isFalse);
    });

    test(
      'a reading started before midnight closes the step of its day',
      () async {
        _value(await repository.completeOnboarding(draft()));
        final step = _value(await repository.loadToday()).steps
            .firstWhere((s) => s.unitId != null);
        final result = reading(step, completesStep: true);
        final day = _localDateOf(clock.now());
        clock.advance(const Duration(days: 1));
        _value(await repository.recordReading(result));
        final plan = _value(await storage.dailyPlans.get(day));
        expect(jsonEncode(plan!.items.toJson()), contains('"done":true'));
      },
    );
  });

  test('DEC01 QA5 clean reading retains the actual rules version', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    _value(await repository.recordReading(reading(step)));
    final attempt = _value(await storage.attempts.listForUnit(step.unitId!))
        .single;
    expect(attempt.rulesVersion, isNot('unknown'));
  });

  CheckEvent confirmed(WordKey word) => CheckEvent(
    sessionId: 'session',
    atMs: 10,
    eventId: 'e1',
    kind: CheckKind.substitution,
    state: CheckState.confirmed,
    words: [word],
    expectedText: 'expected-test',
    heardText: 'heard-test',
    audioStartMs: 0,
    audioEndMs: 100,
    versions: const ReadingVersions(
      modelId: 'model',
      modelVersion: '1',
      rulesVersion: 'r',
      textVersion: 't',
    ),
  );

  test(
    'REVIEW R33 replaying one result must not duplicate an attempt',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      final result = reading(step);
      _value(await repository.recordReading(result));
      _value(await repository.recordReading(result));
      expect(
        _value(await storage.attempts.listForUnit(step.unitId!)),
        hasLength(1),
      );
    },
  );

  test('mode Г: reading on the visible text gives the plan no rating '
      '(13.2, owner decision 01.12.2026)', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    _value(
      await repository.recordReading(
        reading(step, mode: SessionMode.supported, rated: false),
      ),
    );
    final attempt = _value(await storage.attempts.listForUnit(step.unitId!))
        .single;
    expect(attempt.rating, isNull);
  });

  group('Q19 / F33.6: continuing a reading from the same word', () {
    ReadingResult upTo(ReadingResult whole, int read, {int skip = 0}) =>
        ReadingResult(
          stepId: whole.stepId,
          from: whole.words[skip].wordKey,
          to: whole.to,
          mode: whole.mode,
          behavior: whole.behavior,
          startedAt: whole.startedAt,
          duration: whole.duration,
          words: [
            for (final (i, w) in whole.words.indexed)
              if (i >= skip)
                SessionWordResult(
                  wordKey: w.wordKey,
                  outcome: i < read
                      ? SessionWordOutcome.read
                      : SessionWordOutcome.notRead,
                ),
          ],
          hints: const {},
          checks: const [],
          unlocked: const {},
        );

    test('a reading stopped midway keeps the next word; reading on to '
        'the end forgets it', () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      final whole = reading(step);
      // The fixture passage has two words: stop after the first.
      expect(whole.words.length, greaterThanOrEqualTo(2));
      final last = whole.words.length - 1;
      Future<Result<WordKey?>> place() =>
          repository.resumePoint(from: whole.from, to: whole.to);

      expect(_value(await place()), isNull);
      _value(await repository.recordReading(upTo(whole, last)));
      expect(_value(await place()), whole.words[last].wordKey);

      // Continued from there to the end: nothing left to continue.
      clock.advance(const Duration(minutes: 1));
      _value(
        await repository.recordReading(
          upTo(whole, whole.words.length, skip: last),
        ),
      );
      expect(_value(await place()), isNull);
    });

    test(
      'a reading the app was closed in is continued from its place',
      () async {
        _value(await repository.completeOnboarding(draft()));
        final step = _value(await repository.loadToday()).steps
            .firstWhere((s) => s.unitId != null);
        final whole = reading(step);
        _value(await repository.saveReadingCheckpoint(upTo(whole, 1)));

        expect(_value(await repository.recoverInterruptedReading()), isTrue);
        expect(
          _value(await repository.resumePoint(from: whole.from, to: whole.to)),
          whole.words[1].wordKey,
        );
      },
    );
  });

  test(
    'REVIEW R33 a partial hinted passage must not receive a rating',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      final original = reading(step);
      final partial = ReadingResult(
        stepId: step.id,
        from: original.from,
        to: original.to,
        mode: SessionMode.test,
        behavior: original.behavior,
        startedAt: original.startedAt,
        duration: original.duration,
        words: [
          for (final (i, w) in original.words.indexed)
            SessionWordResult(
              wordKey: w.wordKey,
              outcome: i == 0
                  ? SessionWordOutcome.readWithHint
                  : SessionWordOutcome.notRead,
            ),
        ],
        hints: const {HintKind.word: 1},
        checks: const [],
        unlocked: const {},
      );
      _value(await repository.recordReading(partial));
      expect(
        _value(await storage.attempts.listForUnit(step.unitId!)).single.rating,
        isNull,
      );
    },
  );

  test(
    'REVIEW R33 a reading crossing midnight still belongs to its unit',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      final result = reading(step);
      clock.advance(const Duration(days: 1));
      _value(await repository.recordReading(result));
      expect(
        _value(await storage.attempts.listForUnit(step.unitId!)),
        hasLength(1),
      );
    },
  );

  test(
    'REVIEW R39 repeat from progress without Today step updates the unit',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      final original = reading(step);
      final repeat = ReadingResult(
        from: original.from,
        to: original.to,
        mode: original.mode,
        behavior: original.behavior,
        startedAt: original.startedAt,
        duration: original.duration,
        words: original.words,
        hints: const {},
        checks: const [],
        unlocked: const {},
      );
      _value(await repository.recordReading(repeat));
      expect(
        _value(await storage.attempts.listForUnit(step.unitId!)),
        hasLength(1),
      );
    },
  );

  test(
    'REVIEW R33 passage transaction rolls back after a late write failure',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      final before = _value(await storage.units.getState(step.unitId!));
      final failAt =
          nextId + 2; // Session, check event, then attempt identifier.
      brokenId = (n) => n == failAt ? 'broken' : null;
      expect(
        await repository.recordReading(
          reading(step, checks: [confirmed(step.from!)]),
        ),
        isA<Error<RecordedReading>>(),
      );
      expect(_value(await storage.attempts.listForUnit(step.unitId!)), isEmpty);
      final profile = _value(await storage.profiles.list()).single;
      expect(
        _value(await storage.sessions.listForProfile(profile.id)),
        isEmpty,
      );
      expect(_value(await storage.units.getState(step.unitId!)), before);
    },
  );

  test(
    'ПЛ-12: a reading of two and a half passages gives two attempts',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final passages = index.passagesOf(78);
      final first = passages[0];
      final second = passages[1];
      final third = passages[2];
      final half = (third.fromWordIndex + third.toWordIndex) ~/ 2;
      _value(
        await repository.recordReading(
          ReadingResult(
            from: index.keyOf(first.fromWordIndex),
            to: index.keyOf(third.toWordIndex),
            mode: SessionMode.test,
            behavior: SessionBehavior.gentle,
            startedAt: clock.now(),
            duration: const Duration(minutes: 2),
            words: [
              for (var i = first.fromWordIndex; i <= third.toWordIndex; i++)
                SessionWordResult(
                  wordKey: index.keyOf(i),
                  outcome: i <= half
                      ? SessionWordOutcome.read
                      : SessionWordOutcome.notRead,
                ),
            ],
            hints: const {},
            checks: const [],
            unlocked: const {},
          ),
        ),
      );
      final byRange = {
        for (final u in await units())
          if (u.fromWordIndex != null) u.fromWordIndex: u.id,
      };
      // Every passage of the range has a unit (created at the start).
      Future<List<AttemptData>> of(int from) =>
          storage.attempts.listForUnit(byRange[from]!).then(_value);
      expect((await of(first.fromWordIndex)).single.rating, isNotNull);
      expect((await of(second.fromWordIndex)).single.rating, isNotNull);
      // The third, read to its middle: kept as a fact, not rated.
      expect((await of(third.fromWordIndex)).single.rating, isNull);
    },
  );

  test(
    'review F33.4: heard text stored by an older version is removed',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final profile = _value(await storage.profiles.list()).single;
      _value(
        await storage.sessions.put((
          id: '00000000-0000-4000-8000-00000000aaaa',
          profileId: profile.id,
          fromWordIndex: 1,
          toWordIndex: 7,
          mode: StoredReadingMode.test,
          behavior: ReadingBehavior.gentle,
          startedAt: 1,
          endedAt: 2,
          listeningMs: 1,
          signalOkRatio: null,
          summary: null,
        )),
      );
      _value(
        await storage.checkEvents.put((
          id: '00000000-0000-4000-8000-00000000bbbb',
          sessionId: '00000000-0000-4000-8000-00000000aaaa',
          kind: CheckKind.substitution,
          state: CheckState.confirmed,
          wordIndexes: WordIndexes.fromJson(const [1]),
          expectedText: 'expected-test',
          heardText: 'heard-old',
          jumpFromWordIndex: null,
          jumpToWordIndex: null,
          audioStartMs: 0,
          audioEndMs: 1,
          versions: const ReadingVersions(
            modelId: 'm',
            modelVersion: '1',
            rulesVersion: 'r',
            textVersion: 't',
          ),
          createdAt: 1,
          updatedAt: 1,
        )),
      );
      _value(await repository.loadToday());
      final events = _value(
        await storage.checkEvents.listForSession(
          '00000000-0000-4000-8000-00000000aaaa',
        ),
      );
      expect(events.single.heardText, isEmpty);
      expect(events.single.expectedText, 'expected-test');
    },
  );

  test('ЭЧ-07: a reading the app was closed in is written at the next start, '
      'once, without a rating for the unread part', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    final full = reading(step);
    final partial = ReadingResult(
      from: full.from,
      to: full.to,
      mode: full.mode,
      behavior: full.behavior,
      startedAt: full.startedAt,
      duration: full.duration,
      words: [
        for (final (i, w) in full.words.indexed)
          SessionWordResult(
            wordKey: w.wordKey,
            outcome: i == 0
                ? SessionWordOutcome.read
                : SessionWordOutcome.notRead,
          ),
      ],
      hints: const {},
      checks: [confirmed(step.from!)],
      unlocked: const {},
    );
    _value(await repository.saveReadingCheckpoint(partial));
    expect(_value(await repository.recoverInterruptedReading()), isTrue);
    expect(_value(await repository.recoverInterruptedReading()), isFalse);
    final attempt = _value(await storage.attempts.listForUnit(step.unitId!))
        .single;
    expect(attempt.rating, isNull);
    expect(attempt.outcome, AttemptOutcome.withErrors);
  });

  test('a damaged reading checkpoint is dropped', () async {
    _value(await repository.completeOnboarding(draft()));
    _value(
      await storage.settings.put((
        key: 'readingCheckpoint',
        value: JsonValueData.fromJson(const {'from': 'x'}),
      )),
    );
    expect(_value(await repository.recoverInterruptedReading()), isFalse);
    expect(_value(await repository.recoverInterruptedReading()), isFalse);
  });

  for (final withPartial in [false, true]) {
    test(
      'DEC01 R34 dispute rebuild respects unrated partial: $withPartial',
      () async {
        _value(await repository.completeOnboarding(draft()));
        final step = _value(await repository.loadToday()).steps
            .firstWhere((s) => s.unitId != null);
        final before = _value(await storage.units.getState(step.unitId!));
        if (withPartial) {
          final full = reading(step);
          final partial = ReadingResult(
            from: full.from,
            to: full.to,
            mode: full.mode,
            behavior: full.behavior,
            startedAt: full.startedAt,
            duration: full.duration,
            words: [
              for (final (i, w) in full.words.indexed)
                SessionWordResult(
                  wordKey: w.wordKey,
                  outcome: i == 0
                      ? SessionWordOutcome.readWithHint
                      : SessionWordOutcome.notRead,
                ),
            ],
            hints: const {HintKind.word: 1},
            checks: const [],
            unlocked: {},
          );
          _value(await repository.recordReading(partial));
          expect(
            _value(await storage.attempts.listForUnit(step.unitId!))
                .single
                .rating,
            isNull,
          );
        }
        clock.advance(const Duration(days: 1));
        final saved = _value(
          await repository.recordReading(
            reading(step, checks: [confirmed(step.from!)]),
          ),
        );
        _value(
          await repository.disputeCheck(
            saved.eventIds['e1']!,
            unitId: saved.unitId,
          ),
        );
        final after = _value(await storage.units.getState(step.unitId!));
        expect(after?.fsrsCard?.value, before?.fsrsCard?.value);
      },
    );
  }

  test('DEC01 R34 dispute preserves the originally familiar queue', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    final before = _value(await storage.units.getState(step.unitId!));
    final saved = _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    _value(
      await repository.disputeCheck(
        saved.eventIds['e1']!,
        unitId: saved.unitId,
      ),
    );
    final after = _value(await storage.units.getState(step.unitId!));
    expect(after?.queue, before?.queue);
  });

  test('DEC01 R36 disputed sole error leaves no active hard spot', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    final saved = _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    _value(
      await repository.disputeCheck(
        saved.eventIds['e1']!,
        unitId: saved.unitId,
      ),
    );
    final spots = (await units()).where((u) => u.kind == UnitKind.hardSpot);
    for (final spot in spots) {
      final state = _value(await storage.units.getState(spot.id));
      expect(state?.queue, UnitQueue.closed);
    }
  });

  test('DEC02 R36 a trained hard spot reopens its learning stage', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    final spot = (await units()).singleWhere(
      (u) => u.kind == UnitKind.hardSpot,
    );
    final old = _value(await storage.units.getState(spot.id))!;
    // State left by successful spaced hard-spot practice, not a dispute.
    _value(
      await storage.units.putState((
        unitId: old.unitId,
        queue: UnitQueue.closed,
        memoryState: JsonObjectData.fromJson(
          const PlanMemoryState(hardSpotStage: HardSpotStage.closed).toJson(),
        ),
        fsrsCard: old.fsrsCard,
        dueAt: old.dueAt,
        recentSince: old.recentSince,
        lastAttemptAt: old.lastAttemptAt,
        lastMethod: old.lastMethod,
        updatedAt: old.updatedAt,
      )),
    );
    clock.advance(const Duration(days: 1));
    _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    final reopened = _value(await storage.units.getState(spot.id))!;
    expect(reopened.queue, UnitQueue.learning);
    expect(
      PlanMemoryState.fromJson(reopened.memoryState?.value).hardSpotStage,
      isNot(HardSpotStage.closed),
    );
  });

  test('T36.1: the reopened hard spot forgets its clean reading and comes '
      'back in the plan', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    final spot = (await units()).singleWhere(
      (u) => u.kind == UnitKind.hardSpot,
    );
    final old = _value(await storage.units.getState(spot.id))!;
    _value(
      await storage.units.putState((
        unitId: old.unitId,
        queue: UnitQueue.closed,
        memoryState: JsonObjectData.fromJson(
          PlanMemoryState(
            hardSpotStage: HardSpotStage.closed,
            hardSpotCleanAt: clock.now(),
          ).toJson(),
        ),
        fsrsCard: old.fsrsCard,
        dueAt: old.dueAt,
        recentSince: old.recentSince,
        lastAttemptAt: old.lastAttemptAt,
        lastMethod: old.lastMethod,
        updatedAt: old.updatedAt,
      )),
    );
    clock.advance(const Duration(days: 1));
    _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    final reopened = _value(await storage.units.getState(spot.id))!;
    final memory = PlanMemoryState.fromJson(reopened.memoryState?.value);
    expect(memory.hardSpotStage, HardSpotStage.open);
    expect(memory.hardSpotCleanAt, isNull);
    expect(reopened.fsrsCard?.value, old.fsrsCard?.value, reason: 'kept');

    clock.advance(const Duration(days: 1));
    final today = _value(await repository.loadToday());
    expect(today.steps.map((s) => s.unitId), contains(spot.id));
  });

  test('N36.1: the mistake coming again opens the closed hard spot', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    final saved = _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    _value(
      await repository.disputeCheck(
        saved.eventIds['e1']!,
        unitId: saved.unitId,
      ),
    );
    clock.advance(const Duration(days: 1));
    _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    final spots = (await units()).where((u) => u.kind == UnitKind.hardSpot);
    expect(spots, isNotEmpty);
    for (final spot in spots) {
      final state = _value(await storage.units.getState(spot.id));
      expect(state?.queue, isNot(UnitQueue.closed));
    }
  });

  test('DEC01 R38 demo lessons must not feed real skill planning', () async {
    _value(await repository.completeOnboarding(draft()));
    final course = LocalCourseRepository(
      installer: PrototypeAssetInstaller(const _FakePlatform()),
      storage: AppStorageService.fromStorage(storage),
      clock: clock,
      createId: () =>
          '00000000-0000-4000-8000-${(nextId++).toString().padLeft(12, '0')}',
    );
    _value(
      await course.record(
        [
          lessons.SkillsLearned(
            lessonId: 'test-stage1-01',
            skills: const ['test-skill'],
            at: clock.now(),
          ),
        ],
        const lessons.LessonProgress(
          lessonId: 'test-stage1-01',
          state: lessons.LessonState.passed,
          stepIndex: 5,
          quizPercent: 100,
          contentVersion: '1.0.0-test',
        ),
      ),
    );
    expect((await units()).where((u) => u.skillId == 'test-skill'), isEmpty);
  });

  test('REVIEW R34 disputing a mistake must remove its FSRS rating', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    final saved = _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    _value(
      await repository.disputeCheck(
        saved.eventIds['e1']!,
        unitId: saved.unitId,
      ),
    );
    final attempt = _value(await storage.attempts.listForUnit(step.unitId!))
        .single;
    expect(attempt.rating, isNull);
    expect(attempt.outcome, AttemptOutcome.disputed);
  });

  test(
    'REVIEW R33 recognized text must not enter persistent storage',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      final saved = _value(
        await repository.recordReading(
          reading(step, checks: [confirmed(step.from!)]),
        ),
      );
      final events = _value(
        await storage.checkEvents.listForSession(saved.sessionId),
      );
      expect(
        events.single.heardText,
        isEmpty,
        reason: 'Keep recognized text only in the live review, not SQLite/export/backup.',
      );
    },
  );

  test(
    'REVIEW R36 a confirmed error creates a hard spot before exercise',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      _value(
        await repository.recordReading(
          reading(step, checks: [confirmed(step.from!)]),
        ),
      );
      expect(
        (await units()).where((u) => u.kind == UnitKind.hardSpot),
        isNotEmpty,
      );
    },
  );

  test('review F38.2: a skill review rates the skill unit once', () async {
    _value(await repository.completeOnboarding(draft()));
    final profile = _value(await storage.profiles.list()).single;
    const skillId = '00000000-0000-4000-8000-00000000cccc';
    _value(
      await storage.units.putUnit((
        id: skillId,
        profileId: profile.id,
        kind: UnitKind.skill,
        fromWordIndex: null,
        toWordIndex: null,
        skillId: 'letters-1',
        surah: null,
        origin: UnitOrigin.lesson,
        parentUnitId: null,
        createdAt: clock.now().millisecondsSinceEpoch,
      )),
    );
    final started = clock.now();
    for (var i = 0; i < 2; i++) {
      _value(
        await repository.recordSkillReview(
          skillId,
          SelfCheckAnswer.remembered,
          startedAt: started,
        ),
      );
    }
    final attempt = _value(await storage.attempts.listForUnit(skillId)).single;
    expect(attempt.rating, AttemptRating.good);
    expect(attempt.method, CheckMethod.self);
    expect(_value(await storage.units.getState(skillId)), isNotNull);
  });

  test('a clean check of a known passage moves its unit to recent', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);

    _value(await repository.recordReading(reading(step)));

    final attempts = _value(await storage.attempts.listForUnit(step.unitId!));
    // The step was chosen by its unit id.
    expect(attempts.single.outcome, AttemptOutcome.clean);
    expect(attempts.single.method, CheckMethod.voice);
    final state = _value(await storage.units.getState(step.unitId!))!;
    expect(state.queue, UnitQueue.recent);
    expect(state.lastAttemptAt, isNotNull);
    final profile = _value(await storage.profiles.list()).single;
    expect(
      _value(await storage.sessions.listForProfile(profile.id)),
      hasLength(1),
    );
  });

  test(
    'a confirmed mistake is stored, but not what was heard (review F33.4)',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);

      _value(
        await repository.recordReading(
          reading(step, checks: [confirmed(step.from!)]),
        ),
      );

      final attempt = _value(await storage.attempts.listForUnit(step.unitId!))
          .single;
      expect(attempt.outcome, AttemptOutcome.withErrors);
      expect(attempt.errorEventIds.value, hasLength(1));
      final events = _value(
        await storage.checkEvents.listForSession(attempt.sessionId),
      );
      expect(events.single.heardText, isEmpty);
      expect(events.single.wordIndexes.value, [index.indexOf(step.from!)]);
      expect(
        _value(await storage.units.getState(step.unitId!))!.queue,
        UnitQueue.learning,
        reason: 'a failed recovery check goes back to learning',
      );
    },
  );

  test('I disagree: the event is disputed and the unit is due again', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    final recorded = _value(
      await repository.recordReading(
        reading(step, checks: [confirmed(step.from!)]),
      ),
    );
    final stored = recorded.eventIds['e1']!;
    // The reading above had event e1.
    clock.advance(const Duration(hours: 1));

    _value(await repository.disputeCheck(stored, unitId: recorded.unitId));

    final event = _value(await storage.checkEvents.get(stored))!;
    // Just written above.
    expect(event.state, CheckState.disputed);
    expect(event.heardText, isEmpty); // Not kept on disk (review F33.4).
    final state = _value(await storage.units.getState(step.unitId!))!;
    expect(state.dueAt, clock.now().millisecondsSinceEpoch);
  });

  test('review F35.1: the same self-check written twice counts once', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);
    final result = SelfCheckResult(
      from: step.from!,
      to: step.to!,
      answer: SelfCheckAnswer.remembered,
      startedAt: clock.now(),
      duration: const Duration(seconds: 20),
    );
    _value(await repository.recordSelfCheck(result));
    _value(await repository.recordSelfCheck(result));
    expect(
      _value(await storage.attempts.listForUnit(step.unitId!)),
      hasLength(1),
    );
  });

  for (final (answer, rating) in [
    (SelfCheckAnswer.remembered, AttemptRating.good),
    (SelfCheckAnswer.withDifficulty, AttemptRating.hard),
    (SelfCheckAnswer.forgotten, AttemptRating.again),
  ]) {
    test(
      'self-check ${answer.name} is rated ${rating.name} (3.4, СП-02)',
      () async {
        _value(await repository.completeOnboarding(draft()));
        final step = _value(await repository.loadToday()).steps
            .firstWhere((s) => s.unitId != null);

        _value(
          await repository.recordSelfCheck(
            SelfCheckResult(
              stepId: step.id,
              from: step.from!,
              to: step.to!,
              // A step of surah 78 carries its words.
              answer: answer,
              startedAt: clock.now(),
              duration: const Duration(seconds: 20),
            ),
          ),
        );

        final attempt = _value(await storage.attempts.listForUnit(step.unitId!))
            .single;
        expect(attempt.mode, StoredReadingMode.self);
        expect(attempt.method, CheckMethod.self);
        expect(attempt.rating, rating);
        expect(
          _value(await storage.units.getState(step.unitId!))!.lastMethod,
          CheckMethod.self,
        );
      },
    );
  }

  test('reading with support gives no rating', () async {
    _value(await repository.completeOnboarding(draft()));
    final step = _value(await repository.loadToday()).steps
        .firstWhere((s) => s.unitId != null);

    _value(
      await repository.recordReading(
        reading(step, mode: SessionMode.supported),
      ),
    );

    final attempt = _value(await storage.attempts.listForUnit(step.unitId!))
        .single;
    expect(attempt.mode, StoredReadingMode.supported);
    expect(attempt.rating, isNull);
  });

  test('ЗН-01, ЗН-03: steps of a new passage; the second one adds the '
      'junction and both in a row; progress is kept (ЗН-04)', () async {
    _value(
      await repository.completeOnboarding(
        draft(
          path: AppLearningPath.memorize,
          familiar: const {},
          startPoint: AppStartPoint.firstSurah,
        ),
      ),
    );
    final today = _value(await repository.loadToday());
    final step = today.steps.firstWhere((s) => s.unitId != null);
    final plan = _value(await repository.learnPlan(step.id));
    expect(plan.steps.map((s) => s.kind), [
      LearnStepKind.listen,
      LearnStepKind.listen,
      LearnStepKind.listen,
      LearnStepKind.supported,
      LearnStepKind.supported,
      LearnStepKind.recall,
      LearnStepKind.test,
      if (plan.from !=
          index.keyOf(index.passagesOf(1).first.fromWordIndex)) ...[
        LearnStepKind.junction,
        LearnStepKind.combined,
      ],
    ]);

    _value(await repository.saveLearnProgress(plan.unitId, 5));
    expect(_value(await repository.learnPlan(step.id)).startIndex, 5);

    // Review F37.1: the cursor follows its kind of step when the number
    // of repetitions changes.
    _value(
      await repository.saveLearnProgress(
        plan.unitId,
        plan.steps.indexWhere((s) => s.kind == LearnStepKind.recall),
        kind: LearnStepKind.recall,
      ),
    );
    _value(
      await repository.updateStudySettings(
        dailyMinutes: 10,
        strictBehavior: false,
        showFirstWord: true,
        listenRepeats: 1,
        supportedRepeats: 1,
      ),
    );
    final again = _value(await repository.learnPlan(step.id));
    expect(again.steps[again.startIndex].kind, LearnStepKind.recall);
    // Review F37.2: «Сегодня» knows the learning goes on.
    expect(
      _value(await repository.loadToday()).steps
          .firstWhere((s) => s.id == step.id)
          .continuesLearning,
      isTrue,
    );
  });

  test('«Ещё»: listening and reading with the text are two settings that '
      'the steps of a new passage follow', () async {
    _value(
      await repository.completeOnboarding(
        draft(
          path: AppLearningPath.memorize,
          familiar: const {},
          startPoint: AppStartPoint.firstSurah,
        ),
      ),
    );
    final defaults = _value(await repository.loadMoreSettings());
    expect((defaults.listenRepeats, defaults.supportedRepeats), (3, 2));
    _value(
      await repository.updateStudySettings(
        dailyMinutes: 10,
        strictBehavior: false,
        showFirstWord: true,
        listenRepeats: 1,
        supportedRepeats: 4,
      ),
    );
    final stored = _value(await repository.loadMoreSettings());
    expect((stored.listenRepeats, stored.supportedRepeats), (1, 4));
    final today = _value(await repository.loadToday());
    final step = today.steps.firstWhere((s) => s.unitId != null);
    final kinds = _value(await repository.learnPlan(step.id)).steps
        .map((s) => s.kind)
        .toList();
    expect(kinds.where((k) => k == LearnStepKind.listen), hasLength(1));
    expect(kinds.where((k) => k == LearnStepKind.supported), hasLength(4));
  });

  test(
    'ЗН-05: after the last short surah is learned, the next one comes',
    () async {
      _value(
        await repository.completeOnboarding(
          draft(
            path: AppLearningPath.memorize,
            familiar: const {},
            startPoint: AppStartPoint.shortSurahs,
          ),
        ),
      );
      for (final unit in await units()) {
        final state = _value(await storage.units.getState(unit.id))!;
        _value(
          await storage.units.putState((
            unitId: state.unitId,
            queue: UnitQueue.recent,
            memoryState: state.memoryState,
            fsrsCard: state.fsrsCard,
            dueAt: state.dueAt,
            recentSince: state.updatedAt,
            lastAttemptAt: state.updatedAt,
            lastMethod: CheckMethod.voice,
            updatedAt: state.updatedAt,
          )),
        );
      }

      _value(await repository.loadToday());

      expect((await units()).map((u) => u.surah).toSet(), {114, 113});
    },
  );

  test(
    'КП-01: memory states of passages follow the conditions of 11.1',
    () async {
      _value(await repository.completeOnboarding(draft()));
      var progress = _value(await repository.loadProgress());
      expect(progress.single.surah, 78);
      expect(
        progress.single.passages.every(
          (p) => p.status == MemoryStatus.notStarted,
        ),
        isTrue,
      );
      final today = _value(await repository.loadToday());
      final step = today.steps.firstWhere((s) => s.unitId != null);
      MemoryStatus status() => progress.single.passages
          .firstWhere((p) => p.unitId == step.unitId)
          .status;

      _value(
        await repository.recordReading(
          reading(step, mode: SessionMode.supported),
        ),
      );
      progress = _value(await repository.loadProgress());
      expect(status(), MemoryStatus.introduced);

      _value(
        await repository.recordReading(
          reading(step, hints: const {HintKind.word: 1}),
        ),
      );
      progress = _value(await repository.loadProgress());
      expect(status(), MemoryStatus.withHelp);

      // Another reading starts later; the same start would be a replay of
      // the same result (review F33.3).
      clock.advance(const Duration(minutes: 1));
      _value(await repository.recordReading(reading(step)));
      progress = _value(await repository.loadProgress());
      expect(status(), MemoryStatus.independent);
      expect(
        progress.single.passages
            .firstWhere((p) => p.unitId == step.unitId)
            .lastMethod,
        LastCheckMethod.voice,
      );

      clock.advance(const Duration(days: 2));
      // A second clean check two days later, written as stored data: which
      // day the plan offers it again is the planner's business.
      final unitId = step.unitId;
      if (unitId == null) fail('the step has a unit');
      final last = _value(await storage.attempts.listForUnit(unitId)).last;
      _value(
        await storage.attempts.add((
          id: '00000000-0000-4000-8000-777777777777',
          unitId: last.unitId,
          sessionId: last.sessionId,
          mode: last.mode,
          outcome: AttemptOutcome.clean,
          hints: last.hints,
          errorEventIds: last.errorEventIds,
          rating: last.rating,
          method: last.method,
          durationMs: last.durationMs,
          words: last.words,
          modelId: last.modelId,
          modelVersion: last.modelVersion,
          rulesVersion: last.rulesVersion,
          textVersion: last.textVersion,
          createdAt: clock.now().millisecondsSinceEpoch,
        )),
      );
      progress = _value(await repository.loadProgress());
      expect(status(), MemoryStatus.confirmed);

      clock.advance(const Duration(days: 60));
      progress = _value(await repository.loadProgress());
      expect(status(), MemoryStatus.stale);
    },
  );

  test('reminders: at most two, in order, minutes of a day only', () async {
    _value(await repository.completeOnboarding(draft()));
    expect(_value(await repository.saveReminders([1200, 300, 600, -5])), [
      300,
      600,
    ]);
    expect(_value(await repository.loadReminders()), [300, 600]);
  });

  test(
    'Б-02: diagnostics hold counts and states, never texts or the profile',
    () async {
      _value(await repository.completeOnboarding(draft()));
      final step = _value(await repository.loadToday()).steps
          .firstWhere((s) => s.unitId != null);
      _value(
        await repository.recordReading(
          reading(step, checks: [confirmed(step.from!)]),
        ),
      );
      // A step of surah 78 carries its words.

      _value(await repository.reportProblem(withDiagnostics: true));

      final json = File(
        '/tmp/sudur-e01-test/diagnostics/sudur-diagnostics.json',
      ).readAsStringSync();
      final profile = _value(await storage.profiles.list()).single;
      expect(json, isNot(contains('heard-test')));
      expect(json, isNot(contains('expected-test')));
      expect(json, isNot(contains(profile.id)));
      final data = jsonDecode(json) as Map<String, Object?>;
      expect(data['checkEvents'], {'substitution/confirmed': 1});
      expect(data['sessions'], 1);

      _value(await repository.reportProblem(withDiagnostics: false));
      final bare = jsonDecode(
        File('/tmp/sudur-e01-test/diagnostics/sudur-diagnostics.json')
            .readAsStringSync(),
      ) as Map<String, Object?>;
      expect(bare.keys, unorderedEquals(['format', 'kind', 'createdAt', 'os']));
    },
  );

  test('a report from an error screen carries its technical reason, also '
      'when the database cannot be read', () async {
    final broken = StorageAppUserRepository(
      storage: AppStorageService.opening(
        () async => throw ArgumentError(
          "Failed to load dynamic library 'libsqlite3.so': dlopen failed",
        ),
      ),
      files: const AppFileService(_FakePlatform()),
      modelInstaller: PrototypeAssetInstaller(const _FakePlatform()),
      canon: canon,
      planner: AppPlannerService(clock: clock, random: Random(1)),
      clock: clock,
      createId: () => 'id',
      config: const E01Config(),
    );
    _value(
      await broken.reportProblem(
        withDiagnostics: true,
        failure: 'ArgumentError: library not loaded: libsqlite3.so',
      ),
    );
    final data = jsonDecode(
      File('/tmp/sudur-e01-test/diagnostics/sudur-diagnostics.json')
          .readAsStringSync(),
    ) as Map<String, Object?>;
    expect(data['failure'], 'ArgumentError: library not loaded: libsqlite3.so');
    expect(
      data['storageError'],
      'ArgumentError: library not loaded: libsqlite3.so',
    );

    // N29.1: a reason not in that shape never reaches the file.
    _value(
      await broken.reportProblem(
        withDiagnostics: false,
        failure: 'StateError: private-sentinel',
      ),
    );
    final file = File('/tmp/sudur-e01-test/diagnostics/sudur-diagnostics.json')
        .readAsStringSync();
    expect(file, isNot(contains('private-sentinel')));
    expect(jsonDecode(file), containsPair('failure', 'unrecognized'));
  });

  test('review F39.3: reminders the phone refused are reported, then '
      'cleared once it takes them', () async {
    final notifications = _RecordingNotifications()..refuse = true;
    const platform = _FakePlatform();
    final withReminders = StorageAppUserRepository(
      storage: AppStorageService.fromStorage(storage),
      files: const AppFileService(platform),
      modelInstaller: PrototypeAssetInstaller(platform),
      canon: canon,
      planner: AppPlannerService(clock: clock, random: Random(1)),
      clock: clock,
      createId: () =>
          '00000000-0000-4000-8000-${(nextId++).toString().padLeft(12, '0')}',
      config: const E01Config(),
      notifications: notifications,
      reminderText: (language, minutes) =>
          ReminderText(body: '$minutes', channel: 'c'),
    );
    _value(await withReminders.completeOnboarding(draft()));
    _value(await withReminders.saveReminders(const [600]));
    expect(_value(await withReminders.remindersFailing()), isTrue);
    notifications.refuse = false;
    _value(await withReminders.saveReminders(const [600]));
    expect(_value(await withReminders.remindersFailing()), isFalse);
  });

  test('11.8: reminders are scheduled for the next days in the interface '
      'language, and none today once today is done', () async {
    final notifications = _RecordingNotifications();
    const platform = _FakePlatform();
    final withReminders = StorageAppUserRepository(
      storage: AppStorageService.fromStorage(storage),
      files: const AppFileService(platform),
      modelInstaller: PrototypeAssetInstaller(platform),
      canon: canon,
      planner: AppPlannerService(clock: clock, random: Random(1)),
      clock: clock,
      createId: () =>
          '00000000-0000-4000-8000-${(nextId++).toString().padLeft(12, '0')}',
      config: const E01Config(),
      notifications: notifications,
      reminderText: (language, minutes) =>
          ReminderText(body: '${language.name} $minutes', channel: 'c'),
    );
    _value(await withReminders.completeOnboarding(draft()));
    final now = clock.now().toLocal();
    final early = now.hour * 60 + now.minute - 60;
    final late = now.hour * 60 + now.minute + 60;
    _value(await withReminders.saveReminders([late, early]));
    expect(notifications.text?.body, 'en 10');
    expect(notifications.at, hasLength(2 * 14 - 1));
    expect(notifications.at.first.day, now.day);

    final today = _value(await withReminders.loadToday());
    for (final step in today.steps) {
      _value(await withReminders.finishTodayStep(step.id));
    }
    expect(notifications.at, hasLength(2 * 13));
    expect(notifications.at.every((m) => m.day != now.day), isTrue);

    _value(await withReminders.saveReminders(const []));
    expect(notifications.at, isEmpty);
  });

  test('reminder moments: only ahead, none today when done', () {
    final now = DateTime(2026, 11, 19, 12);
    expect(
      reminderMoments([60, 13 * 60], now: now, todayDone: false, days: 2),
      [
        DateTime(2026, 11, 19, 13),
        DateTime(2026, 11, 20, 1),
        DateTime(2026, 11, 20, 13),
      ],
    );
    expect(reminderMoments([13 * 60], now: now, todayDone: true, days: 2), [
      DateTime(2026, 11, 20, 13),
    ]);
  });

  test('planner state survives its JSON', () {
    final at = DateTime.utc(2026, 11, 20, 9);
    const memory = PlanMemoryState(
      hardSpotStage: HardSpotStage.practicing,
      recentReviewIndex: 2,
      consecutiveForgot: 1,
      acceleratedLearning: true,
    );
    final back = PlanMemoryState.fromJson(memory.toJson());
    expect(back.hardSpotStage, HardSpotStage.practicing);
    expect(back.recentReviewIndex, 2);
    expect(back.consecutiveForgot, 1);
    expect(back.acceleratedLearning, isTrue);

    final card = FsrsCardSnapshot(
      cardId: 7,
      stage: FsrsStage.review,
      due: at,
      stability: 3.5,
      difficulty: 6,
      lastReview: at,
    );
    final cardBack = decodeFsrsCard(encodeFsrsCard(card));
    expect(cardBack.cardId, 7);
    expect(cardBack.stage, FsrsStage.review);
    expect(cardBack.stability, 3.5);
    expect(cardBack.due, at);
    expect(cardBack.lastReview, at);
  });
}

T _value<T>(Result<T> result) => switch (result) {
  Ok<T>(:final value) => value,
  Error<T>(:final error) => throw error,
};

final class _FakePlatform implements PrototypePlatformService {
  const new({this.root = '/tmp/sudur-e01-test'});

  final String root;

  @override
  Future<String> applicationDirectory() async => root;

  @override
  Future<String?> pickUserDataArchive() async => null;

  @override
  Future<String?> pickWavFile() async => null;

  @override
  Future<void> shareFile(String path) async {}
}

final class _RecordingNotifications implements NotificationService {
  List<DateTime> at = const [];
  ReminderText? text;

  @override
  Future<Result<bool>> requestPermission() async => const Result.ok(true);

  /// Makes the phone refuse the reminders.
  bool refuse = false;

  @override
  Future<Result<void>> scheduleAt(List<DateTime> at, ReminderText text) async {
    if (refuse) return const Result.error(FormatException('refused'));
    this.at = at;
    this.text = text;
    return const Result.ok(null);
  }
}

/// The local date key the repository uses for a day's plan.
String _localDateOf(DateTime value) {
  final local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}
