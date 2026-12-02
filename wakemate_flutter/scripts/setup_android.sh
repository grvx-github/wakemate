#!/usr/bin/env bash
# Generates the android/ project (kept out of git) and patches it for alarms.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"
flutter create --platforms=android --project-name wakemate --org com.wakemate "$TMP/gen" > /dev/null
rm -rf android && cp -r "$TMP/gen/android" android
python3 scripts/patch_android.py
