import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudur/data/services/device_service.dart';
import 'package:sudur/data/services/prototype_session.dart';

final class _FakePlayer implements MemoryBytesPlayer {
  final List<Uint8List> played = [];
  int stops = 0;
  bool disposed = false;

  @override
  Future<void> play(Uint8List wav) async => played.add(wav);

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> dispose() async => disposed = true;
}

// Review N34.4: closing «Разбор» drops the player and its copy of the
// audio, not only the sound.
void main() {
  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('N34.4: release drops the player; stop only stops it', () async {
    final players = <_FakePlayer>[];
    final device = PluginDeviceService(
      createPlayer: () => (players..add(_FakePlayer())).last,
    );
    final audio = ReviewAudio(
      samples: Float32List.fromList([0, 0.5]),
      sampleRate: 16000,
    );

    await device.play(audio);
    await device.stopPlaying();
    expect(players.single.stops, 1);
    expect(players.single.disposed, isFalse);

    await device.releasePlayback();
    expect(players.single.disposed, isTrue);

    // The next «Послушать себя» gets a new player.
    await device.play(audio);
    expect(players, hasLength(2));
  });
}
