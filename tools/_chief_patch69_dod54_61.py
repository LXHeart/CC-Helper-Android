# -*- coding: utf-8 -*-
"""第二十九批：补第十轮条目的**断言与新 DoD**（DoD 优先，断言随规则同批）。

【范围】
  交互师 🟠-2 的 DoD 54 新形态 → 断言必须改成**模式匹配 + 扫区间**（换个数字不能绕过）
  交互师 🟡-1 + 用户之声 🟠B → DoD 55 表述收窄（不带件数），断言同步
  用户之声 🟠F → 新增 **DoD 61**：本地数据可恢复性的如实告知（导出/清空/微信缓存）
  用户之声 🟠E → DoD 61 ③ 覆盖删除确认框
  用户之声 🟡7 → device_id 表述断言
  用户之声 🟠D → 北极星「自愿样本」口径 + 30%/15% 标注初始假设值（PRD 侧 + 断言）
  架构师 🟠-2 → DoD 50④ 补「在 D+7 观察窗内」时间窗

【为什么 DoD 54 的断言必须扫区间】
  原断言只查「30 秒」三个字 → 改成「20–25 秒」「25 秒」「2 分钟」即绕过。
  → 新断言查**计时形态**（`\\d+\\s*(秒|分钟|分|s|min)`），且**扫全文区间**（PRD §1.3 / §1.6 /
    §5.1 / 原型渲染层），不是只查首屏。
  ⚠️ 注意：§1.6 是**允许**出现秒数的地方（内部成本说明），所以区间扫描要**排除 §1.6 的边界说明**，
    改成「§1.6 里的秒数必须带双重前提」。

【为什么北极星要补「自愿样本」口径（用户之声 🟠D）】
  剔除「观察窗内关闭过埋点的设备」后，剩下的全是**从未关过埋点**的设备 ——
  北极星只代表**自愿样本**，不是全量用户留存。
  报告指出读数是**偏低**不是偏高：「先关后开且 D+7 当天真的回来了」的设备被整台剔掉 → 分子少了一个真实回访。
  → PRD 必须写明：① 这是自愿样本口径；② 30%/15% 是**初始假设值**，首个 cohort 出数后校准并记录日期。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
COVER = os.path.join(ROOT, "tools", "dod_coverage_check.js")

# ============================================================
# PRD
# ============================================================
PRD_REPS = [
    # ---- ① §1.5 北极星：自愿样本口径 + 初始假设值（用户之声 🟠D） ----
    # ⚠️ 北极星在 §1.5 的**指标表格行**里（不是独立段落）→ 锚点取该行的末尾。
    (
        r"""→ ①取不到则降级为「日均 `home_view` 设备数」等可直接取到的口径；②取不到则**必须走导出明细自算**（这条前置要一并落地，否则落地时会被当成「后台自带」才发现做不到，指标变成「怎么算都不对」） |""",
        r"""→ ①取不到则降级为「日均 `home_view` 设备数」等可直接取到的口径；②取不到则**必须走导出明细自算**（这条前置要一并落地，否则落地时会被当成「后台自带」才发现做不到，指标变成「怎么算都不对」） |
