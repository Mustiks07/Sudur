import 'package:app_settings/app_settings.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sudur/data/services/prototype_session.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// The phone itself: keeping the screen on and opening the app's settings.
abstract interface class DeviceService {
  /// Keeps the screen on while [on] (ЭЧ-09: it does not go dark while
  /// reading).
  Future<void> keepScreenOn({required bool on});

  /// Opens the system settings of the app («Открыть настройки», 13.3).
  Future<void> openAppSettings();

  /// Whether [play] really plays from memory on this phone. Where the
  /// player would write the audio to a file first, «Послушать себя» is off
  /// (review F34.1, ЗВ-02/07).
  bool get playsFromMemory;

  /// Plays [audio] from memory, never from a file («Послушать себя»).
  Future<void> play(ReviewAudio audio);

  /// Stops what [play] started.
  Future<void> stopPlaying();

  /// Stops and drops the player with its copy of the audio («Разбор»
  /// closed, review N34.4); the next [play] starts a new one.
  Future<void> releasePlayback();

  /// Opens the share sheet with [text] («Поделиться итогом», РБ-06).
  Future<void> shareText(String text);
}

/// What «Послушать себя» needs from a player of WAV bytes in memory.
abstract interface class MemoryBytesPlayer {
  /// Plays [wav] from memory.
  Future<void> play(Uint8List wav);

  /// Stops playing; the source may stay loaded.
  Future<void> stop();

  /// Drops the loaded source and the player itself.
  Future<void> dispose();
}

/// audioplayers 6.8.1: `stop` keeps the `BytesSource` (the WAV copy) in
/// Dart, `release` and `dispose` drop it.
final class _AudioPlayersBytesPlayer implements MemoryBytesPlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<void> play(Uint8List wav) async {
    await _player.stop();
    await _player.play(BytesSource(wav, mimeType: 'audio/wav'));
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() async {
    await _player.release();
    await _player.dispose();
  }
}

/// `wakelock_plus` and `app_settings`.
final class PluginDeviceService implements DeviceService {
  /// Creates the service; [createPlayer] is the test seam of the player.
  ///
  /// `iosMemoryPlayer` turns on the iOS player of `AppDelegate.swift`. It
  /// stays off until a native build and a check on a real iPhone (review
  /// T51.1): until then iOS does not offer «Послушать себя» and the screen
  /// says why. It never falls back to audioplayers on iOS, which writes the
  /// bytes to a file.
  new({
    MemoryBytesPlayer Function()? createPlayer,
    this._iosMemoryPlayer = false,
  }) : _createPlayer = createPlayer ?? _AudioPlayersBytesPlayer.new;

  final MemoryBytesPlayer Function() _createPlayer;
  final bool _iosMemoryPlayer;

  @override
  Future<void> keepScreenOn({required bool on}) =>
      on ? WakelockPlus.enable() : WakelockPlus.disable();

  @override
  Future<void> openAppSettings() => AppSettings.openAppSettings();

  /// The iOS player of `AppDelegate.swift` (review F34.1).
  static const MethodChannel memoryPlayerChannel = MethodChannel(
    'kz.sudur/memory_player',
  );

  bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  // audioplayers 6.8.1 plays bytes from memory on Android only; on iOS,
  // macOS and Linux it writes them to a temporary file first. iOS plays
  // through its own channel from an in-memory buffer instead.
  @override
  bool get playsFromMemory =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          (_ios && _iosMemoryPlayer && !_memoryPlayerFailed));

  // The iOS player failed once (no channel on this build, or the audio
  // engine refused): «Послушать себя» turns off instead of failing again.
  var _memoryPlayerFailed = false;

  Future<void> _callMemoryPlayer(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      await memoryPlayerChannel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      _memoryPlayerFailed = true;
    } on MissingPluginException {
      _memoryPlayerFailed = true;
    }
  }

  // Created on first «Послушать себя», not at start-up, and dropped when
  // «Разбор» closes.
  MemoryBytesPlayer? _player;

  @override
  Future<void> play(ReviewAudio audio) async {
    if (!playsFromMemory) return;
    if (_ios) {
      await _callMemoryPlayer('play', {
        'samples': audio.samples,
        'sampleRate': audio.sampleRate,
      });
      return;
    }
    await (_player ??= _createPlayer()).play(wavBytes(audio));
  }

  @override
  Future<void> stopPlaying() async {
    if (_ios) {
      await _callMemoryPlayer('stop');
      return;
    }
    await _player?.stop();
  }

  @override
  Future<void> releasePlayback() async {
    // iOS keeps no copy in Dart; the native buffer goes with the stop.
    if (_ios) {
      await _callMemoryPlayer('stop');
      return;
    }
    final player = _player;
    _player = null;
    await player?.dispose();
  }

  @override
  Future<void> shareText(String text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  }
}

const int _bytesPerSample = 2;
const int _pcmMax = 32767;
const int _wavHeaderBytes = 44;

/// [audio] as a mono 16-bit PCM WAV file in memory.
Uint8List wavBytes(ReviewAudio audio) {
  final samples = audio.samples;
  final dataBytes = samples.length * _bytesPerSample;
  final out = ByteData(_wavHeaderBytes + dataBytes);
  void text(int at, String value) {
    for (var i = 0; i < value.length; i++) {
      out.setUint8(at + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  out.setUint32(4, _wavHeaderBytes - 8 + dataBytes, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  out
    ..setUint32(16, 16, Endian.little) // PCM format chunk size.
    ..setUint16(20, 1, Endian.little) // PCM.
    ..setUint16(22, 1, Endian.little) // Mono.
    ..setUint32(24, audio.sampleRate, Endian.little)
    ..setUint32(28, audio.sampleRate * _bytesPerSample, Endian.little)
    ..setUint16(32, _bytesPerSample, Endian.little)
    ..setUint16(34, 8 * _bytesPerSample, Endian.little);
  text(36, 'data');
  out.setUint32(40, dataBytes, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final clamped = samples[i].clamp(-1.0, 1.0);
    out.setInt16(
      _wavHeaderBytes + i * _bytesPerSample,
      (clamped * _pcmMax).round(),
      Endian.little,
    );
  }
  return out.buffer.asUint8List();
}
