# -*- coding: utf-8 -*-
"""第二十四批：给 4 个「检测器」配负向对照，堵住 M45–M49 漏网。

【现象】mutation-check.js 语法修好后（patch63），49 条变异里 **5 条机制侧变异全部漏网**：
    M45 恒真正则只认 true      M46 visibleHTML 不剥注释
    M47 恒真字符串形态判据被删 M48 对账器不检出零成功断言的 DoD
    M49 热区 EXEMPT 改前缀匹配

【根因 —— 变异测试里一个隐蔽但致命的结构性问题】
    这 5 条变异改的是**检测器本身**，而不是产品实现。
    而「检测器被削弱」在语义上是**正确的**（削弱后的检测器仍然不会误报），
    所以**没有任何针对产品行为的断言会因此变红** → 变异漏网 → 看起来像「断言写漏了」。

    错误做法：把这 5 条变异删掉或改方向（那是掩盖问题）。
    正确做法：**给每个检测器配一份负向对照**（negative control）——
        用**已知的坏样本**去测检测器，断言「检测器必须把它抓出来」。

    这跟医学检验的思路一致：
        测「检验方法有没有病」不能只看「好样本测出来是好的」
        （那是**灵敏度**为 0 的检验），必须喂**坏样本**看它是否报警。

【具体做法】把 4 个检测器从「内联在 check 里」抽成**纯函数**（可被单独喂样本）：
    ① findTautAssertions(lines)  —— 恒真断言扫描器
    ② visibleHTMLOf(html)        —— 剥 HTML 注释
    ③ isExempt(sel, EXEMPT)      —— 热区豁免匹配
    ④ coverageGaps(reg, max, manual) —— 找出「未登记 / 零成功断言」的 DoD

【为什么必须抽成纯函数】
    检测器若内联在 check 里，就没法在「不改动产品状态」的前提下单独喂样本 ——
    只能靠真跑一遍全量流程，那既慢又不可控（且状态会被前面的用例污染）。
    抽成纯函数后，负向对照可以**独立于产品状态**运行，且能精确定位「检测器坏了」。

【变异目标同步】M45/M47/M48/M49 的 from 串随抽取而变化 → 必须同步更新，
    否则变异会「没打上」而被判失败（变异器的设计是「没打上 = 失败」，不是静默跳过）。
    另新增 M50：破坏运行时断言计数器 → 整条「至少一条成功断言」链路会变红。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

# ============================================================
# selfcheck.js
# ============================================================

SELF_REPS = [
    # ---- rep 1：抽 visibleHTMLOf（剥注释的纯函数）+ 负向对照 ----
    (
        r"""function visibleHTML(){
  // ⚠️ **两段式剥注释**：先剥闭合的 `<!-- … -->`，再剥**残留的未闭合注释** `<!-- …$`。
  //   只剥闭合的话，`<p><!-- 还没有物品</p>`（编辑时删掉注释尾比写注释更常见）
  //   能把字面量藏起来 → 断言照样绿，而用户看到的是空段落（测试官第十轮 🔴R2）。
  //   未闭合注释在 HTML 语义下会吞掉其后全部内容，所以这里直接吞到末尾 —— 与浏览器行为一致。
  return String(viewport["innerHTML"])
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/<!--[\s\S]*$/g, "");
}""",
        r"""/**
 * 剥掉 HTML 注释 —— **纯函数**（入参是 html 字符串，不是 viewport）。
 * ⚠️ 为什么抽成纯函数（Chief 第二十四批）：变异 M46「visibleHTML 不剥注释」属于
 *   **削弱检测器**的变异 —— 削弱后的检测器仍然不误报，所以**没有任何产品行为断言会变红**
 *   → 变异漏网 → 看起来像「断言写漏了」，实际是「没人测检测器本身」。
 *   抽成纯函数后才能给它配**负向对照**：喂一段「注释里藏着字面量」的坏样本，
 *   断言「必须剥掉」—— 检测器一旦被削弱，这条对照立刻变红。
 */
function visibleHTMLOf(html){
  // ⚠️ **两段式剥注释**：先剥闭合的 `<!-- … -->`，再剥**残留的未闭合注释** `<!-- …$`。
  //   只剥闭合的话，`<p><!-- 还没有物品</p>`（编辑时删掉注释尾比写注释更常见）
  //   能把字面量藏起来 → 断言照样绿，而用户看到的是空段落（测试官第十轮 🔴R2）。
  //   未闭合注释在 HTML 语义下会吞掉其后全部内容，所以这里直接吞到末尾 —— 与浏览器行为一致。
  return String(html)
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/<!--[\s\S]*$/g, "");
}

