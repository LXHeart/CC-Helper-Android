# -*- coding: utf-8 -*-
"""第二十九批（修正版）：修 patch69 已落地部分里的两处**判据自身**的错误。

【两处错误】
  ① DoD 54 的「扫区间」切成了**章**（`indexOf("## 1. 产品概述")` → `indexOf("## 2.")`），
     而 §1.6 是**允许**出现秒数的地方（内部成本说明）→ 用章级区间会让这条断言**必然变红**。
     → 改为切到**小节**：`### 1.3` → `### 1.4`。
     ⚠️ 教训：区间型断言的切片粒度必须与「允许/禁止的范围」**同粒度** ——
       切粗了会把「允许的地方」也算进来 → 假红；切细了会漏 → 假绿。

  ② DoD 61 的 device_id 断言查的是「把这台设备的多次使用记在一起」，
     但文案实际是「用来**把你这台设备**的多次使用记在一起」→ 中间夹了个「你」→ 永远不命中。
     → 改查**稳定子串**「多次使用记在一起」，并另加一条「不关联你的任何个人信息」。

【注意】本脚本只做这两处**修正**，不重复 patch69 已落地的部分（幂等）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    (
        r"""  const sec13 = prd.slice(prd.indexOf("## 1. 产品概述"), prd.indexOf("## 2."));
  assert(!TIME_FORM.test(sec13), "PRD §1.3 不得出现任何计时表述（它会被抄进商店介绍）");""",
        r"""  // ⚠️ **区间必须切到「小节」而不是「章」**：`indexOf("## 2.")` 切出的是整个 §1（**包含 §1.6**），
  //   而 §1.6 是**允许**出现秒数的地方（内部成本说明）→ 用章级区间会让这条断言**必然变红**。
  //   ⚠️ 切片粒度必须与「允许/禁止的范围」**同粒度**：切粗了会把允许的地方算进来 → 假红；切细了会漏 → 假绿。
  const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));
  assert(!TIME_FORM.test(sec13), "PRD §1.3 不得出现任何计时表述（它会被抄进商店介绍）：" + sec13.match(TIME_FORM));""",
    ),
    (
        r"""  assert(src.indexOf("同一次上报归到一台设备") < 0, "device_id 的表述不得再用「把同一次上报归到一台设备」（语义是反的）");
  assert(src.indexOf("把这台设备的多次使用记在一起") >= 0,
         "device_id 的表述必须改成「把你这台设备的多次使用记在一起」");""",
        r"""  //    ⚠️ 断言串要选**稳定子串**：「把这台设备的多次使用记在一起」并不存在于文案里
  //    （实际是「用来把你这台设备的多次使用记在一起」）→ 查一个中间夹了字的串会永远不命中。
  assert(src.indexOf("同一次上报归到一台设备") < 0, "device_id 的表述不得再用「把同一次上报归到一台设备」（语义是反的）");
  assert(src.indexOf("多次使用记在一起") >= 0,
         "device_id 的表述必须改成「把你这台设备的多次使用记在一起」");
  assert(src.indexOf("不关联你的任何个人信息") >= 0, "device_id 必须说明「不关联你的任何个人信息」");""",
    ),
]


def apply(target, reps, label):
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    misses = []
    done = 0
    skipped = 0
    for idx, (old, new) in enumerate(reps):
        co = src.count(old)
        cn = src.count(new)
        if cn == 1 and (co == 0 or old in new):
            skipped += 1
            continue
        if co == 1 and cn == 0:
            src = src.replace(old, new, 1)
            done += 1
            continue
        misses.append((idx, co, cn, old[:70]))
    if misses:
        for idx, co, cn, o in misses:
            sys.stderr.write("MISS %s rep#%d (old=%d new=%d): %s\n" % (label, idx, co, cn, o))
        sys.exit(1)
    with io.open(target, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK %-6s %d applied, %d already-applied(skipped) -> %s"
          % (label, done, skipped, os.path.relpath(target, ROOT)))


if __name__ == "__main__":
    apply(SELF, SELF_REPS, "SELF")
