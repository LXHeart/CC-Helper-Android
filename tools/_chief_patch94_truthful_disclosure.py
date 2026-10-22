# -*- coding: utf-8 -*-
"""patch94 —— 「如实告知」整条线闭环（PRD 规格表 + 原型文案 + 断言判据）

【本 patch 修的东西】
A. **用户之声第十一轮 🔴B：DoD 61 的 PRD 侧断言是恒真的**
   原写法 `prd.indexOf("暂不支持导回") >= 0` 扫的是**整份 PRD**，
   而 DoD 61 自己的正文就写着「暂不支持导回」→ **被检查对象自己满足了检查**
   → 「§5.5 规格表落后原型」「§16.1 风险表自欺欺人」两处漂移无人发现。
   → 修法：改成**切 §5.5 段与 §16.1 段各自判**（DoD 61 正文在 §13，天然不参与）。
B. **测试官第十一轮 🔴1：DoD 23 断言「前置即结论」**
   原写法先 `filter(c=>c.def)` 再断言 `categories.length === 3` → 断言的是自己刚做出来的状态。
   → 修法：先造一个自定义分类 → 走真实 `confirm-clear` 流程 → 再断言。
C. **测试官第十一轮 🔴2：§12 `analytics_toggle` 例外条款两处重复，断言只验「至少存在一处」**
   → 修法：定位到**事件表行**与**备注行**两处，各自必须含同一组「口径要素」。
D. **§12 事件表行有一句自相矛盾的陈旧表述**
   「否则…是假的：**关闭这一次恰恰报了台账件数**」—— 与同句前半段「唯一不带 item_count」直接矛盾。
   → 修法：改写为「关闭这一次必须不带台账件数…」。
E. **用户之声第十一轮 🟠C/🟠D：§5.5 规格表落后原型 / §16.1 风险表对策自欺欺人**
   → 修法：三行按原型实际补齐；风险行写明「v1.0 导出也导不回来」。
F. **交互师第十一轮 🟠2：「备份」一词在 v1.0 不成立**
   导出行说「导出」、确认框说「从备份找回」→ 用户会以为有备份功能。
   → 修法：确认框改「从**导出的文件**找回」；DoD 61③ 同步。
G. **用户之声第十一轮 🟠E/🟠F：告知到位但没给出路 / 事后没说找不回**
   → 修法：清空确认框加「建议先复制导出留一份」；删除 toast 改「（无法恢复）」；空态补一行。
"""
import io
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRD = os.path.join(ROOT, "docs", "PRD.md")
PROTO = os.path.join(ROOT, "prototype", "index.html")
SC = os.path.join(ROOT, "tools", "selfcheck.js")


def rep1(src, old, new, tag):
    """替换一次；old 命中 0 次 = 已应用过（跳过）；>1 = 歧义报错。"""
    c = src.count(old)
    if c == 0:
        return src
    if c > 1:
        sys.stderr.write("MISS %s：命中 %d 次（歧义）→ %s\n" % (tag, c, old[:60]))
        sys.exit(1)
    return src.replace(old, new, 1)


