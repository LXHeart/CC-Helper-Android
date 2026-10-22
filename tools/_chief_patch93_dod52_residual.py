# -*- coding: utf-8 -*-
"""patch93 —— 修 patch92 遗留 + 架构师第十一轮 🔴1 的**残余互斥**

【本 patch 修的东西】
1. **自检红 1 项**（DoD 52 与 v1.0 方案 A 互斥）—— 根因：DoD 52 的 v1.0 条里
   仍留着方案 B 的约束（「全局只注册一次」「必须主动调用 resolve」「buttonId」），
   而 v1.0 **根本不注册监听** → 没有回调可 resolve。
   → 修法：**把 DoD 52 整条重写**，按「v1.0 段 / v1.1 方案 B 段」切开，
     v1.0 段只留 v1.0 适用的一条（不注册 / requirePrivacyAuthorize / 同意按钮 / 基础库+过审），
     方案 B 三条整体挪进 v1.1 段并标注「v1.0 不要求、也不得照此实现」。
2. **§14.3 的「照抄清单」没有分方案** —— 五环节清单第 1 步是「注册」，
   实现者照 §14.3 抄就会注册监听 → 与方案 A 裁决矛盾（同一个互斥的第二个出口）。
   → 修法：第 1/2/3 步标「方案 B 专属，v1.0 不做」+ 补「v1.0（方案 A）实现者照抄清单」。
3. **§14.3:1761 把 `id="agree-btn"` 划进方案 B 专属** —— 它是两条路都要的。
4. **对账器 MAP 重复 key 52**（patch92 引入）→ JS 对象字面量**后写的静默覆盖先写的**
   → 有效 MAP[52] 指向了一个**不存在的断言名** → 对账器其实**报了 1 处阻塞**
   （此前记的「0 阻塞」是 patch92 之前的数）。
   → 修法：合并成一个 key；**并给对账器加「重复 key 检测」**（这类 bug 不可能被对象字面量自检出来）。
5. **两条断言的消息措辞与作用域不符**（selfcheck 2190/2191）：
   「§14.3 必须写明在 App.onLaunch 里注册」在 v1.0 方案 A 下是**误导**（v1.0 不注册）。
"""
import io
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRD = os.path.join(ROOT, "docs", "PRD.md")
SC = os.path.join(ROOT, "tools", "selfcheck.js")
COVER = os.path.join(ROOT, "tools", "dod_coverage_check.js")

# ======================================================================
# 1. PRD：DoD 52 整条重写（v1.0 段 / v1.1 方案 B 段）
# ======================================================================
NEW_DOD52 = """52. **隐私链路可实现且因果不写反（v1.0 方案 A）**（§14.3 / §11）：v1.0 采用**方案 A**，
    导出按钮直接带 `open-type="agreePrivacyAuthorization"` + `id="agree-btn"`（用户主动点按钮 → 官方「已轻触即免注册」例外成立），
    因此 PRD 必须写清以下**v1.0 适用**的四个环节 ——
    ① **`wx.onNeedPrivacyAuthorization` 在 v1.0【不注册】**（方案 A）——
       ⚠️ 本条此前要求「注册监听」，与 §14.3 的方案 A 裁决**直接互斥**
       （架构师第十一轮 🔴1）→ 已按裁决更正；
    ①' **`wx.requirePrivacyAuthorize` 必须实现**，且**调用时机**写死：在调用 `wx.setClipboardData` **之前**、
       必须 **await 其 resolve** 再调剪贴板接口；reject 时**必须给可读提示**（不得静默失败）；
    ② 同意按钮写 `open-type="agreePrivacyAuthorization"` + `bindagreeprivacyauthorization`（**全小写、无横线**）**且必须有 `id="agree-btn"`**；
    ③ **基础库 ≥ 2.32.3** 且**后台《小程序用户隐私保护指引》已提交并审核通过**（且**声明「剪切板」**）。
    ⚠️ **不得出现「不配 `__usePrivacyCheck__` 则隐私校验不生效」这类因果倒置的表述** ——
       微信自 2023-09-15 / 10-17 起**默认启用隐私功能**，该键**不是开关**；
       导出不可用的**真正原因**是后台指引**未声明「剪切板」**（`wx.setClipboardData` fail，errno 112）。
    —— **以下属 v1.1 方案 B，v1.0【不要求、也不得照此实现】** ——
    （a）**注册** `wx.onNeedPrivacyAuthorization(cb)`（覆盖式注册 → 重复注册只有最后一次生效 → 须**全局只注册一次**）；
    （b）**回调第一个参数是 resolve 函数**、必须**主动调用** resolve；
    （c）**agree 分支必须带 `buttonId`**（disagree 分支不带）。
    ⚠️ 这三条是**方案 B 专属**：v1.0 不注册监听 → **没有回调可 resolve** →
    若在 v1.0 照此实现，就会同时踩「不注册」与「必须主动调用回调」两个互斥要求。
"""


