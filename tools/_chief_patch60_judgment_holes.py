# -*- coding: utf-8 -*-
"""第二十批：修**验收机制自身**的洞（测试官第十轮 🔴R1–R4 + 技术官 🔴-1 + 🟡1 + 🟠S1 + 🟡Y1/Y2）

【测试官 🔴R1】恒真形态仍可绕过：非空字符串 / `assert` 与括号间有空格
  → 正则扩到：`assert` 与 `(` 之间允许空格；**纯字面量字符串**也算恒真；
    且字面量必须是**整个第一个参数**（后面紧跟 `,` 或 `)`），
    否则 `assert("a" === b)` 这类合法断言会被误判。

【测试官 🔴R2】`visibleHTML()` 剥不掉**未闭合**注释；且**同一函数重复定义两份**（补丁重复落地）
  → 剥注释改两段式（先剥闭合的，再剥残留未闭合的）；
  → 删掉重复定义，并**加一条断言锁住「关键标识只出现一次」**。

【测试官 🔴R3】DoD 39 热区扫描：逗号并列选择器**只看第一个** → 30px 可点元素逃逸
  → 逗号列表**逐个分类**；EXEMPT 从「前缀匹配」改成「精确匹配或后代组合」。

【测试官 🔴R4】DoD 39 内联光标扫描：HTML 属性顺序一变就整体失明
  → 改成**先按标签切**，再在标签内独立取 `class=`，不看属性顺序。

【技术官 🔴-1】验收条款可被**整条删除**而三闸全绿（映射表只做单向核对）
  → 对账器加**双向集合比对**：映射表 key 集合 == PRD §13 解析出的编号集合，
    任一方向不等即阻塞；**上界不得硬编码**。

【技术官 🟡-1】§13 的 DoD 编号乱序（…57, 59, 60, 58）
  → 把 DoD 58 移回 57 与 59 之间；并加断言「编号必须升序且连续」。

【测试官 🟠S1】变异清单 35 条里 **0 条**改自检/对账器 → 机制侧零回归保护
  → 补机制侧变异 M45–M49（恒真正则、visibleHTML、对账上界、对账判据、EXEMPT 匹配）。

【测试官 🟡Y1】DoD 50 的两处切片仍是裸 `prd.slice(prd.indexOf(...))`（与 DoD 51 的 sect() 不一致）
  → 统一改用 `sect()`。
"""
import io, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
DODC = os.path.join(ROOT, "tools", "dod_coverage_check.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")
PRD = os.path.join(ROOT, "docs", "PRD.md")

DOD58_BLOCK = """58. **损坏重置不得静默复位用户的隐私选择**（§7.5 / §5.7）：
    存储损坏后重置出的根对象**必须恰好是 §7.5 的 11 键**
    `{schemaVersion, threshold, notify, dnd, analytics, continuousMode, categories, items, deviceId, lastCategory, lastShelfByCat}`；
    且 **`analytics` 与 `continuousMode` 必须与损坏前一致**（从偏好影子键 `shelf-life-manager-v1_prefs` 恢复）。
    > ⚠️ **为什么这是隐私问题而不是体验问题**：`analytics` 缺键 → `DB.analytics` 为 undefined →
    > `track()` 的门 `DB.analytics === false` 不成立 → **继续上报** ——
    > 用户做过「关闭埋点」的选择，一次存储损坏就让他在**不知情下重新开始上报**。
    > `continuousMode` 缺键同理（连续录入模式被静默关掉）。
    > **因此「根对象键集合」不是格式洁癖，而是开关正确性的前提。**
"""

