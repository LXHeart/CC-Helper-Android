#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r13c 收尾批（技术官 r12 全文读完后）：

① 🟠-1 原型 `toggle-analytics` 的**旧注释与代码相反**（还在说「必须先上报再置位」）→ 注释误导比代码缺陷更贵。
② 🟠-2 §5.5 仍写旧口径「先上报、后置位」，与 DoD 57「先落盘成功、再强制上报」**直接矛盾**。
③ 🟠-3 DoD 60 段内**没有点名** `analytics_toggle`（④ 的举例指向删除/清空）→ 最敏感的那条漏掉。
④ 🟡-1 §6.4「日历选择器 `picker`」与 §14.4「自绘日历」口径不一致 → 实施者会困惑用哪个组件。
⑤ 🟡-2 §12 的 `analytics_toggle` 事件表行**没写上报时机** → §12 是实现者读事件契约的第一站。
⑥ 🟡-3 `opts.force` 的**旁路边界**没写明（第二道门 device_id 永不旁路）→ 容易被写成"万能旁路"。
⑦ 🔴-2 建议② §14.4 ⑤ 的注记改成**正确表述**（原来那句是复制错位的、且本身不成立）。
⑧ 🔴-2 建议③ **PRD 段落重复检测进三闸** —— 这是本项目最顽固的缺陷（r11→r12→r13 连续三轮），
   原来只有「等下一轮评审才发现」→ 现在**落地后当场红**。
"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
P_PRD = os.path.join(ROOT, "docs", "PRD.md")
P_PROTO = os.path.join(ROOT, "prototype", "index.html")
P_CHECK = os.path.join(ROOT, "tools", "selfcheck.js")
P_MUT = os.path.join(ROOT, "tools", "mutation-check.js")


def apply_reps(path, reps, label):
    src = open(path, encoding="utf8").read()
    plan = []
    for i, (old, new) in enumerate(reps):
        c = src.count(old)
        if c == 0:
            if src.count(new) > 0:
                print("  [SKIP] rep%d：已应用过" % i)
                plan.append(None)
                continue
            print("  [ERROR] rep%d：锚点命中 0 次且新串也不存在 → 拒绝写盘" % i)
            sys.exit(1)
        if c > 1:
            print("  [ERROR] rep%d：锚点命中 %d 次（不唯一）→ 拒绝写盘" % (i, c))
            sys.exit(1)
        plan.append((old, new))
    n = 0
    for p in plan:
        if p is None:
            continue
        src = src.replace(p[0], p[1], 1)
        n += 1
    if n:
        open(path, "w", encoding="utf8").write(src)
    print("  %s：应用 %d 条 rep（共 %d 条）" % (label, n, len(reps)))


# ============================== 原型 ==============================
proto_reps = [
    ('    // ⚠️ 必须**先上报再置位**：「关了就 return」这条判断在 track() 第一行，\n'
     '    // 先置位的话「我关掉了」这条记录会被自己的下一行掐死 —— 后台永远不知道有设备关闭了埋点，\n'
     '    // 而北极星会把这些设备判成「没回来」（把最守隐私的用户判成流失用户）。',
     '    // ⚠️ **口径：先落盘成功、再强制上报**（DoD 57 / 技术官第十一轮 🔴-2）——\n'
     '    //   「先上报后置位」在**写盘失败**时最危险：开关实际回滚成旧值（用户并没有关掉），\n'
     '    //   而那条 `analytics_toggle` **已经发出去** → 后台据此把这台设备剔出北极星分母 →\n'
     '    //   用户界面却显示「保存失败，请重试」→ **用户以为关掉了、埋点其实还开着**。\n'
     '    //   `opts.force` 旁路保证「落盘后 analytics=false」这条**不会被 track() 的第一道门掐掉**。'),
]
print("prototype/index.html")
apply_reps(P_PROTO, proto_reps, "原型")

