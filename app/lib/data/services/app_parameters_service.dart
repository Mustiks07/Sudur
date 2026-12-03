import 'package:content/content.dart' as content;

/// The app's parameters of 12.4 for a new session (review T46.1): read once
/// when a passage is prepared, then kept unchanged for the whole session.
abstract interface class AppParametersService {
  /// The parameters to use now.
  Future<content.AppConfig> current();
}

/// The built-in values of 12.4: what the app uses until it has the keys to
/// check a signed `config` package (owner's public keys, not in the app
/// yet).
final class BuiltInParametersService implements AppParametersService {
  /// Creates the service.
  const new();

  @override
  Future<content.AppConfig> current() async => content.AppConfig.defaults;
}

/// The signed `config`: the stored copy checked again, or the built-in
/// values when there is none or it is refused (`ConfigLoader.current`).
final class SignedParametersService implements AppParametersService {
  /// Creates the service over a config loader.
  const new(this._loader);

  final content.ConfigLoader _loader;

  @override
  Future<content.AppConfig> current() async => (await _loader.current()).config;
}
