import 'package:flutter_test/flutter_test.dart';
import 'package:storage/storage.dart';
import 'package:sudur/data/services/app_storage_service.dart';

void main() {
  test('a failed opening is tried again; a good one is kept', () async {
    var calls = 0;
    final service = AppStorageService.opening(() async {
      calls++;
      if (calls == 1) throw StateError('cannot open the database');
      return StorageService.memory();
    });
    await expectLater(service.storage, throwsStateError);
    final storage = await service.storage;
    expect(await service.storage, same(storage));
    expect(calls, 2);
    await service.dispose();
  });
}