SELF_REPS = [
    # ① visibleHTML：两段式剥注释（闭合 + 未闭合）+ 删掉重复定义
    (
        r"""function visibleHTML(){
  return String(viewport["innerHTML"]).replace(/<!--[\s\S]*?-->/g, "");
}

/**
 * 渲染层**可见**文本：先剥掉 HTML 注释。
 * ⚠️ 断言直接扫 visibleHTML() 时，注释里的字面量同样能满足 includes() ——
 *    把「还没有物品」挪进 <!-- --> 注释，断言照样绿，而用户根本看不到（测试官 🔴-4）。
 *    注释不是用户可见内容 → 匹配前必须剥掉。
 *    （刻意写成 viewport["innerHTML"]：后面的全局替换 visibleHTML() → visibleHTML() 不会命中本行。）
 */
function visibleHTML(){
  return String(viewport["innerHTML"]).replace(/<!--[\s\S]*?-->/g, "");
}""",
        r"""function visibleHTML(){
  // ⚠️ **两段式剥注释**：先剥闭合的 `<!-- … -->`，再剥**残留的未闭合注释** `<!-- …$`。
  //   只剥闭合的话，`<p><!-- 还没有物品</p>`（编辑时删掉注释尾比写注释更常见）
  //   能把字面量藏起来 → 断言照样绿，而用户看到的是空段落（测试官第十轮 🔴R2）。
  //   未闭合注释在 HTML 语义下会吞掉其后全部内容，所以这里直接吞到末尾 —— 与浏览器行为一致。
  return String(viewport["innerHTML"])
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/<!--[\s\S]*$/g, "");
}""",
    ),
    # ② 恒真正则：容许空格 + 纯字面量字符串（且必须是整个第一个参数）
    (
        r"""      if (/assert\(\s*\(?\s*(?:true|1)\s*\)?\b/.test(out)) taut.push(i + 1);""",
        r"""      // ⚠️ 恒真形态有**四类**（测试官第十轮 🔴R1 补齐后）：
      //   ① assert(true) ② assert((true)) ③ assert (true)（assert 与括号间有空格）
      //   ④ assert("占位") —— **非空字符串字面量**同样是恒真，且运行时登记会把它计成「一条成功断言」
      //      → 既骗过恒真扫描、又骗过「每条 DoD 至少有一条成功断言」的对账。
      //   ⚠️ 字面量必须是**整个第一个参数**（后面紧跟 `,` 或 `)`）——
      //      否则 assert("a" === b) 这类合法断言会被误判成恒真。
      if (/assert\s*\(\s*\(?\s*(?:true|1)\b/.test(out)) taut.push(i + 1);
      else if (/assert\s*\(\s*\(?\s*["'][^"']+["']\s*\)?\s*[,)]/.test(out)) taut.push(i + 1);""",
    ),
    # ③ DoD 39：逗号并列选择器逐个分类 + EXEMPT 精确匹配
    (
        r"""  const classified = [], blind = [];
  for (const r of rules){
    const first = r.sel.split(/\s*,\s*/)[0].trim();
    if (/^[.#][A-Za-z][\w\-. ]*$/.test(first)) classified.push(Object.assign({}, r, { sel:first }));
    else blind.push(first);
  }""",
        r"""  const classified = [], blind = [];
  for (const r of rules){
    // ⚠️ **逗号并列的每一个选择器都要分类** —— 只看第一个的话，
    //   `.item, .minibtn{height:30px}` 里的 `.minibtn` 会被**静默丢弃** → 30px 的可点元素能进产品
    //   （测试官第十轮 🔴R3）。原型里 `.cal-today, .cal-cancel` 就是并列的。
    for (const one of r.sel.split(/\s*,\s*/).map(s => s.trim()).filter(Boolean)){
      if (/^[.#][A-Za-z][\w\-. ]*$/.test(one)) classified.push(Object.assign({}, r, { sel:one }));
      else blind.push(one);
    }
  }""",
    ),
    (
        r"""  const tooSmall = classified.filter(r => {
    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x) === 0)) return false;""",
        r"""  const tooSmall = classified.filter(r => {
    // ⚠️ EXEMPT 必须**精确匹配或后代组合**（`.item` / `.item .abody`）——
    //   不得用「前缀匹配」：`.itemish` 会被 `.item` 一起豁免掉 → 借一个豁免类名就能逃逸。
    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x + " ") === 0)) return false;""",
    ),
    # ④ DoD 39：内联光标按标签切（不看属性顺序）
    (
        r"""  const inlinePtr = src.match(/class="([^"]+)"[^>]*style="[^"]*cursor\s*:\s*pointer/g) || [];
  for (const frag of inlinePtr){
    const cls = (frag.match(/class="([^"]+)"/) || [])[1] || "";""",
        r"""  // ⚠️ 必须**先按标签切**，再在标签内独立取 class= —— 原来的正则要求 class 在 style **之前**，
  //   而 HTML 属性顺序没有语义约束（写前面完全合法）→ 一改顺序整类脱检（测试官第十轮 🔴R4）。
  const inlinePtr = src.match(/<[^>]*cursor\s*:\s*pointer[^>]*>/g) || [];
  for (const frag of inlinePtr){
    const cls = (frag.match(/class="([^"]+)"/) || [])[1] || "";""",
    ),
    # ⑤ DoD 50 的两处切片改用 sect()
    (
        r"""  // 两处定义（§1.5 指标表 与 §13 DoD 50）必须**逐字一致** —— 否则一处改成 10 台没人发现
  const sec15 = prd.slice(prd.indexOf("### 1.5"), prd.indexOf("### 1.6"));
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));""",
        r"""  // 两处定义（§1.5 指标表 与 §13 DoD 50）必须**逐字一致** —— 否则一处改成 10 台没人发现
  // ⚠️ 切片必须**带锚点守卫**（与 DoD 51 的 sect() 同一套）——
  //   裸 `prd.slice(prd.indexOf(a), prd.indexOf(b))` 在 b 缺失时 indexOf 返回 -1
  //   → slice(a, -1) 静默扩成「到全文末尾」（测试官第十轮 🟡Y1）。
  const sect = (a, b) => {
    const i = prd.indexOf("\n" + a), j = prd.indexOf("\n" + b);
    assert(i >= 0, "PRD 缺少章节锚点：" + a);
    assert(j > i, "PRD 章节锚点缺失或顺序异常：" + a + " → " + b);
    return prd.slice(i, j);
  };
  const sec15 = sect("### 1.5", "### 1.6");
  const sec13 = sect("## 13.", "## 14.");""",
    ),
    # ⑤-2 DoD 53 的两处切片同样改用 sect()
    (
        r"""check("北极星分母排除「关闭埋点的设备」【DoD 53】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec15 = prd.slice(prd.indexOf("### 1.5"), prd.indexOf("### 1.6"));
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));""",
        r"""check("北极星分母排除「关闭埋点的设备」【DoD 53】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  // ⚠️ 切片必须**带锚点守卫**（与 DoD 51 的 sect() 同一套）—— 裸 indexOf 在锚点缺失时
  //   会让 slice(a, -1) 静默扩成「到全文末尾」（测试官第十轮 🟡Y1）。
  const sect = (a, b) => {
    const i = prd.indexOf("\n" + a), j = prd.indexOf("\n" + b);
    assert(i >= 0, "PRD 缺少章节锚点：" + a);
    assert(j > i, "PRD 章节锚点缺失或顺序异常：" + a + " → " + b);
    return prd.slice(i, j);
  };
  const sec15 = sect("### 1.5", "### 1.6");
  const sec13 = sect("## 13.", "## 14.");""",
    ),
    # ⑥ 新增断言：PRD §13 的 DoD 编号必须升序且连续（技术官 🟡-1）
    (
        r"""check("setTimeout 回调没有抛出异常（stub 不得吞掉异常）", () => {""",
        r"""check("PRD §13 的 DoD 编号必须升序且连续（人读语义位置不得错位）", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec = prd.split(/^## 13\\./m)[1] ? prd.split(/^## 13\\./m)[1].split(/^## 14\\./m)[0] : "";
  const nos = [];
  sec.split("\\n").forEach((line) => {
    const m = line.match(/^(\\d+)\\.\\s+(.+)$/);
    if (m) nos.push({ no: Number(m[1]), title: m[2].trim() });
  });
  assert(nos.length > 0, "未解析到任何 DoD");
  for (let i = 1; i < nos.length; i++){
    assert(nos[i].no > nos[i-1].no,
           "§13 的 DoD 编号必须**升序**：" + nos[i-1].no + " 之后是 " + nos[i].no +
           "（技术官第十轮 🟡-1：…57, 59, 60, 58 会让人把 58/59 的语义位置看反）");
  }
  for (let i = 0; i < nos.length; i++){
    assert(nos[i].no === i + 1, "§13 的 DoD 编号必须**连续**（1.." + nos.length + "），实际第 " + (i+1) + " 条是 " + nos[i].no);
    assert(nos[i].title.length > 0, "DoD " + nos[i].no + " 缺标题（只留编号会让人读不出这条要求什么）");
  }
});

check("setTimeout 回调没有抛出异常（stub 不得吞掉异常）", () => {""",
    ),
    # ⑦ 新增断言：自检里关键标识不得重复定义（补丁重复落地的活实例，测试官第十轮 🟡Y2）
    (
        r"""check("setTimeout 回调没有抛出异常（stub 不得吞掉异常）", () => {""",
        r"""check("自检里关键标识不得重复定义（补丁重复落地的活实例）", () => {
  const self = fs.readFileSync(__filename, "utf8");
  for (const fn of ["visibleHTML", "resetEmptyLedger", "toastSeq", "lastToast", "clearToasts"]){
    const n = (self.match(new RegExp("function\\\\s+" + fn + "\\\\s*\\\\(", "g")) || []).length;
    assert(n === 1, "函数 " + fn + " 在自检里必须**只定义一次**，实际 " + n + " 次" +
           "（重复定义 = 补丁重复落地；功能上后者覆盖前者，但下一次改动可能只改到其中一份）");
  }
});

check("setTimeout 回调没有抛出异常（stub 不得吞掉异常）", () => {""",
    ),
]