# ======================================================================
# 1. PRD
# ======================================================================
def post_prd(src):
    # --- D. §12 事件表行的自相矛盾陈旧句 ---
    src = rep1(
        src,
        "—— 否则「关闭后不再上报台账件数」这句对外承诺是**假的**：**关闭这一次恰恰报了台账件数** |",
        "—— 关闭这一次**必须不带台账件数**，否则「关闭后不再上报台账件数」这句对外承诺就是**假的**"
        "（例外会从「记录了这一次」扩大到「还多报了一个字段」）。 |",
        "PRD-§12表格行",
    )
    # --- C. §12 备注行补「只带设备内标识、不含台账件数与物品内容」（与表格行口径一致） ---
    src = rep1(
        src,
        "> 但**「我关掉了」这条记录必须发得出去** —— 否则后台无从区分「设备流失」与「设备主动退出埋点」，",
        "> 但**「我关掉了」这条记录必须发得出去**，且**只带设备内标识、不含台账件数与物品内容** —— "
        "> 否则后台无从区分「设备流失」与「设备主动退出埋点」，",
        "PRD-§12备注行",
    )
    # --- E. §5.5 规格表三行按原型实际补齐 ---
    src = rep1(
        src,
        "| 数据 | 导出数据 | 按钮 | — | 导出 JSON 文本（分享到会话 / 复制到剪贴板），含物品 + 分类 + 设置 |",
        "| 数据 | 导出数据 | 按钮 | — | 导出 JSON 文本（分享到会话 / 复制到剪贴板），含物品 + 分类 + 设置；"
        "**目前只能导出，暂不支持导回本应用（v1.1 计划支持）** |",
        "PRD-§5.5导出行",
    )
    src = rep1(
        src,
        "| 数据 | 清空全部数据 | 危险按钮 | — | 二次确认，文案明示不可恢复 |",
        "| 数据 | 清空全部数据 | 危险按钮 | — | 二次确认，文案明示不可恢复；并写明"
        "「微信的『清除缓存』不会删除这里的数据，只有清空本小程序或删除小程序才会」 |",
        "PRD-§5.5清空行",
    )
    src = rep1(
        src,
        "| 关于 | 版本 / 隐私说明 | 文本 | v1.0 | 说明数据仅存本地 |",
        "| 关于 | 版本 / 隐私说明 | 文本 | v1.0 | 说明数据仅存本地；**可展开**查看"
        "「我们会上报什么 / 我们不会上报什么 / 怎么关」三段（折叠态摘要 ≤ 45 字） |",
        "PRD-§5.5关于行",
    )
    # --- E. §16.1 风险行 ---
    src = rep1(
        src,
        "| 本地数据丢失 | 台账清零 | v1.0 纯本地存储，清除小程序缓存 / 换机即丢；"
        "对策：导出 JSON（§5.7）+ 读取失败时保留损坏副本并提示「数据读取异常，已重置」（§6.5） |",
        "| 本地数据丢失 | 台账清零 | v1.0 纯本地存储，清除小程序缓存 / 换机即丢；"
        "对策：**只能导出 JSON（§5.7）** + 读取失败时保留损坏副本并提示「数据读取异常，已重置」（§6.5）。"
        "⚠️ **v1.0 无云端备份，导出也导不回来** —— 导出的 JSON 只能由用户自行留存，v1.1 起才支持导回；"
        "换机 / 清缓存即丢且**无法找回**，这是 v1.0 的已知限制（设置页已如实告知，§5.5 / DoD 61） |",
        "PRD-§16.1风险行",
    )
    # --- F. DoD 61③「备份」→「导出的文件」 ---
    src = rep1(
        src,
        "       「不可恢复，**也暂时无法从备份找回**（v1.0 不支持导入）」。",
        "       「不可恢复，**也暂时无法从导出的文件找回**（v1.0 不支持导入）」 ——\n"
        "       ⚠️ **不得用「备份」一词**：v1.0 没有备份功能，用户会以为有（交互师第十一轮 🟠2）。",
        "PRD-DoD61③",
    )
    return src


# ======================================================================
# 2. 原型
# ======================================================================
def post_proto(src):
    # --- G/F. 导出设置行：加「建议先复制一份留档」（给出路） ---
    src = rep1(
        src,
        "导出为 JSON，含物品 / 分类 / 设置<br>目前只能导出，暂不支持导回本应用（v1.1 计划支持）",
        "导出为 JSON，含物品 / 分类 / 设置<br>目前只能导出，暂不支持导回本应用（v1.1 计划支持）"
        "—— <b>建议先复制一份留档</b>",
        "PROTO-导出行",
    )
    # --- F. 两个确认框：「备份」→「导出的文件」 ---
    src = rep1(
        src,
        "删除后<b>不可恢复</b>，也<b>暂时无法从备份找回</b>（v1.0 不支持导入）。",
        "删除后<b>不可恢复</b>，也<b>暂时无法从导出的文件找回</b>（v1.0 不支持导入）。",
        "PROTO-删除确认框",
    )
    src = rep1(
        src,
        "操作<b>不可恢复</b>，也<b>暂时无法从备份找回</b>（v1.0 不支持导入）。确认继续？",
        "操作<b>不可恢复</b>，也<b>暂时无法从导出的文件找回</b>（v1.0 不支持导入）。"
        "<b>建议先复制导出留一份</b>再清空。确认继续？",
        "PROTO-清空确认框",
    )
    # --- G. 删除 toast：事后必须说「找不回」 ---
    src = rep1(
        src,
        'const ok = commit(() => { DB.items = kept; return save(DB); }, "已删除 1 件物品");',
        'const ok = commit(() => { DB.items = kept; return save(DB); }, "已删除 1 件物品（无法恢复）");',
        "PROTO-删除toast",
    )
    # --- G. 空态「你删掉物品了」补一行「删掉的物品无法恢复」 ---
    src = rep1(
        src,
        '? `<p class="t1">你删掉物品了</p>\n'
        '               <p class="t2">要不要记点新的？<br>记下家里东西的到期日，之后自动帮你倒计时</p>`',
        '? `<p class="t1">你删掉物品了</p>\n'
        '               <p class="t2">删掉的物品无法恢复<br>要不要记点新的？'
        '<br>记下家里东西的到期日，之后自动帮你倒计时</p>`',
        "PROTO-空态",
    )
    return src


