#!/usr/bin/env bash
# Fails when a built APK lacks a native library the app loads at run time.
# Tests on a computer use the system's libraries, so only the APK shows a
# library that is missing on a phone (e.g. libsqlite3.so for the database).
# Usage: tools/check_apk_libs.sh <apk> <abi> <lib>...
set -euo pipefail
apk="$1"
abi="$2"
shift 2
listing="$(unzip -l "$apk")"
missing=0
for lib in "$@"; do
  if grep -q "lib/${abi}/${lib}\$" <<<"$listing"; then
    echo "ok: lib/${abi}/${lib}"
  else
    echo "MISSING: lib/${abi}/${lib} in ${apk}" >&2
    missing=1
  fi
done
exit "$missing"