DODC_REPS = [
    # 对账器：双向集合比对（技术官第十轮 🔴-1）
    (
        r"""  const miss = keys.filter((k) => !assertions.some((a) => a.name.includes(k)));
  if (miss.length) bProblems.push(`DoD ${d.no}：映射的断言不存在 → ${miss.join(" / ")}`);
}""",
        r"""  const miss = keys.filter((k) => !assertions.some((a) => a.name.includes(k)));
  if (miss.length) bProblems.push(`DoD ${d.no}：映射的断言不存在 → ${miss.join(" / ")}`);
}
// ⚠️ **双向集合比对** —— 只做「DoD → 断言」单向核对时，
//   **整条删除一个 DoD 也不会被发现**：对账器把条数从 59 顺滑变成 58 并报「无阻塞」。
//   映射表的 key 集合必须与 PRD §13 解析出的编号集合**完全相等**（任一方向不等即阻塞）。
//   ⚠️ 上界**不得硬编码**（硬编码正是「PRD 一增长就静默漏掉」的旧坑）。
{
  const mapNos = Object.keys(MAP).map(Number).sort((a, b) => a - b);
  const prdNos = dodItems.map((d) => d.no).sort((a, b) => a - b);
  const onlyMap = mapNos.filter((n) => prdNos.indexOf(n) < 0);
  const onlyPrd = prdNos.filter((n) => mapNos.indexOf(n) < 0);
  if (onlyMap.length) bProblems.push(`映射表登记了 PRD §13 里**不存在**的 DoD：${onlyMap.join(", ")}（PRD §13 共 ${prdNos.length} 条）`);
  if (onlyPrd.length) bProblems.push(`PRD §13 的这些 DoD 在映射表里**缺失**：${onlyPrd.join(", ")}`);
}""",
    ),
]

