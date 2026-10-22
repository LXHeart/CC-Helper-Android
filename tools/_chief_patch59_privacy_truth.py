# -*- coding: utf-8 -*-
"""第十九批：隐私承诺如实化（交互师第十轮 🔴1 + 🟠1 + 🟡4）

**问题**：三处不实声明，且**一条断言把假话锁死**。
  · `track()` 无条件把 `session_id` / `device_id` / `item_count` 塞进 payload
    → 关闭埋点的那一条 `analytics_toggle` **带着台账件数与设备内标识**；
  · 界面却写着「（**不含任何内容**）」「关闭后不再上报任何使用统计（**含台账件数与设备内标识**）」
    —— 两句都**与实现直接矛盾**；
  · DoD 51 ③/④ **强制要求**写这两句假话，自检又断言这两个字面
    → **谁去修假话，验收就红，下一个修复者会把假话改回去**。

**修法（实现 + 规格 + 断言同批落地）**
  ① 实现：`analytics_toggle` **去掉 `item_count`**（排除一台设备只需 `device_id`）
     → 「关闭后不再上报台账件数」从此成立。
  ② 文案：开关旁、折叠态摘要、展开态三段全部改成**如实句**，
     并把例外从「展开态才看得到」提到**决策时读得到**的位置（折叠态 + 开关旁）。
  ③ 规格：DoD 51 ③/④、§5.5、§12 事件表、§14.3 三段式原文**四处同步**。
  ④ 断言：从「锁字面」改成「**断语义**」（同时出现「不再上报」+「唯一例外」+「设备内标识」+「不含台账件数」），
     并新增运行时断言「`analytics_toggle` 的 payload 不得含 `item_count`」。
  ⑤ 变异：M41–M44。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROTO = os.path.join(ROOT, "prototype", "index.html")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

# ---------------------------------------------------------------- 原型
PROTO_REPS = [
    # ① track() 支持「不带 item_count」
    (
        r"""function track(name, data){
  // 用户关闭「使用数据」→ 不上报任何事件（设置页可开关，隐私透明度的实质手段）
  if (DB && DB.analytics === false) return;
  const payload = Object.assign({
    session_id: SESSION_ID,
    device_id: (DB && DB.deviceId) || "d-unknown",   // ⚠️ 禁上报 null（后台属性类型只有字符/整数，§12）
    item_count: DB ? DB.items.filter(x => x.demo !== true).length : 0   // 剔除 demo（§1.5 北极星口径）
  }, data || {});""",
        r"""function track(name, data, opts){
  // 用户关闭「使用数据」→ 不上报任何事件（设置页可开关，隐私透明度的实质手段）
  if (DB && DB.analytics === false) return;
  const payload = Object.assign({
    session_id: SESSION_ID,
    device_id: (DB && DB.deviceId) || "d-unknown",   // ⚠️ 禁上报 null（后台属性类型只有字符/整数，§12）
    item_count: DB ? DB.items.filter(x => x.demo !== true).length : 0   // 剔除 demo（§1.5 北极星口径）
  }, data || {});
  // ⚠️ `analytics_toggle`（「我关掉了」这条）**不得带台账件数** ——
  //   否则「关闭后不再上报台账件数」这句对外承诺是**假的**：
  //   **关闭这一次恰恰报了台账件数**。
  //   排除一台设备只需要 `device_id`（§12 的事件表里 analytics_toggle 也只列了 enabled）。
  if (opts && opts.omitItemCount) delete payload.item_count;""",
    ),
    # ② toggle-analytics 传 opts
    (
        r"""    track("analytics_toggle", { enabled: String(next) });""",
        r"""    track("analytics_toggle", { enabled: String(next) }, { omitItemCount: true });   // 不带台账件数（DoD 51）""",
    ),
    # ③ 折叠态摘要补例外（决策时读得到）
    (
        r"""        <span class="k">隐私</span><span class="v">物品名称 / 日期 / 备注只存在本机，不会上传；我们会上报功能使用次数、你的台账件数和一个随机设备内标识（不含物品内容） ${UI.privacyOpen?"▴":"▾"}</span>""",
        r"""        <span class="k">隐私</span><span class="v">物品名称 / 日期 / 备注只存在本机，不会上传；我们会上报功能使用次数、你的台账件数和一个随机设备内标识（不含物品内容）。关掉开关这个动作本身会记录一次（仅含设备内标识，用于把你从统计里排除） ${UI.privacyOpen?"▴":"▾"}</span>""",
    ),
    # ④ 开关旁文案改如实
    (
        r"""      <div class="setrow"><div class="t"><div class="n">使用数据</div><div class="d">关闭后不再上报任何使用统计（含台账件数与设备内标识），不影响其他功能</div></div>""",
        r"""      <div class="setrow"><div class="t"><div class="n">使用数据</div><div class="d">关闭后不再上报任何使用统计；唯一例外：关闭这一次会记录一条（仅含设备内标识，用于把你从统计里排除），不含台账件数与物品内容</div></div>""",
    ),
    # ⑤ 隐私三段：例外只写一次 + 写明「仅含设备内标识」+ ② 补实质内容
    (
        r"""        <div class="pd"><div class="pd-t">我们会上报什么</div><div class="pd-b">功能使用次数（打开、点击、保存各一次）、你的台账当前件数、一个本地随机生成的设备内标识（用于把同一次上报归到一台设备）。<b>不含</b>物品名称、日期、备注、分类名。<br>你按下关闭的那一刻，会记录一次「已关闭」（<b>不含任何内容</b>）—— 这是为了把你的设备从统计里排除出去。</div></div>
        <div class="pd"><div class="pd-t">我们不会上报什么</div><div class="pd-b">不采集位置、通讯录、相册；不需要注册登录；物品名称、日期、备注只存在你手机上。</div></div>
        <div class="pd"><div class="pd-t">怎么关</div><div class="pd-b">关掉下方「使用数据」开关后，以上统计全部不再上报，其他功能不受影响。<br><b>唯一的例外</b>：你这次「关闭」这个动作本身会被记录一次（<b>不含任何内容</b>）—— 这是为了把你的设备从统计里排除出去。</div></div>""",
        r"""        <div class="pd"><div class="pd-t">我们会上报什么</div><div class="pd-b">功能使用次数（打开、点击、保存各一次）、你的台账当前件数、一个本地随机生成的设备内标识（用于把同一次上报归到一台设备）。<b>不含</b>物品名称、日期、备注、分类名。<br>另外，关掉「使用数据」这个动作本身也会被记录一次 —— 详见「怎么关」。</div></div>
        <div class="pd"><div class="pd-t">我们不会上报什么</div><div class="pd-b">不采集位置、通讯录、相册；不需要注册登录；物品名称、日期、备注只存在你手机上。我们没有服务器，也没有账号体系。</div></div>
        <div class="pd"><div class="pd-t">怎么关</div><div class="pd-b">关掉下方「使用数据」开关后，以上统计全部不再上报，其他功能不受影响。<br><b>唯一的例外</b>：你这次「关闭」这个动作本身会被记录一次（<b>仅含设备内标识</b>，用于把你的设备从统计里排除出去），<b>不含</b>台账件数与物品内容。</div></div>""",
    ),
]

