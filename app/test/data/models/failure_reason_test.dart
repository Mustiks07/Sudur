import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sudur/config/app_config.dart';
import 'package:sudur/data/models/failure_reason.dart';
import 'package:sudur/l10n/app_localizations.dart';
import 'package:sudur/ui/core/widgets/load_state_widgets.dart';

void main() {
  test('a missing native library: type and the library from the allowlist', () {
    final reason = technicalReason(
      ArgumentError(
        "Failed to load dynamic library 'libsqlite3.so': dlopen failed",
      ),
    );
    expect(reason, 'ArgumentError: library not loaded: libsqlite3.so');
  });

  test('no statement values, no paths, no long text', () {
    final sql = technicalReason(
      StateError(
        'SqliteException(19): constraint failed\n'
        '  Causing statement: INSERT INTO e VALUES (?), parameters: heard',
      ),
    );
    expect(sql, isNot(contains('heard')));
    expect(sql, isNot(contains('INSERT')));

    final file = technicalReason(
      const FileSystemException(
        'open',
        '/data/user/0/kz.sudur.sudur/files/Alice/db.sqlite',
        OSError('denied', 13),
      ),
    );
    expect(file, 'FileSystemException: os error 13');

    // The message of an unknown error is never passed on (review N29.1).
    final path = technicalReason(
      StateError('cannot open /storage/emulated/0/Alice/notes/db.sqlite'),
    );
    expect(path, 'StateError');
    expect(technicalReason(StateError('x' * 1000)), 'StateError');
  });

  for (final (config, shown) in [
    (AppConfig.dev, true),
    (AppConfig.beta, false),
  ]) {
    testWidgets('error screen: the reason is shown in ${config.name}: $shown', (
      tester,
    ) async {
      await tester.pumpWidget(
        Provider<AppConfig>.value(
          value: config,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: AppErrorState(
                onRetry: () {},
                failure: ArgumentError('libsqlite3.so not found'),
              ),
            ),
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('error-technical-reason')),
        shown ? findsOneWidget : findsNothing,
      );
    });
  }
}
