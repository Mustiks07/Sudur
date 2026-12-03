import 'dart:convert';
import 'dart:io';

import 'package:content/content.dart' as content;
import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/services/prototype_asset_installer.dart';
import 'package:sudur/data/services/session_identity.dart';

/// Rules version written with every event (docs/tz 12.4 values).
const String readingRulesVersion = 'tz-12.4-v1';

/// The rules identity of a model run with [parameters]: the same string
/// the session writes into its events (`sessionRulesIdentity` of
/// [readingRulesVersion], the exact `thresholds.json`, the normalizer and
/// the recognition and sound values; reviews QA5/N48.2, T46.2). An
/// evaluation is valid only for it.
String rulesIdentityOf(
  String thresholdsJson, {
  required String normalizerJson,
  content.AppConfig parameters = content.AppConfig.defaults,
}) => sessionRulesIdentity(
  rulesVersion: readingRulesVersion,
  thresholdsJson: thresholdsJson,
  runtime: sessionRuntimeOf(
    normalizerJson: normalizerJson,
    parameters: parameters,
  ),
);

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

/// The groups of docs/tz КЧ-08 that mode А needs, each with data: the same
/// table `tools/eval/config/acceptance.json` gives the producer (a test
/// keeps the two equal, review T48.1).
const Map<String, List<String>> kch08RequiredGroups = {
  'nativeLanguage': ['ru', 'kk', 'uz'],
  'gender': ['m', 'f'],
  'device': ['budget-android', 'mid-android', 'iphone'],
  'noise': ['quiet', 'noisy'],
};

/// A measured value of the report: a number over a real, non-empty
/// denominator. A status without one proves nothing (review T48.1).
bool _measured(Object? value) => switch (value) {
  {'value': num _, 'numerator': num _, 'denominator': final num d} => d > 0,
  _ => false,
};

/// A measured value with its bootstrap interval over people (docs/tz 5.3).
bool _withInterval(Object? value) =>
    _measured(value) &&
    switch (value) {
      {'ciLow': num _, 'ciHigh': num _} => true,
      _ => false,
    };

/// Every group of [kch08RequiredGroups] is present, has recordings and a
/// measured precision, and is judged pass. Groups beyond the table do not
/// replace a missing one.
bool _groupsProveA(Map<String, Object?> groups) =>
    kch08RequiredGroups.entries.every(
      (required) => switch (groups[required.key]) {
        final Map<String, Object?> byValue => required.value.every(
          (value) => switch (byValue[value]) {
            {
              'recordings': final int recordings,
              'precisionStatus': 'pass',
              'precision': final Object? precision,
            } =>
              recordings > 0 && _measured(precision),
            _ => false,
          },
        ),
        _ => false,
      },
    );

/// The release mode of a model by its `eval.json` (docs/tz 5.3, 12.3;
/// owner decisions 01.12.2026, reviews N48.2, T48.1).
///
/// It fails closed: anything not proven is mode Г. Only a real evaluation
/// counts — `status: evaluated`, made with exactly [rulesVersion] (the
/// identity of the running rules and thresholds), with every metric of
/// 5.3 and its status. A metric passes only with its measured value over
/// a real denominator. The letter it claims is then capped by what the
/// evidence supports: А needs every metric passed with its interval and
/// every group of [kch08RequiredGroups] measured and passed, Б precision
/// and false alarms, В following.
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
    bool passed(String name) =>
        status(name) == 'pass' && _measured(metrics[name]);
    final supported =
        _requiredMetrics.every(
              (name) => passed(name) && _withInterval(metrics[name]),
            ) &&
            _groupsProveA(groups)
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
  content.AppConfig parameters = content.AppConfig.defaults,
}) async {
  final closed = ReleaseGate(mode: ReleaseMode.d, experimental: experimental);
  if (modelDirectory == null) return closed;
  final String evalJson;
  final String thresholdsJson;
  final String normalizerJson;
  try {
    evalJson = await File('$modelDirectory/eval.json').readAsString();
    thresholdsJson = await File('$modelDirectory/thresholds.json')
        .readAsString();
    normalizerJson = await File('$modelDirectory/normalizer.json')
        .readAsString();
  } on FileSystemException {
    // A missing or unreadable file closes the gate; self-check stays.
    return closed;
  }
  return ReleaseGate(
    mode: releaseModeOf(
      evalJson,
      rulesVersion: rulesIdentityOf(
        thresholdsJson,
        normalizerJson: normalizerJson,
        parameters: parameters,
      ),
    ),
    experimental: experimental,
  );
}

/// The gate of the model [installer] has installed, for sessions run with
/// [parameters].
Future<ReleaseGate> installedReleaseGate(
  PrototypeAssetInstaller installer, {
  required bool experimental,
  content.AppConfig parameters = content.AppConfig.defaults,
}) => installer.installedFiles().then(
  (files) => releaseGateOf(
    files.modelDirectory,
    experimental: experimental,
    parameters: parameters,
  ),
);
