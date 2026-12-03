import 'package:content/content.dart' as content;
import 'package:contracts/contracts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudur/config/prototype_real_session.dart';
import 'package:sudur/data/services/app_parameters_service.dart';

final class _Store implements content.ConfigStore {
  new(this.stored);

  final String? stored;

  @override
  Future<Result<String?>> read() async => Result.ok(stored);

  @override
  Future<Result<void>> write(String source) async => const Result.ok(null);
}

// Review T46.1: a new session reads the 12.4 parameters from one service.
void main() {
  test('T46.1: without keys the built-in 12.4 values are used', () async {
    final parameters = await const BuiltInParametersService().current();
    expect(
      parameters.audio.segmentEndPauseMs,
      content.AppConfig.defaults.audio.segmentEndPauseMs,
    );
  });

  test('T46.1: a signed config that is missing or refused falls back to the '
      'built-in values, never to a half-read file', () async {
    for (final stored in [null, 'not json']) {
      final loader = content.ConfigLoader(
        // Keys that sign nothing: only the fallback is exercised here.
        keys: content.TrustedKeys(
          main: content.TrustedKey(id: 'main', publicKey: List.filled(32, 1)),
          backup: content.TrustedKey(
            id: 'backup',
            publicKey: List.filled(32, 2),
          ),
        ),
        store: _Store(stored),
      );
      final parameters = await SignedParametersService(loader).current();
      expect(
        parameters.recognition.partialIntervalMs,
        content.AppConfig.defaults.recognition.partialIntervalMs,
      );
    }
  });

  test('T46.2: capture values that ran are part of the rules identity', () {
    String identity(Map<String, Object?> audio) => sessionRulesIdentity(
      rulesVersion: 'r',
      thresholdsJson: '{}',
      runtime: {'normalizer': 'n', 'audio': audio},
    );
    expect(
      identity({'segmentEndPauseMs': 700}),
      identity({'segmentEndPauseMs': 700}),
    );
    expect(
      identity({'segmentEndPauseMs': 700}),
      isNot(identity({'segmentEndPauseMs': 500})),
    );
  });
}