> ⚠️ **本指标只覆盖「从未关闭过埋点」的设备群（自愿样本），读数不代表全量用户留存**
> （用户之声第十轮 🟠D）：分母已剔除「在 D+7 观察窗内**任一时点**关闭过埋点」的设备 →
> 剩下的全是自愿上报者 → 剔除后剩下的样本**不再代表全量用户**。
> ⚠️ **这个口径会让读数系统性偏低，不是偏高**：一台「先关后开」且 D+7 当天真回来了的设备，
> 按新口径被**整台剔除** → 分子少了一个**真实回访** → 活跃率被低估。
> → 这是「隐私换数据」的**既定代价**，不是指标算错了；解读时必须知道分母是谁。
> ⚠️ **30% / 15% 是初始假设值，不是实测结论**（全文此前无任何推导）：
> 剔除规则一改基线就变 → 两个数在首个 cohort 出数前**不可与后续数字直接比较**。
> → 首个 cohort 出数后必须按实际分布**校准并记录校准日期**，否则失败线永远对不上现实。 |""",
    ),
]

# ============================================================
# selfcheck.js
# ============================================================
SELF_REPS = [
    # ---- ② DoD 54 断言：模式匹配 + 扫区间 ----
    (
        r"""check("首屏文案不承诺「30 秒」【DoD 54】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec516 = prd.slice(prd.indexOf("### 5.1"), prd.indexOf("### 5.2"));
  assert(sec516.indexOf("首屏文案不要承诺") >= 0, "§5.1 必须写明首屏文案不得承诺 30 秒");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  assert(src.indexOf("记下家里东西的到期日") >= 0, "原型首屏应写「记下家里东西的到期日」");
  // ⚠️ 验**渲染层**，不验源码：删掉首屏文案、只留注释，源码 grep 照样绿
  resetEmptyLedger();
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(visibleHTML().indexOf("还没有物品") >= 0, "空态应显示「还没有物品」");
  assert(visibleHTML().indexOf("30 秒") < 0, "空态首屏不得出现「30 秒」");
  assert(visibleHTML().indexOf("记下家里东西的到期日") >= 0, "空态首屏应出现「记下家里东西的到期日」");
});""",
        r"""check("对外文案不承诺秒数：扫区间 + 模式匹配，换数字不能绕过【DoD 54】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec516 = prd.slice(prd.indexOf("### 5.1"), prd.indexOf("### 5.2"));
  assert(sec516.indexOf("首屏文案不要承诺") >= 0, "§5.1 必须写明首屏文案不得承诺秒数");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  assert(src.indexOf("记下家里东西的到期日") >= 0, "原型首屏应写「记下家里东西的到期日」");
  // ⚠️ 验**渲染层**，不验源码：删掉首屏文案、只留注释，源码 grep 照样绿
  resetEmptyLedger();
  g.UI.page = "home"; g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.showHandled = false;
  g.renderHome();
  assert(visibleHTML().indexOf("还没有物品") >= 0, "空态应显示「还没有物品」");
  assert(visibleHTML().indexOf("记下家里东西的到期日") >= 0, "空态首屏应出现「记下家里东西的到期日」");
  // ⚠️ **判据是「计时形态」而非某个具体数字** —— 只查「30 秒」的话，
  //   改成「20–25 秒」「25 秒」「2 分钟」即绕过（交互师第十轮 🟠-2）。
  const TIME_FORM = /\d+\s*(秒|分钟|分鐘|s\b|min\b)/;
  assert(!TIME_FORM.test(visibleHTML()), "空态首屏不得出现任何计时表述：" + visibleHTML().match(TIME_FORM));
  // ⚠️ **扫区间**：§1.3 是最容易被抄进商店介绍的一节 → 它也必须没有秒数（用户之声第十轮 🔴C）
  // ⚠️ **区间必须切到「小节」而不是「章」**：`indexOf("## 2.")` 切出的是整个 §1（**包含 §1.6**），
  //   而 §1.6 是**允许**出现秒数的地方（内部成本说明）→ 用章级区间会让这条断言必然变红。
  const sec13 = prd.slice(prd.indexOf("### 1.3"), prd.indexOf("### 1.4"));
  assert(!TIME_FORM.test(sec13), "PRD §1.3 不得出现任何计时表述（它会被抄进商店介绍）：" + sec13.match(TIME_FORM));
  // ⚠️ §1.6 是**允许**出现秒数的地方（内部成本说明）→ 但必须带双重前提
  const sec16 = prd.slice(prd.indexOf("### 1.6"), prd.indexOf("### 1.7"));
  if (TIME_FORM.test(sec16)){
    assert(sec16.indexOf("熟练后") >= 0 && sec16.indexOf("包装在手边") >= 0,
           "§1.6 出现秒数时必须同时带「熟练后」与「包装在手边」两个前提");
    assert(sec16.indexOf("不写秒数") >= 0 || sec16.indexOf("不得出现") >= 0,
           "§1.6 必须写明「对外文案不写秒数」");
  }
});""",
    ),
    # ---- ③ DoD 55 断言：表述收窄（不带件数）已在 patch68 落地；这里补 DoD 61 的断言 ----
    (
        r"""check("空态分叉为三种：处理过 / 曾有过但删光 / 从未有过【DoD 55】", () => {""",
        r"""check("本地数据可恢复性必须如实告知：导出不等于备份 / 清除缓存不清数据 / 删除无法找回【DoD 61】", () => {
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  // ① 导出必须如实说明「只能导出、暂不支持导回」（用户之声第十轮 🟠F）
  //    ⚠️ v1.0 没有导入入口 → 「导出」是用户安全感的主要来源，必须说清它的边界。
  assert(src.indexOf("暂不支持导回") >= 0, "导出设置行必须写明「暂不支持导回本应用」");
  // ② 清空必须如实说明「微信的清除缓存不会删除这里的数据」
  assert(src.indexOf("清除缓存") >= 0 && src.indexOf("不会删除这里的数据") >= 0,
         "清空设置行必须写明「微信的『清除缓存』不会删除这里的数据」");
  // ③ 删除确认框必须说「无法恢复，也暂时无法从备份找回」（用户之声第十轮 🟠E）
  assert(src.indexOf("暂时无法从备份找回") >= 0, "删除确认框必须写明「暂时无法从备份找回」");
  // ④ PRD 侧必须有同样的口径（不能只有原型写）
  assert(prd.indexOf("暂不支持导回") >= 0 || prd.indexOf("导出不等于") >= 0,
         "PRD 必须写明「导出不可导回」这一事实");
  // ⑤ device_id 的作用表述必须改准（用户之声第十轮 🟡7）
  //    ⚠️ 断言串要选**稳定子串**：「把这台设备的多次使用记在一起」并不存在于文案里
  //    （实际是「用来把你这台设备的多次使用记在一起」）→ 查一个中间夹了字的串会永远不命中。
  assert(src.indexOf("同一次上报归到一台设备") < 0, "device_id 的表述不得再用「把同一次上报归到一台设备」（语义是反的）");
  assert(src.indexOf("多次使用记在一起") >= 0,
         "device_id 的表述必须改成「把你这台设备的多次使用记在一起」");
  assert(src.indexOf("不关联你的任何个人信息") >= 0, "device_id 必须说明「不关联你的任何个人信息」");});

check("空态分叉为三种：处理过 / 曾有过但删光 / 从未有过【DoD 55】", () => {""",
    ),
]

# ============================================================
# dod_coverage_check.js：MAP 加 61
# ============================================================
COVER_REPS = [
    (
        r"""  60: ["写盘失败不得谎报成功", "影子键恢复的 threshold"],
};""",
        r"""  60: ["写盘失败不得谎报成功", "影子键恢复的 threshold"],
  61: ["本地数据可恢复性必须如实告知"],
};""",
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
    apply(PRD, PRD_REPS, "PRD")
    apply(SELF, SELF_REPS, "SELF")
    apply(COVER, COVER_REPS, "COVER")
