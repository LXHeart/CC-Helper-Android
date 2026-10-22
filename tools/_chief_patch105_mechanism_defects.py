# -*- coding: utf-8 -*-
"""patch105 —— 测试官第十一轮：验收机制自身的四条缺陷

【本 patch 修的东西】
1. **🟠 R-2（🔴 级影响）：DoD 62 的第二条断言 `assert(badSeq.length === 0)` 结构上不可能失败**
   —— `assert()` 失败即抛异常 → 第一条（`seq.length <= 1`）在 `seq.length > 1` 时已抛出，
   第二条永远走不到；`seq.length <= 1` 时过滤条件恒假 → `badSeq` 恒空 → **恒真**。
   而它**计入 DoD 62 的成功断言数** → 让「每条 DoD 至少有一条成功断言」这条判据失真。
   → 修法：**两条合并成一条**（语义不丢，也不再有走不到的断言）。
2. **🟠 R-3：恒真扫描器的负向对照一条多行样本都没有**
   → 块注释状态机的「进入」/「退出」两条分支改坏后自检**仍全绿**（实测 W-C / W-D）。
   → 修法：补两条**多行**样本（进入分支必须不检出 / 退出分支必须检出第 3 行）。
3. **🟡 R-6：`visibleHTMLOf` 把 HTML5 的合法空注释 `<!-->` 当成未闭合注释，吞掉其后全部内容**
   （浏览器实测：`<p>可见</p><!-->后面还有内容` 里「后面还有内容」**是可见的**）。
   → 修法：第二段正则加负向断言 `(?!>)`；负向对照补样本 D。
4. **🟡 R-7：恒真扫描器把 `assert(1 === n)` / `assert(true === flag)` 误报为恒真**
   → 正则要求 `true|1` 后**紧跟 `,` 或 `)`**（整个第一参数就是字面量）；
     反向对照补这两条样本。
5. **🟠 R-5：M60 与 M5 逐字节相同**（63 条实际只有 62 条互异变异）
   → 修法：把 M60 换成一条**真正未覆盖**的变异（§2.2 重新出现秒数）；
     **并给变异器加一条自检**：清单内不得存在 `(file, from, to)` 相同的两条。
"""
import io
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SC = os.path.join(ROOT, "tools", "selfcheck.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")


def rep1(src, old, new, tag):
    c = src.count(old)
    if c == 0:
        sys.stderr.write("WARN rep 未命中：%s → %s\n" % (tag, old[:60].replace("\n", "\\n")))
        return src
    if c > 1:
        sys.stderr.write("MISS %s：命中 %d 次（歧义）\n" % (tag, c))
        sys.exit(1)
    return src.replace(old, new, 1)