# ======================================================================
# 3. selfcheck
# ======================================================================
NEW_DOD23 = r'''check("清空数据后 items 归零、默认分类保留【DoD 23】", () => {
  resetEmptyLedger();
  // ⚠️ **前置不能即结论**（测试官第十一轮 🔴1）：
  //   原写法先 `g.DB.categories = g.DB.categories.filter(c => c.def)` 再断言
  //   `categories.length === 3` → 断言的是**自己上一行刚做出来的状态**，
  //   与「清空流程到底对不对」无关 —— 把 filter 改成 filter 全部（清空所有分类）照样绿。
  // → 改成：**先造一个自定义分类**（含一件物品），再走**真实的 confirm-clear 流程**，
  //   最后断言「默认分类仍在 + 自定义分类已被清掉 + 自定义分类数量为 0」。
  g.DB.categories.push({ id:"c_dod23", name:"DOD23 自定义分类", def:false, order:9 });
  g.DB.items.push({ id:"t_dod23", name:"DOD23 测试物", cat:"c_dod23", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.save(g.DB);
  // 前置自检：确保后面那些断言**有可能失败**（前置本就不满足时，断言恒真）
  assert(g.DB.categories.length === 4,
         "前置：造完自定义分类后应有 4 个分类，实际 " + g.DB.categories.length);
  assert(g.DB.categories.some(c => !c.def),
         "前置：自定义分类必须真的存在（否则这条断言又是恒真）");
  assert(g.DB.items.length === 1, "前置：应造出 1 件物品，实际 " + g.DB.items.length);
  // 走真实的清空流程（不是手动改 DB）
  g.handleAction("confirm-clear", { dataset:{} }, {});
  assert(g.DB.items.length === 0, "清空后 items 必须归零，实际 " + g.DB.items.length);
  assert(g.DB.categories.length === 3, "清空后只保留 3 个默认分类，实际 " + g.DB.categories.length);
  assert(g.DB.categories.every(c => c.def), "清空后留下的必须全是默认分类（不能留自定义分类）");
  assert(!g.DB.categories.some(c => c.id === "c_dod23"), "清空后自定义分类必须被移除");
  assert(g.DB.categories.filter(c => !c.def).length === 0, "清空后自定义分类数量必须为 0");
  g.renderHome();
  assert(visibleHTML().includes("还没有物品"), "空状态文案缺失");
});
'''