# ---------------------------------------------------------------- PRD
PRD_REPS = [
    # P1 §5.5 设置页「使用数据」行
    (
        r"""| 隐私 | 使用数据 | 开关 | 开 | 关闭后**不再上报任何功能使用统计**（§12），不影响其他功能；埋点透明度的唯一实质手段。<br>⚠️ **唯一的例外**：「关闭」这个动作本身（`analytics_toggle`）**必须照发**（先上报、后置位）—— 否则后台无法区分「设备流失」与「设备主动退出埋点」（§12 / DoD 57） |""",
        r"""| 隐私 | 使用数据 | 开关 | 开 | 关闭后**不再上报任何功能使用统计**（§12），不影响其他功能；埋点透明度的唯一实质手段。<br>⚠️ **唯一的例外**：「关闭」这个动作本身（`analytics_toggle`）**必须照发**（先上报、后置位）—— 否则后台无法区分「设备流失」与「设备主动退出埋点」（§12 / DoD 57）。<br>⚠️ **这条例外必须写进界面文案，且不得说「不含任何内容」**：该事件**只带 `device_id`**（排除一台设备足够），**不得带 `item_count`** —— 否则「关闭后不再上报台账件数」是**假的**（**关闭这一次恰恰报了台账件数**）。开关旁与折叠态摘要**都要**写明这个例外（§14.3 / DoD 51） |""",
    ),
    # P2 §12 事件表 analytics_toggle 行
    (
        r"""| `analytics_toggle` | 使用数据开关 | enabled(字符型布尔) —— ⚠️ **本事件不受「使用数据」开关限制**：关闭埋点时这条**必须照发**（否则后台无从知道该设备已退出，§1.5 北极星会把它判成「没回来」） |""",
        r"""| `analytics_toggle` | 使用数据开关 | enabled(字符型布尔) —— ⚠️ **本事件不受「使用数据」开关限制**：关闭埋点时这条**必须照发**（否则后台无从知道该设备已退出，§1.5 北极星会把它判成「没回来」）。<br>⚠️ **本事件是唯一「不带 `item_count`」的事件**（只带 `device_id` 足够排除一台设备）—— 否则「关闭后不再上报台账件数」这句对外承诺是**假的**：**关闭这一次恰恰报了台账件数** |""",
    ),
    # P3 §12 统一附带字段的说明
    (
        r"""**每个事件统一附带 `session_id`（本次启动生成）、`device_id`（匿名设备标识）与 `item_count`（当前物品数）**，
否则「次周留存」「人均活跃物品数」这类指标无法去重计算。""",
        r"""**每个事件统一附带 `session_id`（本次启动生成）、`device_id`（匿名设备标识）与 `item_count`（当前物品数）**，
否则「次周留存」「人均活跃物品数」这类指标无法去重计算。
> ⚠️ **唯一例外：`analytics_toggle` 不带 `item_count`** —— 它是「我关掉了」这条记录；
> 带上台账件数，就会让「关闭后不再上报台账件数」这句**对外承诺变成假的**（DoD 51）。""",
    ),
    # P4 DoD 51 ③
    (
        r"""       **不得用「只统计」代替「会上报」**；隐私声明**可展开**为「上报什么 / 不上报什么 / 怎么关」三段；
       **「怎么关」一段必须写明例外**：「关闭」这个动作本身会被记录一次（不含任何内容）——
       否则界面上写着「全部不再上报」而实际正在发一条，**用户最敏感的那句承诺就是假的**；""",
        r"""       **不得用「只统计」代替「会上报」**；隐私声明**可展开**为「上报什么 / 不上报什么 / 怎么关」三段；
       **「怎么关」一段必须写明例外**：「关闭」这个动作本身会被记录一次（**仅含设备内标识**，用于把设备从统计里排除），
       **不得写成「不含任何内容」**（该事件仍带 `device_id`）——
       否则界面上写着「全部不再上报」而实际正在发一条，**用户最敏感的那句承诺就是假的**；
       **开关旁那句与折叠态摘要都必须出现这个例外**（只写在展开态 = 决策时读不到，属层级错配）；""",
    ),
    # P5 DoD 51 ④
    (
        r"""    ④ 设置页开关的说明必须写明「关闭后不再上报**任何**使用统计（含台账件数与设备内标识）」。""",
        r"""    ④ 设置页**开关旁**的说明必须写明「关闭后不再上报**任何**使用统计」**并同时写明例外**
       （关闭这一次会记录一条，**仅含设备内标识**，不含台账件数与物品内容）——
       **不得写成「关闭后不再上报任何使用统计（含台账件数与设备内标识）」**：
       那句话是**假的**（关闭这一次恰恰带着台账件数与设备内标识），
       而且它会把假话写进规范、逼着实现照做。
    ⑤ **`analytics_toggle` 的 payload 不得含 `item_count`**（排除一台设备只需要 `device_id`）——
       否则「关闭后不再上报台账件数」在实现层面就不成立。""",
    ),
    # P6 §14.3 三段式规格原文
    (
        r"""  > **怎么关**（关掉「使用数据」开关后，以上全部不再上报，其他功能不受影响）。""",
        r"""  > **怎么关**（关掉「使用数据」开关后，以上全部不再上报，其他功能不受影响；
  > **唯一例外**：关闭这个动作本身会被记录一次，**仅含设备内标识**，用于把设备从统计里排除，**不含**台账件数与物品内容）。
  > ⚠️ **不得写「以上全部不再上报」而不写例外** —— 关闭这一条**确实会发出去**（§12 `analytics_toggle`），
  > 只写前半句就是**不实声明**（交互师第十轮 🔴1：PRD 里有两条规则在要求写假话）。""",
    ),
]

