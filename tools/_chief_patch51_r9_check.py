# -*- coding: utf-8 -*-
"""第十二批 C：自检 + 变异 + 快照结构修正。

自检：
  ① 修 DoD 52 的断言 —— 原来它用正则锁死了**缺 buttonId 的错误写法**（官方标注 agree 时 buttonId 必填）；
     补「覆盖式注册」与「注册位置不是硬性要求」的断言。
  ② 新增 DoD 59：描边色实算 ≥3:1 + 焦点可见 + PRD 无废弃类名。
变异：M24–M27 覆盖上述新判据。
PRD：把 §14.3 里**逐字引用旧错误写法**的两处改掉（否则「不得出现旧写法」的断言会被自己的解释文字触发）。
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SC = os.path.join(ROOT, "tools", "selfcheck.js")
MC = os.path.join(ROOT, "tools", "mutation-check.js")
PRD = os.path.join(ROOT, "docs", "PRD.md")

PRD_REPS = [
    (
        r"""     ⚠️ 早前版本写的是 `resolve({ event: 'agree' })`（**缺 buttonId**）—— 照此实现，用户点了同意**导出依然失败**""",
        r"""     ⚠️ 早前版本写的是**不带 `buttonId` 的 agree 写法** —— 照此实现，用户点了同意**导出依然失败**""",
    ),
    (
        r"""     ⚠️ **早前版本写的「小程序要求在 `onLaunch` 注册，不能在页面里注册」是错误表述** ——""",
        r"""     ⚠️ **早前版本把注册位置写成了硬性要求（必须 `onLaunch`、禁止在页面注册）—— 那是错误表述**：""",
    ),
]

OLD_DOD52 = r"""  // ② 回调第一个参数是 resolve 函数，必须主动调用
  assert(/resolve\(\{\s*event:\s*'agree'\s*\}\)/.test(sec143), "§14.3 必须写明 resolve({ event: 'agree' })");
  assert(/resolve\(\{\s*event:\s*'disagree'\s*\}\)/.test(sec143), "§14.3 必须写明 resolve({ event: 'disagree' })");
  // ③ 同意按钮
  assert(sec143.indexOf("open-type=\"agreePrivacyAuthorization\"") >= 0, "§14.3 必须写明 open-type=\"agreePrivacyAuthorization\"");
  assert(sec143.indexOf("bindagreeprivacyauthorization") >= 0, "§14.3 必须写明 bindagreeprivacyauthorization");"""

NEW_DOD52 = r"""  // ② 回调第一个参数是 resolve 函数，必须主动调用
  // ⚠️ **agree 分支必须带 buttonId** —— 官方「resolve 接口参数」表标注 `buttonId` **仅 event=agree 时必填**，
  //    基础库会**检查对应的同意按钮是否被点击过**。缺了它：用户点了同意，导出依然 fail（errno 112），
  //    症状是「用户明明点了同意还是不让导出」，极难归因。
  assert(/resolve\(\{\s*buttonId\s*:\s*'[^']+'\s*,\s*event\s*:\s*'agree'\s*\}\)/.test(sec143),
         "§14.3 必须写明 resolve({ buttonId: 'agree-btn', event: 'agree' })（agree 时 buttonId 必填）");
  assert(/resolve\(\{\s*event\s*:\s*'disagree'\s*\}\)/.test(sec143),
         "§14.3 必须写明 resolve({ event: 'disagree' })（disagree 分支不带 buttonId）");
  assert(!/resolve\(\{\s*event\s*:\s*'agree'\s*\}\)/.test(sec143),
         "§14.3 不得写不带 buttonId 的 agree 写法 —— 用户点了同意导出依然会失败");
  // ③ 同意按钮（必须有 id，buttonId 传的就是它）
  assert(sec143.indexOf("open-type=\"agreePrivacyAuthorization\"") >= 0, "§14.3 必须写明 open-type=\"agreePrivacyAuthorization\"");
  assert(sec143.indexOf("bindagreeprivacyauthorization") >= 0, "§14.3 必须写明 bindagreeprivacyauthorization");
  assert(sec143.indexOf("agree-btn") >= 0, "§14.3 必须写明同意按钮的 id（buttonId 传的就是它）");
  // 覆盖式注册：官方原文「若重复注册监听，则只有最后一次注册会生效」
  assert(sec143.indexOf("覆盖式注册") >= 0, "§14.3 必须写明 onNeedPrivacyAuthorization 是覆盖式注册");
  assert(sec143.indexOf("只有最后一次注册会生效") >= 0, "§14.3 必须写明重复注册只有最后一次生效");
  // ⚠️ 注册位置**不是**硬性要求 —— 官方示例就在 page.js 的 onLoad 里注册（demo2/demo4 演示多页面注册）
  assert(!/小程序要求在/.test(sec143),
         "§14.3 不得写「小程序要求在 onLaunch 注册」—— 官方无此要求，官方示例就在 page.js 的 onLoad 注册");
  assert(sec143.indexOf("错误表述") >= 0, "§14.3 必须把「注册位置的硬性要求」明确标为错误表述");"""

NEW_DOD59 = r"""
check("描边色 ≥3:1 + 焦点可见 + PRD 无废弃类名【DoD 59】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  // ① 描边色**实算**（WCAG 1.4.11 非文本对比度 ≥3:1，白底）—— 不用「这个色看着还行」判断
  const lum = (h) => {
    const c = [1,3,5].map(i => parseInt(h.substr(i,2),16)/255)
      .map(x => x <= 0.03928 ? x/12.92 : Math.pow((x+0.055)/1.055, 2.4));
    return 0.2126*c[0] + 0.7152*c[1] + 0.0722*c[2];
  };
  const ratio = (a,b) => { const l1 = lum(a), l2 = lum(b); return (Math.max(l1,l2)+0.05)/(Math.min(l1,l2)+0.05); };
  const token = (name) => {
    const m = src.match(new RegExp("--" + name + "\\s*:\\s*(#[0-9A-Fa-f]{6})"));
    return m ? m[1] : null;
  };
  const colorIn = (body) => {
    const hex = body.match(/#[0-9A-Fa-f]{6}/);
    if (hex) return hex[0];
    const v = body.match(/var\(--([\w-]+)\)/);
    return v ? token(v[1]) : null;
  };
  const RULES = [
    [/\.chip\.dashed\{([^}]*)\}/,        ".chip.dashed 虚线描边"],
    [/\.cselect\.dashed\{([^}]*)\}/,     ".cselect.dashed 虚线描边"],
    [/\.btn-ghost\{([^}]*)\}/,           ".btn-ghost 危险按钮描边"],
    [/\.emptytxt \.go\{([^}]*)\}/,       ".emptytxt .go 空态 CTA 描边"],
    [/\.modal input\{([^}]*)\}/,         ".modal input 弹窗输入框描边"],
    [/\.row\{([^}]*)\}/,                 ".row 表单输入框下划线"]
  ];
  const bad = [], missing = [];
  for (const [re, name] of RULES){
    const m = src.match(re);
    if (!m){ missing.push(name); continue; }
    const c = colorIn(m[1]);
    if (!c){ missing.push(name + "（未找到描边色声明）"); continue; }
    const r = ratio(c, "#FFFFFF");
    if (r < 3.0) bad.push(name + " " + c + " = " + r.toFixed(2) + ":1");
  }
  assert(missing.length === 0, "这些描边声明没找到（原型 CSS 改了？）：" + missing.join(" / "));
  assert(bad.length === 0, "这些描边色低于 3:1（作为控件识别线索的边界，WCAG 1.4.11）：" + bad.join(" / "));
  // ② 焦点必须可见：不得只写 outline:none 而没有 :focus 补偿
  assert(/\.row \.val input:focus\{[^}]*outline\s*:/.test(src), "主表单必须有 :focus 可见焦点环（声明 outline:）");
  assert(/\.modal input:focus\{[^}]*outline\s*:/.test(src), "弹窗输入框必须有 :focus 可见焦点环");
  const noneCnt = (src.match(/outline\s*:\s*none/g) || []).length;
  const focusCnt = (src.match(/:focus\{[^}]*outline\s*:/g) || []).length;
  assert(focusCnt >= noneCnt, "存在没有 :focus 补偿的裸 outline:none（" + noneCnt + " 处 outline:none vs " + focusCnt + " 处焦点 outline）");
  // ③ PRD 不得再出现已废弃的类名（正确名是 .cd-cell，DoD 48）
  assert(prd.indexOf(".cal-cell") < 0, "PRD 不得再出现已废弃的 .cal-cell（正确名是 .cd-cell）");
});
"""

MC_REPS = [
    (
        r"""  {
    id: "M23",
    desc: "原型 fresh 补齐 lastShelfByCat / lastCategory（根对象键集合不再是 §7.5 的 11 键，DoD 58）",
    file: "prototype/index.html",
    from: "    lastCategory: null,\n    lastShelfByCat: {},",
    to:   "    // 变异：去掉这两个设备状态键"
  }
];""",
        r"""  {
    id: "M23",
    desc: "原型 fresh 补齐 lastShelfByCat / lastCategory（根对象键集合不再是 §7.5 的 11 键，DoD 58）",
    file: "prototype/index.html",
    from: "    lastCategory: null,\n    lastShelfByCat: {},",
    to:   "    // 变异：去掉这两个设备状态键"
  },
  {
    id: "M24",
    desc: "PRD §14.3 的 agree 写法去掉 buttonId（用户点了同意导出依然失败，DoD 52）",
    file: "docs/PRD.md",
    from: "resolve({ buttonId: 'agree-btn', event: 'agree' })",
    to:   "resolve({ event: 'agree' })"
  },
  {
    id: "M25",
    desc: "虚线 chip 描边改回 #9FC8B2（1.85:1，控件边界看不见，DoD 59）",
    file: "prototype/index.html",
    from: ".chip.dashed{border:1.5px dashed #7E9A8C;",
    to:   ".chip.dashed{border:1.5px dashed #9FC8B2;"
  },
  {
    id: "M26",
    desc: "删掉主表单 :focus 焦点环（焦点不可见，DoD 59）",
    file: "prototype/index.html",
    from: ".row .val input:focus{outline:2px solid var(--primary);outline-offset:2px;border-radius:6px}",
    to:   ".row .val input:focus{outline:none}"
  },
  {
    id: "M27",
    desc: "PRD §14.4 迁移清单改回已废弃的 .cal-cell（照抄会写错选择器，DoD 59）",
    file: "docs/PRD.md",
    from: "`.modal input:focus` / `.cd-cell:hover`",
    to:   "`.modal input:focus` / `.cal-cell:hover`"
  }
];""",
    ),
]


def apply(target, reps):
    with io.open(target, encoding="utf-8") as f:
        src = f.read()
    misses = []
    for old, new in reps:
        c = src.count(old)
        if c != 1:
            misses.append((c, old[:70]))
    if misses:
        for c, o in misses:
            sys.stderr.write("MISS(%d): %s\n" % (c, o))
        sys.exit(1)
    for old, new in reps:
        src = src.replace(old, new, 1)
    with io.open(target, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK: %d reps -> %s" % (len(reps), target))


if __name__ == "__main__":
    apply(PRD, PRD_REPS)
    apply(SC, [(OLD_DOD52, NEW_DOD52)])
    # DoD 59 断言插到「对账」块之前
    with io.open(SC, encoding="utf-8") as f:
        src = f.read()
    anchor = r"""console.log("\n【DoD → 断言 对账（防止「规则写了、验收没跟上」）】");"""
    if src.count(anchor) != 1:
        sys.stderr.write("ANCHOR MISS\n"); sys.exit(1)
    src = src.replace(anchor, NEW_DOD59 + anchor, 1)
    with io.open(SC, "w", encoding="utf-8") as f:
        f.write(src)
    print("OK: inserted DoD 59 -> %s" % SC)
    apply(MC, MC_REPS)