NEW_SEC12 = r'''check("【例外条款】analytics_toggle 的两处表述必须是同一组口径要素【DoD 57】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  // ⚠️ **必须定位到「两处」并逐项比对**（测试官第十一轮 🔴2）：
  //   原写法 `assert(/analytics_toggle[^\n]*不受/.test(sec12))` 只验「**至少存在一处**」
  //   → 两处表述不一致（甚至自相矛盾）时照样全绿。
  //   事件表行（`| `analytics_toggle` | ...`）与表下备注行（「是唯一不受…的事件」）
  //   必须给出**同一组口径要素**，否则实现者读到哪一处就按哪一处做。
  const lines12 = sec12.split("\n");
  const rowTog = (sec12.match(/^\s*\| `analytics_toggle` \|.*$/m) || [""])[0];
  assert(rowTog.length > 0, "§12 事件表必须有 `analytics_toggle` 行");
  const noteIdx = lines12.findIndex(l => l.indexOf("是唯一不受「使用数据」开关限制的事件") >= 0);
  assert(noteIdx >= 0, "§12 必须有「analytics_toggle 是唯一不受『使用数据』开关限制的事件」备注行");
  const noteTog = lines12.slice(noteIdx, noteIdx + 4).join("\n");
  // 四组口径要素：**两处都必须有**，缺一即红
  const elems = [
    ["不受开关限制", (t) => /不受/.test(t) && /开关/.test(t) && /限制/.test(t)],
    ["唯一性", (t) => /唯一/.test(t)],
    ["关闭时必须发得出去", (t) => /照发|必须发得出去/.test(t)],
    ["不带台账件数", (t) => /不含台账件数|不带 `?item_count|不带台账件数/.test(t)],
  ];
  for (const [tag, txt] of [["事件表行", rowTog], ["备注行", noteTog]]){
    for (const [name, fn] of elems){
      assert(fn(txt), "§12 的「" + tag + "」缺少口径要素「" + name + "」—— 两处必须逐字一致，不能只写一处");
    }
  }
  // ⚠️ **反向查**：不得出现与「唯一不带 item_count」直接矛盾的陈旧表述
  assert(rowTog.indexOf("关闭这一次恰恰报了台账件数") < 0,
         "§12 事件表行仍写着「关闭这一次恰恰报了台账件数」—— 与同句前半段「唯一不带 item_count」直接矛盾");
});
'''


NEW_DOD61 = r'''check("本地数据可恢复性必须如实告知：导出不等于备份 / 清除缓存不清数据 / 删除无法找回【DoD 61】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  // ① 导出必须如实说明「只能导出、暂不支持导回」（用户之声第十轮 🟠F）
  //    ⚠️ v1.0 没有导入入口 → 「导出」是用户安全感的主要来源，必须说清它的边界。
  assert(src.indexOf("暂不支持导回") >= 0, "导出设置行必须写明「暂不支持导回本应用」");
  // ② 清空必须如实说明「微信的清除缓存不会删除这里的数据」
  assert(src.indexOf("清除缓存") >= 0 && src.indexOf("不会删除这里的数据") >= 0,
         "清空设置行必须写明「微信的『清除缓存』不会删除这里的数据」");
  // ③ 删除确认框必须说「无法恢复，也暂时无法从导出的文件找回」（交互师第十一轮 🟠2）
  //    ⚠️ **不得用「备份」一词**：v1.0 没有备份功能，用户会以为有。
  //    ⚠️ **只能查这一句用户文案**，不能全局禁「备份」二字 —— PRD 与代码注释里的
  //    「备份恢复」是 v1.1 的功能名（合法），全局禁会假红。
  assert(src.indexOf("暂时无法从备份找回") < 0,
         "用户可见文案不得说「暂时无法从备份找回」（v1.0 没有备份功能）");
  assert(src.indexOf("暂时无法从导出的文件找回") >= 0,
         "两个确认框必须写明「暂时无法从导出的文件找回」");
  assert(src.split("暂时无法从导出的文件找回").length - 1 >= 2,
         "**两个**确认框（删除物品 / 清空全部数据）都要写「暂时无法从导出的文件找回」");
  assert(prd.indexOf("暂时无法从备份找回") < 0,
         "PRD 的 DoD 61③ 也不得写「暂时无法从备份找回」（v1.0 没有备份功能）");
  // ④ PRD 侧必须**分段定位**（用户之声第十一轮 🔴B）——
  //    ⚠️ 原写法是**整份 PRD 的全文 indexOf**，而 DoD 61 自己的正文就写着「暂不支持导回」
  //    → **被检查对象自己满足了检查** → 「§5.5 规格表落后原型」「§16.1 风险表自欺欺人」两处无人发现。
  //    → 改成：切 §5.5 段与 §16.1 段**各自**判（DoD 61 正文在 §13，天然不参与判据）。
  const sec55  = prd.slice(prd.indexOf("### 5.5"), prd.indexOf("### 5.6"));
  const sec161 = prd.slice(prd.indexOf("### 16.1"), prd.indexOf("### 16.2"));
  assert(sec55.length > 0, "PRD 必须有 §5.5 段（设置页规格表）");
  assert(sec161.length > 0, "PRD 必须有 §16.1 段（风险表）");
  assert(sec55.indexOf("暂不支持导回") >= 0 || sec55.indexOf("导不回") >= 0,
         "§5.5 规格表「导出数据」行必须写明「v1.0 暂不支持导回本应用」");
  assert(sec55.indexOf("清除缓存") >= 0,
         "§5.5 规格表「清空全部数据」行必须写明「微信的『清除缓存』不会删除这里的数据」");
  assert(sec161.indexOf("导不回") >= 0 || sec161.indexOf("无法导回") >= 0,
         "§16.1 风险表「本地数据丢失」的对策必须写明「v1.0 导出也导不回来」");
  // ⑤ 事后也要说「找不回」（用户之声第十一轮 🟠F）——
  //    误删的用户脑子里的问题是「能找回来吗」，而删除后的 toast 与空态原本都不回答。
  assert(src.indexOf("已删除 1 件物品（无法恢复）") >= 0,
         "删除后的 toast 必须写明「无法恢复」");
  assert(src.indexOf("删掉的物品无法恢复") >= 0,
         "空态「你删掉物品了」下方必须补一行「删掉的物品无法恢复」");
  // ⑥ 告知到位还要给出路（用户之声第十一轮 🟠E）——
  //    用户正准备点「确认清空」的那一刻，正是最该提示「先导出」的时刻。
  assert(src.indexOf("建议先复制导出留一份") >= 0,
         "清空确认框必须加一句「建议先复制导出留一份」（如实告知但不给出路 = 用户以为没救）");
  // ⑦ device_id 的作用表述必须改准（用户之声第十轮 🟡7）
  //    ⚠️ 断言串要选**稳定子串**：「把这台设备的多次使用记在一起」并不存在于文案里
  //    （实际是「用来把你这台设备的多次使用记在一起」）→ 查一个中间夹了字的串会永远不命中。
  assert(src.indexOf("同一次上报归到一台设备") < 0, "device_id 的表述不得再用「把同一次上报归到一台设备」（语义是反的）");
  assert(src.indexOf("多次使用记在一起") >= 0,
         "device_id 的表述必须改成「把你这台设备的多次使用记在一起」");
  assert(src.indexOf("不关联你的任何个人信息") >= 0, "device_id 必须说明「不关联你的任何个人信息」");
});
'''


