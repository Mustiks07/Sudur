#!/usr/bin/env bash
# Run before applying regressions.patch. Flutter/Dart must match .fvmrc.
set -uo pipefail
repo="${1:?Usage: run-baseline.sh /path/to/repository /path/to/logs}"
logs="${2:?Provide an output directory}"
mkdir -p "$logs"
cd "$repo" || exit 2
flutter pub get > "$logs/pub-get.log" 2>&1 || exit 2
dart format --output=none --set-exit-if-changed . > "$logs/format.log" 2>&1
format_status=$?
flutter analyze > "$logs/analyze.log" 2>&1
analyze_status=$?
bash tools/check_deps.sh > "$logs/check-deps.log" 2>&1
deps_status=$?
failed=0
for dir in packages/*/ tools/*/ app/; do
  [ -d "${dir}test" ] || continue
  name=${dir%/}; name=${name//\//-}
  if rg -q 'sdk: flutter' "${dir}pubspec.yaml"; then
    (cd "$dir" && flutter test --reporter expanded) > "$logs/$name.log" 2>&1
  else
    (cd "$dir" && dart test --reporter expanded) > "$logs/$name.log" 2>&1
  fi
  status=$?
  echo "$name $status" | tee -a "$logs/results.txt"
  if [ "$status" -ne 0 ]; then failed=1; fi
done
dart run tools/eval/bin/eval.dart --corpus tools/eval/reference/corpus --model synthetic --normalizer packages/testing/fixtures/models/normalizer.abdou.json --baseline tools/eval/reference/report.json --out build/eval/reference --ci > "$logs/eval.log" 2>&1
eval_status=$?
[ "$format_status" -eq 0 ] && [ "$analyze_status" -eq 0 ] && [ "$deps_status" -eq 0 ] && [ "$eval_status" -eq 0 ] && [ "$failed" -eq 0 ]
