#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r13b 收尾批（第十二轮 + 第十一轮剩余的**行为级 / 假红级**问题）：

① 架构师 r12 🔴2｜§6.2 写死「到期日年份 > 9999 → invalid」，**原型根本没实现** →
   合法输入（2026 年 + 保质期 9999 年）得到 status=normal、剩余 3,652,060 天 → 计入「时间充足」统计卡。
   → 原型 `decorate()` 判年份上限 + **行为侧**断言（此前只有「§6.2 文本含这句话」的文档断言）。
② 测试官 r12 🟠R-2｜DoD 52 的「必须注册」判据**否定盲**（子串匹配不看否定词）
   → 「不注册 `wx.onNeedPrivacyAuthorization`」被误判成「要求注册」→ **假红**，会把正确文案改错。
③ 架构师 r12 🟠3｜§14.4 ① 写「18 处」，实测 **20 处**（漏算 2 处静默 `save(DB, true)`），
   且自检把这个错数字**写死**在断言名里 → 断言与实现一起漂。
④ 测试官 r12 🟠R-3｜DoD 64 只有**源码正则**（形态绑定 → 等价改写即假红），
   且「用户从未保存过」这个窗口里 device_id **真的会变** → 补行为断言 + 原型首次启动即落影子键。
⑤ 架构师 r12 🟠1/🟠2｜r11 的 DoD 52 切分**制造了新的互斥**：
   §14.5 L3 第 2 条仍要求「带 `buttonId`」、§14.3 第 4 步仍写「调用 resolve」（都是 v1.1 方案 B 专属）。
