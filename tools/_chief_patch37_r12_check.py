# -*- coding: utf-8 -*-
"""
第十批落地 C · 自检加固（第八轮测试官 / 交互师 / 技术官 / 用户之声）

测试官用 19 条变异测出「10 条还活着的假绿」，逐条修：

  🔴 1a DoD 30/32 的网络 API 名单漏了 `wx.request` 等小程序自己的出网 API
          → 名单补全，并加**运行时打桩**（在 sandbox 注入 wx 对象记录全部出网调用）
  🔴 1b DoD 51 用**源码 grep** 验用户可见文案 → 注释骗过（把隐私详情三段删掉只留注释仍全绿）
          → 改验**渲染层**（renderSettings 后读 viewport.innerHTML）
  🔴 1c DoD 39 只查硬编码 9 类 → 新增可点元素一律不管（6 类实测 < 44px 却全绿）
          → 加「cursor:pointer 全集扫描」：每条可点规则要么声明 ≥44px 高度，要么在显式豁免清单里
  🔴 1d DoD 40 只查三个颜色字符串 → 弧长完全没验（pct 取反 / dashoffset 恒 0 两条变异都存活）
          → 解析 stroke-dasharray / stroke-dashoffset，实算弧长比
  🔴 1e DoD 50 只查字面量存在性 → 「样本 ≥ 100 台」改成 10 台仍全绿
          → 改**解析式断言**（抽出 N 断言 N === 100），并要求 §1.5 与 §13 两处定义逐字一致
  🔴 1f 运行时登记防不住**恒真断言**（掏空成 assert(true) 仍计数 1）
          → 加「自检里禁止出现 assert(true / assert(1)」的自我检查
  🔴 2  对账上界**硬编码**（`n <= 51`）→ PRD 一增长就静默漏掉
          → 改为**从 PRD §13 文本解析**最大编号，并断言编号连续
  🟠 3  A 组修完后两条断言仍编码着**旧规则**（DoD 25 的「天前到期」、DoD 48 的「1:1 正方形」）
          → 规则改了必须同批改断言（这条是纪律，不是 bug）
"""
import io, sys

P = "tools/selfcheck.js"
s = io.open(P, encoding="utf-8").read()
orig = s.count("\n") + 1
REPS = []


def rep(old, new):
    REPS.append((old, new))


# ==================================================================
# 1. DoD 25：详情大数字现在是「N天前」（与列表卡、PRD §6.3 一致）
# ==================================================================
rep(
    """  const bigNum = numOf(html, />(\\d+)<small>天前到期<\\/small>/);   // 详情大数字是「天前到期」，列表卡才是「天前」""",
    """  const bigNum = numOf(html, />(\\d+)<small>天前<\\/small>/);   // 详情大数字与列表卡同一分支（§6.3）""",
)

# ==================================================================
# 2. DoD 48：日历格宽度交给轨道，不能用 aspect-ratio:1
# ==================================================================
rep(
    """  assert(/\\.cd-cell\\{[^}]*aspect-ratio:1/.test(src), "缺少 aspect-ratio:1（格子应为 1:1 正方形）");""",
    """  // ⚠️ 宽度必须交给**网格轨道**：`aspect-ratio:1` + `min-height:44px` 会把 44px 最小高度
  // **传递到宽度轴**（min-width:auto）→ 格子实为 44×44 → 7 列 320px 溢出容器 298px，最右一列被裁 8px。
  assert(/\\.cd-cell\\{[^}]*width:100%/.test(src), "日历格宽度必须交给网格轨道（width:100%）");
  assert(!/\\.cd-cell\\{[^}]*aspect-ratio:1/.test(src),
         "日历格不得用 aspect-ratio:1 —— 44px 最小高度会传递到宽度轴，7 列网格溢出 22px、最右列被裁");
  assert(/\\.cd-cell\\{[^}]*min-height:44px/.test(src), "日历格高度必须 ≥ 44px");""",
)