def post_sc(src):
    # --- R-2：合并两条断言 ---
    src = rep1(
        src,
        "  const badSeq = seq.filter(v => v === true && seq.length > 1);\n"
        "  assert(seq.length <= 1,\n"
        "         \"上报 analytics_toggle 时不得临时改写 DB.analytics（先置 true 再置回 = 改用户状态去凑上报），\" +\n"
        "         \"实际赋值序列：\" + JSON.stringify(seq));\n"
        "  assert(badSeq.length === 0, \"不得出现中间态 true\");\n",
        "  const badSeq = seq.filter(v => v === true && seq.length > 1);\n"
        "  // ⚠️ **两条必须合并成一条**（测试官第十一轮 🔴R-2）：\n"
        "  //   原来的第二条 `assert(badSeq.length === 0)` **结构上不可能失败** ——\n"
        "  //   `assert()` 失败即抛异常 → 第一条（`seq.length <= 1`）在 `seq.length > 1` 时已经抛出，\n"
        "  //   第二条**永远执行不到**；`seq.length <= 1` 时过滤条件 `seq.length > 1` 恒假 → `badSeq` 恒空 → 第二条恒真。\n"
        "  //   → 它还**计入 DoD 62 的成功断言数** → 让「每条 DoD 至少有一条成功断言」这条判据失真。\n"
        "  //   → 合并后语义不丢（中间态 true 仍被禁止），且不再有走不到的断言。\n"
        "  assert(seq.length <= 1 && badSeq.length === 0,\n"
        "         \"上报 analytics_toggle 时不得临时改写 DB.analytics（先置 true 再置回 = 改用户状态去凑上报），\" +\n"
        "         \"实际赋值序列：\" + JSON.stringify(seq));\n",
        "SC-DoD62合并断言",
    )
    # --- R-6：visibleHTMLOf 排除 `<!-->` ---
    src = rep1(
        src,
        "    .replace(/<!--[\\s\\S]*$/g, \"\");",
        "    // ⚠️ **必须排除 HTML5 的合法空注释 `<!-->`**（测试官第十一轮 🟡R-6）：\n"
        "    //   浏览器把 `<!-->` 当成**一条完整的空注释**，其后内容照常呈现；\n"
        "    //   原来的正则会把它当「未闭合注释」→ **吞掉其后全部内容** →\n"
        "    //   用户实际看得见的内容被判成「不存在」→ 断言假红（假红比假绿危险）。\n"
        "    .replace(/<!--(?!>)[\\s\\S]*$/g, \"\");",
        "SC-visibleHTMLOf空注释",
    )
    # --- R-6 负向对照样本 D ---
    src = rep1(
        src,
        "  // 样本 C：无注释时不得改动内容\n"
        "  assert(visibleHTMLOf(\"<p>干净</p>\") === \"<p>干净</p>\", \"无注释时不得改动内容\");\n",
        "  // 样本 C：无注释时不得改动内容\n"
        "  assert(visibleHTMLOf(\"<p>干净</p>\") === \"<p>干净</p>\", \"无注释时不得改动内容\");\n"
        "  // 样本 D：**HTML5 的合法空注释 `<!-->`**（测试官第十一轮 🟡R-6）——\n"
        "  //   浏览器把它当一条**完整的空注释**，其后内容照常呈现 → 不得被吞。\n"
        "  const emptyComment = \"<p>可见</p><!-->后面还有内容\";\n"
        "  const out3 = visibleHTMLOf(emptyComment);\n"
        "  assert(out3.indexOf(\"后面还有内容\") >= 0,\n"
        "         \"`<!-->` 是 HTML5 的合法空注释，其后内容**必须保留**（浏览器实测可见），实际输出：\" + out3);\n",
        "SC-visibleHTMLOf样本D",
    )
    # --- R-7：恒真正则要求整个第一参数 ---
    src = rep1(
        src,
        "    if (/assert\\s*\\(\\s*\\(?\\s*(?:true|1)\\b/.test(out)) taut.push(i + 1);",
        "    // ⚠️ **字面量必须是**整个第一个参数**（后面紧跟 `,` 或 `)`）——\n"
        "    //   否则 `assert(1 === n, \"x\")` / `assert(true === flag, \"x\")` 这类\n"
        "    //   **完全合法**的断言会被误报为恒真（测试官第十一轮 🟡R-7）→\n"
        "    //   整个自检被自己的「反假绿」机制卡死，且报错信息会把人引向「哪里写错了」。\n"
        "    if (/assert\\s*\\(\\s*\\(?\\s*(?:true|1)\\s*(?=[),])/.test(out)) taut.push(i + 1);",
        "SC-恒真正则",
    )
    # --- R-3 + R-7：负向对照补样本 ---
    src = rep1(
        src,
        "  const mustNot = [\n"
        "    ['assert(a === b, \"x\");',           \"assert(a === b)\"],\n"
        "    ['assert(x.length > 0, \"x\");',      \"assert(表达式)\"],\n"
        "    ['assert(v === \"占位\", \"x\");',      'assert(v === \"占位\")（字面量不是整个第一参数）']\n"
        "  ];\n"
        "  for (const [sample, label] of mustNot){\n"
        "    const hit = findTautAssertions([sample]);\n"
        "    assert(hit.length === 0, \"恒真扫描器误报了「\" + label + \"」：\" + sample);\n"
        "  }\n",
        "  const mustNot = [\n"
        "    ['assert(a === b, \"x\");',           \"assert(a === b)\"],\n"
        "    ['assert(x.length > 0, \"x\");',      \"assert(表达式)\"],\n"
        "    ['assert(v === \"占位\", \"x\");',      'assert(v === \"占位\")（字面量不是整个第一参数）'],\n"
        "    // ⚠️ **字面量开头但不是整个第一参数**（测试官第十一轮 🟡R-7）：\n"
        "    ['assert(1 === n, \"x\");',           \"assert(1 === n)\"],\n"
        "    ['assert(1 === arr.length, \"x\");',  \"assert(1 === arr.length)\"],\n"
        "    ['assert(true === flag, \"x\");',     \"assert(true === flag)\"]\n"
        "  ];\n"
        "  for (const [sample, label] of mustNot){\n"
        "    const hit = findTautAssertions([sample]);\n"
        "    assert(hit.length === 0, \"恒真扫描器误报了「\" + label + \"」：\" + sample);\n"
        "  }\n"
        "  // ⚠️ **必须有多行样本**（测试官第十一轮 🟠R-3）：\n"
        "  //   原来 9 条样本**全部单行** → 块注释状态机的「进入」/「退出」两条分支\n"
        "  //   改坏后自检**仍全绿**（实测 W-C / W-D）—— 探针行为是对的，只是没东西钉住它。\n"
        "  // 样本 D：跨行块注释**里面**的 assert(true) → **不得**被检出（进入分支坏了 → 假红）\n"
        "  const multiIn = ['/*', '  assert(true, \"x\");', '*/'];\n"
        "  assert(findTautAssertions(multiIn).length === 0,\n"
        "         \"跨行块注释里的 assert(true) 不得被判恒真（块注释状态机的『进入』分支坏了）\");\n"
        "  // 样本 E：块注释**闭合之后**的 assert(true) → **必须**被检出（退出分支坏了 → 整文件被吞成注释）\n"
        "  const multiOut = ['/*', '*/', 'assert(true, \"x\");'];\n"
        "  const hitOut = findTautAssertions(multiOut);\n"
        "  assert(hitOut.length === 1 && hitOut[0] === 3,\n"
        "         \"块注释闭合之后的 assert(true) 必须被检出（第 3 行），实际：\" + JSON.stringify(hitOut));\n",
        "SC-恒真负向对照",
    )
    return src


