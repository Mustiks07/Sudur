import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/services/prototype_asset_installer.dart';

/// Rules version written with every event (docs/tz 12.4 values).
const String readingRulesVersion = 'tz-12.4-v1';

/// The rules identity of a model: [readingRulesVersion] with the SHA-256
/// of its exact `thresholds.json`, the same identity the session writes
/// into its events (review QA5/N48.2). An evaluation is valid only for it.
String rulesIdentityOf(String thresholdsJson) =>
    '$readingRulesVersion+thresholds-sha256:'
    '${crypto.sha256.convert(utf8.encode(thresholdsJson))}';

/// Metrics an evaluation must carry (docs/tz 5.3), as `tools/eval` names
/// them in its report.
const List<String> _requiredMetrics = [
  'followRevealedInPlace',
  'followRevealedNotRead',
  'precision',
  'omissionRecall',
  'substitutionRecall',
  'falseAlarmsPer1000',
  'refusalRate',
  'selfCorrectionRecall',
];

/// The release mode of a model by its `eval.json` (docs/tz 5.3, 12.3;
/// owner decisions 01.12.2026, review N48.2).
///
/// It fails closed: anything not proven is mode Г. Only a real evaluation
/// counts — `status: evaluated`, made with exactly [rulesVersion] (the
/// identity of the running rules and thresholds), with every metric of
/// 5.3 and its status, and with groups that are present and judged. The
/// letter it claims is then capped by what its own statuses support: А
/// needs every metric and every group passed, Б precision and false
/// alarms, В following.
ReleaseMode releaseModeOf(String evalJson, {required String rulesVersion}) {
  final Object? json;
  try {
    json = jsonDecode(evalJson);
  } on FormatException {
    return ReleaseMode.d;
  }
  if (json
      case {
        'status': 'evaluated',
        'rulesVersion': final String rules,
        'releaseMode': final String letter,
        'metrics': final Map<String, Object?> metrics,
        'groups': final Map<String, Object?> groups,
      }
      when rules == rulesVersion &&
          groups.isNotEmpty &&
          // A run that is not a replay of the reading session says so and
          // is no ground for А–В (review N47.3).
          json['notReleaseEvidence'] != true) {
    String? status(String name) => switch (metrics[name]) {
      {'status': final String value} => value,
      _ => null,
    };
    if (_requiredMetrics.any((name) => status(name) == null)) {
      return ReleaseMode.d;
    }
    bool passed(String name) => status(name) == 'pass';
    final groupsPassed = groups.values.every(
      (byValue) =>
          byValue is Map<String, Object?> &&
          byValue.isNotEmpty &&
          byValue.values.every(
            (group) =>
                group is Map<String, Object?> &&
                group['precisionStatus'] == 'pass',
          ),
    );
    final supported = _requiredMetrics.every(passed) && groupsPassed
        ? ReleaseMode.a
        : passed('precision') && passed('falseAlarmsPer1000')
        ? ReleaseMode.b
        : passed('followRevealedInPlace') && passed('followRevealedNotRead')
        ? ReleaseMode.c
        : ReleaseMode.d;
    final claimed = switch (letter) {
      'А' => ReleaseMode.a,
      'Б' => ReleaseMode.b,
      'В' => ReleaseMode.c,
      _ => ReleaseMode.d,
    };
    // The lesser of the claim and the evidence (modes are ordered А…Г).
    return claimed.index > supported.index ? claimed : supported;
  }
  return ReleaseMode.d;
}

/// What the installed model allows: its `eval.json` read from [modelDirectory]
/// (mode Г without a model or a readable file); [experimental] in the
/// development build.
Future<ReleaseGate> releaseGateOf(
  String? modelDirectory, {
  required bool experimental,
}) async {
  final closed = ReleaseGate(mode: ReleaseMode.d, experimental: experimental);
  if (modelDirectory == null) return closed;
  final String evalJson;
  final String thresholdsJson;
  try {
    evalJson = await File('$modelDirectory/eval.json').readAsString();
    thresholdsJson = await File('$modelDirectory/thresholds.json')
        .readAsString();
  } on FileSystemException {
    // A missing or unreadable file closes the gate; self-check stays.
    return closed;
  }
  return ReleaseGate(
    mode: releaseModeOf(
      evalJson,
      rulesVersion: rulesIdentityOf(thresholdsJson),
    ),
    experimental: experimental,
  );
}

/// The gate of the model [installer] has installed.
Future<ReleaseGate> installedReleaseGate(
  PrototypeAssetInstaller installer, {
  required bool experimental,
}) => installer.installedFiles().then(
  (files) => releaseGateOf(files.modelDirectory, experimental: experimental),
);
