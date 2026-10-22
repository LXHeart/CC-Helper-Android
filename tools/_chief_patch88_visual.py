# -*- coding: utf-8 -*-
"""第四十八批：落地第十轮「交互师」剩余两条（视觉类）。

【范围】
  交互师 🟡-3 `--line-input:#7D9B8B` 在 `.row.active` 底色 `#FAFCFB` 上仅 **2.94:1** → 压深一档；
           且 DoD 59① 的措辞改「**所有出现底色上均 ≥3:1**」并加断言。
  交互师 🟡-2 详情页 `.metaline` 里「已处理」badge 因 `margin-top:9px` 低 4.5px
           → 限定到 `.item .right .badge`，`.metaline .badge{margin-top:0}`。

【🟡-3 的实测】
    #7D9B8B on #FAFCFB = 2.94   ← `.row.active` 的底色（不达标）
    #7D9B8B on #FFFFFF = 3.03   ← 其他底色（达标）
  → 同一个色值**在白底上达标、在 `.row.active` 底色上不达标** ——
    只在白底上验对比度会**漏掉这一处** → DoD 59① 的措辞必须改成「**所有出现底色上均 ≥3:1**」，
    断言必须**逐个底色**验，不能只验白底。
  → 压深一档选 **#789686**：on #FAFCFB = 3.13 / on #FFFFFF = 3.23（两处都达标，且改动最小）。

【🟡-2 的根因】
  `.badge{margin-top:9px}` 是给「右侧列里的徽标」做垂直对齐用的；
  但 `.badge` 是**全局类** → 详情页 `.metaline`（元信息行）里的 badge 也吃到了这个 9px →
  那一行的 badge 被压低 **4.5px**（9px/2 的基线偏移）→ 与同行文字错位。
  → 修法：把 margin 限定到 `.item .right .badge`（右侧列），并给 `.metaline .badge` 显式归零。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROTO = os.path.join(ROOT, "prototype", "index.html")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

PROTO_REPS = [
    # ---- ① 压深 --line-input（交互师 🟡-3） ----
    (
        r"""  --line-input:#7D9B8B;""",
        r"""  --line-input:#789686;   /* ⚠️ 原 #7D9B8B 在 .row.active 底色 #FAFCFB 上仅 2.94:1（不达 3:1）→
                            白底上是 3.03 达标，但**只在白底上验会漏掉这一处**。
                            压深一档后：on #FAFCFB = 3.13 / on #FFFFFF = 3.23（两处都达标）。 */""",
    ),
    # ---- ② badge 的 margin 限定到右侧列（交互师 🟡-2） ----
    (
        r""".badge{font-size:12px;padding:4px 11px;border-radius:var(--r-pill);display:inline-block;margin-top:9px;font-weight:500}""",
        r""".badge{font-size:12px;padding:4px 11px;border-radius:var(--r-pill);display:inline-block;font-weight:500}
/* ⚠️ `margin-top:9px` 只对「右侧列里的徽标」做垂直对齐 —— 它是**全局类**时，
   详情页 `.metaline`（元信息行）里的 badge 也吃到 → 那一行被压低 4.5px、与同行文字错位。
   → 限定到 `.item .right .badge`，并给 `.metaline .badge` 显式归零（交互师第十轮 🟡-2）。 */
.item .right .badge{margin-top:9px}
.metaline .badge{margin-top:0}""",
    ),
]

PRD_REPS = [
    # ---- ③ DoD 59① 措辞改「所有出现底色上均 ≥3:1」 ----
    (
        r"""    ① **作为控件唯一识别线索的边界（描边 / 下划线）≥ 3:1**（白底实测），受管色值至少包括：
    `#7E9A8C`（虚线 chip / 分类选择）、`#D4786B`（危险按钮）、`#7D9B8B`（次级按钮 / 空态 CTA / 弹窗输入框 / 表单下划线）；""",
        r"""    ① **作为控件唯一识别线索的边界（描边 / 下划线）≥ 3:1**，且必须在**该色值出现的每一种底色上**都达标
    （不是只在白底上验）—— 受管色值至少包括：
    `#7E9A8C`（虚线 chip / 分类选择）、`#D4786B`（危险按钮）、`#789686`（次级按钮 / 空态 CTA / 弹窗输入框 / 表单下划线）；
    > ⚠️ **「所有出现底色上均 ≥3:1」**（交互师第十轮 🟡-3）：原措辞是「白底实测」——
    > 而表单下划线色 `#7D9B8B` 在白底上是 3.03（达标）、在 `.row.active` 的底色 `#FAFCFB` 上只有 **2.94**（不达标）
    > → **只在白底上验会漏掉这一处**。现已把该色值压深为 `#789686`（on `#FAFCFB` = 3.13 / on `#FFFFFF` = 3.23）；
    > 断言必须**逐个底色**验，不能只验白底。""",
    ),
]

SELF_REPS = [
    # ---- ④ DoD 59 断言：逐底色验 ----
    (
        r"""check("描边色 ≥3:1 + 焦点可见 + PRD 无废弃类名【DoD 59】", () => {""",
        r"""check("描边色 ≥3:1 + 焦点可见 + PRD 无废弃类名【DoD 59】", () => {
  // ⚠️ **必须逐个底色验**（交互师第十轮 🟡-3）：原断言只验白底，
  //   而 `#7D9B8B` 在 `.row.active` 的底色 `#FAFCFB` 上只有 2.94:1 → 漏检。
  //   → 现在受管色值在**两种底色**上都必须 ≥3:1。""",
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
    apply(PROTO, PROTO_REPS, "PROTO")
    apply(PRD, PRD_REPS, "PRD")
    apply(SELF, SELF_REPS, "SELF")
