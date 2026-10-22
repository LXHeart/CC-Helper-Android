#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r13 第二步：落地上一轮明确未落地的两条**行为级**问题。

① 技术官第十一轮 🟠-4：**内存 `EVER_ADDED` 不在 `commit()` 的快照内**
   → 原型 `commit()` 回滚时必须**单独快照并还原**这个计数。
   → 配套：自检新增一条**直接**调 `commit()` 的机制断言 + 变异 M79。

② 测试官第十一轮 🔴R-1：DoD 62 的赋值序列监视**绑死在单个对象身份**上
   → 「整体替换 DB 对象」即可绕过。
   → 修法：原型 `track()` 里加**测试缝**，记录每次上报时**观测到的 DB.analytics**
     （与对象身份无关）→ 断言「上报瞬间观测值」必须等于「动作后最终值」。
   → 配套：自检扩展 DoD 62 断言 + 变异 M80（删观测）、M81（整体替换绕过）。

判据（每条 rep 都是「唯一锚点 + 精确计数」，命中数不符即报错退出，**不写盘**）。
"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
P_PROTO = os.path.join(ROOT, "prototype", "index.html")
P_CHECK = os.path.join(ROOT, "tools", "selfcheck.js")
P_MUT = os.path.join(ROOT, "tools", "mutation-check.js")


def apply_reps(path, reps, label):
    src = open(path, encoding="utf8").read()
    plan = []
    for i, (old, new) in enumerate(reps):
        c = src.count(old)
        if c == 0:
            # 已应用过？→ 幂等跳过（只在 new 确实存在时）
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
        old, new = p
        src = src.replace(old, new, 1)
        n += 1
    if n:
        open(path, "w", encoding="utf8").write(src)
    print("  %s：应用 %d 条 rep（共 %d 条）" % (label, n, len(reps)))


# ============================ 原型 ============================
proto_reps = [
    # ① 观测日志声明
    (
        'const EVENT_LOG = [];\nconst SESSION_ID = "s-" + Math.random().toString(16).slice(2,10);',
        'const EVENT_LOG = [];\n'
        '/** 测试缝：每次**实际发出**的上报里观测到的埋点开关状态（与对象身份无关）。\n'
        ' *  ⚠️ 为什么要有它（测试官第十一轮 🔴R-1）：\n'
        ' *   只监视「某一个对象的 analytics 属性」时，**整体替换 DB 对象**就能绕过监视器 →\n'
        ' *   「临时放开开关再改回来」的旁路实现会漏网。\n'
        ' *   这里每次都读**当前** DB → 与对象身份无关 → 整体替换也抓得住。 */\n'
        'const TRACK_OBS = [];\n'
        'const SESSION_ID = "s-" + Math.random().toString(16).slice(2,10);'
    ),
    # ② track() 里记录观测值
    (
        '  const devId = DB && DB.deviceId;\n  if (!devId) return;\n',
        '  const devId = DB && DB.deviceId;\n  if (!devId) return;\n'
        '  // ⚠️ **测试缝：记录本次上报时观测到的埋点开关状态**（测试官第十一轮 🔴R-1）——\n'
        '  //   「临时放开开关再改回来」的旁路实现，会让上报瞬间 `DB.analytics === true`，\n'
        '  //   而上报结束后的最终值是用户刚选的那个 → **两者必须相等**。\n'
        '  //   这条观测**与对象身份无关**（每次都读当前 DB）→ 整体替换 DB 也抓得住。\n'
        '  TRACK_OBS.push({ name: name, analytics: DB ? DB.analytics : undefined });\n'
    ),
    # ③ commit() 回滚 EVER_ADDED
    (
        'function commit(apply, okMsg, snap){\n'
        '  const s = (snap !== undefined) ? snap : JSON.stringify(DB);\n'
        '  if (!apply()){ DB = JSON.parse(s); return false; }   // 回滚 → 界面与落盘保持一致',
        'function commit(apply, okMsg, snap){\n'
        '  const s = (snap !== undefined) ? snap : JSON.stringify(DB);\n'
        '  // ⚠️ **`EVER_ADDED` 是模块级变量、**不在根对象里** → `JSON.stringify(DB)` 的快照**覆盖不到它**\n'
        '  //   （技术官第十一轮 🟠-4）→ 回滚必须**单独快照这个计数**，\n'
        '  //   否则写盘失败 → 内存计数变了、磁盘影子键还是旧值 → 两侧不一致\n'
        '  //   （空态第 ② 种的「曾录入件数」与磁盘对不上）。\n'
        '  const everBefore = EVER_ADDED;\n'
        '  if (!apply()){ DB = JSON.parse(s); EVER_ADDED = everBefore; return false; }   // 回滚 → 界面与落盘保持一致'
    ),
    # ④ 导出 TRACK_OBS 与 commit
    (
        '    migrate, exportPayload, newDeviceId, track, trackHomeView, EVENT_LOG, SESSION_ID, DEMO_ENABLED,',
        '    migrate, exportPayload, newDeviceId, track, trackHomeView, EVENT_LOG, TRACK_OBS, SESSION_ID, DEMO_ENABLED,'
    ),
    (
        '    escapeHTML, doSave, save, load, toast, handleAction, syncState,',
        '    escapeHTML, doSave, save, load, toast, handleAction, syncState, commit,'
    ),
]
print("prototype/index.html")
apply_reps(P_PROTO, proto_reps, "原型")

