# -*- coding: utf-8 -*-
"""
第六批补漏 · 自检（patch21 跑完后剩两处）

  1. DoD 46 断言的判据写成「源码里不得出现 wx.reportAnalytics」→ **误伤**：
     原型的**注释里本来就该出现**这个废弃接口名（说明它已停维护）。
     判据应是「**没有调用**」→ 改成 `wx.reportAnalytics(` / `wx.reportEvent(`（带左括号的调用形态）。
  2. DoD 47（小程序端首帧「加载态 ≠ 空态」）是**小程序端**规则，
     H5 原型同步读 localStorage、根本没有加载态 → 列入 MANUAL 人工验收白名单。
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


rep(
    """  assert(src.indexOf("wx.reportAnalytics") < 0, "原型不得再调用已停止维护的 wx.reportAnalytics（基础库 2.31.1 起停维护）");
  assert(src.indexOf("wx.reportEvent") > 0, "原型应调用 wx.reportEvent");""",
    """  // 注意：判据是「**没有调用**」——注释里可以、也应该出现这个废弃接口名（说明它已停维护）
  assert(src.indexOf("wx.reportAnalytics(") < 0, "原型不得再调用已停止维护的 wx.reportAnalytics（基础库 2.31.1 起停维护）");
  assert(src.indexOf("wx.reportEvent(") > 0, "原型应调用 wx.reportEvent");""",
)

rep(
    """  const MANUAL = [30, 32, 33, 34];   // 真机 / 合规 / 网络类，只能人工验收""",
    """  const MANUAL = [30, 32, 33, 34, 47];   // 真机 / 合规 / 网络类，只能人工验收（47 = 小程序端首帧加载态）""",
)

missing = []
for old, new in REPS:
    c = s.count(old)
    if c != 1:
        missing.append("x%d :: %s" % (c, old[:78].replace("\n", "\\n")))
    else:
        s = s.replace(old, new, 1)

if missing:
    print("❌ 未命中 %d 项，未写盘：" % len(missing))
    for m in missing:
        print("   - " + m)
    sys.exit(1)

io.open(P, "w", encoding="utf-8").write(s)
print("✅ 自检（第六批补漏）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
