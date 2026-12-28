#!/usr/bin/env bash
# From cc_helper_app, pass an explicitly selected isolated test device and synthetic model directory.
set -euo pipefail
: "${CC_TEST_DEVICE:?set the authorized test serial}"
: "${CC_TEST_MODEL:?set the expected ro.product.model}"
: "${CC_MODELS:?set the directory containing the pinned model files}"
: "${AAPT:?set the Android build-tools aapt path}"
pkg=com.cchelper.app.localbench
device() { adb -s "$CC_TEST_DEVICE" "$@"; }
check_device() {
  [[ "$(device shell getprop ro.product.model | tr -d '\r')" == "$CC_TEST_MODEL" ]]
}
check_device
mode=${1:-matrix}
files=(bge/bge.onnx bge/vocab.txt qwen/qwen.gguf)
case "$mode" in
  matrix) files+=(bge/int8.onnx qwen/q4.gguf qwen/q5.gguf); soak=false ;;
  soak) soak=true ;;
  *) exit 2 ;;
esac
for file in "${files[@]}"; do test -s "$CC_MODELS/${file##*/}"; done
ORG_GRADLE_PROJECT_localBench=true flutter build apk --debug --no-pub \
  --dart-define=SOAK="$soak" -t tool/local_agent/device_bench.dart
apk=build/app/outputs/flutter-apk/app-debug.apk
"$AAPT" dump badging "$apk" | grep "^package: name='$pkg'" >/dev/null
check_device
existing=$(device shell pm list packages "$pkg")
[[ -z "$existing" ]] || { echo 'Test package already present. Stopped.' >&2; exit 3; }
sample_device() {
  device shell dumpsys battery | grep -E '^  (level|temperature):' || true
  device shell dumpsys thermalservice | grep 'Thermal Status:' || true
}
cleanup() {
  check_device || return 1
  sample_device
  device uninstall "$pkg" || return 1
  existing=$(device shell pm list packages "$pkg") || return 1
  [[ -z "$existing" ]]
}
sample_device
device install -t "$apk"
trap cleanup EXIT
device shell run-as "$pkg" mkdir -p no_backup/local-v1/{bge,qwen}
for file in "${files[@]}"; do
  device shell -T run-as "$pkg" sh -c "'cat > no_backup/local-v1/$file'" < "$CC_MODELS/${file##*/}"
done
device shell am start -n "$pkg/com.cchelper.app.MainActivity"
sleep 2
pid=$(device shell pidof -s "$pkg" | tr -d '\r')
[[ "$pid" =~ ^[0-9]+$ ]]
for ((i=0;i<300;i++)); do
  [[ "$(device shell pidof -s "$pkg" | tr -d '\r')" == "$pid" ]] || exit 4
  if ((i % 5 == 0)); then
    sample_device
    device shell dumpsys meminfo "$pid" | grep 'TOTAL PSS' || true
  fi
  rows=$(device logcat --pid="$pid" -d -v raw flutter:I '*:S' | grep '^CC4 ' || true)
  if [[ "$rows" == *'CC4 done'* ]]; then
    printf '%s\n' "$rows"
    exit 0
  fi
  if [[ "$rows" == *'CC4 failure'* ]]; then
    printf '%s\n' "$rows" >&2
    exit 5
  fi
  sleep 2
done
exit 6