# ---------------------------------------------------------------- 自检
SELF_REPS = [
    # ① DoD 51 ⑤：开关旁断言从「锁字面」改成「断语义」
    (
        r"""  // ⑤ 开关说明必须写明关掉后连台账件数与设备内标识也不上报
  assert(src.indexOf("关闭后不再上报任何使用统计（含台账件数与设备内标识）") > 0,
         "开关说明必须写明「关闭后不再上报任何使用统计（含台账件数与设备内标识）」");""",
        r"""  // ⑤ 开关旁的说明必须**语义**正确：既说「不再上报」，又说清例外，且例外不谎称「不含任何内容」
  // ⚠️ 此前这条断言锁的是**字面**「关闭后不再上报任何使用统计（含台账件数与设备内标识）」——
  //   而那句话是**假的**（关闭这一次恰恰带着台账件数与设备内标识）。
  //   **断言锁假话 = 谁去修这句假话，验收就红，下一个修复者会把假话改回去**（交互师第十轮 🔴1）。
  const switchText = (src.match(/<div class="d">关闭后[^<]*/) || [""])[0];
  assert(switchText.indexOf("不再上报任何使用统计") >= 0, "开关说明必须写明「关闭后不再上报任何使用统计」");
  assert(switchText.indexOf("唯一例外") >= 0, "开关说明必须写明例外（关闭这一次会记录一条）");
  assert(switchText.indexOf("设备内标识") >= 0, "例外必须写明带的是设备内标识");
  assert(switchText.indexOf("不含台账件数") >= 0, "例外必须写明不含台账件数");
  assert(switchText.indexOf("（含台账件数与设备内标识）") < 0,
         "开关说明不得写「关闭后不再上报任何使用统计（含台账件数与设备内标识）」—— 那是假话");""",
    ),
    # ② 折叠态必须提到例外 + 展开态不得说「不含任何内容」
    (
        r"""  assert(closedHtml.indexOf("我们会上报什么") < 0, "折叠态不应展开隐私详情三段");
  assert(closedHtml.indexOf("会上报") >= 0, "折叠态的摘要行也必须出现「会上报」");""",
        r"""  assert(closedHtml.indexOf("我们会上报什么") < 0, "折叠态不应展开隐私详情三段");
  assert(closedHtml.indexOf("会上报") >= 0, "折叠态的摘要行也必须出现「会上报」");
  // ⚠️ **例外必须出现在决策时读得到的地方**（折叠态摘要 + 开关旁）——
  //   只写在展开态 = 只有「做完决定后才会展开核对」的那批人看得到（交互师第十轮 🟠1：层级错配）
  assert(closedHtml.indexOf("关掉开关这个动作本身会记录一次") >= 0,
         "折叠态摘要必须提到「关掉开关这个动作本身会记录一次」—— 例外是决策必需信息，不该只藏在展开区");
  assert(closedHtml.indexOf("仅含设备内标识") >= 0, "折叠态摘要必须写明例外只含设备内标识");
  // 展开态三段：不得说「不含任何内容」（该事件仍带设备内标识）
  assert(openHtml.indexOf("不含任何内容") < 0,
         "隐私详情不得写「（不含任何内容）」—— 该事件仍带设备内标识，那是假的");""",
    ),
    # ③ 新增运行时断言：analytics_toggle 不得带 item_count
    (
        r"""check("验收工具选型与 npm 三步前置【DoD 56】", () => {""",
        r"""check("analytics_toggle 不得带台账件数：否则「关闭后不再上报台账件数」是假话【DoD 51】", () => {
  const wasAnalytics = g.DB.analytics;
  g.DB.analytics = true;
  const n0 = g.EVENT_LOG.length;
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  const evs = g.EVENT_LOG.slice(n0).filter(e => e.name === "analytics_toggle");
  assert(evs.length === 1, "应产生 1 条 analytics_toggle，实际 " + evs.length);
  assert(!("item_count" in evs[0]),
         "analytics_toggle 不得带 item_count（台账件数）—— 否则「关闭后不再上报台账件数」是假话，实际字段：" + Object.keys(evs[0]).join(","));
  assert(evs[0].device_id, "analytics_toggle 必须带 device_id（排除一台设备靠它）");
  assert(evs[0].enabled === "true" || evs[0].enabled === "false", "enabled 必须是字符型布尔");
  g.DB.analytics = wasAnalytics;
});

check("验收工具选型与 npm 三步前置【DoD 56】", () => {""",
    ),
]