MUT_REPS = [
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M45",
    desc: "【机制侧】恒真正则只认 true（放行 assert(1) 与 assert(\\"占位\\")，DoD 覆盖被掏空）",
    file: "tools/selfcheck.js",
    from: "      if (/assert\\s*\\(\\s*\\(?\\s*(?:true|1)\\b/.test(out)) taut.push(i + 1);",
    to:   "      if (/assert\\s*\\(\\s*\\(?\\s*true\\b/.test(out)) taut.push(i + 1);"
  },
  {
    id: "M46",
    desc: "【机制侧】visibleHTML 改成不剥注释（注释里的字面量能骗过渲染层断言）",
    file: "tools/selfcheck.js",
    from: "    .replace(/<!--[\\s\\S]*?-->/g, \"\")",
    to:   "    .replace(/NOTHING/g, \"\")"
  },
  {
    id: "M47",
    desc: "【机制侧】恒真扫描的字符串形态判据被删（assert(\\"占位\\") 能骗过对账）",
    file: "tools/selfcheck.js",
    from: "      else if (/assert\\s*\\(\\s*\\(?\\s*[\"'][^\"']+[\"']\\s*\\)?\\s*[,)]/.test(out)) taut.push(i + 1);",
    to:   "      // （变异：字符串形态不再判恒真）"
  },
  {
    id: "M48",
    desc: "【机制侧】对账器删掉「每条 DoD 至少一条成功断言」判据（掏空断言也能算已覆盖）",
    file: "tools/selfcheck.js",
    from: "  assert(weak.length === 0, \"这些 DoD 在运行时登记过、但零条断言成功执行（断言体可能恒真或未被触达）：\" + weak.join(\", \"));",
    to:   "  // （变异：不再检查零断言的 DoD）"
  },
  {
    id: "M49",
    desc: "【机制侧】热区 EXEMPT 改回前缀匹配（借豁免类名即可逃逸）",
    file: "tools/selfcheck.js",
    from: "    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x + \" \") === 0)) return false;",
    to:   "    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x) === 0)) return false;"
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
        old_in_new = old in new
        if cn == 1 and (co == 0 or old_in_new):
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


def move_dod58():
    """把 DoD 58 从 §13 末尾移回 57 与 59 之间（编号必须升序）。"""
    with io.open(PRD, encoding="utf-8") as f:
        src = f.read()
    if src.count(DOD58_BLOCK) != 1:
        sys.stderr.write("MISS DoD58 block count=%d\n" % src.count(DOD58_BLOCK))
        sys.exit(1)
    if src.index(DOD58_BLOCK) < src.index("59. **描边色与焦点可见性**"):
        print("OK PRD-58  已在正确位置（跳过）")
        return
    src = src.replace(DOD58_BLOCK, "", 1)
    anchor = "    > ⚠️ 顺序不能反：**先置位再上报**会让这条记录被自己的开关掐掉 —— 「我关掉了」这条记录恰恰是**最该发出去**的一条。\n"
    if src.count(anchor) != 1:
        sys.stderr.write("MISS DoD57 anchor count=%d\n" % src.count(anchor))
        sys.exit(1)
    src = src.replace(anchor, anchor + "\n" + DOD58_BLOCK, 1)
    with io.open(PRD, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK PRD-58  DoD 58 已移到 57 与 59 之间（编号升序）")


if __name__ == "__main__":
    apply(SELF, SELF_REPS, "SELF")
    apply(DODC, DODC_REPS, "DODC")
    apply(MUT, MUT_REPS, "MUT")
    move_dod58()
