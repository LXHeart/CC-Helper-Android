# -*- coding: utf-8 -*-
"""第四十七批：落地第十轮「测试官」两条。

【范围】
  测试官 🟠S2 40 条自动验收 DoD 中有若干条**无变异证明可证伪** → 至少补 6 条变异：
           DoD 30（加 `fetch(`）/ DoD 32 / DoD 35（加工由文本字段）/ DoD 7（改 `sv > 9999`）/
           DoD 12（改区间口径）/ DoD 21（加导出键）/ DoD 2（改标题）
  测试官 🟠S3 DoD 33 / 34 / 47 只有**要求句、没有判定标准** → 补「验收步骤 + 通过条件 + 留痕要求」

【为什么「40 条 DoD 无变异证明」是个真问题】
  「断言全绿」不等于「断言有用」—— 一条从没被变异挑战过的断言，
  它的**可证伪性是未经验证的假设**。变异检查是唯一能证伪这个假设的手段。
  → 本批补的 6 条都是**改实现而不改断言**的变异，验证对应断言确实会红。

【DoD 47 的判定标准为什么要特别写】
  「加载态 ≠ 空态」在 H5 原型里**基本不可见**（同步 localStorage 读取，没有真正的加载窗口），
  但在小程序端 `wx.getStorage` 是**异步**的 → 加载态**真实存在** → 判据必须在**真机**上验。
  → PRD 必须写明「H5 同步读无加载态，**本条不适用**」，否则实现者/验收者会困惑。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PRD = os.path.join(ROOT, "docs", "PRD.md")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

# ============================================================
# PRD：DoD 33 / 34 / 47 补判定标准
# ============================================================
PRD_REPS = [
    (
        r"""33. **iOS 推送降级路径成立**（§14.2）：v1.0 只做应用内提醒（首页角标 + 提醒中心），
    订阅消息列为 v1.1 可选且**必须由用户 TAP 手势同步触发**，不得在 onLoad/onShow/定时器里调用。
34. 真机 iOS / Android 各一台走通全流程，无布局错位与安全区遮挡。""",
        r"""33. **iOS 推送降级路径成立**（§14.2）：v1.0 只做应用内提醒（首页角标 + 提醒中心），
    订阅消息列为 v1.1 可选且**必须由用户 TAP 手势同步触发**，不得在 onLoad/onShow/定时器里调用。
    **验收步骤**：① 在 iOS 真机上把应用切到后台 → 保持 3 天不打开 → 重新打开；
    ② 检查角标与提醒中心是否按 §6.1 的档位规则显示；
    ③ 确认**没有任何**订阅消息推送到达。
    **通过条件**：①②③ 三项**全部**满足；尤其 ③ —— iOS 上必须**收不到**推送（系统一次性订阅授权的限制）。
    **留痕**：录屏 + 截图（角标、提醒中心）；③ 的「收不到」以**推送列表截图**为准
    （不能只写「已验证」——「没收到」本身无法自证，必须有截图作为「当时确实没有」的证据）。
    > ⚠️ **本条必须在真机上验，H5 原型不适用**（原型没有推送通道）。

