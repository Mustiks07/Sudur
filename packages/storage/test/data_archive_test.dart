import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';

import 'helpers.dart';

const _tableNames = <String>[
  'profile',
  'unit',
  'unit_state',
  'attempt',
  'check_event',
  'session',
  'daily_plan',
  'lesson_progress',
  'setting',
  'download',
  'search_key_cache',
  'ngram_cache',
  'saved_recording',
  'upload_queue',
  'entitlement_cache',
  'free_usage',
  'outbox',
];

void main() {
  late StorageService storage;

  setUp(() {
    storage = StorageService.memory();
  });

  tearDown(() => storage.close());

  test('REVIEW R28 corrupted v1 relationships must be rejected atomically',
      () async {
    await _seedEveryRepository(storage);
    final before = unwrap(await storage.units.listForProfile(profileId));
    final corrupt = _rewrite(unwrap(await storage.exportData()), {
      'manifest.json': <String, Object?>{
        'format': 'sudur-user-data',
        'schemaVersion': 1,
      },
      'unit.json': (Object? rows) => <Object?>[
            for (final row in rows! as List<Object?>)
              <String, Object?>{
                ...row! as Map<String, Object?>,
                'profile_id': '11111111-1111-4111-8111-111111111111',
              },
          ],
    });
    final result = await storage.importData(corrupt);
    expect(result, isA<Error<void>>());
    expect(unwrap(await storage.units.listForProfile(profileId)), before);
  });

  for (final (name, change) in <(String, Object? Function(Object?))>[
    (
      'a session of no profile',
      (rows) => [
            for (final row in rows! as List<Object?>)
              {...row! as Map<String, Object?>, 'profile_id': _strangerId},
          ],
    ),
    (
      'a unit under a parent that is not there',
      (rows) => [
            for (final row in rows! as List<Object?>)
              {...row! as Map<String, Object?>, 'parent_unit_id': _strangerId},
          ],
    ),
    (
      'a unit that is its own parent (N28.1)',
      (rows) => [
            for (final row in rows! as List<Object?>)
              {
                ...row! as Map<String, Object?>,
                'parent_unit_id': (row as Map<String, Object?>)['id'],
              },
          ],
    ),
    (
      'a word range out of order',
      (rows) => [
            for (final row in rows! as List<Object?>)
              {
                ...row! as Map<String, Object?>,
                'from_word_index': 9,
                'to_word_index': 3,
              },
          ],
    ),
  ]) {
    test('an archive with $name is refused and nothing is replaced', () async {
      await _seedEveryRepository(storage);
      final before = unwrap(await storage.units.listForProfile(profileId));
      final table = name.startsWith('a session') ? 'session.json' : 'unit.json';
      final corrupt =
          _rewrite(unwrap(await storage.exportData()), {table: change});
      expect(await storage.importData(corrupt), isA<Error<void>>());
      expect(unwrap(await storage.units.listForProfile(profileId)), before);
    });
  }

  test('DEC01 R28 archive cannot contain orphan error event ids', () async {
    await _seedEveryRepository(storage);
    final corrupt = _rewrite(unwrap(await storage.exportData()), {
      'attempt.json': (Object? rows) => <Object?>[
            for (final row in rows! as List<Object?>)
              <String, Object?>{
                ...row! as Map<String, Object?>,
                'error_event_ids': ['11111111-1111-4111-8111-111111111111'],
              },
          ],
    });
    expect(await storage.importData(corrupt), isA<Error<void>>());
  });

  test('export, erase and import restores user data from every table file',
      () async {
    await _seedEveryRepository(storage);
    final exported = unwrap(await storage.exportData());
    final archive = ZipDecoder().decodeBytes(exported, verify: true);
    expect(
      archive.map((entry) => entry.name).toSet(),
      <String>{
        'manifest.json',
        for (final table in _tableNames) '$table.json',
      },
    );

    final fileSystem = _FakeRecordingFileSystem();
    unwrap(await storage.eraseAll(fileSystem));
    expect(fileSystem.deleted, <String>['/private/saved.opus']);
    await _expectEveryRepositoryEmpty(storage);

    unwrap(await storage.importData(exported));

    await _expectEveryRepositoryHasOne(storage);
    expect(
      unwrap(await storage.settings.get('language'))?.value.value,
      'ru',
    );
    expect(
      unwrap(await storage.recordings.list()).single.path,
      '/private/saved.opus',
    );
  });

  test('unsupported archive version changes no data', () async {
    unwrap(await storage.profiles.put(profile()));
    final bytes = unwrap(await storage.exportData());
    final archive = ZipDecoder().decodeBytes(bytes)
      ..addFile(
        ArchiveFile.string(
          'manifest.json',
          jsonEncode(<String, Object?>{
            'format': 'sudur-user-data',
            'schemaVersion': 3,
          }),
        ),
      );

    final result = await storage.importData(ZipEncoder().encodeBytes(archive));

    expect(result, isA<Error<void>>());
    expect(unwrap(await storage.profiles.list()), hasLength(1));
  });

  test(
      'N33.5: heard text of an older archive never reaches the database '
      'file or its journal', () async {
    await _seedEveryRepository(storage);
    const marker = 'N33-5-PRIVATE-MARKER';
    final exported =
        ZipDecoder().decodeBytes(unwrap(await storage.exportData()));
    final rewritten = Archive();
    for (final file in exported) {
      var bytes = file.readBytes()!;
      if (file.name == 'check_event.json') {
        final rows = jsonDecode(utf8.decode(bytes)) as List<Object?>;
        expect(rows, isNotEmpty);
        bytes = utf8.encode(
          jsonEncode([
            for (final row in rows)
              {...row! as Map<String, Object?>, 'heard_text': marker},
          ]),
        );
      }
      rewritten.addFile(ArchiveFile(file.name, bytes.length, bytes));
    }
    final archive = Uint8List.fromList(ZipEncoder().encode(rewritten));

    final directory = Directory.systemTemp.createTempSync('sudur-n33-5');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = '${directory.path}/user.sqlite';
    final file = StorageService.openFile(path);
    expect(await file.importData(archive), isA<Ok<void>>());
    await file.close();

    for (final name in directory.listSync().whereType<File>()) {
      expect(
        latin1.decode(name.readAsBytesSync()),
        isNot(contains(marker)),
        reason: name.path,
      );
    }
  });

  test('a schema 1 archive restores every table, pending becomes queued',
      () async {
    await _seedEveryRepository(storage);
    final v1 = _rewrite(unwrap(await storage.exportData()), {
      'manifest.json': <String, Object?>{
        'format': 'sudur-user-data',
        'schemaVersion': 1,
      },
      'download.json': (Object? rows) => <Object?>[
            for (final row in rows! as List<Object?>)
              // The export above wrote a list of row objects.
              <String, Object?>{
                ...row! as Map<String, Object?>,
                'state': 'pending',
              },
          ],
    });
    unwrap(await storage.eraseAll(_FakeRecordingFileSystem()));

    unwrap(await storage.importData(v1));

    await _expectEveryRepositoryHasOne(storage);
    expect(
      unwrap(await storage.downloads.list()).single.state,
      DownloadState.queued,
    );
  });

  test('a broken schema 1 archive changes no data', () async {
    await _seedEveryRepository(storage);
    final v1 = _rewrite(unwrap(await storage.exportData()), {
      'manifest.json': <String, Object?>{
        'format': 'sudur-user-data',
        'schemaVersion': 1,
      },
      // The last table is broken: nothing before it may be written either.
      'outbox.json': <Object?>[
        <String, Object?>{'id': 'not-a-uuid', 'event': 1, 'created_at': 0},
      ],
    });
    unwrap(await storage.eraseAll(_FakeRecordingFileSystem()));
    unwrap(await storage.profiles.put(profile()));

    final result = await storage.importData(v1);

    expect(result, isA<Error<void>>());
    expect(unwrap(await storage.profiles.list()), hasLength(1));
    expect(unwrap(await storage.downloads.list()), isEmpty);
    expect(unwrap(await storage.outbox.list()), isEmpty);
  });

  for (final version in <Object?>[0, 3, '2', null]) {
    test('archive schema $version is refused and changes no data', () async {
      unwrap(await storage.profiles.put(profile()));
      final bytes = _rewrite(unwrap(await storage.exportData()), {
        'manifest.json': <String, Object?>{
          'format': 'sudur-user-data',
          'schemaVersion': version,
        },
      });

      final result = await storage.importData(bytes);

      expect(result, isA<Error<void>>());
      expect(unwrap(await storage.profiles.list()), hasLength(1));
    });
  }

  test('zip-slip archive entry is rejected', () async {
    final archive = Archive()
      ..addFile(ArchiveFile.string('../manifest.json', '{}'));

    final result = await storage.importData(ZipEncoder().encodeBytes(archive));

    expect(result, isA<Error<void>>());
    await _expectEveryRepositoryEmpty(storage);
  });

  test('invalid JSON field leaves existing database untouched', () async {
    unwrap(await storage.profiles.put(profile()));
    final archive = ZipDecoder().decodeBytes(unwrap(await storage.exportData()))
      ..addFile(
        ArchiveFile.string(
          'profile.json',
          jsonEncode(<Object?>[
            <String, Object?>{
              'id': profileId,
              'created_at': 'not-an-int',
              'ui_language': 'ru',
              'path': 'read',
              'daily_minutes': 10,
              'behavior': 'gentle',
              'show_first_word': true,
            },
          ]),
        ),
      );

    final result = await storage.importData(ZipEncoder().encodeBytes(archive));

    expect(result, isA<Error<void>>());
    expect(unwrap(await storage.profiles.list()), hasLength(1));
  });

  test('malformed zip is returned as Result.error', () async {
    final result = await storage.importData(
      Uint8List.fromList(<int>[1, 2, 3]),
    );

    expect(result, isA<Error<void>>());
  });
}

