# -*- coding: utf-8 -*-
"""第二十五批（续）：修 M46 负向对照的**样本设计缺陷**。

【现象】M46（把闭合注释的剥离改成 NOTHING）打上后，自检**全绿** → 变异漏网。

【根因 —— 负向对照的样本同时踩中了「两条剥离规则」，互相掩护】
    剥离器有两段：
        ① .replace(/<!--[\\s\\S]*?-->/g, "")   ← 剥**闭合**注释
        ② .replace(/<!--[\\s\\S]*$/g, "")        ← 兜底剥**未闭合**注释（吞到末尾）
    样本 = "<p>可见内容</p><!-- 还没有物品 --><span>还有别的</span>"
    把 ① 删掉后，残留的 `<!--` 被 ② 整段吞掉 → 输出 = "<p>可见内容</p>"
    → 里面**根本没有**「还没有物品」→ 负向对照的 includes 断言**反而通过**。

    ⚠️ 这是一条**负向对照自身的假绿**：它看起来在测「能不能剥掉注释里的字面量」，
       实际测的是「输出里有没有那个字面量」—— 而当剥离器**过度剥离**（吞得更多）时，
       它同样会「通过」。
    → **过度剥离（假阴性）也要被抓**，否则判据从「剥太少」改成「剥太多」会漏网。

【修法】样本必须让两条规则**各自独占**一条路径：
    · 样本 A（只踩闭合注释）：`"<!-- 还没有物品 -->后面还有内容"`
        → 剥 ① 之后还剩 `"后面还有内容"`（**非空**）
        → 若 ① 被删，② 会把 `<!--` 到末尾全吞 → 输出 = ""（**空**）
        → 判据：必须**既不含该字面量、又不为空** → ① 被删时输出为空 → 变红 ✓
    · 样本 B（只踩未闭合注释）：`"<p>可见</p><!-- 还没有物品"`
        → ② 兜底吞到末尾 → 输出 = "<p>可见</p>"
        → 若 ② 被删 → 输出含字面量 → 变红 ✓（已有）

    ⚠️ 关键：判据要同时检查「字面量不在」和「**内容没被过度吞掉**」。
       只查字面量不在 → 过度剥离也会通过（这正是原来的洞）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    (
        r"""check("【检测器负向对照】visibleHTMLOf 必须剥掉注释里的字面量（M46 的对照）", () => {
  const dirty = "<p>可见内容</p><!-- 还没有物品 --><span>还有别的</span>";
  const out = visibleHTMLOf(dirty);
  assert(out.indexOf("还没有物品") < 0, "注释里的字面量必须被剥掉，实际输出：" + out);
  assert(out.indexOf("可见内容") >= 0, "可见内容必须保留，实际输出：" + out);
  // ⚠️ 未闭合注释同样要剥（测试官第十轮 🔴R2）：它会吞掉后续全部内容
  const unclosed = "<p>可见内容</p><!-- 还没有物品";
  assert(visibleHTMLOf(unclosed).indexOf("还没有物品") < 0, "未闭合注释必须被剥掉");
});""",
        r"""check("【检测器负向对照】visibleHTMLOf 必须剥掉注释里的字面量（M46 的对照）", () => {
  // ⚠️ 样本必须让「闭合注释」与「未闭合注释」**各自独占一条剥离规则**，否则互相掩护。
  //   原来用一个样本同时含闭合与未闭合：把闭合剥离删掉后，残留的 `<!--` 被未闭合兜底
  //   整段吞掉 → 输出里**根本没有**那个字面量 → 判据反而通过 → 变异漏网。
  //   → 负向对照要同时防两种坏法：**剥太少**（字面量还在）与**剥太多**（内容被吞空）。
  // 样本 A：只踩闭合注释 —— 剥掉后必须**还剩下后面的内容**（证明不是整段吞空）
  const dirty = "<!-- 还没有物品 -->后面还有内容";
  const out = visibleHTMLOf(dirty);
  assert(out.indexOf("还没有物品") < 0, "闭合注释里的字面量必须被剥掉，实际输出：" + out);
  assert(out.indexOf("后面还有内容") >= 0, "闭合注释后面的内容必须保留（不能整段吞空），实际输出：" + out);
  // 样本 B：只踩未闭合注释 —— 未闭合注释在 HTML 语义下会吞掉其后全部内容（测试官第十轮 🔴R2）
  const unclosed = "<p>可见内容</p><!-- 还没有物品";
  const out2 = visibleHTMLOf(unclosed);
  assert(out2.indexOf("还没有物品") < 0, "未闭合注释必须被剥掉，实际输出：" + out2);
  assert(out2.indexOf("可见内容") >= 0, "未闭合注释前面的内容必须保留，实际输出：" + out2);
  // 样本 C：无注释时不得改动内容
  assert(visibleHTMLOf("<p>干净</p>") === "<p>干净</p>", "无注释时不得改动内容");
});""",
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