# ---------------------------------------------------------------- 变异器
MUT_REPS = [
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M41",
    desc: "analytics_toggle 改回带台账件数（「关闭后不再上报台账件数」变成假话，DoD 51）",
    file: "prototype/index.html",
    from: "  if (opts && opts.omitItemCount) delete payload.item_count;",
    to:   "  // （变异：不再去掉 item_count）"
  },
  {
    id: "M42",
    desc: "开关旁文案改回「关闭后不再上报任何使用统计（含台账件数与设备内标识）」（假话，DoD 51）",
    file: "prototype/index.html",
    from: "关闭后不再上报任何使用统计；唯一例外：关闭这一次会记录一条（仅含设备内标识，用于把你从统计里排除），不含台账件数与物品内容",
    to:   "关闭后不再上报任何使用统计（含台账件数与设备内标识）"
  },
  {
    id: "M43",
    desc: "折叠态摘要删掉例外（决策时读不到，DoD 51）",
    file: "prototype/index.html",
    from: "关掉开关这个动作本身会记录一次（仅含设备内标识，用于把你从统计里排除）",
    to:   ""
  },
  {
    id: "M44",
    desc: "隐私详情写回「（不含任何内容）」（假话，DoD 51）",
    file: "prototype/index.html",
    from: "（<b>仅含设备内标识</b>，用于把你的设备从统计里排除出去），<b>不含</b>台账件数与物品内容",
    to:   "（<b>不含任何内容</b>）"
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


if __name__ == "__main__":
    apply(PROTO, PROTO_REPS, "PROTO")
    apply(PRD, PRD_REPS, "PRD")
    apply(SELF, SELF_REPS, "SELF")
    apply(MUT, MUT_REPS, "MUT")
