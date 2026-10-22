# -*- coding: utf-8 -*-
"""第十六批：落地第九轮 测试官 🔴×2 + 🟠×4 与 用户之声 的剩余项。

本批全部是**验收机制自身**的加固（不是产品功能），逐条对应第九轮报告：

【测试官】
 T1 🔴 HTML 注释骗过 innerHTML 断言 → 断言扫渲染层时先剥注释
 T2 🔴 `assert((true))` 骗过两个工具 → 恒真正则容许多余括号 + 块注释状态机
 T3 🔴 DoD 4「开封日期」零覆盖 → 补断言
 T4 🔴 DoD 39 选择器过滤漏元素 → 剥 CSS 注释 + 禁止静默丢弃 + 内联光标样式纳入
 T5 🟠 §1.3 切片无锚点守卫 → 加 sect() 守卫（slice(a,-1) 会静默扩成全文）
 T6 🟠 `weak` 判据措辞把「推测」写成「事实」→ 中性化
 T7 🟠 DoD 56 两条断言没绑同一句 → 改成同句匹配
 T8 🟠 DoD 50 失败线只查字符串不解析数值 → 解析 15% 并要求两处一致

【用户之声】
 V1 出网三类口径只有 §1.3 被断言 → 扩到 §1.3/§5.7/§11/§14.1/§14.3 五处
 V2 「怎么关」的例外只写在 PRD 里 → 渲染层断言（用户看到的那一句）

【工具同步】
 D1 dod_coverage_check.js 的 R1 同步恒真形态检测（此前只查「有没有 assert(」）
 D2 MAP 表 DoD 55 指向旧断言名 → 改 + 补 DoD 4
 M1 M17 锚点随 §1.5 分母口径改写失配 → 更新
 M2 新增 M28–M35（8 条），覆盖本批每条新断言
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROTO = os.path.join(ROOT, "prototype", "index.html")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
DODC = os.path.join(ROOT, "tools", "dod_coverage_check.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

# ---------------------------------------------------------------- 原型
PROTO_REPS = [
    # P1 §设置页可点行（内联 cursor:pointer）显式声明热区 —— 此前只有 padding 撑出 ~48px，
    #    判据无法从「cursor:pointer」推出高度 → 扫描对它失明。显式 min-height 才能被断言。
    (
        r""".kv{display:flex;justify-content:space-between;gap:16px;padding:13px 18px;border-bottom:1px solid var(--line);font-size:14.5px}""",
        r""".kv{display:flex;justify-content:space-between;gap:16px;padding:13px 18px;border-bottom:1px solid var(--line);font-size:14.5px;min-height:44px}""",
    ),
]

# ---------------------------------------------------------------- 自检
SELF_REPS = [
    # T1 剥 HTML 注释后再匹配渲染层
    (
        r"""function resetEmptyLedger(){ g.DB.items = []; g.everAdded = 0; }""",
        r"""function resetEmptyLedger(){ g.DB.items = []; g.everAdded = 0; }

/**
 * 渲染层**可见**文本：先剥掉 HTML 注释。
 * ⚠️ 断言直接扫 viewport.innerHTML 时，注释里的字面量同样能满足 includes() ——
 *    把「还没有物品」挪进 <!-- --> 注释，断言照样绿，而用户根本看不到（测试官 🔴-4）。
 *    注释不是用户可见内容 → 匹配前必须剥掉。
 *    （刻意写成 viewport["innerHTML"]：后面的全局替换 viewport.innerHTML → visibleHTML() 不会命中本行。）
 */