⑥ 测试官 r12 🟡R-5｜§14.4 的「success/fail **双分支**」这条规则**零判据** → 改成「单分支」全绿。
⑦ 测试官 r12 🟡R-7｜README 仍写「35 个已知变异」（实 87）；BASELINE.md 的 README 行数写错。
"""
import os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
P_PRD = os.path.join(ROOT, "docs", "PRD.md")
P_PROTO = os.path.join(ROOT, "prototype", "index.html")
P_CHECK = os.path.join(ROOT, "tools", "selfcheck.js")
P_MUT = os.path.join(ROOT, "tools", "mutation-check.js")
P_README = os.path.join(ROOT, "README.md")
P_BASE = os.path.join(ROOT, "docs", "snapshots", "r13-20261022-1349", "BASELINE.md")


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
    # ① 到期日年份 > 9999 → invalid
    ('function decorate(it){\n'
     '  const eff = effectiveExpiry(it);\n'
     '  const expiryISO = eff ? toISO(eff.date) : null;',
     'function decorate(it){\n'
     '  const eff = effectiveExpiry(it);\n'
     '  // ⚠️ **到期日年份 > 9999 → invalid**（PRD §6.2 写死的硬判据，架构师第十二轮 🔴2）——\n'
     '  //   原实现只看「有没有算出日期」→ 输入 2026 年 + 保质期 **9999 年**（§6.4 **允许**的合法输入）\n'
     '  //   会得到到期日 12025 年、剩余 **3,652,060** 天、状态 **normal** → 计入「时间充足」统计卡\n'
     '  //   → 与 §6.2 写的判据**正好相反**，而且**没有任何断言守得住**（此前只有「§6.2 文本含这句话」）。\n'
     '  const outOfRange = !!(eff && eff.date && eff.date.getFullYear() > 9999);\n'
     '  const expiryISO = (eff && !outOfRange) ? toISO(eff.date) : null;'),
    # ④ 首次启动即把 deviceId 落进影子键
    ('  try{ localStorage.setItem(LS_KEY, JSON.stringify(fresh)); }catch(e){}\n'
     '  if (corrupted) setTimeout(() => toast("数据读取异常，已重置"), 0);',
     '  try{ localStorage.setItem(LS_KEY, JSON.stringify(fresh)); }catch(e){}\n'
     '  // ⚠️ **首次启动 / 重置后也要把 `deviceId` 落进影子键**（测试官第十二轮 🟠R-3）——\n'
     '  //   否则「用户**还没保存过任何东西**」这个窗口里影子键里**没有** deviceId →\n'
     '  //   一旦主键损坏，`prefs.deviceId || newDeviceId()` 会**生成一个新 ID** →\n'
     '  //   同一台物理设备在后台变成「新设备」→ 北极星分母虚高 + D+7 分子丢失（DoD 64）。\n'
     '  try{ localStorage.setItem(LS_KEY + "_prefs", JSON.stringify({\n'
     '    analytics: fresh.analytics !== false,\n'
     '    continuousMode: fresh.continuousMode !== false,\n'
     '    notify: fresh.notify !== false,\n'
     '    dnd: !!fresh.dnd,\n'
     '    threshold: fresh.threshold,\n'
     '    everAdded: 0,\n'
     '    deviceId: fresh.deviceId\n'
     '  })); }catch(e){}\n'
     '  if (corrupted) setTimeout(() => toast("数据读取异常，已重置"), 0);'),
    # ③ 注释里的字面量 `save(DB)` 会被计数正则误计 → 去掉字面量
    (' * ⚠️ 此前 17 处 `save(DB)` 调用里**只有 2 处**检查了返回值（表单保存路径）——',
     ' * ⚠️ 此前 17 处保存调用里**只有 2 处**检查了返回值（表单保存路径）——'),
]
print("prototype/index.html")
apply_reps(P_PROTO, proto_reps, "原型")

# ============================== PRD ==============================
prd_reps = [
    # ① DoD 24 措辞同步
    ('24. **「日期无效」的记录**（到期日超出可表示范围）→',
     '24. **「日期无效」的记录**（**到期日年份 > 9999**）→'),
    # ③ §14.4 ① 18 处 → 20 处（实测）
    ('   ⚠️ **实测是 18 处，不是「两处」**（技术官第十一轮 🔴-3）：原型 `save(DB)` 共 18 个调用点\n'
     '   （走 `commit()` 的 15 处 + 裸 `if (!save())` 2 处（新增 / 编辑）+ 静默 `save(DB, true)` 1 处）。\n'
     '   **只重写 2 处 = 其余 16 处在小程序端弹「已删除 / 已清空 / 已关闭使用数据统计」而实际没落盘**',
     '   ⚠️ **实测是 20 处，不是「两处」**（技术官第十一轮 🔴-3；架构师第十二轮 🟠-3 修正为 20）：\n'
     '   原型 `save(DB)` 共 **20** 个调用点 —— 走 `commit()` 的 15 处 + 裸 `if (!save())` 2 处（新增 / 编辑）\n'
     '   + 静默 `save(DB, true)` **3 处**（表单内部状态写入 2 处 + 连续录入补存 1 处）。\n'
     '   ⚠️ **上一版写「18 处」时漏算的正是那 2 处静默写盘** → 迁移清单把它们落在拆解之外 →\n'
     '   实施者照抄改了 18/20 → 剩下 2 处仍是「静默失败」（写盘失败不提示、界面与落盘不一致）。\n'
     '   **只重写 2 处 = 其余 18 处在小程序端弹「已删除 / 已清空 / 已关闭使用数据统计」而实际没落盘**'),
    # ⑤ §14.5 L3 第 2 条：buttonId 属 v1.1 方案 B
    ('| 2 | **隐私授权 · 同意路径** | 后台指引已声明「剪切板」→ 点导出 → 同意 → `wx.setClipboardData` 成功（**带 `buttonId`**） | DoD 52 / 21 |',
     '| 2 | **隐私授权 · 同意路径** | 后台指引已声明「剪切板」→ 点导出 → 同意 → `wx.setClipboardData` 成功<br>⚠️ **方案 A 不传 `buttonId`** —— v1.0 **不注册**监听、没有 `resolve` 可传；`buttonId` 校验属 **v1.1 方案 B**（DoD 52 v1.0 / v1.1 段） | DoD 52 / 21 |'),
    # ⑤ §14.3 第 4 步：resolve 是方案 B 专属
    ('     官方提示：**要在 `bindagreeprivacyauthorization` 事件触发后再调用 resolve**。',
     '     官方提示（**方案 B 专属，v1.0 不适用**）：要在 `bindagreeprivacyauthorization` 事件触发后再调用 resolve。'),
]
print("docs/PRD.md")
apply_reps(P_PRD, prd_reps, "PRD")

# ============================== 自检 ==============================
check_reps = [
    # ② DoD 52 判据否定盲
    ('  const saysMustRegister = (t) => /必须注册/.test(t) || /注册\\s*`wx\\.onNeedPrivacyAuthorization/.test(t);',
     '  // ⚠️ **否定词必须参与判定**（测试官第十二轮 🟠R-2）：\n'
     '  //   原文「v1.0 方案 A 下**不注册** `wx.onNeedPrivacyAuthorization`」里的「注册 `wx.onNeedPrivacyAuthorization`」\n'
     '  //   正好命中子串 → **把正确的文案判红**，且报错把人引向相反方向（**假红比假绿危险**）。\n'
     '  const saysMustRegister = (t) => {\n'
     '    if (/必须注册/.test(t)) return true;\n'
     '    const hit = /注册\\s*`wx\\.onNeedPrivacyAuthorization/.exec(t);\n'
     '    if (!hit) return false;\n'
     '    // 看命中处**前面**有没有否定词（不 / 勿 / 无需 / 不得 / 不会 / 不做 / 不要求）\n'
     '    const before = t.slice(Math.max(0, hit.index - 14), hit.index);\n'
     '    return !/不|勿|无需|不得|不会|不做|不要求/.test(before);\n'
     '  };\n'
     '  // ⚠️ **负向对照**（等价改写不得被判红）—— 这两条是**判据自身的**自检\n'
     '  assert(!saysMustRegister("v1.0 方案 A 下不注册 `wx.onNeedPrivacyAuthorization`"),\n'
     '         "「不注册 wx.onNeedPrivacyAuthorization」不得被判成「要求注册」（否定词必须参与判定）");\n'
     '  assert(!saysMustRegister("v1.0 **不注册** `wx.onNeedPrivacyAuthorization`（方案 A）"),\n'
     '         "「**不注册** wx.onNeedPrivacyAuthorization」不得被判成「要求注册」");\n'
     '  assert(saysMustRegister("必须注册 `wx.onNeedPrivacyAuthorization`"),\n'
     '         "「必须注册 wx.onNeedPrivacyAuthorization」必须被识别为「要求注册」");'),
    # ③ §14.4 ① 的数字必须实测
    ('check("§14.4 迁移清单必须写全 18 处调用点 + commit() 封装层【DoD 60】【DoD 63】", () => {\n'
     '  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");\n'
     '  const sec144 = prd.slice(prd.indexOf("### 14.4"), prd.indexOf("### 14.5"));\n'
     '  assert(sec144.length > 0, "PRD 必须有 §14.4 段（迁移硬约束清单）");\n'
     '  // ① 影响面必须是「全部 18 处」，不是「两处」——\n'
     '  //    只重写 2 处 = 其余 16 处在小程序端弹「已删除 / 已清空」而实际没落盘（技术官第十一轮 🔴-3）\n'
     '  assert(/全部\\s*`save\\(DB\\)`\\s*调用点|全部\\s*18\\s*处|18\\s*个调用点/.test(sec144),\n'
     '         "§14.4 ① 必须写明「全部 18 处 `save(DB)` 调用点」（原文写「两处」→ 其余 16 处漏改）");\n'
     '  assert(sec144.indexOf("两处回滚必须整体重写") < 0,\n'
     '         "§14.4 ① 不得再写「两处回滚必须整体重写」—— 实测是 18 处调用点");',
     'check("§14.4 迁移清单必须写全**实测**的全部 save() 调用点 + commit() 封装层【DoD 60】【DoD 63】", () => {\n'
     '  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");\n'
     '  const sec144 = prd.slice(prd.indexOf("### 14.4"), prd.indexOf("### 14.5"));\n'
     '  assert(sec144.length > 0, "PRD 必须有 §14.4 段（迁移硬约束清单）");\n'
     '  // ⚠️ **数字必须从原型源码实测得出**，不得写死在断言里（架构师第十二轮 🟠3）：\n'
     '  //   上一版把「18 处」写死在**断言名与消息**里 → 原型加了 2 处静默 `save(DB, true)` 之后，\n'
     '  //   PRD 与断言**一起停在 18** → 迁移清单漏掉那 2 处 → 照抄即漏改（漏算的正是静默写盘路径）。\n'
     '  const srcCall = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");\n'
     '  const callSites = (srcCall.match(/save\\(DB(?=[,)])/g) || []).length;\n'
     '  assert(callSites >= 15, "原型 save(DB) 调用点解析异常（实测 " + callSites + " 处）—— 解析器坏了？");\n'
     '  // ① 影响面必须是「全部 N 处」，不是「两处」——\n'
     '  //    只重写 2 处 = 其余 N-2 处在小程序端弹「已删除 / 已清空」而实际没落盘（技术官第十一轮 🔴-3）\n'
     '  assert(/全部\\s*`save\\(DB\\)`\\s*调用点/.test(sec144),\n'
     '         "§14.4 ① 必须写明「全部 `save(DB)` 调用点」");\n'
     '  assert(sec144.indexOf("实测是 " + callSites + " 处") >= 0,\n'
     '         "§14.4 ① 必须写明「实测是 " + callSites + " 处」（从原型源码实测得 " + callSites + " 处）");\n'
     '  assert(sec144.indexOf("两处回滚必须整体重写") < 0,\n'
     '         "§14.4 ① 不得再写「两处回滚必须整体重写」—— 实测是 " + callSites + " 处调用点");'),
    # ⑥ §14.4 「双分支」必须有判据
    ('  assert(sec144.indexOf("okMsg") >= 0 && sec144.indexOf("fail") >= 0,\n'
     '         "§14.4 ⑤ 必须写明「`okMsg` 只能在 success 分支弹、回滚必须在 fail 分支执行」");',
     '  assert(sec144.indexOf("okMsg") >= 0 && sec144.indexOf("fail") >= 0,\n'
     '         "§14.4 ⑤ 必须写明「`okMsg` 只能在 success 分支弹、回滚必须在 fail 分支执行」");\n'
     '  // ⚠️ **形态也要判**（测试官第十二轮 🟡R-5）：「success/fail **双分支**」这条规则此前**零判据** →\n'
     '  //   把它改成「单分支」照样全绿 → 而「没有 fail 分支 = 没有回滚」正是 DoD 60 要防的 bug。\n'
     '  const i144a = sec144.indexOf("全部 `save(DB)` 调用点");\n'
     '  assert(i144a >= 0, "§14.4 ① 找不到「全部 `save(DB)` 调用点」那句");\n'
     '  const line144a = sec144.slice(i144a, sec144.indexOf("\\n", i144a));\n'
     '  assert(line144a.indexOf("双分支") >= 0 && line144a.indexOf("success") >= 0 && line144a.indexOf("fail") >= 0,\n'
     '         "§14.4 ① 的那一句必须同时含「双分支」「success」「fail」三个要素（缺 fail 分支 = 没有回滚）");'),
    # ④ DoD 64：放宽源码正则 + 加行为侧断言
    ('  assert(/deviceId:\\s*db\\.deviceId/.test(src),\n'
     '         "原型写影子键时必须带上 `deviceId`（否则主键损坏后 ID 会变 → 后台当成新设备）");\n'
     '  assert(/deviceId:\\s*prefs\\.deviceId\\s*\\|\\|\\s*newDeviceId\\(\\)/.test(src),\n'
     '         "原型损坏重置路径必须**沿用旧 `deviceId`**（`prefs.deviceId || newDeviceId()`）");',
     '  // ⚠️ **源码正则必须允许等价写法**（测试官第十二轮 🟠R-3）：形态绑定的正则 →\n'
     '  //   「`(prefs.deviceId) || newDeviceId()`」「`prefs.deviceId ?? newDeviceId()`」这类**语义相同**的写法\n'
     '  //   会**假红** → 诱导把正确实现改回去（假红比假绿危险）。\n'
     '  assert(/deviceId:\\s*\\(?\\s*db\\.deviceId\\s*\\)?/.test(src),\n'
     '         "原型写影子键时必须带上 `deviceId`（否则主键损坏后 ID 会变 → 后台当成新设备）");\n'
     '  assert(/deviceId:\\s*\\(?\\s*prefs\\.deviceId\\s*(\\|\\||\\?\\?)\\s*newDeviceId\\(\\)/.test(src),\n'
     '         "原型损坏重置路径必须**沿用旧 `deviceId`**（`prefs.deviceId || newDeviceId()`，允许 `??` 与括号）");\n'
     '  // --- **行为侧**（测试官第十二轮 🟠R-3）：此前 DoD 64 **只有源码正则、零行为断言**，\n'
     '  //   而「用户**从未保存过**」这个窗口里 device_id **真的会变**（实测 d-6ad8b0eb → d-af115322）。\n'
     '  const LS64 = "shelf-life-manager-v1";\n'
     '  const bk64 = sandbox.localStorage.getItem(LS64);\n'
     '  const bkp64 = sandbox.localStorage.getItem(LS64 + "_prefs");\n'
     '  const bkc64 = sandbox.localStorage.getItem(LS64 + "_corrupted");\n'
     '  try{\n'
     '    sandbox.localStorage.removeItem(LS64 + "_prefs");    // 模拟「用户从未保存过」→ 影子键里没有 deviceId\n'
     '    sandbox.localStorage.setItem(LS64, "{坏掉的 JSON");  // 主键损坏 → 走重置路径\n'
     '    const dbA = g.load();\n'
     '    const idA = dbA.deviceId;\n'
     '    assert(idA, "重置后必须有 deviceId");\n'
     '    sandbox.localStorage.setItem(LS64, "{坏掉的 JSON");  // 再坏一次\n'
     '    const dbB = g.load();\n'
     '    assert(dbB.deviceId === idA,\n'
     '           "主键损坏重置后 device_id 必须沿用（**即使用户从未保存过**）—— 实际 " + idA + " → " + dbB.deviceId +\n'
     '           "（换了 = 同一台设备在后台被当成新设备 → 北极星分母虚高 + D+7 分子丢失，DoD 64）");\n'
     '  } finally {\n'
     '    if (bk64 !== null) sandbox.localStorage.setItem(LS64, bk64); else sandbox.localStorage.removeItem(LS64);\n'
     '    if (bkp64 !== null) sandbox.localStorage.setItem(LS64 + "_prefs", bkp64); else sandbox.localStorage.removeItem(LS64 + "_prefs");\n'
     '    if (bkc64 !== null) sandbox.localStorage.setItem(LS64 + "_corrupted", bkc64); else sandbox.localStorage.removeItem(LS64 + "_corrupted");\n'
     '  }'),
    # ① 到期日年份 > 9999 的行为断言（新增独立块）
    ('check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {',
     'check("到期日年份 > 9999 → invalid（合法输入也必须判掉，DoD 24）", () => {\n'
     '  // ⚠️ **此前只有「§6.2 文本含『到期日年份 > 9999』」的文档断言，行为侧零覆盖**（架构师第十二轮 🔴2）——\n'
     '  //   输入 2026 年 + 保质期 **9999 年**（§6.4 **允许**的合法输入）→ 原型给出 status=normal、\n'
     '  //   剩余 **3,652,060** 天 → **计入「时间充足」统计卡** → 与 §6.2 写的判据正好相反。\n'
     '  const g9999 = { id:"y1", name:"超上限件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:9999, shelfUnit:"y",\n'
     '                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:1 };\n'
     '  const d = g.decorate(g9999);\n'
     '  assert(d.status === "invalid", "到期日年份 > 9999 必须落 invalid，实际 " + d.status);\n'
     '  assert(d.expiryISO === null, "超范围件不得产生到期日（12025 年这种日期不能出现），实际 " + d.expiryISO);\n'
     '  assert(d.days === null, "超范围件不得有剩余天数（否则会进「时间充足」统计卡），实际 " + d.days);\n'
     '  // 统计卡不得把它算进去\n'
     '  const oldItems = g.DB.items;\n'
     '  g.DB.items = [g9999];\n'
     '  const nNormal = g.statCount("all", "normal");\n'
     '  assert(nNormal === 0, "超范围件不得计入「时间充足」统计卡，实际 " + nNormal);\n'
     '  g.DB.items = oldItems;\n'
     '  // 对照：**9999 天**（同数值但单位是天）必须仍是正常件 —— 防止把阈值写错单位\n'
     '  const gOk = Object.assign({}, g9999, { shelfVal:9999, shelfUnit:"d" });\n'
     '  assert(g.decorate(gOk).status === "normal", "9999 **天**必须是正常件（单位不同不能误判）");\n'
     '});\n'
     'check("本地数据损坏 → 降级为空列表且保留损坏副本", () => {'),
]
print("tools/selfcheck.js")
apply_reps(P_CHECK, check_reps, "自检")

# ============================== 变异 ==============================
mut_reps = [
    (
        '];\n\n/* ============ 跑起来 ============ */',
        '''  {
    id: "M88",
    desc: "原型去掉「到期日年份 > 9999 → invalid」判断（合法输入算出 12025 年 → 计入时间充足统计卡，DoD 24）",
    file: "prototype/index.html",
    from: "  const outOfRange = !!(eff && eff.date && eff.date.getFullYear() > 9999);",
    to:   "  const outOfRange = false;   // 变异：不判年份上限"
  },
  {
    id: "M89",
    desc: "【机制侧】DoD 52 的「必须注册」判据去掉否定词识别（等价的「不注册」写法会被判红 = 假红）",
    file: "tools/selfcheck.js",
    from: "    return !/不|勿|无需|不得|不会|不做|不要求/.test(before);",
    to:   "    return true;   // 变异：否定词不参与判定"
  },
  {
    id: "M90",
    desc: "§14.4 ① 把「实测是 20 处」改回「18 处」（漏算 2 处静默写盘 → 迁移清单照抄即漏改）",
    file: "docs/PRD.md",
    from: "   ⚠️ **实测是 20 处，不是「两处」**（技术官第十一轮 🔴-3；架构师第十二轮 🟠-3 修正为 20）：",
    to:   "   ⚠️ **实测是 18 处，不是「两处」**（技术官第十一轮 🔴-3）："
  }
];

/* ============ 跑起来 ============ */'''
    ),
]
print("tools/mutation-check.js")
apply_reps(P_MUT, mut_reps, "变异")

# ============================== README / BASELINE ==============================
apply_reps(P_README, [
    ("它把项目复制到临时目录，逐一注入 35 个已知变异",
     "它把项目复制到临时目录，逐一注入 87 个已知变异"),
], "README")
apply_reps(P_BASE, [
    ("| `README.md` | 2026-10-22 13:49:06 | **285** |",
     "| `README.md` | 2026-10-22 13:49:06 | **314** |"),
], "BASELINE")
print("完成")