# ============================== PRD ==============================
prd_reps = [
    # ② §5.5 旧口径
    ('**必须照发**（先上报、后置位）—— 否则后台无法区分',
     '**必须照发**（**先落盘成功、再强制上报** —— 见 DoD 57）—— 否则后台无法区分'),
    # ③ DoD 60 ④ 点名 analytics_toggle
    ('    ④ 落盘失败时**不得上报**该动作的埋点事件（后台的「删除数 / 清空数」不能虚高）。',
     '    ④ 落盘失败时**不得上报**该动作的埋点事件（**含 `analytics_toggle`** —— 开关实际回滚成旧值、'
     '用户并没有关掉；后台的「删除数 / 清空数 / 已关闭设备数」都不能虚高）。'),
    # ④ §6.4 picker → 自绘日历
    ('> v1.0 **没有自由文本日期输入**（只有日历选择器 `picker`），选择器**天然只吐合法月/日** →',
     '> v1.0 **没有自由文本日期输入**（只有**自绘日历**，原型为 `.cd-cell` 网格、按当月实际天数渲染），'
     '日历**天然只吐合法月/日** →'),
    ('→ 必须给选择器加**年份下界 = 1900**（与本表「年」判据同源）。',
     '→ 必须给**自绘日历的 `‹ ›` 翻页**加**年份下界 = 1900**（与本表「年」判据同源）。'),
    # ⑤⑥ §12 事件行：上报时机 + force 旁路边界
    ('<br>⚠️ **本事件是唯一「不带 `item_count`」的事件**（只带 `device_id` 足够排除一台设备）—— '
     '关闭这一次**必须不带台账件数**，否则「关闭后不再上报台账件数」这句对外承诺就是**假的**'
     '（例外会从「记录了这一次」扩大到「还多报了一个字段」）。 |',
     '<br>⚠️ **本事件是唯一「不带 `item_count`」的事件**（只带 `device_id` 足够排除一台设备）—— '
     '关闭这一次**必须不带台账件数**，否则「关闭后不再上报台账件数」这句对外承诺就是**假的**'
     '（例外会从「记录了这一次」扩大到「还多报了一个字段」）。'
     '<br>⚠️ **上报时机：先落盘成功、再强制上报**（落盘失败则**根本不上报** —— 见 DoD 57 / DoD 60④）：'
     '「先上报后置位」在写盘失败时会让后台误判设备已关埋点，而用户的开关实际回滚了。'
     '<br>⚠️ **`opts.force` 只旁路第一道门**（「analytics 关闭则不上报」那道）；'
     '**`device_id` 未就绪那道门永远不旁路**（数据没就绪就上报 = 污染口径，见 DoD 62）。 |'),
    # ⑦ §14.4 ⑤ 的注记改成正确表述
    ('   ⚠️ **原型这一版 `commit()` 是 r10 新增的结构** —— r11 之前的迁移清单里根本没有它，\n'
     '   实施者连「要改这个集中点」都不知道。',
     '   ⚠️ **原型这一版 `commit()` 是 r10 新增的结构** —— r11 之前的迁移清单里根本没有它，\n'
     '   实施者连「要改这个集中点」都不知道。\n'
     '   ⚠️ **本条（`commit()` 封装层）目前只写在 §14.4 一处** —— §5.7 / §6.5 与 DoD 60–64 **均不覆盖**它 →\n'
     '   实施者必须把本条一起搬进小程序端（**不能只改 `save()` 的调用点而留着 `commit()` 的同步布尔**）。'),
]
print("docs/PRD.md")
apply_reps(P_PRD, prd_reps, "PRD")