def post_prd(src):
    # --- 1.1 DoD 52 整条重写 ---
    m = re.search(r"^52\. \*\*隐私链路可实现且因果不写反.*?(?=^53\. )", src, re.S | re.M)
    if not m:
        sys.stderr.write("MISS PRD：DoD 52 区块未找到\n")
        sys.exit(1)
    src = src[:m.start()] + NEW_DOD52 + src[m.end():]

    # --- 1.2 §14.3 五环节清单：标出哪些步骤属方案 B 专属 ---
    reps = [
        (
            "- ⚠️ **`wx.onNeedPrivacyAuthorization` 的五个环节，缺一个就静默失效**（本节是实现者照抄清单）：",
            "- ⚠️ **`wx.onNeedPrivacyAuthorization` 的五个环节（**第 1 / 2 / 3 步属 v1.1 方案 B**，v1.0 方案 A 不注册监听 → 不适用；**第 4 / 5 步两条路都要**；**v1.0 照抄清单见本节末尾**）**：",
        ),
        (
            "  1. **注册**：`wx.onNeedPrivacyAuthorization(cb)`。",
            "  1. **注册（方案 B 专属，v1.0 不做）**：`wx.onNeedPrivacyAuthorization(cb)`。",
        ),
        (
            "  2. **回调参数**：回调**第一个参数是 resolve 函数**（不是事件对象）—— 必须**主动调用**",
            "  2. **回调参数（方案 B 专属，v1.0 不做）**：回调**第一个参数是 resolve 函数**（不是事件对象）—— 必须**主动调用**",
        ),
        (
            "  3. **`buttonId` 在 agree 时必填**（官方「resolve 接口参数」表：",
            "  3. **`buttonId` 在 agree 时必填（方案 B 专属，v1.0 不做）**（官方「resolve 接口参数」表：",
        ),
    ]
    for old, new in reps:
        c = src.count(old)
        if c == 0:
            continue  # 已应用过
        if c > 1:
            sys.stderr.write("MISS PRD：命中 %d 次（歧义）→ %s\n" % (c, old[:40]))
            sys.exit(1)
        src = src.replace(old, new, 1)

    # --- 1.3 §14.3 补「v1.0（方案 A）实现者照抄清单」 ---
    anchor = "  - **可选**：弹窗曝光时先调 `resolve({ event: 'exposureAuthorization' })` 告知平台（官方支持）。\n"
    checklist = anchor + """  > ✅ **v1.0（方案 A）实现者照抄清单** —— **只做这三件，缺一件就静默失效**：
  > ① **同意按钮**：`open-type="agreePrivacyAuthorization"` + `bindagreeprivacyauthorization` + `id="agree-btn"`（上表第 4 步，两条路都要）；
  > ② **`wx.requirePrivacyAuthorize` 兜底**：**await** 其 resolve 后再调 `wx.setClipboardData`（reject 必须给可读提示，不得静默失败）；
  > ③ **前置条件**：基础库 ≥ 2.32.3 + 后台《小程序用户隐私保护指引》已过审且声明「剪切板」（上表第 5 步，两条路都要）。
  > ⚠️ **v1.0 不做第 1 步（注册），也不做第 2 / 3 步（回调 resolve / `buttonId` 校验）** —— 那是 v1.1 方案 B 的清单；
  > v1.0 不注册监听 → **没有回调可 resolve**，照抄第 2 步会直接踩「不注册」与「必须主动调用回调」两个互斥要求。
"""
    if "v1.0（方案 A）实现者照抄清单" not in src:
        if src.count(anchor) != 1:
            sys.stderr.write("MISS PRD：照抄清单锚点命中 %d 次\n" % src.count(anchor))
            sys.exit(1)
        src = src.replace(anchor, checklist, 1)

    # --- 1.4 §14.3 的历史修订说明：不要**原文引用**被删掉的旧要求 ---
    #   旧句把「必须实现 `wx.onNeedPrivacyAuthorization`」逐字抄了下来 →
    #   判据扫到这一行就会报红（这正是「注释/说明文字救活被删正文」那类坑）。
    #   → 改成**转述**，既保留可追溯性，又不让旧要求以字面量形态留在文档里。
    old_note = ("  > ⚠️ 本行早前写的是「**必须实现** `wx.onNeedPrivacyAuthorization` / `wx.requirePrivacyAuthorize` 兜底」——\n")
    new_note = ("  > ⚠️ 本行早前写的是「**两个接口都要实现**」的旧表述（把 `wx.onNeedPrivacyAuthorization` 也列进了必须实现项）——\n")
    if old_note in src:
        src = src.replace(old_note, new_note, 1)

    # --- 1.5 §14.3:1761 —— `id="agree-btn"` 不是方案 B 专属 ---
    old = '  > 且 `buttonId` / `resolve` 时序 / `id="agree-btn"` 那一整套**方案 B 专属**约束见 DoD 52 的 v1.1 条。'
    new = ('  > 且**方案 B 专属**的 `buttonId` 校验 / `resolve` 时序 / 覆盖式注册约束见 DoD 52 的 **v1.1 段** ——\n'
           '  > ⚠️ **`id="agree-btn"` 不是方案 B 专属**：两条路都要它（`buttonId` 传的就是它），别把它划进 v1.1。')
    if old in src:
        src = src.replace(old, new, 1)

    return src


