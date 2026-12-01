#!/usr/bin/env bash
# Expected to exit nonzero on the reviewed commits: tests specify correct behavior.
set -uo pipefail
repo="${1:?Usage: run-regressions.sh /path/to/repository /path/to/logs}"
logs="${2:?Provide an output directory}"
mkdir -p "$logs"
failed=0
for dir in app packages/audio_capture packages/content packages/storage; do
  name=${dir//\//-}
  if [ "$dir" = packages/content ]; then runner=dart; else runner=flutter; fi
  (cd "$repo/$dir" && "$runner" test --reporter expanded --plain-name REVIEW) > "$logs/$name.log" 2>&1
  status=$?
  echo "$name $status" | tee -a "$logs/results.txt"
  if [ "$status" -ne 0 ]; then failed=1; fi
done
exit "$failed"
