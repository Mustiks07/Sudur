import 'dart:async';

import 'package:contracts/contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:storage/storage.dart';
import 'package:sudur/data/services/prototype_platform_service.dart';

// Keep the constructor spelling consistent with the rest of the application.
// ignore_for_file: unnecessary_type_name_in_constructor

/// Lazily opens the user database after the platform directory is available.
///
/// A failed opening is not kept: the next [storage] tries again, so
/// «Повторить» on an error screen really opens the database again.
final class AppStorageService {
  /// Creates a file-backed production service.
  AppStorageService(PrototypePlatformService platform)
    : _open = (() => _openFile(platform));

  /// Creates a service around an injected database for tests.
  AppStorageService.fromStorage(StorageService storage)
    : _open = (() async => storage);

  /// Creates a service that opens the database with [open]; for tests.
  @visibleForTesting
  AppStorageService.opening(Future<StorageService> Function() open)
    : _open = open;

  final Future<StorageService> Function() _open;
  Future<StorageService>? _storage;

  /// Ready storage facade; drift rows remain inside data repositories.
  Future<StorageService> get storage {
    final opened = _storage;
    if (opened != null) return opened;
    final opening = _open();
    _storage = opening;
    unawaited(
      opening.then<void>(
        (_) {},
        onError: (Object _) {
          if (identical(_storage, opening)) _storage = null;
        },
      ),
    );
    return opening;
  }

  static Future<StorageService> _openFile(
    PrototypePlatformService platform,
  ) async {
    final directory = await platform.applicationDirectory();
    final storage = StorageService.openFile('$directory/sudur-user.sqlite');
    // Drift opens the file on the first query: a missing native library or
    // a broken file shows here, so the opening fails and can be retried.
    switch (await storage.profiles.list()) {
      case Ok():
        return storage;
      case Error(:final error):
        await storage.close();
        throw error;
    }
  }

  /// Closes the database after all pending initialization completes.
  Future<void> dispose() async {
    final opened = _storage;
    if (opened == null) return;
    await (await opened).close();
  }
}