34. 真机 iOS / Android 各一台走通全流程，无布局错位与安全区遮挡。
    **验收步骤**：在 iOS 与 Android 各一台真机上依次走完
    ① 首次打开空态 → ② 添加物品（含「生产日期 + 保质期」与「开封日期 + 开封后期限」两组各一次）
    → ③ 首页三张统计卡 → ④ 详情页 → ⑤ 提醒中心 → ⑥ 设置页（导出 + 清空）→ ⑦ 连续录入模式。
    **通过条件**：无横向滚动、无文字截断、无元素重叠；**底部操作区不被 Home Indicator 遮挡**
    （iOS 底部安全区留白 ≥ 34pt）；两台设备的布局判断**一致**（同一断点下不出现一台正常一台错位）。
    **留痕**：每台设备 7 张截图（覆盖上述 7 个界面）+ 一段录屏（连续录入模式）。
    > ⚠️ **「无错位」是主观描述，必须写成可判定的条件**（无横向滚动 / 无截断 / 无重叠 / 安全区数值）——
    > 否则每个验收者都能得出「看起来还行」的结论，这条就永远无法判定通过或不通过。""",
    ),
    (
        r"""47. **加载态 ≠ 空态**（§5.1 / §11 / §12）：数据未就绪时显示**加载态**（骨架 / 留白），
    **不得显示「还没有物品」空态**（否则用户以为自己的台账被清空了）；
    `home_view` **只在数据就绪并完成首次渲染后上报一次**，不得在加载态上报（否则北极星被一批假 0 污染）。""",
        r"""47. **加载态 ≠ 空态**（§5.1 / §11 / §12）：数据未就绪时显示**加载态**（骨架 / 留白），
    **不得显示「还没有物品」空态**（否则用户以为自己的台账被清空了）；
    `home_view` **只在数据就绪并完成首次渲染后上报一次**，不得在加载态上报（否则北极星被一批假 0 污染）。
    **验收步骤**（**必须在小程序端验，H5 同步读无加载态 → 本条在原型上不适用**）：
    ① 冷启动小程序，在 `wx.getStorage` 的回调返回前截图（此时应见加载态）；
    ② 回调返回后截图（此时应见真实内容或「还没有物品」空态）；
    ③ 检查 `home_view` 事件的**上报时机与次数**。
    **通过条件**：
    ① 画面上**不得**出现「还没有物品」（也不得出现「你删掉物品了」等任何空态文案）；
    ② 数据里有物品时显示物品列表，没有时显示「还没有物品」；
    ③ `home_view` **恰好上报 1 次**，且时间戳**晚于**首次渲染完成。
    **留痕**：① ② 两张截图（时间戳相差可见）+ 埋点日志截图（事件条数与时间戳）。
    > ⚠️ **「H5 原型不适用」必须写明**：`localStorage` 是**同步**读取，原型没有真正的加载窗口 →
    > 若不写明，验收者会在原型上找一个**不存在**的加载态，然后误判为「没实现」。""",
    ),
]

# ============================================================
# mutation-check：补 6 条变异
# ============================================================
MUT_REPS = [
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M57",
    desc: "DoD 30：断网状态下多出一个 fetch( 请求（网络约束被破）",
    file: "prototype/index.html",
    from: "  try{ if (typeof wx !== \"undefined\" && wx && wx.reportEvent) wx.reportEvent(name, payload); }catch(e){}",
    to:   "  try{ if (typeof wx !== \"undefined\" && wx && wx.reportEvent) wx.reportEvent(name, payload); fetch(\"/probe\"); }catch(e){}"
  },
  {
    id: "M58",
    desc: "DoD 35：上报 payload 里塞进用户自填的分类名（字段白名单被破）",
    file: "prototype/index.html",
    from: "  EVENT_LOG.push(Object.assign({ name:name, ts:Date.now() }, payload));",
    to:   "  EVENT_LOG.push(Object.assign({ name:name, ts:Date.now() }, payload, { category_name: (DB.categories[0]||{}).name }));"
  },
  {
    id: "M59",
    desc: "DoD 7：保质期上限校验从 9999 放宽到 99999（上限失效）",
    file: "prototype/index.html",
    from: "sv > 9999",
    to:   "sv > 99999"
  },
  {
    id: "M60",
    desc: "DoD 12：提醒档位判读改回子串匹配（档位去重失效）",
    file: "prototype/index.html",
    from: "return String(bits).split(\"|\").includes(ch);",
    to:   "return String(bits).indexOf(ch) >= 0;"
  },
  {
    id: "M61",
    desc: "DoD 21：导出产物多带一个键（与本地存储不再同构 → 回导失败）",
    file: "prototype/index.html",
    from: "  return JSON.stringify({",
    to:   "  return JSON.stringify({\n    extraKey: 1,"
  },
  {
    id: "M62",
    desc: "DoD 2：首页标题改掉（首页渲染含关键元素被破）",
    file: "prototype/index.html",
    from: "<h1>保质期管家</h1>",
    to:   "<h1>到期日提醒</h1>"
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
    apply(MUT, MUT_REPS, "MUT")
