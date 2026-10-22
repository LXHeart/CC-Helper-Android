# -*- coding: utf-8 -*-
"""第四十九批：DoD 59 的对比度断言改为**逐底色**验（交互师第十轮 🟡-3）。

【问题】原断言只验白底：
      const r = ratio(c, "#FFFFFF");
  而 `--line-input`（表单下划线）在白底上是 3.03（达标）、
  在 `.row.active` 的底色 `#FAFCFB` 上只有 **2.94**（不达标）→ **漏检**。
  → 「只在白底上验」是一个**系统性盲区**：任何元素只要**可能**出现在非白底上，
    它的描边色就必须**逐个底色**验。

【修法】受管描边 → 适用底色的**显式矩阵**（而不是「全部都是白底」）：
    · `.chip.dashed` / `.cselect.dashed` / `.btn-ghost` / `.emptytxt .go` → 白底（弹窗/空态卡片）
    · `.modal input` → 弹窗底色 `#FFFFFF`（弹窗本身是白底）
    · `.row`（表单下划线）→ **白底 + `.row.active` 底色 `#FAFCFB`**（选中态行）
  → `.row` 这一条必须**两个底色都过**。
  ⚠️ 矩阵是**显式列出**的，不是「扫出所有底色」—— 后者会在原型改版时静默漏掉新底色。

【同时】原型已把 `--line-input` 从 `#7D9B8B` 压深为 `#789686`
    （on #FAFCFB = 3.13 / on #FFFFFF = 3.23）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    (
        r"""  const RULES = [
    [/\.chip\.dashed\{([^}]*)\}/,        ".chip.dashed 虚线描边"],
    [/\.cselect\.dashed\{([^}]*)\}/,     ".cselect.dashed 虚线描边"],
    [/\.btn-ghost\{([^}]*)\}/,           ".btn-ghost 危险按钮描边"],
    [/\.emptytxt \.go\{([^}]*)\}/,       ".emptytxt .go 空态 CTA 描边"],
    [/\.modal input\{([^}]*)\}/,         ".modal input 弹窗输入框描边"],
    [/\.row\{([^}]*)\}/,                 ".row 表单输入框下划线"]
  ];
  const bad = [], missing = [];
  for (const [re, name] of RULES){
    const m = src.match(re);
    if (!m){ missing.push(name); continue; }
    const c = colorIn(m[1]);
    if (!c){ missing.push(name + "（未找到描边色声明）"); continue; }
    const r = ratio(c, "#FFFFFF");
    if (r < 3.0) bad.push(name + " " + c + " = " + r.toFixed(2) + ":1");
  }""",
        r"""  // ⚠️ **必须逐个底色验**（交互师第十轮 🟡-3）：原实现只验白底，
  //   而 `--line-input` 在白底上 3.03（达标）、在 `.row.active` 的底色 `#FAFCFB` 上只有 **2.94**（不达标）→ 漏检。
  //   → 矩阵是**显式列出**的（不是「扫出所有底色」）—— 后者会在原型改版时静默漏掉新底色。
  const RULES = [
    [/\.chip\.dashed\{([^}]*)\}/,        ".chip.dashed 虚线描边",      ["#FFFFFF"]],
    [/\.cselect\.dashed\{([^}]*)\}/,     ".cselect.dashed 虚线描边",   ["#FFFFFF"]],
    [/\.btn-ghost\{([^}]*)\}/,           ".btn-ghost 危险按钮描边",     ["#FFFFFF"]],
    [/\.emptytxt \.go\{([^}]*)\}/,       ".emptytxt .go 空态 CTA 描边", ["#FFFFFF"]],
    [/\.modal input\{([^}]*)\}/,         ".modal input 弹窗输入框描边", ["#FFFFFF"]],
    // ⚠️ 表单下划线会出现在**选中态行**（`.row.active` 底色 #FAFCFB）上 → 两个底色都要过
    [/\.row\{([^}]*)\}/,                 ".row 表单输入框下划线",       ["#FFFFFF", "#FAFCFB"]]
  ];
  const bad = [], missing = [];
  for (const [re, name, bgs] of RULES){
    const m = src.match(re);
    if (!m){ missing.push(name); continue; }
    const c = colorIn(m[1]);
    if (!c){ missing.push(name + "（未找到描边色声明）"); continue; }
    for (const bg of bgs){
      const r = ratio(c, bg);
      if (r < 3.0) bad.push(name + " " + c + " on " + bg + " = " + r.toFixed(2) + ":1");
    }
  }""",
    ),
    (
        r"""  assert(bad.length === 0, "这些描边色低于 3:1（作为控件识别线索的边界，WCAG 1.4.11）：" + bad.join(" / "));""",
        r"""  assert(bad.length === 0, "这些描边色在其出现的底色上低于 3:1（作为控件识别线索的边界，WCAG 1.4.11）：" + bad.join(" / "));
  // ⚠️ 受管色值清单必须与 PRD §13 DoD 59① 一致（压深后是 #789686，不再是 #7D9B8B）
  assert(prd.indexOf("#789686") >= 0, "DoD 59① 必须写明压深后的受管色值 #789686");
  assert(prd.indexOf("所有出现底色上均 ≥3:1") >= 0, "DoD 59① 必须写明「所有出现底色上均 ≥3:1」（不只白底）");""",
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
