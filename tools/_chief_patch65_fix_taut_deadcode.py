# -*- coding: utf-8 -*-
"""第二十五批：修「字符串字面量恒真判据是死代码」这个真 bug。

【发现方式】patch64 给恒真扫描器配了**负向对照**（喂已知坏样本，必须被抓出来）——
    负向对照立刻变红：
        【检测器负向对照】恒真扫描器必须抓出已知坏样本（M45/M47 的对照）
        → 恒真扫描器漏检了「assert("占位")」：assert("占位", "x");

【根因 —— 这是一个「判据写了但永远打不着」的死代码】
    扫描器在匹配前会**把字符串字面量整体抹成空格**（为了不让 `assert(true)` 出现在
    字符串/注释里时被误判）。但它抹的是**连引号一起抹**：

        const c = line[j];
        if (c === '"' || c === "'" || c === "`"){
          ...
          out += " ".repeat(stop - j);        // ← 连引号一起抹掉了

    于是 `assert("占位", "x")` 抹完变成 `assert(       , "x")` ——
    **引号没了** → 后面那条判字符串字面量的正则
        /assert\s*\(\s*\(?\s*["'][^"']+["']\s*\)?\s*[,)]/
    **永远不可能命中** → 它是一条死代码。

    ⚠️ 这解释了 M47 为什么一直漏网：
        M47 变异 = 「删掉字符串形态判据」→ 删掉一条**本来就打不着的**分支
        → 自检当然不会变红 → 变异漏网。
        **当时被误判成「这条变异方向有问题」，其实是「被变异的判据是死代码」。**
        → 教训：**一条变异漏网，有两种可能：① 断言写漏了；② 被变异的判据本身是死代码。**
          必须先排除②再判定①，否则会改错地方（把正确的判据删掉）。

【修法】抹字符串时**保留引号**、只抹内容：
        out += c + " ".repeat(Math.max(0, stop - j - 2)) + c;
    → `assert("占位", "x")` 变成 `assert("     ", "x")` → 引号还在 → 判据能命中。

【为什么保留引号是安全的】
    判据要求「字面量是**整个第一个参数**」（后面紧跟 `,` 或 `)`）：
        assert("占位", "x")     → 命中 ✓（第一个参数就是字符串字面量）
        assert(v === "占位", 1) → 不命中 ✓（字面量只是表达式的一部分）
        assert("a" === b, "x")  → 不命中 ✓
    而 `assert("note" in saved.items[0], "…")`（自检里真实存在的一行）→
        抹完是 `assert("     " in saved.items[0], "…")` → 后面跟的是 ` in ` 不是 `,`/`)` → 不命中 ✓
    → 保留引号**不会**造成假红。

【顺带】保留引号后，M47 变成一条**真的**变异（删掉一条活着的判据 → 负向对照变红）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")

SELF_REPS = [
    (
        r"""        const stop = Math.min(k + 1, line.length);
        out += " ".repeat(stop - j);
        j = stop; continue;""",
        r"""        const stop = Math.min(k + 1, line.length);
        // ⚠️ 抹字符串时必须**保留引号**、只抹内容（Chief 第二十五批）——
        //   原来连引号一起抹（`" ".repeat(stop - j)`），于是 `assert("占位", "x")`
        //   变成 `assert(       , "x")` → 引号没了 → 「字符串字面量形态」那条判据
        //   **永远不可能命中** → 它是一条死代码。
        //   而这正是 M47（删掉字符串形态判据）一直漏网的真正原因 ——
        //   被删的是一条本来就打不着的分支，自检当然不会变红。
        //   → 教训：一条变异漏网有两种可能：① 断言写漏了；② **被变异的判据本身是死代码**。
        //     必须先排除②再判定①，否则会把正确的判据删掉。
        // ⚠️ 保留引号是安全的：判据要求「字面量是**整个第一个参数**」（后面紧跟 `,` 或 `)`），
        //   所以 `assert(v === "占位", 1)` / `assert("a" === b, "x")` 都不会命中。
        out += c + " ".repeat(Math.max(0, stop - j - 2)) + c;
        j = stop; continue;""",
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