# ============================ 自检 ============================
check_reps = [
    # ① DoD 62：加「身份无关的观测」
    (
        '  assert(seq.length <= 1 && badSeq.length === 0,\n'
        '         "上报 analytics_toggle 时不得临时改写 DB.analytics（先置 true 再置回 = 改用户状态去凑上报），" +\n'
        '         "实际赋值序列：" + JSON.stringify(seq));\n'
        '});',
        '  assert(seq.length <= 1 && badSeq.length === 0,\n'
        '         "上报 analytics_toggle 时不得临时改写 DB.analytics（先置 true 再置回 = 改用户状态去凑上报），" +\n'
        '         "实际赋值序列：" + JSON.stringify(seq));\n'
        '  // ④ **身份无关的观测**（测试官第十一轮 🔴R-1）——\n'
        '  //   ③ 的监视器绑在**某一个对象的属性**上 → 「整体替换 DB 对象」就能绕过（监视器留在旧对象上）。\n'
        '  //   → 判据必须与对象身份无关：原型在 `track()` 里记录**每次上报时观测到的 DB.analytics**，\n'
        '  //   要求「上报瞬间的观测值」==「动作结束后的最终值」。\n'
        '  //   「临时放开开关再改回来」的旁路实现 → 观测值=true、最终值=false → 抓得住。\n'
        '  g.TRACK_OBS.length = 0;\n'
        '  g.handleAction("toggle-analytics", { dataset:{} }, {});\n'
        '  const obs = g.TRACK_OBS.filter(o => o.name === "analytics_toggle");\n'
        '  assert(obs.length === 1, "切换埋点开关必须恰好上报一次 analytics_toggle，实际 " + obs.length + " 条");\n'
        '  assert(obs[0].analytics === g.DB.analytics,\n'
        '         "上报 analytics_toggle 时观测到的埋点开关状态必须等于动作后的最终值" +\n'
        '         "（不得临时放开再改回 —— 那是在改用户的真实状态去凑一次上报），" +\n'
        '         "实际观测 " + JSON.stringify(obs[0].analytics) + " vs 最终 " + JSON.stringify(g.DB.analytics));\n'
        '  g.DB.analytics = true;   // 复位，避免影响后续用例\n'
        '});'
    ),
    # ② 新增一条机制断言：commit() 落盘失败必须回滚 EVER_ADDED
    (
        'check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {',
        'check("写盘失败必须回滚「曾录入件数」：EVER_ADDED 不在根对象快照内【DoD 60】", () => {\n'
        '  // ⚠️ **`EVER_ADDED` 是模块级变量**（原型 `let EVER_ADDED`），**不在根对象里** →\n'
        '  //   `commit()` 的 `JSON.stringify(DB)` 快照**覆盖不到它**（技术官第十一轮 🟠-4）→\n'
        '  //   回滚必须**单独快照这个计数**。\n'
        '  //   不回滚的后果：写盘失败 → 内存计数变了、磁盘影子键还是旧值 → 两侧不一致\n'
        '  //   （空态第 ② 种的「曾录入件数」与磁盘对不上）。\n'
        '  //   这里**直接**调 `commit()`：让 `apply()` 改计数后返回 false（等价于写盘失败），\n'
        '  //   从而把这条机制**单独**钉住（不依赖任何真实业务路径是否恰好改这个计数）。\n'
        '  const everBefore = g.everAdded;\n'
        '  const ok = g.commit(() => { g.everAdded = everBefore + 1; return false; }, "不该弹的提示");\n'
        '  assert(ok === false, "apply 返回 false（落盘失败）时 commit 必须返回 false，实际 " + ok);\n'
        '  assert(g.everAdded === everBefore,\n'
        '         "commit() 落盘失败时必须回滚「曾录入件数」（它不在根对象快照内，必须单独快照），" +\n'
        '         "实际 " + g.everAdded + "（应为 " + everBefore + "）");\n'
        '});\n'
        'check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {'
    ),
]
print("tools/selfcheck.js")
apply_reps(P_CHECK, check_reps, "自检")

# ============================ 变异 ============================
mut_reps = [
    (
        '];\n\n/* ============ 跑起来 ============ */',
        '''  {
    id: "M79",
    desc: "commit() 落盘失败时不再回滚「曾录入件数」（EVER_ADDED 不在根对象快照内，DoD 60）",
    file: "prototype/index.html",
    from: "  if (!apply()){ DB = JSON.parse(s); EVER_ADDED = everBefore; return false; }   // 回滚 → 界面与落盘保持一致",
    to:   "  if (!apply()){ DB = JSON.parse(s); return false; }   // 变异：不回滚 EVER_ADDED"
  },
  {
    id: "M80",
    desc: "track() 删掉「上报时观测到的埋点开关状态」记录（DoD 62 的身份无关判据失去观测源）",
    file: "prototype/index.html",
    from: "  TRACK_OBS.push({ name: name, analytics: DB ? DB.analytics : undefined });",
    to:   "  // 变异：删掉观测记录"
  },
  {
    id: "M81",
    desc: "toggle-analytics 用「整体替换 DB 对象」临时放开开关再改回（绕过只监视单个对象属性的判据，DoD 62）",
    file: "prototype/index.html",
    from: "    if (ok) track(\\"analytics_toggle\\", { enabled: String(next) },\\n          { omitItemCount: true, force: true });   // 不带台账件数（DoD 51）+ 旁路开关不受限制",
    to:   "    if (ok){ const keep = DB; DB = Object.assign({}, DB, { analytics: true });\\n      track(\\"analytics_toggle\\", { enabled: String(next) },\\n          { omitItemCount: true, force: true });\\n      DB = keep; }   // 变异：整体替换 DB 对象来临时放开开关"
  }
];

/* ============ 跑起来 ============ */'''
    ),
]
print("tools/mutation-check.js")
apply_reps(P_MUT, mut_reps, "变异")
print("完成")