/// Rebuilds [archive] with some entries replaced: a JSON value, or a
/// function of the old decoded value.
Uint8List _rewrite(Uint8List archive, Map<String, Object?> replacements) {
  final result = Archive();
  for (final entry in ZipDecoder().decodeBytes(archive)) {
    if (!replacements.containsKey(entry.name)) {
      result.addFile(entry);
      continue;
    }
    final replacement = replacements[entry.name];
    final value = replacement is Object? Function(Object?)
        ? replacement(jsonDecode(utf8.decode(entry.readBytes()!)))
        // Every entry of an export has content.
        : replacement;
    result.addFile(ArchiveFile.string(entry.name, jsonEncode(value)));
  }
  return ZipEncoder().encodeBytes(result);
}

final class _FakeRecordingFileSystem implements RecordingFileSystem {
  final deleted = <String>[];

  @override
  Future<void> deleteRecording(String path) async {
    deleted.add(path);
  }
}

Future<void> _seedEveryRepository(StorageService storage) async {
  unwrap(await storage.profiles.put(profile()));
  unwrap(await storage.units.putUnit(unit()));
  unwrap(await storage.units.putState(unitState()));
  unwrap(await storage.sessions.put(session()));
  unwrap(await storage.attempts.add(attempt()));
  unwrap(await storage.checkEvents.put(checkEvent()));
  unwrap(
    await storage.dailyPlans.put(
      (
        date: '2026-11-17',
        items: DailyPlanItems.fromJson(const <Object?>[]),
        createdAt: 1000,
      ),
    ),
  );
  unwrap(
    await storage.lessons.put(
      const (
        lessonId: 'lesson-1',
        state: LessonState.passed,
        stepIndex: 3,
        quizPercent: 100,
        contentVersion: '1',
        updatedAt: 2000,
      ),
    ),
  );
  unwrap(
    await storage.settings.put(
      (
        key: 'language',
        value: JsonValueData.fromJson('ru'),
      ),
    ),
  );
  unwrap(
    await storage.downloads.put(
      const (
        packageId: 'model-1',
        kind: DownloadKind.model,
        activeVersion: '1',
        pendingVersion: null,
        state: DownloadState.installed,
        bytesTotal: 100,
        bytesDone: 100,
        updatedAt: 2000,
      ),
    ),
  );
  unwrap(
    await storage.searchKeys.replace('normalizer-1', const <SearchKeyCacheData>[
      (normalizerId: 'normalizer-1', wordIndex: 10, key: 'key'),
    ]),
  );
  unwrap(
    await storage.ngrams.replace('normalizer-1', <NgramCacheData>[
      (
        normalizerId: 'normalizer-1',
        ngram: 'key',
        wordIndexes: WordIndexes.fromJson(const <Object?>[10]),
      ),
    ]),
  );
  unwrap(
    await storage.recordings.put(
      const (
        id: recordingId,
        sessionId: sessionId,
        path: '/private/saved.opus',
        durationMs: 100,
        createdAt: 2000,
      ),
    ),
  );
  unwrap(
    await storage.uploads.put(
      (
        id: uploadId,
        sessionId: sessionId,
        filePath: '/private/upload.opus',
        meta: uploadMetadata(),
        priority: 1,
        bytes: 100,
        state: UploadState.queued,
        tries: 0,
        createdAt: 2000,
      ),
    ),
  );
  unwrap(
    await storage.entitlements.put(
      const (
        id: 'premium',
        state: EntitlementState.active,
        expiresAt: 3000,
        lastVerifiedAt: 2000,
      ),
    ),
  );
  unwrap(
    await storage.freeUsage.put(
      const (
        date: '2026-11-17',
        listeningMs: 900,
      ),
    ),
  );
  unwrap(
    await storage.outbox.add(
      (
        id: outboxId,
        event: JsonObjectData.fromJson(
          const <String, Object?>{'kind': 'attempt'},
        ),
        createdAt: 2000,
      ),
    ),
  );
}