# ======================================================================
# 2. selfcheck.js：重写 DoD 52 一致性断言 + 修两条误导性消息
# ======================================================================
NEW_CHECK = r'''check("【一致性断言】v1.0 是否注册 onNeedPrivacyAuthorization，§14.3 / §11 / DoD 三处必须同义【DoD 52】", () => {
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  const sec143 = prd.slice(prd.indexOf("### 14.3"), prd.indexOf("### 14.4"));
  const sec11  = prd.slice(prd.indexOf("## 11."), prd.indexOf("## 12."));
  const sec13  = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  // ⚠️ **三处必须给出同一答案**（架构师第十一轮 🔴1）——
  //   变异 M1–M4 证明：只改其中任何一处、甚至三处同时改（矛盾彻底消除），自检**都全绿**
  //   → 说明此前对「同一件事在三处是否同义」**零覆盖**。
  // → 现在逐处取「v1.0 是否注册」的判据，三处必须一致。
  const saysNoRegister = (t) => /不注册/.test(t) && /onNeedPrivacyAuthorization/.test(t);
  const saysMustRegister = (t) => /必须注册/.test(t) || /注册\s*`wx\.onNeedPrivacyAuthorization/.test(t);
  // §14.3 裁决表：v1.0 = 方案 A = 不注册
  assert(saysNoRegister(sec143), "§14.3 必须写明「v1.0 方案 A 下 `wx.onNeedPrivacyAuthorization` 不注册」");
  // ⚠️ **必须按「裁决表的那一行 / 方案 A 那一列」判**，不能整段扫：
  //   整段扫会漏（变异 M66：把方案 A 列改成「必须注册」→ 整段里仍有别处的「不注册」→ 整段判据照样通过 = 假绿），
  //   也会假红（方案 B 列本来就该写「必须注册」→ 整段扫必然命中）。
  const row143 = (sec143.match(/^\s*\| 需注册的监听 \|.*$/m) || [""])[0];
  assert(row143.length > 0, "§14.3 裁决表必须保留「需注册的监听」行");
  const cells143 = row143.split("|").map((s) => s.trim());
  assert(cells143.length >= 4, "§14.3 裁决表「需注册的监听」行必须有 方案A / 方案B 两列（实际 " + cells143.length + " 列）");
  const cellA = cells143[2], cellB = cells143[3];
  assert(cellA.indexOf("不注册") >= 0, "§14.3 裁决表「需注册的监听」行，**方案 A 列**必须写明【不注册】");
  assert(!/必须注册/.test(cellA), "§14.3 裁决表「需注册的监听」行，**方案 A 列**不得写「必须注册」（与方案 A 裁决矛盾）");
  assert(/必须注册/.test(cellB), "§14.3 裁决表「需注册的监听」行，**方案 B 列**应写明「必须注册」（v1.1 才用）");
  // §11 兼容行：必须与 §14.3 同义（**定位到那一行**再判）
  const line11 = sec11.split("\n").find((l) => l.indexOf("wx.onNeedPrivacyAuthorization") >= 0) || "";
  assert(line11.length > 0, "§11 兼容行必须提到 `wx.onNeedPrivacyAuthorization`");
  assert(line11.indexOf("不注册") >= 0, "§11 兼容行必须与 §14.3 一致：v1.0 不注册 `wx.onNeedPrivacyAuthorization`");
  assert(!/必须注册/.test(line11), "§11 兼容行不得说「必须注册 onNeedPrivacyAuthorization」（与 §14.3 矛盾）");
  assert(!saysMustRegister(sec11), "§11 兼容行不得再说「必须注册 onNeedPrivacyAuthorization」（与 §14.3 矛盾）");
  // DoD 52：v1.0 条必须写明不注册
  const dod52 = (sec13.match(/^52\.[\s\S]*?(?=^53\.)/m) || [""])[0];
  assert(dod52.length > 0, "§13 必须找得到 DoD 52");
  assert(saysNoRegister(dod52), "DoD 52（v1.0 方案 A）必须写明「不注册 `wx.onNeedPrivacyAuthorization`」");
  assert(dod52.indexOf("wx.requirePrivacyAuthorize") >= 0, "DoD 52 必须写明 `wx.requirePrivacyAuthorize` 必须实现");
  // ⚠️ **DoD 52 内部必须按「v1.0 段 / v1.1 方案 B 段」切开**（架构师第十一轮 🔴1 的**残余互斥**）：
  //   v1.0 段若残留方案 B 专属约束（注册 / 覆盖式注册只生效一次 / 主动调用 resolve / `buttonId`），
  //   实现者照做就会同时踩「不注册」与「必须主动调用回调」两个互斥要求。
  //   → 判据必须**定位到 v1.0 段**，不能全文搜：v1.1 段里出现这些词是**应该**的。
  const V11_ANCHOR = "—— **以下属 v1.1 方案 B，v1.0【不要求、也不得照此实现】** ——";
  assert(dod52.indexOf(V11_ANCHOR) >= 0,
         "DoD 52 必须有明确的 v1.1 方案 B 分段锚点（否则 v1.0 与 v1.1 的约束无法分辨）");
  assert(dod52.split(V11_ANCHOR).length === 2,
         "DoD 52 的 v1.1 分段锚点必须**唯一**（出现多次 → 判据无法定位是哪一段）");
  const cut = dod52.indexOf(V11_ANCHOR);
  const dod52v10 = dod52.slice(0, cut);   // v1.0 段（规范部分）
  const dod52v11 = dod52.slice(cut);       // v1.1 方案 B 段（v1.0 不要求）
  for (const bad of ["全局只注册一次", "buttonId", "主动调用", "覆盖式注册"]){
    assert(dod52v10.indexOf(bad) < 0,
           "DoD 52 的 **v1.0 段**不得出现方案 B 专属约束「" + bad + "」（v1.0 不注册监听 → 没有回调可 resolve）");
  }
  assert(!saysMustRegister(dod52v10), "DoD 52 的 v1.0 段不得要求「注册 onNeedPrivacyAuthorization」");
  // v1.1 段必须把方案 B 的硬要求写全（否则 v1.1 实现者无据可依）
  for (const need of ["全局只注册一次", "buttonId", "主动调用", "wx.onNeedPrivacyAuthorization(cb)"]){
    assert(dod52v11.indexOf(need) >= 0, "DoD 52 的 v1.1 方案 B 段必须写明「" + need + "」");
  }
  // 三处都不得出现「v1.0 必须注册 onNeedPrivacyAuthorization」
  // ⚠️ **逐行判**（不是整段扫）：文档里**允许**引用被删掉的旧要求，但只能在
  //    **带修订标记**的行里（历史说明）—— 否则「原文引用旧要求」会让本断言假红。
  //    反过来：一条**规范行**若写着「必须实现 onNeedPrivacyAuthorization」，
  //    又没有修订标记 → 就是把旧要求当当前要求写回去了 → 必须报红。
  const BAD_IMPL = /必须实现[^。\n]*onNeedPrivacyAuthorization/;
  const REV_MARK = /早前|此前|已按|更正|互斥|不得|不是/;
  for (const [name, txt] of [["§14.3", sec143], ["§11", sec11], ["DoD 52 v1.0 段", dod52v10]]){
    const lines = txt.split("\n");
    for (const line of lines){
      if (!BAD_IMPL.test(line)) continue;
      assert(REV_MARK.test(line),
             name + " 有一行把「必须实现 onNeedPrivacyAuthorization」写成当前要求（该行没有历史修订标记）→ " +
             line.trim().slice(0, 60));
    }
  }
  // ⚠️ **§14.3 的「照抄清单」也必须分方案** —— 否则实现者照 §14.3 抄就会注册监听（同一个互斥的第二个出口）
  assert(/方案 B 专属/.test(sec143), "§14.3 的五环节清单必须标注哪些步骤属方案 B 专属");
  assert(sec143.indexOf("v1.0（方案 A）实现者照抄清单") >= 0,
         "§14.3 必须给出「v1.0（方案 A）实现者照抄清单」—— 否则「照抄清单」在 v1.0 是误导");
});
'''


