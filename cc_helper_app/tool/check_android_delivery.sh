#!/usr/bin/env bash
# 仅复制构建输入和 SDK 路径，不移动开发机签名文件，不复用工程中的构建产物。
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/cc-delivery.XXXXXXXX")
work=$(cd "$work" && pwd)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work"/{android/app,.dart_tool}
cp -R lib assets packages pubspec.yaml pubspec.lock .flutter-plugins-dependencies "$work/"
cp .dart_tool/{package_config.json,package_graph.json,version} "$work/.dart_tool/"
cp -R android/{gradle,gradlew,gradle.properties,settings.gradle.kts,build.gradle.kts} "$work/android/"
{
  grep -E '^(flutter\.sdk|sdk\.dir)=' android/local.properties
  printf '\n'
  sed -nE 's/^version: *([^ +]+).*/flutter.versionName=\1/p' pubspec.yaml
} > "$work/android/local.properties"
cp -R android/app/{src,build.gradle.kts} "$work/android/app/"
cd "$work/android"
test ! -e key.properties

gradle_args=(--offline -Ptarget-platform=android-arm64)
./gradlew "${gradle_args[@]}" :app:testDebugUnitTest :app:assembleDebug
grep -h '<testsuite ' ../build/app/test-results/testDebugUnitTest/TEST-*.xml | sed 's/ timestamp=.*//'
apk=../build/app/outputs/flutter-apk/app-debug.apk
unzip -tq "$apk" 'lib/arm64-v8a/libcc_local.so'
for task in assembleRelease bundleRelease; do
  if ./gradlew "${gradle_args[@]}" ":app:$task" > "$work/$task.log" 2>&1; then
    echo "缺少签名配置时 $task 意外通过" >&2
    exit 1
  fi
  grep -F '缺少或无法读取正式签名配置' "$work/$task.log" || { tail -40 "$work/$task.log"; exit 1; }
done
test -z "$(find ../build/app/outputs -type f \( -name '*release*.apk' -o -name '*.aab' \) -print)"
echo "无签名调试构建与单元测试通过，未生成发布包。"