check("【检测器负向对照】visibleHTMLOf 必须剥掉注释里的字面量（M46 的对照）", () => {
  const dirty = "<p>可见内容</p><!-- 还没有物品 --><span>还有别的</span>";
  const out = visibleHTMLOf(dirty);
  assert(out.indexOf("还没有物品") < 0, "注释里的字面量必须被剥掉，实际输出：" + out);
  assert(out.indexOf("可见内容") >= 0, "可见内容必须保留，实际输出：" + out);
  // ⚠️ 未闭合注释同样要剥（测试官第十轮 🔴R2）：它会吞掉后续全部内容
  const unclosed = "<p>可见内容</p><!-- 还没有物品";
  assert(visibleHTMLOf(unclosed).indexOf("还没有物品") < 0, "未闭合注释必须被剥掉");
});

function visibleHTML(){
  return visibleHTMLOf(viewport["innerHTML"]);
}""",
    ),

    # ---- rep 2：内联恒真扫描改为调用纯函数 ----
    (
        r"""  const taut = [];
  {
    const lines = self.split("\n");
    let inBlock = false;
    for (let i = 0; i < lines.length; i++){
      const line = lines[i];
      let out = "", j = 0;
      while (j < line.length){
        if (inBlock){
          const end = line.indexOf("*/", j);
          if (end < 0){ j = line.length; break; }
          inBlock = false; j = end + 2; continue;
        }
        if (line.startsWith("//", j)) break;
        if (line.startsWith("/*", j)){ inBlock = true; j += 2; continue; }
        const c = line[j];
        if (c === '"' || c === "'" || c === "`"){
          const q = c; let k = j + 1;
          while (k < line.length){
            if (line[k] === "\\"){ k += 2; continue; }
            if (line[k] === q) break;
            k++;
          }
          const stop = Math.min(k + 1, line.length);
          out += " ".repeat(stop - j);
          j = stop; continue;
        }
        out += c; j++;
      }
      // ⚠️ 恒真形态有**四类**（测试官第十轮 🔴R1 补齐后）：
      //   ① assert(true) ② assert((true)) ③ assert (true)（assert 与括号间有空格）
      //   ④ assert("占位") —— **非空字符串字面量**同样是恒真，且运行时登记会把它计成「一条成功断言」
      //      → 既骗过恒真扫描、又骗过「每条 DoD 至少有一条成功断言」的对账。
      //   ⚠️ 字面量必须是**整个第一个参数**（后面紧跟 `,` 或 `)`）——
      //      否则 assert("a" === b) 这类合法断言会被误判成恒真。
      if (/assert\s*\(\s*\(?\s*(?:true|1)\b/.test(out)) taut.push(i + 1);
      else if (/assert\s*\(\s*\(?\s*["'][^"']+["']\s*\)?\s*[,)]/.test(out)) taut.push(i + 1);
    }
  }
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1) / assert((true))，行号：" + taut.join(","));""",
        r"""  const taut = findTautAssertions(self);
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1) / assert((true))，行号：" + taut.join(","));""",
    ),

    # ---- rep 3：插入 findTautAssertions 纯函数 + 负向对照 ----
    (
        r"""check("DoD 编号解析器本身可用（合成样本自检，不依赖真实 PRD）", () => {""",
        r"""/**
 * 恒真断言扫描器 —— **纯函数**（入参是源码行数组）。
 * ⚠️ 为什么抽成纯函数（Chief 第二十四批）：
 *   变异 M45「恒真正则只认 true」与 M47「删掉字符串形态判据」都是**削弱检测器**的变异 ——
 *   削弱后的扫描器仍然不会误报，**没有任何产品行为断言会因此变红** → 变异漏网。
 *   抽成纯函数后可以喂**已知的坏样本**，断言「必须被抓出来」——
 *   这就是**灵敏度**检测：只测好样本等于没测（灵敏度为 0 的检验毫无价值）。
 */
function findTautAssertions(lines){
  const taut = [];
  let inBlock = false;
  for (let i = 0; i < lines.length; i++){
    const line = lines[i];
    let out = "", j = 0;
    while (j < line.length){
      if (inBlock){
        const end = line.indexOf("*/", j);
        if (end < 0){ j = line.length; break; }
        inBlock = false; j = end + 2; continue;
      }
      if (line.startsWith("//", j)) break;
      if (line.startsWith("/*", j)){ inBlock = true; j += 2; continue; }
      const c = line[j];
      if (c === '"' || c === "'" || c === "`"){
        const q = c; let k = j + 1;
        while (k < line.length){
          if (line[k] === "\\"){ k += 2; continue; }
          if (line[k] === q) break;
          k++;
        }
        const stop = Math.min(k + 1, line.length);
        out += " ".repeat(stop - j);
        j = stop; continue;
      }
      out += c; j++;
    }
    // ⚠️ 恒真形态有**四类**（测试官第十轮 🔴R1 补齐后）：
    //   ① assert(true) ② assert((true)) ③ assert (true)（assert 与括号间有空格）
    //   ④ assert("占位") —— **非空字符串字面量**同样是恒真，且运行时登记会把它计成「一条成功断言」
    //      → 既骗过恒真扫描、又骗过「每条 DoD 至少有一条成功断言」的对账。
    //   ⚠️ 字面量必须是**整个第一个参数**（后面紧跟 `,` 或 `)`）——
    //      否则 assert("a" === b) 这类合法断言会被误判成恒真。
    if (/assert\s*\(\s*\(?\s*(?:true|1)\b/.test(out)) taut.push(i + 1);
    else if (/assert\s*\(\s*\(?\s*["'][^"']+["']\s*\)?\s*[,)]/.test(out)) taut.push(i + 1);
  }
  return taut;
}

check("【检测器负向对照】恒真扫描器必须抓出已知坏样本（M45/M47 的对照）", () => {
  // ⚠️ 每条都是**已知会构成恒真**的样本 → 扫描器必须**逐条**报出来。
  //   若把 M45（只认 true）或 M47（删字符串形态）打进来，这两条会漏检 → 本对照变红。
  const must = [
    ['assert(true, "x");',              "assert(true)"],
    ['assert((true), "x");',            "assert((true))"],
    ['assert (true, "x");',             "assert (true)（有空格）"],
    ['assert(1, "x");',                 "assert(1)"],
    ['assert("占位", "x");',            'assert("占位")'],
    ['assert(("占位"), "x");',          'assert(("占位"))']
  ];
  for (const [sample, label] of must){
    const hit = findTautAssertions([sample]);
    assert(hit.length === 1, "恒真扫描器漏检了「" + label + "」：" + sample);
  }
  // ⚠️ 反向对照：**合法**断言不得被误报（否则是假红 —— 假红比假绿更危险）。
  const mustNot = [
    ['assert(a === b, "x");',           "assert(a === b)"],
    ['assert(x.length > 0, "x");',      "assert(表达式)"],
    ['assert(v === "占位", "x");',      'assert(v === "占位")（字面量不是整个第一参数）']
  ];
  for (const [sample, label] of mustNot){
    const hit = findTautAssertions([sample]);
    assert(hit.length === 0, "恒真扫描器误报了「" + label + "」：" + sample);
  }
  // ⚠️ 注释与字符串里的 assert(true) 不算恒真（自检自己的注释就写着 assert(true)）
  assert(findTautAssertions(['// assert(true, "注释里")']).length === 0, "注释里的 assert(true) 不得被判恒真");
  assert(findTautAssertions(['const s = "assert(true)";']).length === 0, "字符串里的 assert(true) 不得被判恒真");
});

check("DoD 编号解析器本身可用（合成样本自检，不依赖真实 PRD）", () => {""",
    ),

    # ---- rep 4：热区豁免改为调用纯函数 ----
    (
        r"""    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x + " ") === 0)) return false;""",
        r"""    if (isExempt(r.sel, EXEMPT)) return false;""",
    ),

    # ---- rep 5：插入 isExempt 纯函数 + 负向对照 ----
    (
        r"""check("月末 clamp：2026-01-31 + 1 月 = 2026-02-28", () => {""",
        r"""/**
 * 热区豁免匹配 —— **纯函数**。
 * ⚠️ 为什么抽成纯函数（Chief 第二十四批）：
 *   变异 M49「EXEMPT 改回前缀匹配」把 `sel.indexOf(x + " ")` 换成 `sel.indexOf(x)`，
 *   于是 `.itemish` 会被 `.item` 一起豁免 → **借一个豁免类名就能逃逸热区检查**。
 *   但这种削弱**不会让任何产品行为断言变红**（它只是放宽了豁免）→ 变异漏网。
 *   负向对照：EXEMPT 含 `.item` 时，'.itemish' 必须**不**豁免。
 */
function isExempt(sel, exempt){
  // ⚠️ EXEMPT 必须**精确匹配或后代组合**（`.item` / `.item .abody`）——
  //   不得用「前缀匹配」：`.itemish` 会被 `.item` 一起豁免掉 → 借一个豁免类名就能逃逸。
  return exempt.some(x => sel === x || sel.indexOf(x + " ") === 0);
}

check("【检测器负向对照】热区豁免不得用前缀匹配（M49 的对照）", () => {
  const EX = [".item", ".cal-cell.blank", ".cd-cell", ".switch"];
  assert(isExempt(".item", EX) === true, ".item 必须被豁免");
  assert(isExempt(".item .abody", EX) === true, ".item 的后代组合必须被豁免");
  assert(isExempt(".cal-cell.blank", EX) === true, ".cal-cell.blank 必须被豁免");
  // ⚠️ 反向对照：借前缀逃逸必须失败
  assert(isExempt(".itemish", EX) === false, ".itemish 不得被 .item 豁免（前缀匹配漏洞）");
  assert(isExempt(".switchx", EX) === false, ".switchx 不得被 .switch 豁免");
  assert(isExempt(".cd-cellx", EX) === false, ".cd-cellx 不得被 .cd-cell 豁免");
  assert(isExempt(".cal-cell.blankx", EX) === false, ".cal-cell.blankx 不得被豁免");
});

check("月末 clamp：2026-01-31 + 1 月 = 2026-02-28", () => {""",
    ),

    # ---- rep 6：覆盖对账改为调用纯函数 ----
    (
        r"""  const MANUAL = [33, 34, 47];   // 真机走查 / iOS 推送降级 / 小程序端首帧加载态 —— 只能人工验收
  const miss = [], weak = [];
  for (let n = 1; n <= max; n++){
    if (MANUAL.indexOf(n) >= 0) continue;
    if (!REG[n]){ miss.push(n); continue; }
    if (REG[n].asserts === 0) weak.push(n);
  }""",
        r"""  const MANUAL = [33, 34, 47];   // 真机走查 / iOS 推送降级 / 小程序端首帧加载态 —— 只能人工验收
  const gaps = coverageGaps(REG, max, MANUAL);
  const miss = gaps.miss, weak = gaps.weak;""",
    ),

    # ---- rep 7：插入 coverageGaps 纯函数 + 负向对照 ----
    (
        r"""check("DoD 编号解析器本身可用（合成样本自检，不依赖真实 PRD）", () => {""",
        r"""/**
 * DoD 覆盖缺口检测 —— **纯函数**。
 * ⚠️ 为什么抽成纯函数（Chief 第二十四批）：
 *   变异 M48「不检出零成功断言的 DoD」削弱的是**对账器本身** ——
 *   削弱后它依然不会误报（真实场景里每条 DoD 都恰好有成功断言），
 *   所以**没有任何产品行为断言会因此变红** → 变异漏网。
 *   负向对照：喂一份「登记过但零成功断言」的假 registry → 必须被报出来。
 */
function coverageGaps(registry, max, manual){
  const miss = [], weak = [];
  for (let n = 1; n <= max; n++){
    if (manual.indexOf(n) >= 0) continue;
    if (!registry[n]){ miss.push(n); continue; }
    if (registry[n].asserts === 0) weak.push(n);
  }
  return { miss: miss, weak: weak };
}

check("【检测器负向对照】覆盖对账器必须检出「未登记」与「零成功断言」（M48 的对照）", () => {
  // 负向样本 1：登记过但零条成功断言 → 必须报为 weak
  const g1 = coverageGaps({ 1: { asserts: 0 } }, 1, []);
  assert(g1.weak.length === 1 && g1.weak[0] === 1, "零成功断言的 DoD 必须被报为 weak，实际：" + JSON.stringify(g1));
  // 负向样本 2：根本没登记 → 必须报为 miss
  const g2 = coverageGaps({}, 1, []);
  assert(g2.miss.length === 1 && g2.miss[0] === 1, "未登记的 DoD 必须被报为 miss，实际：" + JSON.stringify(g2));
  // 反向对照：一切正常时不得报缺口（否则是假红）
  const g3 = coverageGaps({ 1: { asserts: 3 } }, 1, []);
  assert(g3.miss.length === 0 && g3.weak.length === 0, "正常登记不得报缺口，实际：" + JSON.stringify(g3));
  // 反向对照：MANUAL 清单里的必须被跳过（人工验收项没有自动断言）
  const g4 = coverageGaps({}, 1, [1]);
  assert(g4.miss.length === 0 && g4.weak.length === 0, "MANUAL 清单必须被跳过，实际：" + JSON.stringify(g4));
});

check("DoD 编号解析器本身可用（合成样本自检，不依赖真实 PRD）", () => {""",
    ),

    # ---- rep 8：关键标识清单加入新纯函数 ----
    (
        r"""  for (const fn of ["visibleHTML", "resetEmptyLedger", "toastSeq", "lastToast", "clearToasts", "parseDoDNumbers"]){""",
        r"""  for (const fn of ["visibleHTML", "resetEmptyLedger", "toastSeq", "lastToast", "clearToasts",
                      "parseDoDNumbers", "visibleHTMLOf", "findTautAssertions", "isExempt", "coverageGaps"]){""",
    ),
]