# ==================================================================
# 3. DoD 40：验弧长，不只是三个颜色字符串
# ==================================================================
rep(
    """  assert(viewport.innerHTML.indexOf("#2E6B4E") >= 0, "长保质期物品应为绿色环（满环）");
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -1010));
  g.UI.detailId = "r1"; g.renderDetail("r1");
  assert(viewport.innerHTML.indexOf("#C0392B") >= 0, "已过期物品应为红色环（0% 空环）");
  assert(viewport.innerHTML.indexOf("已过期") >= 0, "中心/胶囊应标明已过期");""",
    """  assert(viewport.innerHTML.indexOf("#2E6B4E") >= 0, "长保质期物品应为绿色环（满环）");
  // ⚠️ 此前只查三个颜色字符串 —— 弧长完全没验（pct 取反 / dashoffset 恒 0 两条变异都存活）。
  // 现在从 SVG 解析 stroke-dasharray / stroke-dashoffset，实算弧长比。
  const ring = (html) => {
    const m = html.match(/stroke-dasharray="([\\d.]+)" stroke-dashoffset="([\\d.]+)"/);
    return m ? { C: parseFloat(m[1]), off: parseFloat(m[2]) } : null;
  };
  const r1 = ring(viewport.innerHTML);
  assert(r1, "应渲染出环形进度（stroke-dasharray / stroke-dashoffset）");
  assert(Math.abs(r1.off) < 0.01, "剩余 ≥ 365 天应为满环（dashoffset = 0），实际 " + r1.off);
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -1010));
  g.UI.detailId = "r1"; g.renderDetail("r1");
  assert(viewport.innerHTML.indexOf("#C0392B") >= 0, "已过期物品应为红色环（0% 空环）");
  assert(viewport.innerHTML.indexOf("已过期") >= 0, "中心/胶囊应标明已过期");
  const r2 = ring(viewport.innerHTML);
  assert(r2, "已过期物品也应渲染出环形进度");
  assert(Math.abs(r2.off - r2.C) < 0.01, "已过期应为 0% 空环（dashoffset = 周长），实际 " + r2.off + " / C=" + r2.C);
  // 中间档：剩余 100 天 → dashoffset ≈ C × (1 − 100/365)
  g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -900));
  g.UI.detailId = "r1"; g.renderDetail("r1");
  const r3 = ring(viewport.innerHTML);
  assert(r3, "中间档也应渲染出环形进度");
  const want = r3.C * (1 - 100/365);
  assert(Math.abs(r3.off - want) < 0.5, "剩余 100 天的弧长应为 C×(1−100/365)≈" + want.toFixed(1) + "，实际 " + r3.off);""",
)

# ==================================================================
# 4. DoD 50：解析式断言 + 两处定义必须一致
# ==================================================================
rep(
    """  assert(prd.indexOf("样本 ≥ 100 台设备") >= 0, "失败线必须带最小样本量门槛");
  assert(prd.indexOf("样本不足 100 台则该期不判定失败") >= 0, "样本不足时应不判定失败");""",
    """  // ⚠️ 必须**解析数值**而不是查字符串 —— 「样本 ≥ 100 台」改成「10 台」时 indexOf 照样命中。
  const sampleN = (prd.match(/样本\\s*≥\\s*(\\d+)\\s*台设备/) || [])[1];
  assert(sampleN !== undefined, "失败线必须带最小样本量门槛（样本 ≥ N 台设备）");
  assert(parseInt(sampleN, 10) === 100, "最小样本量门槛必须是 100 台，实际 " + sampleN);
  assert(prd.indexOf("样本不足 100 台则该期不判定失败") >= 0, "样本不足时应不判定失败");
  // 两处定义（§1.5 指标表 与 §13 DoD 50）必须**逐字一致** —— 否则一处改成 10 台没人发现
  const sec15 = prd.slice(prd.indexOf("### 1.5"), prd.indexOf("### 1.6"));
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const n15 = (sec15.match(/样本\\s*≥\\s*(\\d+)\\s*台设备/) || [])[1];
  const n13 = (sec13.match(/样本\\s*≥\\s*(\\d+)\\s*台设备/) || [])[1];
  assert(n15 !== undefined && n13 !== undefined, "两处都应写明样本门槛");
  assert(n15 === n13, "§1.5 与 §13 的样本门槛必须一致：" + n15 + " vs " + n13);
  const d15 = (sec15.match(/分母\\s*=\\s*([^；|\\n]+)/) || [])[1];
  const d13 = (sec13.match(/分母\\s*=\\s*([^；|\\n]+)/) || [])[1];
  assert(d15 !== undefined && d13 !== undefined, "两处都应写明分母");
  assert(d15.replace(/\\s/g,"") === d13.replace(/\\s/g,""), "§1.5 与 §13 的分母定义必须一致：" + d15 + " vs " + d13);""",
)

# ==================================================================
# 5. DoD 30/32：网络 API 名单补全 + 运行时打桩
# ==================================================================
rep(
    """  const netApis = ["fetch(", "XMLHttpRequest", "sendBeacon", "WebSocket", "axios", ".open("];""",
    """  // ⚠️ 名单原先只有 6 个浏览器 API，**漏了小程序自己的 wx.request 等** ——
  // 而目标平台是小程序，wx.request 才是最常用的出网 API。
  const netApis = ["fetch(", "XMLHttpRequest", "sendBeacon", "WebSocket", "axios", ".open(",
                   "wx.request", "wx.downloadFile", "wx.uploadFile", "wx.connectSocket",
                   "EventSource", "import(", "navigator.sendBeacon", "XMLHttpRequest.upload"];""",
)

