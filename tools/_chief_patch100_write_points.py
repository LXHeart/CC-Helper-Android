# -*- coding: utf-8 -*-
"""patch100 —— 技术官第十一轮线：写盘点全 + 隐私副本 + 设备标识生命周期

【本 patch 修的东西】
A. **技术官第十一轮 🔴-3：§14.4 ① 把影响面写成「两处」，实际是 18 处调用点**；
   且本轮新增的 **`commit()` 封装层完全没进迁移清单**；示例还指错了代码（写 `items.length -= 1`，
   原型里真实的自减是 `EVER_ADDED -= 1`）。
   → 修法：① 改「全部 18 处」+ 点名三处特殊点；② 新增 ⑤「`commit()` 封装层」；
     ③ 改计数回滚示例并写明「`EVER_ADDED` 不在 `DB` 里 → `commit()` 的快照覆盖不到它」。
B. **技术官第十一轮 🟠-1：`_corrupted` 副本是隐私漏洞** —— §14.4 ④ 已定性，
   但 §5.7「清空」没写、§6.5 没写保留期、DoD 60/61/62 都不覆盖、原型 `confirm-clear` 也不删。
   → 修法：§5.7 + §6.5 补写；原型「清空全部数据」**落盘成功后**删副本；
     **新增 DoD 63** 把这条变成验收项。
C. **技术官第十一轮 🟠-3：`device_id` 在主键损坏后会被重新生成** → 同一台物理设备在后台变成「新设备」
   → 北极星分母膨胀 + D+7 分子丢失。
   → 修法：`device_id` 进**偏好影子键**（6 → 7 个标量）→ 损坏重置时**沿用旧 ID**；
     §12 写明生命周期；**新增 DoD 64**。
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from chief_patch import apply_with_dep  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRD = os.path.join(ROOT, "docs", "PRD.md")
PROTO = os.path.join(ROOT, "prototype", "index.html")
SC = os.path.join(ROOT, "tools", "selfcheck.js")
COVER = os.path.join(ROOT, "tools", "dod_coverage_check.js")


def rep1(src, old, new, tag):
    c = src.count(old)
    if c == 0:
        sys.stderr.write("WARN rep 未命中（可能已应用，也可能 old 写错）：%s → %s\n"
                         % (tag, old[:50].replace("\n", "\\n")))
        return src
    if c > 1:
        sys.stderr.write("MISS %s：命中 %d 次（歧义）→ %s\n" % (tag, c, old[:60]))
        sys.exit(1)
    return src.replace(old, new, 1)


# ======================================================================
# 1. PRD
# ======================================================================
def post_prd(src):
    # --- A1. §14.4 ① 改「全部 18 处」 ---
    src = rep1(
        src,
        "→ **两处回滚必须整体重写为 success/fail 双分支**，不得沿用 `if (!save())`：\n"
        "   1. `index.html` 的**表单保存路径**（`if (!save(DB)){ … }`）；\n"
        "   2. `index.html` 的**写盘失败 toast 路径**（`save()` 内部 `catch` 分支）。\n",
        "→ **全部 `save(DB)` 调用点都必须重写为 success/fail 双分支**，不得沿用 `if (!save())`：\n"
        "   ⚠️ **实测是 18 处，不是「两处」**（技术官第十一轮 🔴-3）：原型 `save(DB)` 共 18 个调用点\n"
        "   （走 `commit()` 的 15 处 + 裸 `if (!save())` 2 处（新增 / 编辑）+ 静默 `save(DB, true)` 1 处）。\n"
        "   **只重写 2 处 = 其余 16 处在小程序端弹「已删除 / 已清空 / 已关闭使用数据统计」而实际没落盘**\n"
        "   —— 正是 DoD 60 要防的「界面说存好了、数据没落盘」。\n"
        "   1. **表单保存路径**（`if (!save(DB)){ … }`，新增与编辑各一处）；\n"
        "   2. **静默补存路径**（`save(DB, true)`，`quiet` 模式 → fail 分支不弹 toast 但**必须 `console.warn`**；\n"
        "      影子键写失败的 `catch(e){}` 目前**完全无日志**，必须补 —— 否则影子键长期陈旧且无人知晓）；\n"
        "   3. **其余走 `commit()` 的 15 处**（设置页整类写操作 + 提醒中心）→ 见 ⑤。\n",
        "PRD-§14.4①",
    )
    # --- A2. 计数回滚示例 ---
    src = rep1(
        src,
        "   - ⚠️ **计数回滚必须改「快照式」**：`items.length -= 1` 这类**自减**是基于\n"
        "     「本次操作恰好只影响一个计数」的假设 —— 写盘失败时正确的回退值必须来自\n"
        "     **操作前的快照**（`const before = DB.items.length`），不能靠自减。\n",
        "   - ⚠️ **计数回滚必须改「快照式」**：原型里真实的计数自减是 **`EVER_ADDED -= 1`**\n"
        "     （新增路径，`index.html`），这类**自减**是基于「本次操作恰好只影响一个计数」的假设 ——\n"
        "     写盘失败时正确的回退值必须来自**操作前的快照**（`const everBefore = EVER_ADDED`），不能靠自减。\n"
        "   - ⚠️ **`EVER_ADDED` 不在 `DB` 里**（它是**模块级变量**）→ `commit()` 的 `JSON.stringify(DB)` 快照\n"
        "     **覆盖不到它** → 回滚后 `EVER_ADDED` 虚高 → 重启后空态谎报「你删掉物品了」。\n"
        "     → `commit()` 必须**额外快照 `EVER_ADDED`**（或把它纳入快照范围），DoD 60 同理。\n",
        "PRD-§14.4计数回滚",
    )
    # --- A3. 新增 ⑤ commit() 封装层 ---
    src = rep1(
        src,
        "   → 「清空全部数据」必须**同时删除 `_corrupted` 副本**；且这个副本的保留期/清理时机必须写死。\n",
        "   → 「清空全部数据」必须**同时删除 `_corrupted` 副本**；且这个副本的保留期/清理时机必须写死。\n"
        "   ⚠️ **本条此前只有 §14.4 写了** → §5.7「清空」与 §6.5 都没写、DoD 60/61/62 也不覆盖 →\n"
        "   照规格实现 = 把这个漏洞带进 v1.0。已补 §5.7 / §6.5，并新增 **DoD 63**。\n"
        "\n"
        "**⑤ `commit()` 封装层本身依赖同步布尔（🔴 与 ① 同源，优先级相同）**\n"
        "\n"
        "| | 原型（H5） | 小程序端 |\n"
        "| --- | --- | --- |\n"
        "| `commit()` 的成功判定 | `if (!apply())` —— `apply()` 返回 `save(db)` 的同步布尔 | **恒真**（`wx.setStorage` 异步）→ **回滚永不执行**，且**成功提示在未落盘时就弹出** |\n"
        "\n"
        "→ `commit()` 必须整体改为 **Promise / `wx.setStorage` 回调形态**：\n"
        "   `okMsg` **只能在 success 分支弹**；**回滚必须在 fail 分支执行**；\n"
        "   `save(db, quiet)` 的 `quiet` 语义 = fail 分支不弹 toast 但**必须 `console.warn`**。\n"
        "   ⚠️ **原型这一版 `commit()` 是 r10 新增的结构** —— r11 之前的迁移清单里根本没有它，\n"
        "   实施者连「要改这个集中点」都不知道。\n",
        "PRD-§14.4⑤",
    )
    # --- B1. §5.7 清空条目补删副本 ---
    src = rep1(
        src,
        "- **清空**：二次确认 → 清空全部表 → 回到空状态首页。\n",
        "- **清空**：二次确认 → 清空全部表 → 回到空状态首页；\n"
        "  **并且必须同时删除损坏副本 `shelf-life-manager-v1_corrupted`**（§14.4 ④）——\n"
        "  ⚠️ **必须「落盘成功之后」才删**：先删副本再落盘失败 = 副本没了、数据也没清 → **更糟**。\n",
        "PRD-§5.7清空",
    )
    # --- B2. §6.5 损坏行补保留期 ---
    src = rep1(
        src,
        "| 保质期大到超出日期可表示范围 | 到期日计算返回空，详情页显示「日期无效」，**不计入任何状态统计**，**不得产生 `NaN` 到期日** |",
        "| 保质期大到超出日期可表示范围 | 到期日计算返回空，详情页显示「日期无效」，**不计入任何状态统计**，**不得产生 `NaN` 到期日** |\n"
        "| 主键损坏 → 重置 | 原始内容另存为 `shelf-life-manager-v1_corrupted` 供事后诊断，并提示「数据读取异常，已重置」（§11）。⚠️ **保留期必须写死**：该副本**保留到下一次成功写入主键，或用户执行「清空全部数据」为止**；在此之前它**带着完整的物品名称 / 日期 / 备注**留在设备上（DoD 63） |",
        "PRD-§6.5损坏行",
    )
    # --- C1. §7.5 影子键 6 → 7 标量 ---
    src = rep1(
        src,
        "  - **偏好影子键**（`shelf-life-manager-v1_prefs`）：另存 **6** 个标量\n"
        "    `{analytics, continuousMode, notify, dnd, threshold, everAdded}`，**每次 save 都同步写**。",
        "  - **偏好影子键**（`shelf-life-manager-v1_prefs`）：另存 **7** 个标量\n"
        "    `{analytics, continuousMode, notify, dnd, threshold, everAdded, deviceId}`，**每次 save 都同步写**。",
        "PRD-§7.5影子键",
    )
    src = rep1(
        src,
        "    ② 承载 `everAdded`（曾成功录入件数）—— 它决定空态的第一句话（DoD 55 第 ② 种）。\n",
        "    ② 承载 `everAdded`（曾成功录入件数）—— 它决定空态的第一句话（DoD 55 第 ② 种）；\n"
        "    ③ 承载 `deviceId` —— **主键整份损坏时沿用旧 ID**（技术官第十一轮 🟠-3）：\n"
        "       换新 ID = 同一台物理设备在后台变成「新设备」→ 北极星分母膨胀 + D+7 分子丢失（DoD 64）。\n",
        "PRD-§7.5影子键用途",
    )
    # --- C2. §12 device_id 生命周期 ---
    src = rep1(
        src,
        "  - `deviceId` **不进导出**（纯本地标识，不属用户数据），读回后重新生成；",
        "  - `deviceId` **不进导出**（纯本地标识，不属用户数据），读回后重新生成；\n"
        "    ⚠️ **但在本机内它必须稳定**：主键有效时**永不改变**；主键整份损坏并重置时\n"
        "    **沿用偏好影子键里的旧 ID**（`shelf-life-manager-v1_prefs` 的 `deviceId`）——\n"
        "    换新 ID = 同一台物理设备在后台变成「新设备」→ 北极星分母虚高、\n"
        "    该设备的 D+7 `home_view` 与首次录入事件**关联不上** → 判成流失（DoD 64）；",
        "PRD-§12deviceId",
    )
    # --- B3 + C3. 新增 DoD 63 / 64 ---
    # ⚠️ **幂等守卫**：old ⊂ new（old 是 new 的开头）→ 用「old 在不在」判会**重复插入**
    #   （实测：重跑一次 → DoD 从 64 条变成 66 条）。→ 改用「新块在不在」判。
    if "63. **「清空全部数据」必须同时删除损坏副本**" not in src:
      # ⚠️ **幂等守卫**：old ⊂ new（old 是 new 的开头）→ 用「old 在不在」判会**重复插入**
    #   （实测：重跑一次 → DoD 从 64 条变成 66 条）。→ 改用「新块在不在」判。
    if "63. **「清空全部数据」必须同时删除损坏副本**" not in src:
      src = rep1(
        src,
        "    > ⚠️ 这三条此前**零自动覆盖**：改前改后自检都全绿（现有断言只看事件名与 `enabled` 值）。\n"
        "    > **规则改了必须同批加断言**，否则「改了但没测」= 没改。\n",
        "    > ⚠️ 这三条此前**零自动覆盖**：改前改后自检都全绿（现有断言只看事件名与 `enabled` 值）。\n"
        "    > **规则改了必须同批加断言**，否则「改了但没测」= 没改。\n"
        "63. **「清空全部数据」必须同时删除损坏副本**（§5.7 / §6.5 / §14.4 ④）：\n"
        "    ① 用户执行「清空全部数据」并**落盘成功后**，`shelf-life-manager-v1_corrupted` 必须**不存在**；\n"
        "    ② **顺序不得反**：先删副本再落盘，一旦落盘失败 → 副本没了、数据也没清 → **比不删更糟**；\n"
        "    ③ 落盘失败时副本**必须仍在**（不得提前删）。\n"
        "    > ⚠️ **这是隐私承诺的漏洞**（技术官第十一轮 🟠-1）：`_corrupted` 里是**主键原文**\n"
        "    > （含物品名称、日期、备注）→ 用户以为清空了，设备上还留着完整台账副本。\n"
        "    > §14.4 早已把它定性，但**规格落不到验收、原型也没实现** → 本条补上。\n"
        "64. **`device_id` 在本机内必须稳定**（§12 / §7.5）：\n"
        "    ① 主键有效时，`device_id` **永不改变**；\n"
        "    ② 主键整份损坏并重置时，**必须沿用偏好影子键里的旧 `deviceId`**，不得重新生成；\n"
        "    ③ 一次存储损坏**前后**的 `device_id` 必须**相同**。\n"
        "    > ⚠️ **为什么这条不是小事**（技术官第十一轮 🟠-3）：换新 ID = 同一台物理设备在后台\n"
        "    > 变成「新设备」→ ① 北极星分母（首次成功录入的设备数）**虚高**；\n"
        "    > ② 该设备的 D+7 `home_view` 与首次录入事件**关联不上** → 分子丢失 → **判成流失**。\n"
        "    > DoD 53「按 `device_id` 关联」的前提被打破。\n",
        "PRD-DoD63-64",
      )
    return src


# ======================================================================
# 2. 原型
# ======================================================================
def post_proto(src):
    # --- C1. 影子键加 deviceId ---
    if ("deviceId: db.deviceId" not in src):
      src = rep1(
        src,
        "    threshold: db.threshold,\n    everAdded: EVER_ADDED\n  })); }catch(e){}",
        "    threshold: db.threshold,\n    everAdded: EVER_ADDED,\n"
        "    // ⚠️ **`deviceId` 必须在影子键里**（技术官第十一轮 🟠-3 / DoD 64）：\n"
        "    //   主键整份损坏时若重新生成 ID → 同一台物理设备在后台变成「新设备」→\n"
        "    //   北极星分母虚高 + D+7 分子丢失（该设备的首次录入与 D+7 事件关联不上 → 判成流失）。\n"
        "    deviceId: db.deviceId\n  })); }catch(e){}",
        "PROTO-影子键deviceId",
    )
    # --- C2. 损坏重置沿用旧 ID ---
    if ("deviceId: prefs.deviceId || newDeviceId()" not in src):
      src = rep1(
        src,
        "    deviceId: newDeviceId(),\n    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),",
        "    // ⚠️ **沿用旧 `deviceId`，不得重新生成**（技术官第十一轮 🟠-3 / DoD 64）：\n"
        "    //   换新 ID = 同一台物理设备在后台变成「新设备」→ 北极星分母虚高 + D+7 分子丢失。\n"
        "    deviceId: prefs.deviceId || newDeviceId(),\n"
        "    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),",
        "PROTO-fresh-deviceId",
    )
    # --- B. confirm-clear 成功后删损坏副本 ---
    src = rep1(
        src,
        "    const ok = commit(() => { DB.items = []; DB.categories = DB.categories.filter(c=>c.def); return save(DB); },\n"
        "                      \"已清空全部数据\");\n",
        "    const ok = commit(() => { DB.items = []; DB.categories = DB.categories.filter(c=>c.def); return save(DB); },\n"
        "                      \"已清空全部数据\");\n"
        "    // ⚠️ **落盘成功后**才删损坏副本（技术官第十一轮 🟠-1 / DoD 63）——\n"
        "    //   `_corrupted` 里是主键原文（物品名称 / 日期 / 备注）→ 用户以为清空了，\n"
        "    //   设备上还留着完整台账副本 → **隐私承诺的漏洞**。\n"
        "    //   顺序不得反：先删副本再落盘失败 → 副本没了、数据也没清 → 比不删更糟。\n"
        "    if (ok){ try{ localStorage.removeItem(LS_KEY + \"_corrupted\"); }catch(e){} }\n",
        "PROTO-confirm-clear删副本",
    )
    return src


# ======================================================================
# 3. selfcheck
# ======================================================================
NEW_CHECK = r'''check("清空必须删除损坏副本 + device_id 必须稳定【DoD 63】【DoD 64】", () => {
  const LS = "shelf-life-manager-v1";
  const prd = fs.readFileSync(path.join(__dirname, "..", "docs", "PRD.md"), "utf8");
  // --- DoD 63：清空必须删 `_corrupted` 副本，且顺序不得反 ---
  const sec13dod = prd.slice(prd.indexOf("## 13."), prd.indexOf("## 14."));
  const d63 = (sec13dod.match(/^63\.[\s\S]*?(?=^64\.)/m) || [""])[0];
  assert(d63.length > 0, "§13 必须找得到 DoD 63");
  assert(d63.indexOf("_corrupted") >= 0, "DoD 63 必须点名 `_corrupted` 副本");
  assert(d63.indexOf("落盘成功后") >= 0, "DoD 63 必须写明「落盘成功后」才删副本（顺序不得反）");
  // 规格侧：§5.7「清空」与 §6.5「损坏」两处都要写
  const sec57 = prd.slice(prd.indexOf("### 5.7"), prd.indexOf("## 6."));
  const sec65 = prd.slice(prd.indexOf("### 6.5"), prd.indexOf("## 7."));
  assert(sec57.indexOf("_corrupted") >= 0, "§5.7「清空」必须写明「同时删除 `_corrupted` 副本」");
  assert(sec65.indexOf("_corrupted") >= 0, "§6.5 损坏行必须写明 `_corrupted` 副本的保留期");
  // 行为侧：**先造一个损坏副本**，再走真实的 confirm-clear
  sandbox.localStorage.setItem(LS + "_corrupted", JSON.stringify({ items: [{ name: "不该还在的物品名" }] }));
  assert(sandbox.localStorage.getItem(LS + "_corrupted") !== null, "前置：损坏副本必须真的存在");
  g.DB.items = [{ id:"cc63", name:"待清空的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:5, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.handleAction("confirm-clear", { dataset:{} }, {});
  assert(sandbox.localStorage.getItem(LS + "_corrupted") === null,
         "「清空全部数据」成功后 `_corrupted` 副本必须被删除（用户以为清空了，设备上还留着完整台账副本）");
  // 顺序不得反：落盘失败时副本必须仍在
  const orig = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = (k, v) => { if (k === LS) throw new Error("QuotaExceededError"); return orig.call(sandbox.localStorage, k, v); };
  sandbox.localStorage.setItem(LS + "_corrupted", "corrupted-copy");
  g.handleAction("confirm-clear", { dataset:{} }, {});
  sandbox.localStorage.setItem = orig;
  assert(sandbox.localStorage.getItem(LS + "_corrupted") !== null,
         "落盘失败时 `_corrupted` 副本必须**仍在**（先删副本再落盘失败 = 副本没了、数据也没清，比不删更糟）");
  // --- DoD 64：device_id 在本机内必须稳定 ---
  const d64 = (sec13dod.match(/^64\.[\s\S]*/m) || [""])[0];
  assert(d64.length > 0, "§13 必须找得到 DoD 64");
  assert(d64.indexOf("沿用") >= 0, "DoD 64 必须写明「损坏重置时沿用旧 `deviceId`」");
  const sec12 = prd.slice(prd.indexOf("## 12."), prd.indexOf("## 13."));
  assert(sec12.indexOf("沿用") >= 0 && sec12.indexOf("deviceId") >= 0,
         "§12 必须写明 `device_id` 生命周期（主键有效时永不改变；损坏重置时沿用旧 ID）");
  // 行为侧：影子键里必须有 deviceId
  const src = fs.readFileSync(path.join(__dirname, "..", "prototype", "index.html"), "utf8");
  assert(/deviceId:\s*db\.deviceId/.test(src),
         "原型写影子键时必须带上 `deviceId`（否则主键损坏后 ID 会变 → 后台当成新设备）");
  assert(/deviceId:\s*prefs\.deviceId\s*\|\|\s*newDeviceId\(\)/.test(src),
         "原型损坏重置路径必须**沿用旧 `deviceId`**（`prefs.deviceId || newDeviceId()`）");
});
'''


def post_sc(src):
    m = re.search(r'check\("清空必须删除损坏副本 \+ device_id 必须稳定【DoD 63】【DoD 64】".*?\n\}\);\n', src, re.S)
    if m:
        src = src[:m.start()] + NEW_CHECK + src[m.end():]
    else:
        anchor = 'check("本地数据可恢复性必须如实告知：导出不等于备份 / 清除缓存不清数据 / 删除无法找回【DoD 61】", () => {'
        if src.count(anchor) != 1:
            sys.stderr.write("MISS selfcheck：DoD 61 断言锚点命中 %d 次\n" % src.count(anchor))
            sys.exit(1)
        src = src.replace(anchor, NEW_CHECK + "\n" + anchor, 1)
    return src


# ======================================================================
# 4. dod_coverage_check.js：MAP 加 63 / 64
# ======================================================================
def post_cover(src):
    if "63: [" in src:
        return src
    old = '  62: ["埋点必须携带真实 device_id"],\n};'
    new = ('  62: ["埋点必须携带真实 device_id"],\n'
           '  63: ["清空必须删除损坏副本"],\n'
           '  64: ["device_id 在本机内必须稳定"],\n};')
    return rep1(src, old, new, "COVER-MAP63-64")


if __name__ == "__main__":
    apply_with_dep(PRD, [], "patch100-prd", post=post_prd)
    apply_with_dep(PROTO, [], "patch100-proto", post=post_proto)
    apply_with_dep(SC, [], "patch100-self", post=post_sc)
    apply_with_dep(COVER, [], "patch100-cover", post=post_cover)
    print("--- patch100 done ---")