# ============================================================
# mutation-check.js：M45/M47/M48/M49 的目标随抽取而变化 → 同步更新；另加 M50
# ============================================================
MUT_REPS = [
    # M45：恒真正则只认 true
    (
        r'''    from: "      if (/assert\\s*\\(\\s*\\(?\\s*(?:true|1)\\b/.test(out)) taut.push(i + 1);",
    to:   "      if (/assert\\s*\\(\\s*\\(?\\s*true\\b/.test(out)) taut.push(i + 1);"''',
        r'''    from: "    if (/assert\\s*\\(\\s*\\(?\\s*(?:true|1)\\b/.test(out)) taut.push(i + 1);",
    to:   "    if (/assert\\s*\\(\\s*\\(?\\s*true\\b/.test(out)) taut.push(i + 1);"''',
    ),
    # M47：恒真字符串形态判据被删
    (
        r'''    from: "      else if (/assert\\s*\\(\\s*\\(?\\s*[\\"'][^\\"']+[\\"']\\s*\\)?\\s*[,)]/.test(out)) taut.push(i + 1);",
    to:   "      // （变异：字符串形态不再判恒真）"''',
        r'''    from: "    else if (/assert\\s*\\(\\s*\\(?\\s*[\\"'][^\\"']+[\\"']\\s*\\)?\\s*[,)]/.test(out)) taut.push(i + 1);",
    to:   "    // （变异：字符串形态不再判恒真）"''',
    ),
    # M48：改成「不检出零成功断言」→ 目标改为纯函数内部那一行
    (
        r'''    id: "M48",
    desc: "【机制侧】对账器删掉「每条 DoD 至少一条成功断言」判据（掏空断言也能算已覆盖）",
    file: "tools/selfcheck.js",
    from: "  assert(weak.length === 0, \\"这些 DoD 在运行时登记过、但零条断言成功执行（断言体可能恒真或未被触达）：\\" + weak.join(\\", \\"));",
    to:   "  // （变异：不再检查零断言的 DoD）"''',
        r'''    id: "M48",
    desc: "【机制侧】覆盖对账器不再检出「零成功断言」的 DoD（掏空断言也能算已覆盖）",
    file: "tools/selfcheck.js",
    from: "    if (registry[n].asserts === 0) weak.push(n);",
    to:   "    if (registry[n].asserts === -1) weak.push(n);"''',
    ),
    # M49：EXEMPT 改前缀匹配 → 目标改为纯函数内部那一行
    (
        r'''    id: "M49",
    desc: "【机制侧】热区 EXEMPT 改回前缀匹配（借豁免类名即可逃逸）",
    file: "tools/selfcheck.js",
    from: "    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x + \\" \\") === 0)) return false;",
    to:   "    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x) === 0)) return false;"''',
        r'''    id: "M49",
    desc: "【机制侧】热区 EXEMPT 改回前缀匹配（借豁免类名即可逃逸）",
    file: "tools/selfcheck.js",
    from: "  return exempt.some(x => sel === x || sel.indexOf(x + \\" \\") === 0);",
    to:   "  return exempt.some(x => sel === x || sel.indexOf(x) === 0);"''',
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
    apply(MUT, MUT_REPS, "MUT")
