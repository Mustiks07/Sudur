import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudur/data/services/device_service.dart';
import 'package:sudur/data/services/prototype_session.dart';

// Review F34.1 (Q18): on iOS «Послушать себя» plays from an in-memory
// buffer through the app's own channel — no audioplayers, no file.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(
      PluginDeviceService.memoryPlayerChannel,
      null,
    );
  });

  test('Q18 / F34.1: iOS plays the samples from memory', () async {
    messenger.setMockMethodCallHandler(
      PluginDeviceService.memoryPlayerChannel,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    // Turned on explicitly, as after the iPhone check (T51.1).
    final device = PluginDeviceService(iosMemoryPlayer: true);
    expect(device.playsFromMemory, isTrue);
    final samples = Float32List.fromList([0, 0.5, -0.5]);

    await device.play(ReviewAudio(samples: samples, sampleRate: 16000));
    await device.stopPlaying();

    expect(calls.map((c) => c.method), ['play', 'stop']);
    final arguments = calls.first.arguments as Map<Object?, Object?>;
    expect(arguments['samples'], samples);
    expect(arguments['sampleRate'], 16000);
  });

  test(
    'Q18 / F34.1: a failing iOS player turns «Послушать себя» off',
    () async {
      messenger.setMockMethodCallHandler(
        PluginDeviceService.memoryPlayerChannel,
        (call) async => throw PlatformException(code: 'playFailed'),
      );
      final device = PluginDeviceService(iosMemoryPlayer: true);

      await device.play(
        ReviewAudio(samples: Float32List(10), sampleRate: 16000),
      );

      expect(device.playsFromMemory, isFalse);
    },
  );

  test('T51.1: until checked on an iPhone the iOS player is off and '
      'nothing reaches the native channel', () async {
    messenger.setMockMethodCallHandler(
      PluginDeviceService.memoryPlayerChannel,
      (call) async {
        calls.add(call);
        return null;
      },
    );
    final device = PluginDeviceService();
    expect(device.playsFromMemory, isFalse);

    await device.play(ReviewAudio(samples: Float32List(10), sampleRate: 16000));

    expect(calls.where((c) => c.method == 'play'), isEmpty);
  });

  test('other desktop platforms never play (the player would use a file)', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(PluginDeviceService().playsFromMemory, isFalse);
  });
}