function visibleHTML(){
  return String(viewport["innerHTML"]).replace(/<!--[\s\S]*?-->/g, "");
}""",
    ),
    # T2 恒真判据：块注释状态机 + 容许多余括号
    (
        r"""  const taut = [];
  self.split("\n").forEach((ln, i) => {
    const t = ln.trim();
    if (t.startsWith("//") || t.startsWith("*") || t.startsWith("/*")) return;   // 整行注释
    let code = ln.replace(/"(?:[^"\\]|\\.)*"/g, '""')
                 .replace(/'(?:[^'\\]|\\.)*'/g, "''")
                 .replace(/`(?:[^`\\]|\\.)*`/g, "``");
    code = code.replace(/\/\/.*$/, "");                                        // 行尾注释
    if (/assert\(\s*(true|1)\b/.test(code)) taut.push(i + 1);
  });
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1)，行号：" + taut.join(","));""",
        r"""  // ⚠️ 必须**整段剥注释**（含跨行块注释）—— 逐行判「是否整行注释」会漏掉块注释中间那几行：
  //    `/* … */` 包住的 assert(true) 会被当成真代码 → 假红。
  // ⚠️ 正则必须容许**多余的括号** —— assert((true)) / assert( ( true ) ) 同样是恒真，
  //    原正则 `assert\(\s*(true|1)\b` 把它们全放了过去（测试官 🔴-2）。
  const taut = [];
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
      if (/assert\(\s*\(?\s*(?:true|1)\s*\)?\b/.test(out)) taut.push(i + 1);
    }
  }
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1) / assert((true))，行号：" + taut.join(","));""",
    ),
    # T3 DoD 4：开封日期不可选未来
    (
        r"""check("生产日期不能晚于今天【DoD 4】", () => {
  g.UI.form = { cat:"c_food", name:"未来食品", prod: g.toISO(g.addDays(g.today(), 5)),
                  shelfVal:"10", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.prod && g.UI.form.errors.prod.includes("不能晚于今天"), "未拦截未来生产日期");
});""",
        r"""check("生产日期不能晚于今天【DoD 4】", () => {
  g.UI.form = { cat:"c_food", name:"未来食品", prod: g.toISO(g.addDays(g.today(), 5)),
                  shelfVal:"10", shelfUnit:"d", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.prod && g.UI.form.errors.prod.includes("不能晚于今天"), "未拦截未来生产日期");
});
check("开封日期不能晚于今天【DoD 4】", () => {
  // ⚠️ DoD 4 原文是「生产日期、开封日期均不可选择未来日期」——
  //   此前只验了生产日期这一半，开封日期**零覆盖**（测试官 🔴-3）。
  g.UI.form = { cat:"c_food", name:"未来开封件", prod:"", shelfVal:"", shelfUnit:"d",
                openDate: g.toISO(g.addDays(g.today(), 5)), openVal:"10", openUnit:"d",
                note:"", expanded:false, errors:{} };
  g.doSave();
  assert(g.UI.form.errors.open && g.UI.form.errors.open.includes("不能晚于今天"),
         "未拦截未来开封日期，实际错误：" + JSON.stringify(g.UI.form.errors));
  assert(g.DB.items.every(x => x.name !== "未来开封件"), "未来开封日期的物品不得入库");
});""",
    ),
    # T4 DoD 39：剥 CSS 注释 + 禁止静默丢弃 + 内联光标样式
    (
        r"""  const rules = (src.match(/[^{}]+\{[^{}]*\}/g) || [])
    .filter(r => /cursor\s*:\s*pointer/.test(r))
    .map(r => ({ sel: r.split("{")[0].trim().split(/\s*,\s*/)[0], body: r.split("{")[1] || "" }))
    .filter(r => /^[.#][A-Za-z][\w\-. ]*$/.test(r.sel));""",
        r"""  // ⚠️ 扫描前必须**剥掉 CSS 注释** ——
  //   否则注释会被吸进选择器（`/* … */\n.datebtn` 的「选择器」变成 "/* … */\n.datebtn"），
  //   不匹配简单选择器正则 → 被**静默丢弃** → 全集扫描对它完全失明（测试官 🔴-4）。
  //   实测原型 25 条 cursor:pointer 规则里，有 5 条因前置注释落在盲区。
  // ⚠️ 还必须**只扫 <style> 块**：整个 HTML 里扫会把 JS 模板字符串里的片段当成 CSS 规则。
  const styleBlock = (src.match(/<style>([\s\S]*?)<\/style>/) || ["", ""])[1];
  assert(styleBlock.length > 0, "原型必须有 <style> 块");
  const css = styleBlock.replace(/\/\*[\s\S]*?\*\//g, "");
  const rules = (css.match(/[^{}]+\{[^{}]*\}/g) || [])
    .filter(r => /cursor\s*:\s*pointer/.test(r))
    .map(r => ({ sel: r.split("{")[0].trim(), body: r.split("{")[1] || "" }));
  // ⚠️ **不许静默丢弃**：解析不了的选择器必须显式报错，否则「扫描器是瞎的」却全绿。
  const classified = [], blind = [];
  for (const r of rules){
    const first = r.sel.split(/\s*,\s*/)[0].trim();
    if (/^[.#][A-Za-z][\w\-. ]*$/.test(first)) classified.push(Object.assign({}, r, { sel:first }));
    else blind.push(first);
  }
  assert(blind.length === 0,
         "这些 cursor:pointer 规则的选择器无法解析 → 热区扫描对它们失明：" + blind.join(" | "));""",
    ),
    (
        r"""  const tooSmall = rules.filter(r => {""",
        r"""  const tooSmall = classified.filter(r => {""",
    ),
    (
        r"""  assert(tooSmall.length === 0,
         "这些可点元素没有声明 ≥44px 高度，且不在豁免清单里：" + tooSmall.map(r => r.sel).join(", "));
});""",
        r"""  assert(tooSmall.length === 0,
         "这些可点元素没有声明 ≥44px 高度，且不在豁免清单里：" + tooSmall.map(r => r.sel).join(", "));
  // ⚠️ ③ 渲染层的**内联** `style="cursor:pointer"` 也是可点区域 ——
  //    只扫 CSS 规则的话，JS 模板里的内联光标样式完全不在视野内（测试官 🔴-4）。
  //    这里按元素的 class 反查 CSS 里的高度声明，判据与上面同一把尺子。
  const inlinePtr = src.match(/class="([^"]+)"[^>]*style="[^"]*cursor\s*:\s*pointer/g) || [];
  for (const frag of inlinePtr){
    const cls = (frag.match(/class="([^"]+)"/) || [])[1] || "";
    const ok = cls.split(/\s+/).some(c => {
      const m = css.match(new RegExp("\\." + c.replace(/[-.]/g, "\\$&") + "\\{([^}]*)\\}"));
      if (!m) return false;
      const hs = [];
      let mm; const hre = /(?:^|[;{\s])(?:min-height|height)\s*:\s*(\d+(?:\.\d+)?)px/g;
      while ((mm = hre.exec(m[1])) !== null) hs.push(parseFloat(mm[1]));
      return hs.some(n => n >= 44);
    });
    assert(ok, "内联 cursor:pointer 的元素（class=" + cls + "）没有声明 ≥44px 的高度");
  }
});""",
    ),
    # T5 + V1 + V2 DoD 51：切片守卫 + 五处口径 + 「怎么关」例外
    (
        r"""  // ① 「无隐私成本」不得再写「数据全部本地存储，不上传服务器」（与埋点实现矛盾）
  // ⚠️ 只扫 §1.3 区间 —— DoD 51 自己会引用这句禁用语，全文扫描会误伤
  const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));
  assert(sec13.length > 0, "未找到 §1.3 区间");""",
        r"""  // ⚠️ **切片必须带锚点守卫** —— 只写 prd.indexOf(a) 时，末尾锚点缺失 → indexOf 返回 -1
  //   → slice(a, -1) 静默扩成「到全文末尾」→ 「只扫 §1.3」变成「扫全文」→ 断言误伤。
  const sect = (a, b) => {
    const i = prd.indexOf("\n" + a), j = prd.indexOf("\n" + b);
    assert(i >= 0, "PRD 缺少章节锚点：" + a);
    assert(j > i, "PRD 章节锚点缺失或顺序异常：" + a + " → " + b);
    return prd.slice(i, j);
  };
  // ① 「无隐私成本」不得再写「数据全部本地存储，不上传服务器」（与埋点实现矛盾）
  // ⚠️ 只扫 §1.3 区间 —— DoD 51 自己会引用这句禁用语，全文扫描会误伤
  const sec13 = sect("### 1.3 核心价值", "### 1.4 一句话介绍");""",
    ),
    (
        r"""  g.UI.page = "settings"; g.UI.privacyOpen = true; g.renderSettings();
  const openHtml = viewport.innerHTML;""",
        r"""  g.UI.page = "settings"; g.UI.privacyOpen = true; g.renderSettings();
  const openHtml = visibleHTML();""",
    ),
    (
        r"""  g.UI.privacyOpen = false; g.renderSettings();
  const closedHtml = viewport.innerHTML;""",
        r"""  g.UI.privacyOpen = false; g.renderSettings();
  const closedHtml = visibleHTML();""",
    ),
    (
        r"""  // ⑤ 开关说明必须写明关掉后连台账件数与设备内标识也不上报
  assert(src.indexOf("关闭后不再上报任何使用统计（含台账件数与设备内标识）") > 0,
         "开关说明必须写明「关闭后不再上报任何使用统计（含台账件数与设备内标识）」");
});""",
        r"""  // ⑤ 开关说明必须写明关掉后连台账件数与设备内标识也不上报
  assert(src.indexOf("关闭后不再上报任何使用统计（含台账件数与设备内标识）") > 0,
         "开关说明必须写明「关闭后不再上报任何使用统计（含台账件数与设备内标识）」");
  // ⑥ 「怎么关」必须**如实**写出例外（渲染层）——
  //    界面上写着「全部不再上报」而实际正在发一条 = 用户最敏感的那句承诺是假的（用户之声 🔴）。
  assert(openHtml.indexOf("唯一的例外") >= 0, "隐私详情「怎么关」一段必须写明例外");
  assert(openHtml.indexOf("你这次「关闭」这个动作本身会被记录一次") >= 0,
         "「怎么关」必须如实写出：关闭动作本身会被记录一次");
  assert(openHtml.indexOf("以上统计全部不再上报") >= 0, "「怎么关」必须写明关闭后统计不再上报");
  // ③' 出网是三类：§1.3 / §5.7 / §11 / §14.1 / §14.3 五处必须**各自**写明
  //    （只写「交互计数」的地方会让实现者漏掉 item_count —— 用户之声 🟠）
  for (const [a, b, name] of [
    ["### 1.3 核心价值", "### 1.4 一句话介绍", "§1.3"],
    ["### 5.7 F7", "## 6. 核心业务规则", "§5.7"],
    ["## 11. 非功能需求", "## 12. 埋点与数据指标", "§11"],
    ["### 14.1 为什么不需要后端与登录", "### 14.2 唯一需要决策的点：提醒推送", "§14.1"],
    ["### 14.3 隐私与合规结论", "### 14.4 从本原型迁移到小程序的硬约束清单", "§14.3"]]){
    const s = sect(a, b);
    assert(/台账(当前)?件数/.test(s), name + " 必须写明「台账件数」这一类出网（只写交互计数会漏掉 item_count）");
  }
});""",
    ),
    # T8 DoD 50：失败线解析数值 + 两处一致
    (
        r"""  assert(prd.indexOf("护栏") >= 0, "台账厚度应降为护栏指标");
  assert(prd.indexOf("降级为「日均 `home_view` 设备数」") >= 0, "北极星必须写明降级路径");
});""",
        r"""  assert(prd.indexOf("护栏") >= 0, "台账厚度应降为护栏指标");
  assert(prd.indexOf("降级为「日均 `home_view` 设备数」") >= 0, "北极星必须写明降级路径");
  // ⚠️ 失败线必须**解析数值**且**两处一致** ——
  //   只查字符串时，「< 15%」改成「< 5%」在 PRD 别处仍可能命中 15% → 判据假绿（测试官 🟠）。
  const fail15 = (prd.match(/失败线[：:]\s*\*\*D\+7 活跃率\s*<\s*(\d+(?:\.\d+)?)\s*%/) || [])[1];
  const fail13 = (sec13.match(/失败线\s*=\s*\*\*活跃率\s*<\s*(\d+(?:\.\d+)?)\s*%/) || [])[1];
  assert(fail15 !== undefined, "§1.5 失败线必须写明具体百分比（活跃率 < N%）");
  assert(fail13 !== undefined, "§13 失败线必须写明具体百分比（活跃率 < N%）");
  assert(parseFloat(fail15) === 15, "§1.5 失败线阈值必须是 15%，实际 " + fail15);
  assert(parseFloat(fail13) === 15, "§13 失败线阈值必须是 15%，实际 " + fail13);
  assert(fail15 === fail13, "两处失败线阈值必须一致：" + fail15 + " vs " + fail13);
});""",
    ),
    # T6 weak 判据措辞中性化
    (
        r"""  assert(weak.length === 0, "这些 DoD 登记了但一条成功断言都没有（断言体可能被掏空）：" + weak.join(", "));""",
        r"""  assert(weak.length === 0, "这些 DoD 在运行时登记过、但零条断言成功执行（断言体可能恒真或未被触达）：" + weak.join(", "));""",
    ),
    # T7 DoD 56：绑定同一句
    (
        r"""  assert(sec145.indexOf("setting.packNpmManually") >= 0, "§14.5 必须写明 project.config.json 的 setting.packNpmManually");
  assert(sec145.indexOf("packNpmRelationList") >= 0, "§14.5 必须写明 packNpmRelationList");""",
        r"""  assert(sec145.indexOf("setting.packNpmManually") >= 0, "§14.5 必须写明 project.config.json 的 setting.packNpmManually");
  assert(sec145.indexOf("packNpmRelationList") >= 0, "§14.5 必须写明 packNpmRelationList");
  // ⚠️ 必须绑定**同一句** —— 拆成两条 indexOf 断言时，把两者分到不同句子里
  //   （语义上就断开了：读者会以为它们各管各的）照样全绿（测试官 🟠）。
  const npmSentence = (sec145.match(/[^。\n]*setting\.packNpmManually[^。\n]*packNpmRelationList[^。\n]*/) || [])[0];
  assert(npmSentence !== undefined,
         "setting.packNpmManually 与 packNpmRelationList 必须在同一句里说明（npm 三步前置是一条完整动作）");""",
    ),
    # T8-2 修正失败线正则：PRD 里 `**` 在「失败线」**之前**（`**失败线：D+7 活跃率 < 15%…**`），
    #      原正则要求冒号后紧跟 `**` → 匹配不到 → 判据永远不生效（假绿）
    (
        r"""  const fail15 = (prd.match(/失败线[：:]\s*\*\*D\+7 活跃率\s*<\s*(\d+(?:\.\d+)?)\s*%/) || [])[1];
  const fail13 = (sec13.match(/失败线\s*=\s*\*\*活跃率\s*<\s*(\d+(?:\.\d+)?)\s*%/) || [])[1];""",
        r"""  const fail15 = (prd.match(/失败线[：:]\s*\*{0,2}D\+7 活跃率\s*<\s*(\d+(?:\.\d+)?)\s*%/) || [])[1];
  const fail13 = (sec13.match(/失败线\s*=\s*\*{0,2}活跃率\s*<\s*(\d+(?:\.\d+)?)\s*%/) || [])[1];""",
    ),
]

# ---------------------------------------------------------------- 覆盖对账器
DODC_REPS = [
    # D1 R1 同步恒真形态检测（此前只查「有没有 assert(」，assert((true)) 直接通过）
    (
        r"""    assertions.push({ name: lit ? lit[1] : expr.trim(), expr, body: sc.slice(start, i) });""",
        r"""    assertions.push({ name: lit ? lit[1] : expr.trim(), expr, body: sc.slice(start, i),
                      maskedBody: maskedSc.slice(start, i) });   // 屏蔽字面量后的断言体""",
    ),
    (
        r"""const R1 = (a) => (!/\bassert\s*\(/.test(a.body) ? "断言体没有任何 assert() 调用 → 恒真断言" : null);""",
        r"""const R1 = (a) => {
  if (!/\bassert\s*\(/.test(a.body)) return "断言体没有任何 assert() 调用 → 恒真断言";
  // ⚠️ 恒真**形态**也要拦：assert(true) / assert((true)) / assert( ( true ) ) 全是恒真，
  //   只查「有没有 assert(」把它们全放了过去（测试官 🔴-2）。
  //   判的是**屏蔽字面量后**的断言体 —— 否则 message 里的 "assert(true)" 字样会造成假红。
  const body = a.maskedBody || a.body;
  if (/assert\s*\(\s*\(?\s*(?:true|1)\s*\)?\b/.test(body)) return "断言体是恒真形态 assert(true) / assert((true))";
  return null;
};""",
    ),
    # D2 MAP 表
    (
        r"""  4:  ["生产日期不能晚于今天", "未来日期被禁用", "pick-date 拒绝未来日期"],""",
        r"""  4:  ["生产日期不能晚于今天", "开封日期不能晚于今天", "未来日期被禁用", "pick-date 拒绝未来日期"],""",
    ),
    (
        r"""  55: ["空态分叉为两种"],""",
        r"""  55: ["空态分叉为三种", "损坏重置不冒充"],""",
    ),
]

# ---------------------------------------------------------------- 变异器
MUT_REPS = [
    # M1 M17 锚点随 §1.5 分母口径改写失配
    (
        r"""    from: "**分母 = 首次成功录入的设备数（关闭埋点的设备不计入分母）**；**分子 =",
    to:   "**分母 = 首次成功录入的设备数**；**分子 =""",
        r"""    from: "**分母 = 首次成功录入的设备数（观察窗内关闭过埋点的设备不计入分母）**；**分子 =",
    to:   "**分母 = 首次成功录入的设备数**；**分子 =""",
    ),
    # M2 新增 M28–M35
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M28",
    desc: "设置页可点行去掉 min-height（内联 cursor:pointer 的元素热区不达标，DoD 39）",
    file: "prototype/index.html",
    from: "font-size:14.5px;min-height:44px}",
    to:   "font-size:14.5px}"
  },
  {
    id: "M29",
    desc: "空态第三态文案改回「还没有物品」（删光台账与全新台账无法区分，DoD 55）",
    file: "prototype/index.html",
    from: '<p class="t1">台账空了</p>',
    to:   '<p class="t1">还没有物品</p>'
  },
  {
    id: "M30",
    desc: "损坏重置时不把 everAdded 归零（把用户没做过的删除说成他做过，DoD 55）",
    file: "prototype/index.html",
    from: "  // 损坏重置 / 首次启动：都不是「用户删光了」→ 第三种空态不适用\n  EVER_ADDED = 0;",
    to:   "  // 损坏重置 / 首次启动：都不是「用户删光了」→ 第三种空态不适用"
  },
  {
    id: "M31",
    desc: "PRD §5.7 出网口径漏掉「台账件数」（实现者会漏掉 item_count，DoD 51）",
    file: "docs/PRD.md",
    from: "  > **你的台账当前件数**与**一个本地随机设备内标识**（**三类，缺一不可**）；",
    to:   "  > **一个本地随机设备内标识**（**两类**）；"
  },
  {
    id: "M32",
    desc: "PRD §11 出网口径漏掉「台账件数」（DoD 51）",
    file: "docs/PRD.md",
    from: "只上报**不含内容的交互计数、你的台账当前件数、一个本地随机设备内标识**（**三类**）用于改进产品",
    to:   "只上报**不含内容的交互计数**（**一类**）用于改进产品"
  },
  {
    id: "M33",
    desc: "PRD §14.1 出网口径漏掉「台账件数」（DoD 51）",
    file: "docs/PRD.md",
    from: "仅埋点计数出网：交互计数 + 台账件数 + 设备内标识，§12",
    to:   "仅埋点计数出网：交互计数 + 设备内标识，§12"
  },
  {
    id: "M34",
    desc: "PRD §1.5 失败线 15% → 5%（判据只查字符串就发现不了，DoD 50）",
    file: "docs/PRD.md",
    from: "**失败线：D+7 活跃率 < 15% 且当期样本 ≥ 100 台设备**",
    to:   "**失败线：D+7 活跃率 < 5% 且当期样本 ≥ 100 台设备**"
  },
  {
    id: "M35",
    desc: "原型「怎么关」删掉例外说明（用户最敏感的那句承诺变成假的，DoD 51）",
    file: "prototype/index.html",
    from: "<b>唯一的例外</b>：你这次「关闭」这个动作本身会被记录一次",
    to:   "（没有例外）"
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


def global_replace(target, old, new, label):
    """全局替换（幂等：old 不存在即视为已完成）。"""
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    n = src.count(old)
    if n == 0:
        print("OK %-6s 0 replaced (already done) -> %s" % (label, os.path.relpath(target, ROOT)))
        return
    src = src.replace(old, new)
    with io.open(target, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK %-6s %d occurrences replaced -> %s" % (label, n, os.path.relpath(target, ROOT)))


if __name__ == "__main__":
    apply(PROTO, PROTO_REPS, "PROTO")
    apply(SELF, SELF_REPS, "SELF")
    apply(DODC, DODC_REPS, "DODC")
    apply(MUT, MUT_REPS, "MUT")
    # T1 的最后一步：把自检里**所有** viewport.innerHTML 换成 visibleHTML()
    #   （visibleHTML 自身用 viewport["innerHTML"] 写法，不会被本步命中）
    global_replace(SELF, "viewport.innerHTML", "visibleHTML()", "SELF-HTML")