def post_sc(src):
    # --- 2.1 重写 DoD 52 一致性断言 ---
    m = re.search(r'check\("【一致性断言】v1\.0 是否注册 onNeedPrivacyAuthorization.*?\n\}\);\n', src, re.S)
    if not m:
        sys.stderr.write("MISS selfcheck：DoD 52 一致性断言未找到\n")
        sys.exit(1)
    src = src[:m.start()] + NEW_CHECK + src[m.end():]

    # --- 2.2 两条误导性消息（v1.0 不注册，说「必须写明注册位置」是误导） ---
    reps = [
        (
            'assert(sec143.indexOf("App.onLaunch") >= 0, "§14.3 必须写明在 App.onLaunch 里注册");',
            'assert(sec143.indexOf("App.onLaunch") >= 0, "§14.3 必须写明方案 B 的注册位置**建议**（App.onLaunch）—— ⚠️ 这是 v1.1 方案 B 的建议，v1.0 方案 A 根本不注册");',
        ),
        (
            'assert(sec143.indexOf("只注册一次") >= 0, "§14.3 必须写明全局只注册一次（覆盖式注册 → 重复注册只有最后一次生效）");',
            'assert(sec143.indexOf("只注册一次") >= 0, "§14.3 必须写明「覆盖式注册 → 只有最后一次生效 → 须全局只注册一次」—— ⚠️ 这是 v1.1 方案 B 的约束，不是 v1.0 要求");',
        ),
    ]
    for old, new in reps:
        c = src.count(old)
        if c == 0:
            continue
        if c > 1:
            sys.stderr.write("MISS selfcheck：命中 %d 次（歧义）\n" % c)
            sys.exit(1)
        src = src.replace(old, new, 1)

    return src


