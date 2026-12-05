#!/usr/bin/env bash
# ============================================================================
# tool/redesign_capture.sh —— 「逐页截图装置」一键重跑
# ----------------------------------------------------------------------------
# 用法（在 cc_helper_app/ 下）：
#   ./tool/redesign_capture.sh -d emulator-5554            # 取回到默认目录
#   ./tool/redesign_capture.sh -d emulator-5554 -o /tmp/x  # 指定取回目录
#
# 做什么：
#   1. 拍摄轮：flutter test integration_test/redesign_capture_test.dart
#      （浅色 / 深色截图 + 可见文字抄录 + manifest.json）；
#   2. 溢出扫描轮：flutter test integration_test/redesign_sweep_test.dart
#      （320dp 逻辑宽 + 2.0 倍字号，逐站记 RenderFlex 溢出像素）；
#   3. 两轮各自跑完后**立刻**把设备上的产物取回到 -o 目录；跑完再校验 +
#      生成画廊 index.html。
#
# 【为什么分两轮、且用 --no-uninstall】
#   · 单轮跑完拍摄 + 扫描（≈12 分钟）时，模拟器会被宿主 OOM 杀掉 →
#     `flutter test` 以 "did not complete" 收场（实测 2026-12-01），
#     后半段的扫描结果全丢。分成两轮 → 拍摄轮产物先落盘取回，
#     扫描轮即使被杀也不影响拍摄结果。
#   · `--no-uninstall` 让 flutter test **不卸载应用** → 应用缓存目录在测试
#     结束后仍在设备上 → 取回是确定性的「跑完再拉」，不用和卸载赛跑。
#   · 装置侧每写完一个站点就增量落盘 manifest → 设备中途消失也保住已完成的部分。
#
# 纪律：只碰本装置自己的产物目录与 build/redesign_capture.log；不 commit、
#       不改构建配置、不动系统设置。
# ============================================================================
set -uo pipefail

cd "$(dirname "$0")/.."

DEVICE="${DEVICE:-emulator-5554}"
OUT="../docs/design/redesign-2026-11-30/before"
SKIP_NATIVE="${SKIP_NATIVE:-0}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    -d|--device) DEVICE="$2"; shift 2 ;;
    -o|--out)    OUT="$2";    shift 2 ;;
    --skip-native) SKIP_NATIVE=1; shift ;;
    -h|--help)   sed -n '2,30p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

PKG="com.cchelper.app"
REMOTE="/data/user/0/${PKG}/cache/redesign-capture"
LOG="build/redesign_capture.log"

mkdir -p build "$OUT"
: > "$LOG"

log() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*" | tee -a "$LOG"; }

log "device=$DEVICE out=$OUT"
adb -s "$DEVICE" wait-for-device || { log "adb: device $DEVICE not found"; exit 3; }
# 应用私有缓存目录（/data/user/0/<pkg>/cache）只有 root 能读。
adb -s "$DEVICE" root >/dev/null 2>&1 || true
adb -s "$DEVICE" wait-for-device || { log "adb: device $DEVICE lost after adb root"; exit 3; }
log "android sdk=$(adb -s "$DEVICE" shell getprop ro.build.version.sdk | tr -d '\r')"

# 取回某一轮的产物（设备上的 <subdir>）到取回目录。
pull_sub() {
  local sub="$1"
  local dest="$OUT"
  local src="${REMOTE}/${sub}"
  # 目录不存在 = 该轮没产出（例如测试没跑到写盘那一步）→ 不算失败。
  if ! adb -s "$DEVICE" shell "ls ${src}" >/dev/null 2>&1; then
    log "device has no ${src} → skip"
    return 1
  fi
  local tmp
  tmp="$(mktemp -d)"
  if adb -s "$DEVICE" pull "${src}/." "$tmp/" >>"$LOG" 2>&1; then
    local n
    n="$(find "$tmp" -type f | wc -l | tr -d ' ')"
    find "$tmp" -type f -exec cp -p {} "$dest"/ \;
    log "pulled ${n} files from ${sub} → $dest"
    rm -rf "$tmp"
    return 0
  fi
  log "adb pull failed for ${src}（见 $LOG）"
  rm -rf "$tmp"
  return 1
}

run_round() {
  local label="$1"
  local testfile="$2"
  log "=== round ${label}: flutter test ${testfile} ==="
  flutter test "$testfile" -d "$DEVICE" --no-uninstall >>"$LOG" 2>&1
  local rc=$?
  log "round ${label} exit=${rc}"
  grep -E "All tests passed|Some tests failed|Test failed|did not complete|Exception|Error:" "$LOG" \
    | tail -5 | tee -a "$LOG" || true
  return $rc
}

CAPTURE_RC=0
SWEEP_RC=0

# ── 第 1 轮：拍摄 ──────────────────────────────────────────────────────────
run_round "capture" integration_test/redesign_capture_test.dart || CAPTURE_RC=$?
pull_sub capture || true

# ── 第 2 轮：溢出扫描 ──────────────────────────────────────────────────────
run_round "sweep" integration_test/redesign_sweep_test.dart || SWEEP_RC=$?
pull_sub sweep || true

# ── 原生页（启动页 / 桌面小组件）：靠 adb 抓屏 ─────────────────────────────
if [[ "$SKIP_NATIVE" != "1" ]]; then
  log "=== native pages (launch-splash / home-widgets) ==="
  if bash tool/redesign_capture_native.sh -d "$DEVICE" -o "$OUT" >>"$LOG" 2>&1; then
    log "native pages ok"
  else
    log "native pages failed or partially captured（见 $LOG）"
  fi
fi

# ── 校验（字节数非零 + sips 读出宽高）──────────────────────────────────────
VERIFY="$OUT/verify.txt"
: > "$VERIFY"
TOTAL=0; BAD=0
for f in "$OUT"/*.png; do
  [[ -e "$f" ]] || continue
  TOTAL=$((TOTAL + 1))
  BYTES="$(stat -f%z "$f")"
  DIMS="$(sips -g pixelWidth -g pixelHeight "$f" 2>/dev/null | awk '/pixel/ {printf "%s ", $2}')"
  if [[ -n "$DIMS" && "$BYTES" -gt 0 ]]; then
    printf 'OK   %-48s %8s bytes  %s\n' "$(basename "$f")" "$BYTES" "$DIMS" >>"$VERIFY"
  else
    BAD=$((BAD + 1))
    printf 'BAD  %-48s %8s bytes  %s\n' "$(basename "$f")" "$BYTES" "${DIMS:-unreadable}" >>"$VERIFY"
  fi
done
log "verify: $TOTAL png, $BAD bad → $VERIFY"

# ── 画廊 ──────────────────────────────────────────────────────────────────
if [[ -f "$OUT/manifest.json" ]]; then
  dart run tool/redesign_capture_index.dart "$OUT" >>"$LOG" 2>&1 \
    && log "index.html 已生成" \
    || log "index.html 生成失败，看 $LOG"
else
  log "没有 manifest.json（测试未跑到写清单），跳过画廊生成"
fi

log "capture rc=$CAPTURE_RC sweep rc=$SWEEP_RC"
# 任一轮失败 → 退出码非零（拍摄轮失败更要报错）。
if [[ $CAPTURE_RC -ne 0 || $SWEEP_RC -ne 0 ]]; then
  exit 1
fi
exit 0