Future<void> _expectEveryRepositoryEmpty(StorageService storage) async {
  expect(unwrap(await storage.profiles.list()), isEmpty);
  expect(unwrap(await storage.units.listForProfile(profileId)), isEmpty);
  expect(unwrap(await storage.units.getState(unitId)), isNull);
  expect(unwrap(await storage.attempts.listForUnit(unitId)), isEmpty);
  expect(unwrap(await storage.checkEvents.listForSession(sessionId)), isEmpty);
  expect(unwrap(await storage.sessions.listForProfile(profileId)), isEmpty);
  expect(unwrap(await storage.dailyPlans.get('2026-11-17')), isNull);
  expect(unwrap(await storage.lessons.list()), isEmpty);
  expect(unwrap(await storage.settings.list()), isEmpty);
  expect(unwrap(await storage.downloads.list()), isEmpty);
  expect(unwrap(await storage.searchKeys.list('normalizer-1')), isEmpty);
  expect(unwrap(await storage.ngrams.list('normalizer-1')), isEmpty);
  expect(unwrap(await storage.recordings.list()), isEmpty);
  expect(unwrap(await storage.uploads.list()), isEmpty);
  expect(unwrap(await storage.entitlements.getPremium()), isNull);
  expect(unwrap(await storage.freeUsage.get('2026-11-17')), isNull);
  expect(unwrap(await storage.outbox.list()), isEmpty);
}

