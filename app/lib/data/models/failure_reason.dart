import 'dart:io';

/// Longest technical reason shown or sent; enough for a library error.
const _maxReasonLength = 240;

/// A short technical reason of [error] for the development build and for
/// «Сообщить о проблеме»: the error type and, where it is safe, the first
/// line of its message. Never a statement with its values, a recognized
/// text or a file path, so no personal data leaves the phone with it.
String technicalReason(Object error) {
  final type = error.runtimeType.toString();
  final detail = switch (error) {
    // A file error: only the OS code, the path may name the user.
    FileSystemException(:final osError) =>
      osError == null ? '' : 'os error ${osError.errorCode}',
    _ => _firstLine(error.toString()),
  };
  final reason = detail.isEmpty || detail == type ? type : '$type: $detail';
  return reason.length <= _maxReasonLength
      ? reason
      : reason.substring(0, _maxReasonLength);
}

/// The first line of [text] without a database statement or its values.
String _firstLine(String text) {
  var line = text.split('\n').first.trim();
  for (final marker in const ['Causing statement', 'parameters:', 'args:']) {
    final at = line.indexOf(marker);
    if (at >= 0) line = line.substring(0, at).trim();
  }
  // A path of the phone may contain a name; keep only its last part.
  return line.replaceAllMapped(
    RegExp(r'(/[^\s/:]+)+/([^\s/:]+)'),
    (match) => '…/${match.group(2)}',
  );
}
