import 'dart:convert';
import 'dart:io';

import 'package:sudur/data/models/reading_models.dart';
import 'package:sudur/data/services/prototype_asset_installer.dart';

/// Rules version written with every event (docs/tz 12.4 values).
const String readingRulesVersion = 'tz-12.4-v1';

/// The release mode of a model by its `eval.json` (docs/tz 5.3, 12.3;
/// owner decision 01.12.2026, review AUD-01).
///
/// Only a real evaluation counts: `status: evaluated`, made with
/// [rulesVersion], and `releaseMode` as the evaluation report writes it
/// («А»…«Г»). Anything else — a model never evaluated (the prototype
/// writes `notEvaluated`), an evaluation of other rules, a broken file —
/// is mode Г.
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
      }
      when rules == rulesVersion) {
    return switch (letter) {
      'А' => ReleaseMode.a,
      'Б' => ReleaseMode.b,
      'В' => ReleaseMode.c,
      _ => ReleaseMode.d,
    };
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
  if (modelDirectory == null) {
    return ReleaseGate(mode: ReleaseMode.d, experimental: experimental);
  }
  final file = File('$modelDirectory/eval.json');
  final String json;
  try {
    json = await file.readAsString();
  } on FileSystemException {
    return ReleaseGate(mode: ReleaseMode.d, experimental: experimental);
  }
  return ReleaseGate(
    mode: releaseModeOf(json, rulesVersion: readingRulesVersion),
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