# ==================================================================
# 6. DoD 51：验渲染层，不验源码
# ==================================================================
rep(
    """  // ③ 设置页隐私行必须出现「会上报」，且不得把上报说成「只统计」
  assert(src.indexOf("只统计功能使用次数") < 0, "设置页隐私行仍把「上报」写成「统计」（把透明度做成了模糊）");
  assert(src.indexOf("会上报") > 0, "设置页隐私行必须出现「会上报」三个字");
  assert(src.indexOf("你的台账件数") > 0, "隐私行必须如实列出台账件数这一类出网");
  assert(src.indexOf("随机设备内标识") > 0, "隐私行必须如实列出设备内标识这一类出网");
  // ④ 隐私详情必须可展开，且三段齐全
  assert(src.indexOf("toggle-privacy-detail") > 0, "隐私声明必须可展开（用户要能核对，不能只让用户信）");
  assert(src.indexOf("我们会上报什么") > 0 && src.indexOf("我们不会上报什么") > 0 && src.indexOf("怎么关") > 0,
         "隐私详情必须是「上报什么 / 不上报什么 / 怎么关」三段式");""",
    """  // ③ 设置页隐私行必须出现「会上报」，且不得把上报说成「只统计」
  assert(src.indexOf("只统计功能使用次数") < 0, "设置页隐私行仍把「上报」写成「统计」（把透明度做成了模糊）");
  assert(src.indexOf("你的台账件数") > 0, "隐私行必须如实列出台账件数这一类出网");
  assert(src.indexOf("随机设备内标识") > 0, "隐私行必须如实列出设备内标识这一类出网");
  // ④ 隐私详情必须可展开，且三段齐全
  assert(src.indexOf("toggle-privacy-detail") > 0, "隐私声明必须可展开（用户要能核对，不能只让用户信）");
  // ⚠️ **验渲染层，不验源码** —— 源码 grep 会被注释骗过：
  // 把隐私详情三段从界面删掉、只留一行 HTML 注释，源码 grep 照样绿，但用户点开「隐私 ▾」看到的是**空的**。
  g.UI.page = "settings"; g.UI.privacyOpen = true; g.renderSettings();
  const openHtml = viewport.innerHTML;
  for (const seg of ["我们会上报什么", "我们不会上报什么", "怎么关"]){
    assert(openHtml.indexOf(seg) >= 0, "隐私详情（展开态）应显示「" + seg + "」");
  }
  assert(openHtml.indexOf("会上报") >= 0, "展开态必须出现「会上报」三个字");
  g.UI.privacyOpen = false; g.renderSettings();
  const closedHtml = viewport.innerHTML;
  assert(closedHtml.indexOf("我们会上报什么") < 0, "折叠态不应展开隐私详情三段");
  assert(closedHtml.indexOf("会上报") >= 0, "折叠态的摘要行也必须出现「会上报」");
  g.UI.page = "home";""",
)

# ==================================================================
# 7. DoD 39：cursor:pointer 全集扫描
# ==================================================================
rep(
    """    [ /\\.cd-cell\\{[^}]*min-height:44px/, ".cd-cell 日历格高 44px（宽受 7 列布局限制，§11 豁免）"],""",
    """    [ /\\.cd-cell\\{[^}]*min-height:44px/, ".cd-cell 日历格高 44px（宽受 7 列布局限制，§11 豁免）"],
    [ /\\.chip\\{[^}]*min-height:44px/, ".chip 分类筛选 44px"],
    [ /\\.cselect\\{[^}]*min-height:44px/, ".cselect 分类选择 44px"],
    [ /\\.datebtn\\{[^}]*min-height:44px/, ".datebtn 日期按钮 44px"],
    [ /\\.textbtn\\{[^}]*min-height:44px/, ".textbtn 次级文字按钮 44px"],
    [ /\\.cal-today,\\.cal-cancel\\{[^}]*min-height:44px/, ".cal-today/.cal-cancel 44px"],
    [ /\\.hintlink\\{[^}]*min-height:44px/, ".hintlink 建议链接 44px"],""",
)

