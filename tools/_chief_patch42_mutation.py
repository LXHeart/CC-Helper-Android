# -*- coding: utf-8 -*-
"""第十批 C-4：变异清单修锚点（M4/M6 因 patch36 改原型而失配）+ 补 9 条新变异。

原则：每条新判据都要有对应变异 —— 「把实现改坏，断言必须变红」。
"""
import io, os, sys

TARGET = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools", "mutation-check.js")

REPS = [
    # M4：patch36 把 .cd-cell 改成 width:100%（去 aspect-ratio:1），旧锚点失效；
    #     顺带修掉一个潜伏 bug：原 `to:` 行**少了一个结束引号** → 字符串一路吞到 M7 的下一个双引号。
    (
        r"""    from: ".cd-cell{\n  aspect-ratio:1;min-height:44px;",
    to:   ".cal-cell{\n  aspect-ratio:1;min-height:44px;""",
        r"""    from: ".cd-cell{\n  width:100%;min-height:44px;",
    to:   ".cal-cell{\n  width:100%;min-height:44px;",""",
    ),
    # M6：patch36 引入 daysParts() 纯函数，详情大数字改从它出，旧锚点失效
    (
        r"""    from: '(it.days<0?Math.abs(it.days):it.days)}<small>',
    to:   '(it.days<0?Math.abs(it.days)+10:it.days)}<small>'""",
        r"""    from: 'if (d < 0) return { num:String(Math.abs(d)), unit:"天前" };',
    to:   'if (d < 0) return { num:String(Math.abs(d)+10), unit:"天前" };'""",
    ),
    # 追加 M12-M20：覆盖第十批新增的全部判据
    (
        r"""  {
    id: "M11",
    desc: "首页角标不再等于提醒中心条目数（DoD 17 恒等式）",
    file: "prototype/index.html",
    from: '${un>99?"99+":un}',
    to:   '${un>99?"99+":un+1}'   // 角标 +1 → 与提醒中心条目数不再恒等
  }
];""",
        r"""  {
    id: "M11",
    desc: "首页角标不再等于提醒中心条目数（DoD 17 恒等式）",
    file: "prototype/index.html",
    from: '${un>99?"99+":un}',
    to:   '${un>99?"99+":un+1}'   // 角标 +1 → 与提醒中心条目数不再恒等
  },
  {
    id: "M12",
    desc: "折叠态隐私摘要改回「只上报」（用户不展开就看不到「会上报」，DoD 51）",
    file: "prototype/index.html",
    from: "我们会上报功能使用次数、你的台账件数",
    to:   "我们只上报功能使用次数、你的台账件数"
  },
  {
    id: "M13",
    desc: "统计卡 .stat 去掉 min-height:44px（内容撑高但无显式声明，热区判据失守，DoD 39）",
    file: "prototype/index.html",
    from: "flex:1;min-height:44px;border-radius:18px;padding:16px 10px;",
    to:   "flex:1;border-radius:18px;padding:16px 10px;"
  },
  {
    id: "M14",
    desc: "handledCount 恒为 0（空态第二分叉消失，用户清完台账就说「你什么都没有」，DoD 55）",
    file: "prototype/index.html",
    from: "const handledCount = DB.items.filter(it => it.handledAt).length;",
    to:   "const handledCount = 0;"
  },
  {
    id: "M15",
    desc: "toggle-analytics 改回「先置位再上报」（关闭动作被自己的开关掐掉，DoD 57）",
    file: "prototype/index.html",
    from: "    DB.analytics = true;\n    track(\"analytics_toggle\", { enabled: String(next) });\n    DB.analytics = next;",
    to:   "    DB.analytics = next;\n    track(\"analytics_toggle\", { enabled: String(next) });"
  },
  {
    id: "M16",
    desc: "首屏空态文案改回「30 秒」（用户可见第一句话变成没兑现的承诺，DoD 54）",
    file: "prototype/index.html",
    from: "点下方 + 添加第一件<br>记下家里东西的到期日",
    to:   "点下方 + 添加第一件<br>包装在手边时 30 秒录完"
  },
  {
    id: "M17",
    desc: "PRD §1.5 分母去掉「关闭埋点的设备不计入分母」（正确隐私选择被算成流失，DoD 53）",
    file: "docs/PRD.md",
    from: "**分母 = 首次成功录入的设备数（关闭埋点的设备不计入分母）**",
    to:   "**分母 = 首次成功录入的设备数**"
  },
  {
    id: "M18",
    desc: "PRD §14.3 隐私回调只写 agree、不写 disagree（用户点不同意时弹窗永远挂着，DoD 52）",
    file: "docs/PRD.md",
    from: "resolve({ event: 'disagree' })",
    to:   "resolve({ event: 'ignore' })"
  },
  {
    id: "M19",
    desc: "PRD §11 基础库门槛改回 2.20（隐私能力自 2.32.3 起才有，DoD 52）",
    file: "docs/PRD.md",
    from: "基础库 **≥ 2.32.3**",
    to:   "基础库 **≥ 2.20**"
  },
  {
    id: "M20",
    desc: "PRD §14.5 删掉 packNpmManually（npm 三步前置缺失，上线直接失败，DoD 56）",
    file: "docs/PRD.md",
    from: "packNpmManually",
    to:   "packNpmDisabled"
  }
];""",
    ),
]


def main():
    with io.open(TARGET, encoding="utf-8") as f:
        src = f.read()

    misses = []
    for old, new in REPS:
        c = src.count(old)
        if c != 1:
            misses.append((c, old[:80]))
    if misses:
        for c, o in misses:
            sys.stderr.write("MISS(%d): %s\n" % (c, o))
        sys.exit(1)

    for old, new in REPS:
        src = src.replace(old, new, 1)

    with io.open(TARGET, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK: %d reps applied -> %s" % (len(REPS), TARGET))


if __name__ == "__main__":
    main()
