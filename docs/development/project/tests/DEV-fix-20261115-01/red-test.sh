#!/bin/bash
# =============================================================================
# E2E-BUG-weight-001 修复轮 · **新用例转红实验**（可复核）
# =============================================================================
# 目的：证明本轮补的 3 条新用例**不是恒真的假绿** —— 逐条把被锚代码**临时破坏**，
#       确认对应用例**转红**，再**逐字节还原**、确认转绿。
# ⚠️ 破坏只发生在**副本**里（脚本自己改 → 还原 → 校验），不触碰 git 提交。
# ⚠️ 运行前：工作区必须是本轮修复后的状态；运行后：工作区必须与运行前**逐字节一致**。
# 用法：bash docs/development/project/tests/DEV-fix-20261115-01/red-test.sh
# =============================================================================
set -u
ROOT="$(cd "$(dirname "$0")/../../../../.." && pwd)"
cd "$ROOT" || exit 1

EV="docs/development/project/tests/DEV-fix-20261115-01/red-test"
mkdir -p "$EV"
TEST="miniprogram/tests/t-weight-001-pages.test.js"
WXML="miniprogram/pages/weight/stats.wxml"
JS="miniprogram/pages/weight/stats.js"
BAK="$EV/.backup"
mkdir -p "$BAK"
cp "$WXML" "$BAK/stats.wxml"
cp "$JS" "$BAK/stats.js"

SUMMARY="$EV/SUMMARY.txt"
: > "$SUMMARY"

run_case () {   # $1=用例名关键词  $2=日志文件
  node --test "$TEST" 2>&1 | grep -E "^not ok|^# (tests|pass|fail)" > "$2"
}

echo "【基线】修复后（未破坏）应为全绿" | tee -a "$SUMMARY"
run_case "" "$EV/00-baseline.log"
grep -E "^# (tests|pass|fail)" "$EV/00-baseline.log" | tee -a "$SUMMARY"

check_red () {  # $1=期望转红的用例关键词  $2=日志  $3=破坏点说明
  if grep -q "^not ok .*$1" "$2"; then
    echo "  ✅ 转红符合预期：$1" | tee -a "$SUMMARY"
  else
    echo "  ❌ **没有转红**（假绿！）：$1 —— 破坏点：$3" | tee -a "$SUMMARY"
    FAILED=1
  fi
}
check_green () {  # $1=期望转红的用例关键词  $2=日志  $3=破坏点说明
  if grep -q "^not ok .*$1" "$2"; then
    echo "  ❌ **仍然红**（没还原干净）：$1 —— 破坏点：$3" | tee -a "$SUMMARY"
    FAILED=1
  else
    echo "  ✅ 已还原（转绿）：$1" | tee -a "$SUMMARY"
  fi
}

FAILED=0

# —— 破坏 A：把顶栏（设置入口）整块删掉 → 还原成缺陷单描述的「无入口」状态 ——
echo "" | tee -a "$SUMMARY"
echo "【A】破坏：删掉 stats.wxml 的顶栏（设置入口不存在）" | tee -a "$SUMMARY"
python3 - <<'PY'
p = "miniprogram/pages/weight/stats.wxml"
s = open(p, encoding="utf-8").read()
start = s.index('  <!-- ⚠️ **顶栏常驻**')
end = s.index('  <!-- 加载态（**不是空态**） -->')
open(p, "w", encoding="utf-8").write(s[:start] + s[end:])
PY
run_case "" "$EV/01-red-A-no-entry.log"
check_red "趋势页有\*\*「设置」入口\*\*" "$EV/01-red-A-no-entry.log" "顶栏整块删除"
cp "$BAK/stats.wxml" "$WXML"
run_case "" "$EV/01-green-A-restored.log"
check_green "趋势页有\*\*「设置」入口\*\*" "$EV/01-green-A-restored.log" "顶栏整块删除"

# —— 破坏 B：导航 URL 去掉 `?focus=weight` → 落点不再是「瘦了么」分组 ——
echo "" | tee -a "$SUMMARY"
echo "【B】破坏：onSettings 的导航 URL 去掉 ?focus=weight" | tee -a "$SUMMARY"
python3 - <<'PY'
p = "miniprogram/pages/weight/stats.js"
s = open(p, encoding="utf-8").read()
s2 = s.replace('wx.navigateTo({ url: "/pages/settings/index?focus=weight" });',
               'wx.navigateTo({ url: "/pages/settings/index" });')
