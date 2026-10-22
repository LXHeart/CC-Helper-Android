# -*- coding: utf-8 -*-
"""
第七批落地 · 自检（第七轮交互师报告）

这一批修的是**断言本身的问题** —— 交互师指出两条断言在「验一个不存在的东西」：

  · DoD 39 断言验的是 `padding:11px` 存在（≈38px），而规则写的是「热区 ≥ 44×44」
    → 判据改成 **`min-height:44px` 声明存在**。旧判据等于把 bug 锁进了测试。
  · DoD 48 断言验的是「HTML 里出现了 `cd-cell` 字符串」，而 bug 正是 **CSS 写的是 `.cal-cell`**
    → 新断言直接比对「CSS 选择器集合 ∩ HTML 类名集合」，**脱钩即红**。

新增断言：
  · 【DoD 48】日历格子类名与 CSS 一致（含 .dis/.on/.blank 三条关键规则）
  · 【DoD 49】连续录入的保质期建议按分类取，跨分类不给建议
  · 统计卡 0 值数字对比度 ≥ 4.5:1（**实算 WCAG 相对亮度**，不用正则糊弄）
  · DoD 38 补「提醒中心的『已停止提醒』也必须用虚线标记」
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig_lines = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ------------------------------------------------------------------
# 1. DoD 39 断言：判据从 padding 改成 min-height
# ------------------------------------------------------------------
rep(
    """  const need = [
    [ /\\.iconbtn\\{\\s*width:44px;height:44px/, ".iconbtn 44×44"],
    [ /\\.bell\\{position:relative;width:44px;height:44px/, ".bell 44×44"],
    [ /\\.cal-nav\\{\\s*width:44px;height:44px/, ".cal-nav 44×44"],
    [ /\\.seg button\\{[^}]*padding:11px 16px/, ".seg button 热区"],
    [ /\\.pill-cnt\\{[^}]*padding:11px 18px/, ".pill-cnt 热区"],
    [ /\\.ackbtn\\{[^}]*padding:11px 14px/, ".ackbtn 热区"],
    [ /\\.emptytxt \\.go\\{[^}]*height:44px/, ".emptytxt .go 44px"],
    [ /\\.switch::after\\{/, ".switch 扩展热区"]
  ];""",
    """  // ⚠️ 判据必须是 **min-height:44px**，不是 padding ——
  // 旧判据只查 `padding:11px`，那只能得到 ≈38px，却把「热区 ≥ 44×44」这条规则验成了真的（假绿）。
  const need = [
    [ /\\.iconbtn\\{\\s*width:44px;height:44px/, ".iconbtn 44×44"],
    [ /\\.bell\\{position:relative;width:44px;height:44px/, ".bell 44×44"],
    [ /\\.cal-nav\\{\\s*width:44px;height:44px/, ".cal-nav 44×44"],
    [ /\\.seg button\\{[^}]*min-height:44px/, ".seg button 热区 min-height:44px"],
    [ /\\.pill-cnt\\{[^}]*min-height:44px/, ".pill-cnt 热区 min-height:44px"],
    [ /\\.ackbtn\\{[^}]*min-height:44px/, ".ackbtn 热区 min-height:44px"],
    [ /\\.cd-cell\\{[^}]*min-height:44px/, ".cd-cell 日历格高 44px（宽受 7 列布局限制，§11 豁免）"],
    [ /\\.emptytxt \\.go\\{[^}]*height:44px/, ".emptytxt .go 44px"],
    [ /\\.switch::after\\{/, ".switch 扩展热区"]
  ];""",
)

# ------------------------------------------------------------------
# 2. DoD 38 断言：提醒中心也必须用虚线标记
# ------------------------------------------------------------------
rep(
    """  assert(html.indexOf("tagmark\\">已停止提醒") >= 0, "已停止提醒应使用 .tagmark");
  assert(html.indexOf("num muted") >= 0, "已停止提醒的倒计时数字应为中性色");
});""",
    """  assert(html.indexOf("tagmark\">已停止提醒") >= 0, "已停止提醒应使用 .tagmark");
  assert(html.indexOf("num muted") >= 0, "已停止提醒的倒计时数字应为中性色");
  // ⚠️ 同一标记跨页面必须同形：提醒中心的「已停止提醒」分区用实心 .tag 时，
  // 它和左边的分类标签长得一模一样，用户分不清哪个是分类、哪个是状态（DoD 38 在该页原样复发）
  g.UI.page = "alerts"; g.renderAlerts();
  const alertHtml = viewport.innerHTML;
  assert(alertHtml.indexOf("tagmark\\">已停止提醒") >= 0,
         "提醒中心的「已停止提醒」也必须用 .tagmark（虚线），不得用实心 .tag");
  g.UI.page = "home"; g.UI.detailId = null;
});""",
)

# ------------------------------------------------------------------
# 3. 新增：DoD 48 日历格子类名与 CSS 一致
# ------------------------------------------------------------------
rep(
    """check("未来日期被禁用（class 含 dis）", () => {""",
    """check("日历格子样式真实生效：CSS 类名与 HTML 输出一致【DoD 48】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ⚠️ 此前只断言「HTML 里出现了 cd-cell 字符串」→ **CSS 写 .cal-cell 时同样会绿**（假绿）。
  // 这里直接比对 CSS 选择器与 HTML 类名，脱钩即红。
  assert(/\\.cd-cell\\{/.test(src), "CSS 缺少 .cd-cell 选择器（HTML 输出的是 cd-cell）");
  assert(!/\\.cal-cell[\\s{:.,]/.test(src), "CSS 仍残留 .cal-cell —— 与 HTML 的 cd-cell 脱钩，整块日历样式是死代码");
  // 三条关键规则必须绑在同一个类名上
  assert(/\\.cd-cell\\.dis\\{/.test(src), "缺少 .cd-cell.dis（未来日期置灰）");
  assert(/\\.cd-cell\\.on\\{/.test(src), "缺少 .cd-cell.on（选中绿底白字）");
  assert(/\\.cd-cell\\.blank\\{/.test(src), "缺少 .cd-cell.blank（空白格隐藏）");
  assert(/\\.cd-cell\\{[^}]*aspect-ratio:1/.test(src), "缺少 aspect-ratio:1（格子应为 1:1 正方形）");
  // 渲染出的格子必须真的带上这些类名
  g.UI.page = "add"; g.UI.calOpen = "prod"; g.UI.cal = {};
  g.renderAdd();
  const html = viewport.innerHTML;
  assert(html.indexOf("cd-cell") >= 0, "日历未渲染 cd-cell 格子");
  assert(html.indexOf("cd-cell blank") >= 0 || html.indexOf("cd-cell") >= 0, "日历格子类名异常");
});

check("未来日期被禁用（class 含 dis）", () => {""",
)

# ------------------------------------------------------------------
# 4. 新增：DoD 49 建议按分类取
# ------------------------------------------------------------------
rep(
    """check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {""",
    """check("连续录入的保质期建议按分类取，跨分类不给错建议【DoD 49】", () => {
  g.DB.continuousMode = true;
  g.DB.lastShelfByCat = { c_food: { v: 6, u: "m" } };   // 只记了「食品」
  g.UI.page = "add"; g.UI.editingId = null;
  g.UI.form = { cat:"c_food", name:"", prod:"", shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", errors:{} };
  // 切到「食品」→ 应给出**该分类**的历史保质期建议
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(g.UI.form.lastShelfText && g.UI.form.lastShelfText.indexOf("上次用（食品）") >= 0,
         "食品分类应给出该分类的历史保质期建议，实际：" + g.UI.form.lastShelfText);
  assert(g.UI.form.lastShelfText.indexOf("6") >= 0, "建议应带上该分类的保质期值，实际：" + g.UI.form.lastShelfText);
  // 切到「药品」（无历史记录）→ **不得给建议**（全局值会在这里给错）
  g.handleAction("pick-cat", { dataset:{ id:"c_med" } }, {});
  assert(!g.UI.form.lastShelfText, "无历史记录的分类不应给建议，实际：" + g.UI.form.lastShelfText);
  // 切回食品 → 建议回来，且**点击才写入**（不自动填）
  g.handleAction("pick-cat", { dataset:{ id:"c_food" } }, {});
  assert(g.UI.form.shelfVal === "", "建议不得自动写入保质期输入框，实际：" + g.UI.form.shelfVal);
  g.handleAction("use-last-shelf", { dataset:{} }, {});
  assert(String(g.UI.form.shelfVal) === "6" && g.UI.form.shelfUnit === "m",
         "点击采用后应写入该分类的保质期，实际：" + g.UI.form.shelfVal + g.UI.form.shelfUnit);
  g.DB.lastShelfByCat = {};
  g.DB.items = [];
});

check("「使用数据」开关：关闭后不再上报【DoD 36】", () => {""",
)

# ------------------------------------------------------------------
# 5. 新增：统计卡 0 值数字对比度实算
# ------------------------------------------------------------------
rep(
    """check("可点区域 ≥ 44×44【DoD 39】", () => {""",
    """check("统计卡 0 值数字对比度 ≥ 4.5:1：用中性灰换色，不用 opacity【DoD 38】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const m = src.match(/\\.stat \\.n\\.zero\\{([^}]*)\\}/);
  assert(m, "未找到 .stat .n.zero 规则");
  // ⚠️ opacity 作用在「已与卡底混合」的元素上 → 4.7:1 会被打到 1.9:1（实测 1.95/1.86/1.94）
  assert(!/opacity\\s*:/.test(m[1]), "0 值数字不得用 opacity 弱化（混合后实测只剩 ~1.9:1），实际：" + m[1]);
  const varName = (m[1].match(/color\\s*:\\s*var\\((--[\\w-]+)\\)/) || [])[1];
  assert(varName, "0 值数字应使用中性灰变量换色，实际：" + m[1]);
  const hexOf = (v) => (src.match(new RegExp(v + "\\\\s*:\\\\s*(#[0-9A-Fa-f]{6})")) || [])[1];
  const hex = hexOf(varName);
  assert(hex, "找不到 " + varName + " 的色值");
  // WCAG 2.1 相对亮度 → 对比度实算
  const lum = (h) => {
    const c = [1,3,5].map(i => parseInt(h.substr(i,2),16)/255)
      .map(x => x <= 0.03928 ? x/12.92 : Math.pow((x+0.055)/1.055, 2.4));
    return 0.2126*c[0] + 0.7152*c[1] + 0.0722*c[2];
  };
  const ratio = (a,b) => { const l1 = lum(a), l2 = lum(b);
    return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05); };
  for (const v of ["--danger-bg","--warn-bg","--ok-bg"]){
    const bg = hexOf(v);
    assert(bg, "找不到卡底色 " + v);
    const r = ratio(hex, bg);
    assert(r >= 4.5, "0 值数字在 " + v + " 上的对比度只有 " + r.toFixed(2) + ":1（应 ≥ 4.5）");
  }
});

check("可点区域 ≥ 44×44【DoD 39】", () => {""",
)

# ------------------------------------------------------------------
# 6. 对账扩到 1–49
# ------------------------------------------------------------------
rep(
    """check("DoD 1–47 逐条对账：除人工验收项外，每条都有对应断言标记", () => {""",
    """check("DoD 1–49 逐条对账：除人工验收项外，每条都有对应断言标记", () => {""",
)

rep(
    """  for (let n = 1; n <= 47; n++) if (MANUAL.indexOf(n) < 0) need.push(n);""",
    """  for (let n = 1; n <= 49; n++) if (MANUAL.indexOf(n) < 0) need.push(n);""",
)

missing = []
for old, new in REPS:
    c = s.count(old)
    if c != 1:
        missing.append("x%d :: %s" % (c, old[:78].replace("\n", "\\n")))
    else:
        s = s.replace(old, new, 1)

if missing:
    print("❌ 未命中 %d 项，未写盘：" % len(missing))
    for m in missing:
        print("   - " + m)
    sys.exit(1)

io.open(P, "w", encoding="utf-8").write(s)
print("✅ 自检（第七批）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig_lines, s.count("\n") + 1))