def post_mut(src):
    # --- R-5：M60 换成一条真正未覆盖的变异 ---
    old_m60 = ('    id: "M60",\n'
               '    desc: "DoD 12：提醒档位判读改回子串匹配（档位去重失效）",\n'
               '    file: "prototype/index.html",\n'
               '    from: "return String(bits).split(\\"|\\").includes(ch);",\n'
               '    to:   "return String(bits).indexOf(ch) >= 0;"')
    new_m60 = ('    id: "M60",\n'
               '    desc: "DoD 54：§2.2 重新出现秒数（DoD 54 的扫区间补了 §2.1/§2.2，这条守住它）",\n'
               '    file: "docs/PRD.md",\n'
               '    from: "| S1 | 超市买回一堆酸奶，临睡前集中录入（**前提是包装都还在手边**） |",\n'
               '    to:   "| S1 | 超市买回一堆酸奶，临睡前花 2 分钟录入（≈ 8 件 × 15 秒，**前提是包装都还在手边**） |"')
    src = rep1(src, old_m60, new_m60, "MUT-M60")

    # --- R-5：变异器加「清单内不得有完全重复的条目」自检 ---
    if "变异清单存在**完全重复**的条目" in src:
        return src
    anchor = 'const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "expiry-mutation-"));'
    block = ('// ⚠️ **清单内不得存在 (file, from, to) 完全相同的两条**（测试官第十一轮 🟠R-5）——\n'
             '//   重复条目 = **覆盖条数虚高**（实际互异变异比清单条数少），\n'
             '//   且会让「本轮新增 N 条变异」的口径失真（实测 M60 与 M5 逐字节相同）。\n'
             '{\n'
             '  const seen = new Map();\n'
             '  const dups = [];\n'
             '  for (const m of MUTATIONS){\n'
             '    const key = m.file + "\\u0000" + m.from + "\\u0000" + m.to;\n'
             '    if (seen.has(key)) dups.push(m.id + " 与 " + seen.get(key));\n'
             '    else seen.set(key, m.id);\n'
             '  }\n'
             '  if (dups.length){\n'
             '    console.log("✗ 变异清单存在**完全重复**的条目（覆盖条数虚高）：" + dups.join(" / "));\n'
             '    process.exit(1);\n'
             '  }\n'
             '}\n\n')
    src = rep1(src, anchor, block + anchor, "MUT-重复自检")
    return src


if __name__ == "__main__":
    apply_with_dep(SC, [], "patch105-self", post=post_sc)
    apply_with_dep(MUT, [], "patch105-mut", post=post_mut)
    print("--- patch105 done ---")
