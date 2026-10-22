# -*- coding: utf-8 -*-
"""第三十一批：同步 MAP 与变异锚点（跟随第十轮文案改动的连锁）。

【为什么需要这一批】
  patch66–patch70 改了 DoD 54 的断言名（`首屏文案不承诺「30 秒」` →
  `对外文案不承诺秒数：扫区间 + 模式匹配，换数字不能绕过`）与空态文案
  （`台账空了` → `你删掉物品了`），于是两处**按名字/文本定位**的东西失配：
    ① `dod_coverage_check.js` 的 MAP：`54: ["首屏文案不承诺"]` → 该断言名已不存在 → 对账报阻塞。
    ② `mutation-check.js` 的 M29：`from: '<p class="t1">台账空了</p>'` → 原型已改成「你删掉物品了」→ 锚点失配。

【⚠️ 这类「按名字/文本定位」的连锁是设计上的脆弱点】
  MAP 与变异锚点都指向**会变的东西**（断言名、界面文案）。
  → 每次改文案/断言名，**必须同批**同步 MAP 与变异锚点，否则：
     MAP 失配 → 对账报「阻塞」（可见，较好）；
     变异锚点失配 → **变异闸会把「锚点失配」记成「漏网」**（混在一起，看不出是哪种问题）。
  → 本批之后，M29 的目标改为**新文案**，保持它「空态第三态不可与第一态混同」的语义。

【本批同时补两条新变异，验证本轮新增断言可证伪】
  M50：DoD 54 的区间切片改回**章级**（`## 1. 产品概述` → `## 2.`）→ §1.6 的秒数被算进来 → 应变红
  M51：DoD 61 的 device_id 表述改回「把同一次上报归到一台设备」→ 应变红
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
COVER = os.path.join(ROOT, "tools", "dod_coverage_check.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

COVER_REPS = [
    (
        r"""  54: ["首屏文案不承诺"],""",
        r"""  54: ["对外文案不承诺秒数"],""",
    ),
]

MUT_REPS = [
    # M29：空态第三态文案
    (
        r"""    from: '<p class="t1">台账空了</p>',
    to:   '<p class="t1">还没有物品</p>'""",
        r"""    from: '<p class="t1">你删掉物品了</p>',
    to:   '<p class="t1">还没有物品</p>'""",
    ),
    # 新增 M50 / M51
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M50",
    desc: "【机制侧】DoD 54 的区间切片改回章级（§1.6 的秒数被算进禁止区 → 判据形同虚设）",
    file: "tools/selfcheck.js",
    from: "  const sec13 = prd.slice(prd.indexOf(\"### 1.3\"), prd.indexOf(\"### 1.4\"));",
    to:   "  const sec13 = prd.slice(prd.indexOf(\"## 1. 产品概述\"), prd.indexOf(\"## 2.\"));"
  },
  {
    id: "M51",
    desc: "【机制侧】DoD 61 的 device_id 表述改回「把同一次上报归到一台设备」（语义是反的）",
    file: "prototype/index.html",
    from: "用来把你这台设备的多次使用记在一起，不关联你的任何个人信息",
    to:   "用于把同一次上报归到一台设备"
  },
  {
    id: "M27",""",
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
    apply(COVER, COVER_REPS, "COVER")
    apply(MUT, MUT_REPS, "MUT")