Future<void> _expectEveryRepositoryHasOne(StorageService storage) async {
  expect(unwrap(await storage.profiles.list()), hasLength(1));
  expect(unwrap(await storage.units.listForProfile(profileId)), hasLength(1));
  expect(unwrap(await storage.units.getState(unitId)), isNotNull);
  expect(unwrap(await storage.attempts.listForUnit(unitId)), hasLength(1));
  expect(
    unwrap(await storage.checkEvents.listForSession(sessionId)),
    hasLength(1),
  );
  expect(
    unwrap(await storage.sessions.listForProfile(profileId)),
    hasLength(1),
  );
  expect(unwrap(await storage.dailyPlans.get('2026-11-17')), isNotNull);
  expect(unwrap(await storage.lessons.list()), hasLength(1));
  expect(unwrap(await storage.settings.list()), hasLength(1));
  expect(unwrap(await storage.downloads.list()), hasLength(1));
  expect(unwrap(await storage.searchKeys.list('normalizer-1')), hasLength(1));
  expect(unwrap(await storage.ngrams.list('normalizer-1')), hasLength(1));
  expect(unwrap(await storage.recordings.list()), hasLength(1));
  expect(unwrap(await storage.uploads.list()), hasLength(1));
  expect(unwrap(await storage.entitlements.getPremium()), isNotNull);
  expect(unwrap(await storage.freeUsage.get('2026-11-17')), isNotNull);
  expect(unwrap(await storage.outbox.list()), hasLength(1));
}

const _strangerId = '22222222-2222-4222-8222-222222222222';
