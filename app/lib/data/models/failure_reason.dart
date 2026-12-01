import 'dart:io';

/// Native libraries whose failure to load may be named in a reason: the
/// libraries the app ships, nothing taken from the message itself.
const _knownLibraries = [
  'libsqlite3.so',
  'libsqlite3.dylib',
  'libsherpa-onnx-c-api.so',
  'libonnxruntime.so',
];

/// A short technical reason of [error] for the development build and for
/// «Сообщить о проблеме» (review N29.1): the error type and, only for known
/// failures, a detail from an allowlist — an OS error code, or the name of
/// a native library of the app that could not be loaded. The message of
/// an error is never passed on: it may carry a value, a recognized text or
/// a path, and no personal data leaves the phone with a reason.
String technicalReason(Object error) {
  final type = error.runtimeType.toString();
  final detail = switch (error) {
    FileSystemException(:final osError) =>
      osError == null ? null : 'os error ${osError.errorCode}',
    _ => _libraryNotLoaded('$error'),
  };
  return detail == null ? type : '$type: $detail';
}

/// `library not loaded: <name>` when [message] is a failure to load one of
/// the app's own native libraries; otherwise nothing.
String? _libraryNotLoaded(String message) {
  if (!message.contains('Failed to load dynamic library')) return null;
  for (final library in _knownLibraries) {
    if (message.contains(library)) return 'library not loaded: $library';
  }
  return 'library not loaded';
}

/// Whether [reason] has the shape [technicalReason] gives: a type name,
/// optionally with an allowlisted detail. Anything else passed on as a
/// reason (review N29.1) is not trusted.
bool isTechnicalReason(String reason) => RegExp(
  '^[A-Za-z_][A-Za-z0-9_<>]*'
  r'(: (os error -?\d+|library not loaded(: [A-Za-z0-9._-]+)?))?$',
).hasMatch(reason);