# ============================== 自检 ==============================
check_reps = [
    ('check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {',
     '''check("PRD 不得出现「重复段落」（补丁重复应用的活实例）—— ≥4 行的非空块出现两次即红", () => {
  // ⚠️ **这是本项目最顽固的缺陷**（技术官第十二轮 🔴-2 建议③）：
  //   r11 的补丁因「`old ⊂ new` 幂等判据失效」把 4 个区块重复插了 2/4/5 遍，
  //   **一路活到 r12 才被评审发现** —— 一轮复评只能发现一次。
  // → 现在把它**固化进三闸**：落地后当场红，不等下一轮。
  // ⚠️ 阈值取 **4 行**：2 行的跨章节重复是合法的（如 §5.6 与 DoD 55 各解释一次「第 ② 种空态」）。
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const lines = prd.split("\\n");
  const W = 4;
  const seen = new Map();
  for (let i = 0; i + W <= lines.length; i++){
    const blk = lines.slice(i, i + W).map(x => x.trim());
    if (!blk.some(x => x.length)) continue;          // 全空行 → 跳过
    const key = blk.join("\\u0001");
    if (!seen.has(key)) seen.set(key, []);
    seen.get(key).push(i + 1);
  }
  const dups = [];
  for (const [key, pos] of seen) if (pos.length > 1) dups.push({ pos, first: key.split("\\u0001")[0] });
  assert(dups.length === 0,
         "PRD 里有 ≥4 行的重复段落（补丁重复应用）—— " + dups.length + " 处：" +
         dups.slice(0, 3).map(d => "第 " + d.pos.join("、") + " 行：「" + d.first.slice(0, 40) + "」").join(" / "));
});

check("DoD 60 必须点名 `analytics_toggle`，§5.5 不得留旧口径，§12 必须写上报时机与 force 边界", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  // ① DoD 60 段内必须点名 `analytics_toggle`（技术官第十二轮 🟠-3）
  const s60 = prd.indexOf("60. **");
  const e60 = prd.indexOf("61. **");
  assert(s60 >= 0 && e60 > s60, "未找到 DoD 60 的区间");
  const d60 = prd.slice(s60, e60);
  assert(d60.indexOf("analytics_toggle") >= 0,
         "DoD 60 ④ 必须点名 `analytics_toggle`（最敏感的那条：开关实际回滚了、用户并没有关掉）");
  // ② §5.5 不得留旧口径「先上报、后置位」（技术官第十二轮 🟠-2）
  const sec55 = prd.slice(prd.indexOf("### 5.5"), prd.indexOf("### 5.6"));
  assert(sec55.indexOf("先上报、后置位") < 0,
         "§5.5 仍写旧口径「先上报、后置位」—— 与 DoD 57 的「先落盘成功、再强制上报」直接矛盾");
  assert(sec55.indexOf("先落盘成功、再强制上报") >= 0,
         "§5.5 必须写明「先落盘成功、再强制上报」（见 DoD 57）");
  // ③ §12 事件表行必须写上报时机 + force 旁路边界（技术官第十二轮 🟡-2 / 🟡-3）
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  const iEv = sec12.indexOf("`analytics_toggle` | 使用数据开关");
  assert(iEv >= 0, "§12 找不到 `analytics_toggle` 事件行");
  const evRow = sec12.slice(iEv, sec12.indexOf("\\n", iEv));
  assert(evRow.indexOf("先落盘成功、再强制上报") >= 0,
         "§12 的 analytics_toggle 行必须写明上报时机「先落盘成功、再强制上报」");
  assert(evRow.indexOf("只旁路第一道门") >= 0,
         "§12 必须写明 `opts.force` **只旁路第一道门**（device_id 未就绪那道永不旁路）");
});

check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {'''),
]
print("tools/selfcheck.js")
apply_reps(P_CHECK, check_reps, "自检")

# ============================== 变异 ==============================
mut_reps = [
    (
        '];\n\n/* ============ 跑起来 ============ */',
        '''  {
    id: "M91",
    desc: "§5.5 把上报口径改回「先上报、后置位」（与 DoD 57 矛盾 → 写盘失败时后台误判设备已关埋点）",
    file: "docs/PRD.md",
    from: "**必须照发**（**先落盘成功、再强制上报** —— 见 DoD 57）—— 否则后台无法区分",
    to:   "**必须照发**（先上报、后置位）—— 否则后台无法区分"
  },
  {
    id: "M92",
    desc: "§12 的 analytics_toggle 事件行删掉「上报时机」（实现者读事件契约的第一站 → 回到错位写法）",
    file: "docs/PRD.md",
    from: "<br>⚠️ **上报时机：先落盘成功、再强制上报**（落盘失败则**根本不上报** —— 见 DoD 57 / DoD 60④）：",
    to:   "<br>⚠️（上报时机见 DoD 57）："
  },
  {
    id: "M93",
    desc: "PRD 注入一段 4 行重复段落（补丁重复应用的活实例 —— 原来要等下一轮评审才发现）",
    file: "docs/PRD.md",
    from: "### 6.5 边界与异常",
    to:   "### 6.5 边界与异常\\n\\n| 重复块自检样本 | 这是第一份 |\\n| 重复块自检样本 | 这是第一份 |\\n| 重复块自检样本 | 这是第一份 |\\n| 重复块自检样本 | 这是第一份 |"
  }
];

/* ============ 跑起来 ============ */'''
    ),
]
print("tools/mutation-check.js")
apply_reps(P_MUT, mut_reps, "变异")
print("完成")