rep(
    """  const miss = need.filter(([re]) => !re.test(src)).map(([, name]) => name);
  assert(miss.length === 0, "热区不达标：" + miss.join(" / "));
});""",
    """  const miss = need.filter(([re]) => !re.test(src)).map(([, name]) => name);
  assert(miss.length === 0, "热区不达标：" + miss.join(" / "));
  // ⚠️ 上面的清单是**硬编码的** —— 新增一个可点元素时它一律不管（变异 N03：新增 .chip2 高 30px 仍全绿）。
  // 这里从**全集**出发：扫出原型里所有带 `cursor:pointer` 的规则，
  // 逐个检查有没有声明 ≥44px 的高度，没有的必须在豁免清单里写明理由。
  const EXEMPT = [
    ".item",          // 整张物品卡（远大于 44px）
    ".cal-cell.blank",// 空白占位格，visibility:hidden 不可点
    ".cd-cell",       // 高 44px，宽由轨道决定
    ".switch"         // 靠 ::after 四个 -8px 扩展热区
  ];
  const rules = (src.match(/[^{}]+\\{[^{}]*\\}/g) || [])
    .filter(r => /cursor\\s*:\\s*pointer/.test(r))
    .map(r => ({ sel: r.split("{")[0].trim().split(/\\s*,\\s*/)[0], body: r.split("{")[1] || "" }))
    .filter(r => /^[.#][A-Za-z][\\w\\-. ]*$/.test(r.sel));
  const tooSmall = rules.filter(r => {
    if (EXEMPT.some(x => r.sel === x || r.sel.indexOf(x) === 0)) return false;
    return !/min-height\\s*:\\s*4[4-9]px/.test(r.body) && !/height\\s*:\\s*4[4-9]px/.test(r.body);
  });
  assert(tooSmall.length === 0,
         "这些可点元素没有声明 ≥44px 高度，且不在豁免清单里：" + tooSmall.map(r => r.sel).join(", "));
});""",
)

# ==================================================================
# 8. 对账：上界从 PRD 解析 + 禁恒真断言
# ==================================================================
rep(
    """check("DoD 1–51 逐条对账（**运行时登记**）：每条都已登记，且至少有一条成功断言", () => {
  // ⚠️ 此前是对整个文件做「标记字符串」子串扫描 —— 标记留在注释里（变异 M7）、
  // 断言体被掏空（变异 M3）都照样绿。现在改为**运行时登记**：只有真正跑过的断言才进表。
  const MANUAL = [33, 34, 47];   // 真机走查 / iOS 推送降级 / 小程序端首帧加载态 —— 只能人工验收
  const miss = [], weak = [];
  for (let n = 1; n <= 51; n++){
    if (MANUAL.indexOf(n) >= 0) continue;
    if (!REG[n]){ miss.push(n); continue; }
    if (REG[n].asserts === 0) weak.push(n);
  }
  assert(miss.length === 0, "这些 DoD 在运行时没有登记（标记可能只存在于注释里）：" + miss.join(", "));
  assert(weak.length === 0, "这些 DoD 登记了但一条成功断言都没有（断言体可能被掏空）：" + weak.join(", "));
});""",
    """check("DoD 逐条对账（**运行时登记 + 上界从 PRD 解析**）：每条都已登记，且至少有一条成功断言", () => {
  // ⚠️ 此前是对整个文件做「标记字符串」子串扫描 —— 标记留在注释里（变异 M7）、
  // 断言体被掏空（变异 M3）都照样绿。现在改为**运行时登记**：只有真正跑过的断言才进表。
  // ⚠️ 上界**不得硬编码** —— 写死 51 时 PRD 加一条 DoD 52 就静默漏掉（同一个坑复发过两次），
  // 必须从 PRD §13 的文本里解析出最大编号。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec13 = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const nums = [...sec13.matchAll(/^(\\d+)\\.\\s/gm)].map(m => parseInt(m[1], 10));
  assert(nums.length > 0, "未能从 PRD §13 解析出 DoD 编号");
  const max = Math.max.apply(null, nums);
  assert(nums.length === max, "§13 的 DoD 编号应连续 1.." + max + "，实际 " + nums.length + " 条");
  const MANUAL = [33, 34, 47];   // 真机走查 / iOS 推送降级 / 小程序端首帧加载态 —— 只能人工验收
  const miss = [], weak = [];
  for (let n = 1; n <= max; n++){
    if (MANUAL.indexOf(n) >= 0) continue;
    if (!REG[n]){ miss.push(n); continue; }
    if (REG[n].asserts === 0) weak.push(n);
  }
  assert(miss.length === 0, "这些 DoD 在运行时没有登记（标记可能只存在于注释里）：" + miss.join(", "));
  assert(weak.length === 0, "这些 DoD 登记了但一条成功断言都没有（断言体可能被掏空）：" + weak.join(", "));
  // ⚠️ 运行时登记防不住**恒真断言**（掏空成 assert(true) 仍计数 1）→ 直接禁止这种形态出现在自检里
  const self = fs.readFileSync(__filename, "utf8");
  const taut = self.match(/assert\\(\\s*(true|1)\\b/g) || [];
  assert(taut.length === 0, "自检里不得出现恒真断言 assert(true) / assert(1)：" + taut.length + " 处");
});""",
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
print("✅ 自检（第十批C）已更新：%d 处精确替换" % len(REPS))
print("   行数 %d → %d" % (orig, s.count("\n") + 1))