# ======================================================================
# 3. dod_coverage_check.js：合并重复 key 52 + 加「重复 key 检测」
# ======================================================================
def post_cover(src):
    # --- 3.1 合并重复 key ---
    old_a = '  52: ["隐私链路四环节写全"],\n  53: ["北极星分母排除"],'
    new_a = '  52: ["隐私链路四环节写全", "v1.0 是否注册 onNeedPrivacyAuthorization"],\n  53: ["北极星分母排除"],'
    if old_a in src:
        src = src.replace(old_a, new_a, 1)
    old_b = '  52: ["隐私链路可实现且因果不写反", "v1.0 是否注册 onNeedPrivacyAuthorization"],\n  62: ["埋点必须携带真实 device_id"],'
    new_b = '  62: ["埋点必须携带真实 device_id"],'
    if old_b in src:
        src = src.replace(old_b, new_b, 1)

    # --- 3.2 加「重复 key 检测」（这类 bug 不会被对象字面量自检发现） ---
    if "重复 key" not in src:
        anchor = "// ⚠️ **双向集合比对** —— 只做「DoD → 断言」单向核对时，"
        block = '''// ⚠️ **重复 key 检测**（实测 bug）：JS 对象字面量里写了两遍同一个 key 时，
//   **后写的会静默覆盖先写的** → 映射表少登记一条，工具却报「全部通过」。
//   实测：patch92 误写 `52:` 两遍 → 有效 MAP[52] 指向一个**不存在的断言名** → 实际报了阻塞，
//   但「先写的那条」登记的断言**永远查不到**，而工具自己看不出来。
//   → 只能从**源码文本**里数 key 出现次数（对象字面量已折叠，信息不可恢复）。
{
  const selfSrc = fs.readFileSync(__filename, "utf8");
  const mapBlock = (selfSrc.match(/const MAP = \\{[\\s\\S]*?\\n\\};/) || [""])[0];
  const keyCounts = {};
  (mapBlock.match(/^\\s*(\\d+)\\s*:/gm) || []).forEach((m2) => {
    const n = Number(m2.match(/\\d+/)[0]);
    keyCounts[n] = (keyCounts[n] || 0) + 1;
  });
  const dupKeys = Object.keys(keyCounts).filter((k) => keyCounts[k] > 1);
  if (dupKeys.length){
    bProblems.push("映射表存在**重复 key**：" + dupKeys.join(", ") +
      "（JS 对象字面量里后写的会静默覆盖先写的 → 先写的那条登记的断言**永远查不到**）");
  }
}
'''
        if src.count(anchor) != 1:
            sys.stderr.write("MISS cover：重复 key 检测插入锚点命中 %d 次\n" % src.count(anchor))
            sys.exit(1)
        src = src.replace(anchor, block + anchor, 1)

    return src


if __name__ == "__main__":
    apply_with_dep(PRD, [], "patch93-prd", post=post_prd)
    apply_with_dep(SC, [], "patch93-self", post=post_sc)
    apply_with_dep(COVER, [], "patch93-cover", post=post_cover)
    print("--- patch93 done ---")