assert s2 != s
open(p, "w", encoding="utf-8").write(s2)
PY
run_case "" "$EV/02-red-B-wrong-url.log"
check_red "「趋势→设置」来源链路" "$EV/02-red-B-wrong-url.log" "导航 URL 去掉 focus"
cp "$BAK/stats.js" "$JS"
run_case "" "$EV/02-green-B-restored.log"
check_green "「趋势→设置」来源链路" "$EV/02-green-B-restored.log" "导航 URL 去掉 focus"

# —— 破坏 C：onHide 不再保存滚动位置（保存链路断）——
echo "" | tee -a "$SUMMARY"
echo "【C】破坏：onHide 不再调 saveScroll（保存链路断）" | tee -a "$SUMMARY"
python3 - <<'PY'
p = "miniprogram/pages/weight/stats.js"
s = open(p, encoding="utf-8").read()
s2 = s.replace('onHide(){ this.saveScroll(); },', 'onHide(){ /* 破坏 */ },')
assert s2 != s
open(p, "w", encoding="utf-8").write(s2)
PY
run_case "" "$EV/03-red-C-no-save.log"
check_red "「趋势→设置」来源链路" "$EV/03-red-C-no-save.log" "onHide 不保存"
cp "$BAK/stats.js" "$JS"
run_case "" "$EV/03-green-C-restored.log"
check_green "「趋势→设置」来源链路" "$EV/03-green-C-restored.log" "onHide 不保存"

# —— 破坏 D：onShow 不再恢复滚动位置（恢复链路断）——
echo "" | tee -a "$SUMMARY"
echo "【D】破坏：onShow 不再调 restoreScroll（恢复链路断）" | tee -a "$SUMMARY"
python3 - <<'PY'
p = "miniprogram/pages/weight/stats.js"
s = open(p, encoding="utf-8").read()
s2 = s.replace("      self.restoreScroll();", "      /* 破坏 */")
assert s2 != s
open(p, "w", encoding="utf-8").write(s2)
PY
run_case "" "$EV/04-red-D-no-restore.log"
check_red "「趋势→设置」来源链路" "$EV/04-red-D-no-restore.log" "onShow 不恢复"
cp "$BAK/stats.js" "$JS"
run_case "" "$EV/04-green-D-restored.log"
check_green "「趋势→设置」来源链路" "$EV/04-green-D-restored.log" "onShow 不恢复"

# —— 终态：与运行前逐字节一致 ——
echo "" | tee -a "$SUMMARY"
echo "【终态】还原校验 + 基线复跑" | tee -a "$SUMMARY"
if cmp -s "$BAK/stats.wxml" "$WXML" && cmp -s "$BAK/stats.js" "$JS"; then
  echo "  ✅ stats.wxml / stats.js 与运行前逐字节一致" | tee -a "$SUMMARY"
else
  echo "  ❌ 文件没还原干净（必须人工核对！）" | tee -a "$SUMMARY"
  FAILED=1
fi
run_case "" "$EV/05-final-baseline.log"
grep -E "^# (tests|pass|fail)" "$EV/05-final-baseline.log" | tee -a "$SUMMARY"
if grep -q "^# fail 0" "$EV/05-final-baseline.log"; then
  echo "  ✅ 终态全绿" | tee -a "$SUMMARY"
else
  echo "  ❌ 终态有红项" | tee -a "$SUMMARY"
  FAILED=1
fi
rm -rf "$BAK"

if [ "$FAILED" = "0" ]; then
  echo "" | tee -a "$SUMMARY"
  echo "【结论】4 条破坏全部转红 + 全部还原转绿 → 新用例**有区分力**（不是恒真的假绿）✅" | tee -a "$SUMMARY"
else
  echo "" | tee -a "$SUMMARY"
  echo "【结论】**存在未按预期转红或未还原干净** → 见上 ❌" | tee -a "$SUMMARY"
  exit 1
fi