def post_sc(src):
    # --- B. DoD 23 断言重构 ---
    m = re.search(r'check\("清空数据后 items 归零、默认分类保留【DoD 23】".*?\n\}\);\n', src, re.S)
    if not m:
        sys.stderr.write("MISS selfcheck：DoD 23 断言未找到\n")
        sys.exit(1)
    src = src[:m.start()] + NEW_DOD23 + src[m.end():]

    # --- C. §12 例外条款断言（替换原来的单条弱断言） ---
    old12 = '  assert(/analytics_toggle[^\\n]*不受/.test(sec12), "§12 必须写明 analytics_toggle 不受开关限制");\n'
    if old12 in src:
        src = src.replace(old12, "", 1)
    if "【例外条款】analytics_toggle 的两处表述必须是同一组口径要素" not in src:
        # 挂在原 DoD 57 断言块之后
        anchor = 'check("analytics_toggle 不受开关限制：关闭动作本身必须照发【DoD 57】", () => {'
        if src.count(anchor) != 1:
            sys.stderr.write("MISS selfcheck：DoD 57 断言锚点命中 %d 次\n" % src.count(anchor))
            sys.exit(1)
        src = src.replace(anchor, NEW_SEC12 + "\n" + anchor, 1)

    # --- A/F/G. DoD 61 断言重写 ---
    m = re.search(r'check\("本地数据可恢复性必须如实告知：导出不等于备份 / 清除缓存不清数据 / 删除无法找回【DoD 61】".*?\n\}\);\n', src, re.S)
    if not m:
        sys.stderr.write("MISS selfcheck：DoD 61 断言未找到\n")
        sys.exit(1)
    src = src[:m.start()] + NEW_DOD61 + src[m.end():]

    return src


if __name__ == "__main__":
    apply_with_dep(PRD, [], "patch94-prd", post=post_prd)
    apply_with_dep(PROTO, [], "patch94-proto", post=post_proto)
    apply_with_dep(SC, [], "patch94-self", post=post_sc)
    print("--- patch94 done ---")
