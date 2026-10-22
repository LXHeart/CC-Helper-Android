# -*- coding: utf-8 -*-
"""第十八批：写盘原子性 + 失败路径（架构师第十轮 🔴1/🔴2 + 🟠1/🟡2 + Chief 独立发现）

**先重写验收标准，再改实现**（DoD 优先）。

【合并的发现】
· 架构师 🔴2：影子键**先写**、主键后写 → 主键写盘失败时影子键已落盘 → `everAdded` 虚高
  → 重启后空态谎报「你删掉了 1 件物品」（一个从未成功保存过任何东西的用户）。
· 架构师 🔴1：`load()` 用 `Object.assign({}, DEFAULTS, parsed, …)` **整体搬** parsed
  → 导出产物多一个 `exportedAt`，回读后根对象变 **12 键** → 「恒为 11 键」变成按路径而异的伪不变量。
· 架构师 🟠1：§7.5 影子键字段表写「5 个 / 用途只有一个 / 可随时丢弃」，实际 6 个且 `everAdded` 决定空态第一句话。
· 架构师 🟡2：影子键恢复 `threshold` **无闭集校验** → 脏值（"abc"/-5/60）被写回主键并固化
  → "abc" 统计卡合计 1 ≠ 台账 3 件（物品凭空消失）；60 → 设置页四个按钮全不选中。
· **Chief 独立发现（与 🔴2 同源、范围更大）**：原型 **17 处 `save(DB)` 只有 2 处检查了返回值**
  → 设置页与提醒中心的整类写操作在写盘失败时**同时**弹「保存失败，请重试」和
  「已删除 / 已清空 / 已关闭使用数据统计」—— 两条**互相矛盾**的提示，
  且界面显示的状态与落盘状态不一致（重启回弹）。
  对「关闭埋点」尤其严重：**用户最敏感的那句承诺变成假的**，
  而且用户再点一次会把它**打开**（变成撤销而不是重试）。

【落地】
PRD   §6.5 写盘失败行改写 + §7.5 影子键（6 字段 / 写序 / 闭集校验 / 不可丢）+ §7.5 读路径改白名单 + **新增 DoD 60**
原型  save() 改**主键先写、影子键后写** + `quiet` 参数；新增 `commit()` 助手（落盘失败→回滚→不谎报）；
      15 处写操作改走 commit()；load() 改**白名单合并**（恒 11 键）+ threshold 闭集校验；
      内部状态写入（扫描置位、连续录入补充保存）改静默保存
自检  新增 DoD 60 断言（只提示失败 / 内存回滚 / 磁盘影子键未变 / 事件不上报）+ DoD 58 补「导出回读仍 11 键」
变异  M36–M40
"""
import io, os, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
PROTO = os.path.join(ROOT, "prototype", "index.html")
PRD = os.path.join(ROOT, "docs", "PRD.md")
SELF = os.path.join(ROOT, "tools", "selfcheck.js")
MUT = os.path.join(ROOT, "tools", "mutation-check.js")

# ---------------------------------------------------------------- 原型
PROTO_REPS = [
    # ① save()：主键先写、影子键后写 + quiet
    (
        r"""function save(db){
  DB = db;
  // ⚠️ **偏好影子键**（PRD §7.5）：主键整份写坏时，用户的关键选择（**尤其「关闭埋点」**）
  //   不该跟着一起作废。只存 5 个标量，体积可忽略；主键损坏 → 从影子键恢复 → 隐私选择不丢。
  //   没有它：一次存储损坏 = 用户在不知情下重新开始上报（`DB.analytics === false` 的门，undefined ≠ false → 继续上报）。
  try{ localStorage.setItem(LS_KEY + "_prefs", JSON.stringify({
    analytics: db.analytics !== false,
    continuousMode: db.continuousMode !== false,
    notify: db.notify !== false,
    dnd: !!db.dnd,
    threshold: db.threshold,
    everAdded: EVER_ADDED
  })); }catch(e){}
  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); return true; }
  catch(e){
    console.warn("保存失败:", e && e.message);
    toast("保存失败，请重试");   // 写盘失败不能静默：否则界面显示已保存、重启数据消失
    return false;
  }
}""",
        r"""function save(db, quiet){
  DB = db;
  // ⚠️ **主键先写、影子键后写**（PRD §7.5）——
  //   影子键的作用是「主键整份坏掉时把用户的关键选择救回来」，它是**兜底**不是真相源。
  //   若影子键先写：主键写盘失败时影子键已是新值、主键还是旧值 → 两者**不一致** →
  //   重启后读主键 = 用户刚做的选择被**静默丢弃**（对「关闭埋点」就是隐私问题；
  //   对 `everAdded` 则是空态谎报「你删掉了 1 件物品」—— 一个从未成功保存过任何东西的用户）。
  //   主键先写则失败时两者都保持旧值 → 一致 → 用户被正确告知「保存失败，请重试」。
  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); }
  catch(e){
    console.warn("保存失败:", e && e.message);
    if (!quiet) toast("保存失败，请重试");   // 写盘失败不能静默：否则界面显示已保存、重启数据消失
    return false;
  }
  // **偏好影子键**（PRD §7.5）：主键写成功后再写；它失败**不影响**本次保存（主键才是真相源）。
  //   没有它：一次存储损坏 = 用户在不知情下重新开始上报（`DB.analytics === false` 的门，undefined ≠ false → 继续上报）。
  try{ localStorage.setItem(LS_KEY + "_prefs", JSON.stringify({
    analytics: db.analytics !== false,
    continuousMode: db.continuousMode !== false,
    notify: db.notify !== false,
    dnd: !!db.dnd,
    threshold: db.threshold,
    everAdded: EVER_ADDED
  })); }catch(e){}
  return true;
}
/**
 * 用户可见的写操作统一入口：**落盘失败就回滚，且绝不谎报成功**（PRD §6.5 / DoD 60）。
 * ⚠️ 此前 17 处 `save(DB)` 调用里**只有 2 处**检查了返回值（表单保存路径）——
 *   设置页与提醒中心的整类写操作在写盘失败时都会**同时**弹
 *   「保存失败，请重试」和「已删除 / 已清空 / 已关闭使用数据统计」——
 *   两条**互相矛盾**的提示，且界面显示的状态与落盘状态不一致（重启回弹）。
 *   对「关闭埋点」尤其严重：**用户最敏感的那句承诺变成假的**，
 *   而且用户再点一次会把它**打开**（变成撤销而不是重试）。
 *
 * @param apply  改动内存并落盘；返回 false 表示落盘失败（失败提示已由 save() 给出）
 * @param okMsg  成功提示（落盘失败时**不会出现**）；可以是字符串或函数
 * @param snap   可选：内存快照（调用方须在**任何改动之前**取；默认在 apply 前取）
 */
function commit(apply, okMsg, snap){
  const s = (snap !== undefined) ? snap : JSON.stringify(DB);
  if (!apply()){ DB = JSON.parse(s); return false; }   // 回滚 → 界面与落盘保持一致
  if (typeof okMsg === "function") toast(okMsg());
  else if (okMsg) toast(okMsg);
  return true;
}""",
    ),
    # ② load()：白名单合并（恒 11 键）+ threshold 闭集校验
    (
        r"""    const db = Object.assign({}, DEFAULTS, parsed, {
      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),
      items: parsed.items,
      // ⚠️ 这两个是**设备状态**、不在 DEFAULTS 里 → 不显式补齐就会缺键（§7.5 要求根对象恒为 11 键）
      lastCategory: parsed.lastCategory !== undefined ? parsed.lastCategory : null,
      lastShelfByCat: (parsed.lastShelfByCat && typeof parsed.lastShelfByCat === "object") ? parsed.lastShelfByCat : {}
    });""",
        r"""    // ⚠️ **白名单合并**，不是整体搬 parsed ——
    //   导出产物比存储多一个 `exportedAt`（§7.5：导出不进存储、存储也不进导出），
    //   而 DoD 22 要求「导出产物可被本应用原样读回」→ 回读时 parsed 里带着 exportedAt。
    //   若用 `Object.assign({}, DEFAULTS, parsed, …)` 整体搬，根对象就变成 **12 键**，
    //   「恒为 11 键」这条不变量变成**按路径而异**的伪不变量：
    //   任何按主键键集做判断的迁移/校验实现，都会在导出回读这条路上踩空。
    const db = {
      schemaVersion: parsed.schemaVersion !== undefined ? parsed.schemaVersion : DEFAULTS.schemaVersion,
      threshold: parsed.threshold !== undefined ? parsed.threshold : DEFAULTS.threshold,
      notify: parsed.notify !== undefined ? parsed.notify : DEFAULTS.notify,
      dnd: !!parsed.dnd,
      analytics: parsed.analytics !== undefined ? parsed.analytics : DEFAULTS.analytics,
      continuousMode: parsed.continuousMode !== undefined ? parsed.continuousMode : DEFAULTS.continuousMode,
      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),
      items: parsed.items,
      // ⚠️ 这三个是**设备状态**、不在 DEFAULTS 里 → 不显式补齐就会缺键（§7.5 要求根对象恒为 11 键）
      deviceId: parsed.deviceId || newDeviceId(),
      lastCategory: parsed.lastCategory !== undefined ? parsed.lastCategory : null,
      lastShelfByCat: (parsed.lastShelfByCat && typeof parsed.lastShelfByCat === "object") ? parsed.lastShelfByCat : {}
    };""",
    ),
    (
        r"""    threshold: prefs.threshold !== undefined ? prefs.threshold : DEFAULTS.threshold,""",
        r"""    // ⚠️ `threshold` 是影子键里**唯一的闭集字段**（3/7/15/30）——
    //   不校验的话，脏值（"abc" / -5 / 60）会被写回主键并**固化**：
    //   "abc" → 统计卡合计 1 ≠ 台账 3 件（物品凭空消失）；60 → 设置页四个按钮**全部未选中**。
    threshold: [3,7,15,30].indexOf(prefs.threshold) >= 0 ? prefs.threshold : DEFAULTS.threshold,""",
    ),
    # ③ 载入示例数据
    (
        r"""  const added = buildSeed().map(it => Object.assign({}, it, { demo:true }));
  DB.items = added.concat(DB.items);
  applySeedDemo();
  save(DB);
  render();
  toast("已追加 " + added.length + " 件示例数据");""",
        r"""  const added = buildSeed().map(it => Object.assign({}, it, { demo:true }));
  commit(() => { DB.items = added.concat(DB.items); applySeedDemo(); return save(DB); },
         "已追加 " + added.length + " 件示例数据");
  render();""",
    ),
    # ④ 删除物品
    (
        r"""    DB.items = DB.items.filter(x=>x.id!==id);
    save(DB); closeModal(); UI.page = "home"; UI.catFilter="all"; UI.statusFilter="all";
    render();
    track("item_delete", { item_id: id, status: del.status, age_days: del.createdAt ? Math.round((Date.now()-del.createdAt)/86400000) : 0 });
    toast("已删除 1 件物品"); return;""",
        r"""    const kept = DB.items.filter(x=>x.id!==id);
    // ⚠️ 落盘失败**不上报** item_delete（后台「删除数」不能虚高）、**不弹成功提示**（DoD 60）
    const ok = commit(() => { DB.items = kept; return save(DB); }, "已删除 1 件物品");
    closeModal(); UI.page = "home"; UI.catFilter="all"; UI.statusFilter="all";
    render();
    if (!ok) return;
    track("item_delete", { item_id: id, status: del.status, age_days: del.createdAt ? Math.round((Date.now()-del.createdAt)/86400000) : 0 });
    return;""",
    ),
    # ⑤ 新建分类
    (
        r"""    const id = "c_" + Math.random().toString(36).slice(2,8);
    DB.categories.push({ id, name:v, def:false, order: DB.categories.length+1 });
    save(DB);
    track("category_create", { name_len: v.length });   // 只报长度不报名字（§12 上报白名单）
    if (UI.page === "add"){ UI.form.cat = id; UI.form.errors = {}; }
    closeModal(); render(); toast("已创建分类：" + v); return;""",
        r"""    const id = "c_" + Math.random().toString(36).slice(2,8);
    const ok = commit(() => { DB.categories.push({ id, name:v, def:false, order: DB.categories.length+1 }); return save(DB); },
                      "已创建分类：" + v);
    if (!ok){ closeModal(); render(); return; }
    track("category_create", { name_len: v.length });   // 只报长度不报名字（§12 上报白名单）
    if (UI.page === "add"){ UI.form.cat = id; UI.form.errors = {}; }
    closeModal(); render(); return;""",
    ),
    # ⑥ 重命名分类
    (
        r"""    const c = DB.categories.find(x=>x.id===id); if(c) c.name = v;
    save(DB); closeModal(); render(); toast("已重命名"); return;""",
        r"""    commit(() => { const c = DB.categories.find(x=>x.id===id); if(c) c.name = v; return save(DB); }, "已重命名");
    closeModal(); render(); return;""",
    ),
    # ⑦ 删除分类
    (
        r"""    DB.categories = DB.categories.filter(c=>c.id!==id);
    save(DB); render(); toast("已删除分类"); return;""",
        r"""    commit(() => { DB.categories = DB.categories.filter(c=>c.id!==id); return save(DB); }, "已删除分类");
    render(); return;""",
    ),
    # ⑧ 移除示例数据
    (
        r"""  if (act === "confirm-remove-demo"){
    const before = DB.items.length;
    DB.items = DB.items.filter(x => x.demo !== true);
    save(DB); closeModal(); render();
    toast("已移除 " + (before - DB.items.length) + " 件示例数据");
    return;
  }""",
        r"""  if (act === "confirm-remove-demo"){
    const before = DB.items.length;
    const kept = DB.items.filter(x => x.demo !== true);
    commit(() => { DB.items = kept; return save(DB); },
           "已移除 " + (before - kept.length) + " 件示例数据");
    closeModal(); render();
    return;
  }""",
    ),
    # ⑨ toggle-notify / toggle-dnd
    (
        r"""  if (act === "toggle-notify"){ DB.notify = !DB.notify; save(DB); render(); track("notify_toggle", { enabled: String(!!DB.notify) }); toast(DB.notify?"已开启到期提醒":"已关闭到期提醒"); return; }
  if (act === "toggle-dnd"){ DB.dnd = !DB.dnd; save(DB); render(); toast(DB.dnd?"已开启免打扰（22:00–08:00 静默）":"已关闭免打扰"); return; }""",
        r"""  if (act === "toggle-notify"){ const next = !DB.notify; const ok = commit(() => { DB.notify = next; return save(DB); }, next?"已开启到期提醒":"已关闭到期提醒"); render(); if (ok) track("notify_toggle", { enabled: String(!!DB.notify) }); return; }
  if (act === "toggle-dnd"){ const next = !DB.dnd; commit(() => { DB.dnd = next; return save(DB); }, next?"已开启免打扰（22:00–08:00 静默）":"已关闭免打扰"); render(); return; }""",
    ),
    # ⑩ toggle-analytics
    (
        r"""    DB.analytics = true;
    track("analytics_toggle", { enabled: String(next) });
    DB.analytics = next; save(DB); render();
    toast(next?"已开启使用数据统计":"已关闭使用数据统计"); return;""",
        r"""    // ⚠️ 快照必须在**临时放开开关之前**取 —— 否则回滚会恢复成「开」而不是用户原来的选择
    const snap = JSON.stringify(DB);
    DB.analytics = true;
    track("analytics_toggle", { enabled: String(next) });
    DB.analytics = next;
    const ok = commit(() => save(DB), next?"已开启使用数据统计":"已关闭使用数据统计", snap);
    render();
    return;""",
    ),
    # ⑪ threshold
    (
        r"""    DB.threshold = Number(t.dataset.v); save(DB); render();
    track("threshold_change", { from: from, to: DB.threshold });
    toast("阈值已改为 " + DB.threshold + " 天，状态已重算"); return;""",
        r"""    const to = Number(t.dataset.v);
    const ok = commit(() => { DB.threshold = to; return save(DB); },
                      "阈值已改为 " + to + " 天，状态已重算");
    render();
    if (ok) track("threshold_change", { from: from, to: DB.threshold });
    return;""",
    ),
    # ⑫ confirm-clear（不可逆）
    (
        r"""  if (act === "confirm-clear"){
    const n = DB.items.length;
    DB.items = []; DB.categories = DB.categories.filter(c=>c.def);
    save(DB); closeModal(); UI.page="home"; UI.catFilter="all"; UI.statusFilter="all"; render();
    track("data_clear", { count: n });
    toast("已清空全部数据"); return;
  }""",
        r"""  if (act === "confirm-clear"){
    const n = DB.items.length;
    // ⚠️ **不可逆**操作：落盘失败时**绝不能**说「已清空全部数据」（用户会以为清完了）
    const ok = commit(() => { DB.items = []; DB.categories = DB.categories.filter(c=>c.def); return save(DB); },
                      "已清空全部数据");
    closeModal(); UI.page="home"; UI.catFilter="all"; UI.statusFilter="all"; render();
    if (ok) track("data_clear", { count: n });
    return;
  }""",
    ),
    # ⑬ ack-item
    (
        r"""    it.ackAt = Date.now();
    it.handledAt = undefined;
    save(DB); render();
    track("ack_item", { item_id: it.id, bucket: ch });
    toast("已停止提醒这件物品，可在「已停止提醒」里恢复"); return;""",
        r"""    const ok = commit(() => { it.ackAt = Date.now(); it.handledAt = undefined; return save(DB); },
                      "已停止提醒这件物品，可在「已停止提醒」里恢复");
    render();
    if (ok) track("ack_item", { item_id: it.id, bucket: ch });
    return;""",
    ),
    # ⑭ restore-item
    (
        r"""    it.ackAt = undefined; it.handledAt = undefined;
    save(DB); render(); toast("已恢复提醒"); return;""",
        r"""    commit(() => { it.ackAt = undefined; it.handledAt = undefined; return save(DB); }, "已恢复提醒");
    render(); return;""",
    ),
    # ⑮ read-all（批量）
    (
        r"""  if (act === "read-all"){
    let n = 0;
    for (const it of DB.items){
      const d = decorate(it);
      if (d.status === "normal" || d.status === "invalid" || it.handledAt) continue;
      if (it.ackAt) continue;
      const ch = alertBucket(d.days, DB.threshold);
      if (!ch) continue;
      it.ackAt = Date.now(); n++;
    }
    save(DB); render();
    track("ack_all", { count: n });
    toast(n ? ("已停止提醒 " + n + " 件物品") : "没有需要停止提醒的物品");
    return;
  }""",
        r"""  if (act === "read-all"){
    let n = 0;
    // ⚠️ 改动必须**在 apply 内部**做 —— 否则 commit 取到的快照已经带着 ackAt，回滚不回它
    const ok = commit(() => {
      n = 0;
      for (const it of DB.items){
        const d = decorate(it);
        if (d.status === "normal" || d.status === "invalid" || it.handledAt) continue;
        if (it.ackAt) continue;
        const ch = alertBucket(d.days, DB.threshold);
        if (!ch) continue;
        it.ackAt = Date.now(); n++;
      }
      return save(DB);
    }, () => n ? ("已停止提醒 " + n + " 件物品") : "没有需要停止提醒的物品");
    render();
    if (ok) track("ack_all", { count: n });
    return;
  }""",
    ),
    # ⑯ toggle-continuous
    (
        r"""  if (act === "toggle-continuous"){
    DB.continuousMode = !(DB.continuousMode !== false); save(DB); render();
    toast(DB.continuousMode !== false ? "已开启连续录入模式" : "已关闭连续录入模式"); return;
  }""",
        r"""  if (act === "toggle-continuous"){
    const next = !(DB.continuousMode !== false);
    commit(() => { DB.continuousMode = next; return save(DB); },
           next ? "已开启连续录入模式" : "已关闭连续录入模式");
    render(); return;
  }""",
    ),
    # ⑰ 内部状态写入改静默保存（扫描置位 / 连续录入补充保存）
    (
        r"""  if (changed) save(DB);
  return fresh;""",
        r"""  // ⚠️ 内部状态写入：**静默**保存 ——
  //   失败时宁可下次多提醒一次（宁可多提醒不可漏提醒），也不要��用户仅因为打开应用
  //   就弹一条「保存失败，请重试」（那是在说一件用户没做的事）。
  if (changed) save(DB, true);
  return fresh;""",
    ),
    (
        r"""  if (changed) save(DB);
  return finals;""",
        r"""  if (changed) save(DB, true);   // 内部状态写入：静默失败（同上）
  return finals;""",
    ),
    (
        r"""      DB.lastShelfByCat[payload.cat] = { v: sv, u: payload.shelfUnit, name: payload.name, at: Date.now() };   // 按分类记住 + 来源名 + 时间（DoD 49）
    }
    save(DB);""",
        r"""      DB.lastShelfByCat[payload.cat] = { v: sv, u: payload.shelfUnit, name: payload.name, at: Date.now() };   // 按分类记住 + 来源名 + 时间（DoD 49）
    }
    save(DB, true);   // 物品已落盘成功；这次只是补存「按分类记忆」，失败不影响已保存的物品 → 静默""",
    ),
]

# ---------------------------------------------------------------- PRD
PRD_REPS = [
    # P1 §6.5 写盘失败行
    (
        r"""| 本地存储写盘失败（配额满等） | toast「保存失败，请重试」，**界面不得显示已保存**；数据保留在内存中，用户可重试 |""",
        r"""| 本地存储写盘失败（配额满等） | **① 只提示「保存失败，请重试」，不得出现任何成功提示**（「已删除 1 件物品」「已清空全部数据」「已关闭使用数据统计」「阈值已改为 N 天」…一律不得出现）；**② 内存状态回滚到操作前** —— 界面显示的开关/列表与落盘内容保持一致，用户**再点一次是「重试」而不是「撤销」**；**③ 不可逆操作（清空全部数据 / 删除物品）尤其不得显示「已清空」「已删除」**；**④ 落盘失败时磁盘上的偏好影子键不得被改动**（否则 `everAdded` 虚高 → 重启后空态谎报「你删掉了 N 件物品」）。**适用面是全部用户可见的写操作**（表单保存 / 开关切换 / 删除 / 清空 / 分类增删改 / 载入·移除示例数据 / 先别提醒 / 恢复提醒 / 全部停止提醒 / 阈值 / 连续录入模式），**不是只有表单保存** |""",
    ),
    # P2 §7.5 影子键：字段表 / 写序 / 闭集校验 / 不可丢
    (
        r"""  - **偏好影子键**（`shelf-life-manager-v1_prefs`）：另存 5 个标量
    `{analytics, continuousMode, notify, dnd, threshold}`，**每次 save 都同步写**。
    用途只有一个：**主键整份损坏时，从影子键恢复用户的关键选择** ——
    否则「关闭埋点」会随主键一起消失，用户在不知情下重新开始上报（隐私问题，不是体验问题）。
    影子键**不进导出**（导出侧靠 `analytics` 字段，DoD 43）、**不是数据模型的一部分**、可随时丢弃。""",
        r"""  - **偏好影子键**（`shelf-life-manager-v1_prefs`）：另存 **6** 个标量
    `{analytics, continuousMode, notify, dnd, threshold, everAdded}`，**每次 save 都同步写**。
    用途有两个：① **主键整份损坏时，从影子键恢复用户的关键选择** ——
    否则「关闭埋点」会随主键一起消失，用户在不知情下重新开始上报（隐私问题，不是体验问题）；
    ② 承载 `everAdded`（曾成功录入件数）—— 它决定空态的第一句话（DoD 55 第 ② 种）。
    ⚠️ **因此它不可丢**：丢了 `everAdded`，空态会永远退化成第 ③ 种「还没有物品」，
    用户明明删光过东西却被当成从没用过。
    影子键**不进导出**（导出侧靠 `analytics` 字段，DoD 43）、**不是数据模型的一部分**。
    - **写入顺序必须是「主键先写、影子键后写」**：影子键是**兜底**不是真相源。
      若影子键先写，主键写盘失败时影子键已是新值、主键还是旧值 → 两者**不一致** →
      重启后读主键 = 用户刚做的选择被**静默丢弃**（对 `everAdded` 就是空态谎报）。
    - **`threshold` 恢复时必须按闭集校验**（可选 3 / 7 / 15 / 30）：它是影子键里唯一的闭集字段，
      脏值（`"abc"` / `-5` / `60`）若原样写回主键并被固化 →
      `"abc"` 会让统计卡合计与台账件数**对不上**（物品凭空消失），`60` 会让设置页四个按钮**全部未选中**；
      越界一律回落到默认 `7`。""",
    ),
    # P3 §7.5 读路径：白名单合并
    (
        r"""  > **实现口径**：读取路径用 `Object.assign({}, DEFAULTS, parsed, {...})` 补齐；重置路径必须**显式列出全部 11 键**（DoD 58）。""",
        r"""  > **实现口径**：读取路径必须用**白名单合并**（只取这 11 个键），**不得整体搬 `parsed`** ——
  > 导出产物比存储多一个 `exportedAt`（§7.5 导出侧字段），而 DoD 22 要求「导出产物可被本应用原样读回」，
  > 整体搬会让回读后的根对象变成 **12 键**，「恒为 11 键」就退化成**按路径而异的伪不变量**；
  > 重置路径同样必须**显式列出全部 11 键**（DoD 58）。""",
    ),
    # P4 新增 DoD 60
    (
        r"""58. **损坏重置不得静默复位用户的隐私选择**""",
        r"""60. **写盘失败不得谎报成功，且界面必须回滚**（§6.5）：**全部**用户可见的写操作
    （表单保存 / 开关切换 / 删除物品 / 清空全部数据 / 分类增删改 / 载入·移除示例数据 /
    先别提醒 / 恢复提醒 / 全部停止提醒 / 提醒阈值 / 连续录入模式）在**落盘失败**时必须同时满足：
    ① 本次动作的**全部 toast 拼接后逐字等于**「保存失败，请重试」——
       **不得出现任何成功提示**（「已删除 1 件物品」「已清空全部数据」「已关闭使用数据统计」…）；
    ② **内存状态回滚到操作前**，界面显示与落盘内容一致，
       用户**再点一次是「重试」而不是「撤销」**；
    ③ 落盘失败时**磁盘上的偏好影子键不得被改动**（`everAdded` 不得虚高 → 重启后空态不得谎报「你删掉了 N 件物品」）；
    ④ 落盘失败时**不得上报**该动作的埋点事件（后台的「删除数 / 清空数」不能虚高）。
    > ⚠️ **本条此前只覆盖了表单保存路径**（DoD 19）——
    > 实测原型里 17 处 `save(DB)` 只有 2 处检查了返回值，设置页与提醒中心的整类写操作都在覆盖之外。
    > 尤其「关闭埋点」：写盘失败时界面说「已关闭使用数据统计」而实际没存 →
    > **用户最敏感的那句承诺变成假的**，且用户再点一次会把它**打开**（变成撤销而不是重试）。
    > ⚠️ **写盘顺序必须「主键先写、影子键后写」**：影子键先写时，主键写盘失败会让影子键留下新值、
    > 主键留下旧值 → 重启后用户刚做的选择被**静默丢弃**。
58. **损坏重置不得静默复位用户的隐私选择**""",
    ),
]

# ---------------------------------------------------------------- 自检
SELF_REPS = [
    # ① DoD 58 补「导出回读仍 11 键」
    (
        r"""  assert(db.continuousMode === false, "损坏重置后不得把连续录入模式静默关掉");
  // 恢复现场""",
        r"""  assert(db.continuousMode === false, "损坏重置后不得把连续录入模式静默关掉");
  // ⚠️ **导出回读路径也必须是 11 键** —— 导出产物比存储多一个 `exportedAt`，
  //   若读取路径整体搬 parsed，回读后根对象就变成 12 键 → 「恒为 11 键」变成按路径而异的伪不变量。
  {
    const rawExport = g.exportPayload();
    const prevMain = sandbox.localStorage.getItem(LS);
    sandbox.localStorage.setItem(LS, rawExport);
    const db2 = g.load();
    assert(Object.keys(db2).length === 11,
           "导出产物读回后根对象应恰好 11 键，实际 " + Object.keys(db2).length + "：" + Object.keys(db2).sort().join(","));
    assert(db2.exportedAt === undefined, "导出用的 exportedAt 不得进存储根对象");
    if (prevMain !== null) sandbox.localStorage.setItem(LS, prevMain); else sandbox.localStorage.removeItem(LS);
  }
  // 恢复现场""",
    ),
    # ② 新增 DoD 60 断言
    (
        r"""check("验收工具选型与 npm 三步前置【DoD 56】", () => {""",
        r"""check("写盘失败不得谎报成功：只提示失败 + 内存回滚 + 磁盘影子键未变 + 事件不上报【DoD 60】", () => {
  const LS = "shelf-life-manager-v1";
  const orig = sandbox.localStorage.setItem;
  const failMain = () => { sandbox.localStorage.setItem = (k,v) => { if (k === LS) throw new Error("QuotaExceededError"); return orig.call(sandbox.localStorage, k, v); }; };
  // ① 「关闭埋点」：不得说「已关闭使用数据统计」；内存必须回滚；磁盘影子键不得被改动
  g.DB.analytics = true;
  g.save(g.DB);
  const shadowBefore = sandbox.localStorage.getItem(LS + "_prefs");
  failMain(); clearToasts();
  g.handleAction("toggle-analytics", { dataset:{} }, {});
  sandbox.localStorage.setItem = orig;
  assert(toastSeq().join("|") === "保存失败，请重试",
         "写盘失败时全部 toast 必须逐字等于「保存失败，请重试」，实际：" + toastSeq().join("|"));
  assert(g.DB.analytics === true,
         "写盘失败后内存必须回滚（用户再点一次是「重试」而不是「撤销」），实际 analytics=" + g.DB.analytics);
  assert(sandbox.localStorage.getItem(LS + "_prefs") === shadowBefore,
         "写盘失败时磁盘影子键不得被改动（否则 everAdded 虚高 → 重启后空态谎报「你删掉了 N 件物品」）");
  // ② 「清空全部数据」：不可逆操作，落盘失败时不得清空内存、不得说「已清空」
  g.DB.items = [{ id:"dc1", name:"会被清空的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  failMain(); clearToasts();
  g.handleAction("confirm-clear", { dataset:{} }, {});
  sandbox.localStorage.setItem = orig;
  assert(toastSeq().join("|") === "保存失败，请重试",
         "清空失败时不得出现「已清空全部数据」，实际：" + toastSeq().join("|"));
  assert(g.DB.items.length === 1,
         "写盘失败后不得清空内存（用户以为清完了其实没清），实际剩 " + g.DB.items.length + " 件");
  // ③ 「删除物品」：落盘失败时物品不得消失，且不得上报 item_delete
  const target = g.DB.items[0].id;
  const nDel = g.EVENT_LOG.filter(e => e.name === "item_delete").length;
  failMain(); clearToasts();
  g.handleAction("confirm-del", { dataset:{ id: target } }, {});
  sandbox.localStorage.setItem = orig;
  assert(toastSeq().join("|") === "保存失败，请重试",
         "删除失败时不得出现「已删除 1 件物品」，实际：" + toastSeq().join("|"));
  assert(g.DB.items.some(x => x.id === target), "写盘失败后物品不得从内存消失");
  assert(g.EVENT_LOG.filter(e => e.name === "item_delete").length === nDel,
         "写盘失败时不得上报 item_delete（后台删除数不能虚高）");
  // ④ 其余开关类操作逐个走一遍
  for (const act of ["toggle-notify", "toggle-dnd", "toggle-continuous"]){
    failMain(); clearToasts();
    g.handleAction(act, { dataset:{} }, {});
    sandbox.localStorage.setItem = orig;
    assert(toastSeq().join("|") === "保存失败，请重试",
           act + "：写盘失败时不得出现任何成功提示，实际：" + toastSeq().join("|"));
  }
});

check("影子键恢复的 threshold 必须按闭集校验（3/7/15/30）", () => {
  const LS = "shelf-life-manager-v1";
  const orig = sandbox.localStorage.getItem;
  const origSet = sandbox.localStorage.setItem;
  for (const bad of ["abc", -5, 60, 0]){
    sandbox.localStorage.getItem = (k) => {
      if (k === LS + "_prefs") return JSON.stringify({ analytics:true, threshold: bad });
      if (k === LS) return "{ broken json";
      return orig.call(sandbox.localStorage, k);
    };
    const db = g.load();
    assert(db.threshold === 7, "脏 threshold=" + JSON.stringify(bad) + " 必须回落到默认 7，实际 " + JSON.stringify(db.threshold));
  }
  sandbox.localStorage.getItem = orig;
  sandbox.localStorage.setItem = origSet;
  resetEmptyLedger();
});

check("验收工具选型与 npm 三步前置【DoD 56】", () => {""",
    ),
]

# ---------------------------------------------------------------- 变异器
MUT_REPS = [
    (
        r"""  {
    id: "M27",""",
        r"""  {
    id: "M36",
    desc: "影子键改回「先写」→ 主键写盘失败时影子键留下新值（everAdded 虚高 / 隐私选择被静默丢弃，DoD 60）",
    file: "prototype/index.html",
    from: "  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); }\n  catch(e){\n    console.warn(\"保存失败:\", e && e.message);",
    to:   "  try{ localStorage.setItem(LS_KEY + \"_prefs\", JSON.stringify({ analytics: db.analytics !== false, continuousMode: db.continuousMode !== false, notify: db.notify !== false, dnd: !!db.dnd, threshold: db.threshold, everAdded: EVER_ADDED })); }catch(e){}\n  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); }\n  catch(e){\n    console.warn(\"保存失败:\", e && e.message);"
  },
  {
    id: "M37",
    desc: "写盘失败时仍然弹成功提示（谎报「已关闭使用数据统计」，DoD 60）",
    file: "prototype/index.html",
    from: "  if (!apply()){ DB = JSON.parse(s); return false; }   // 回滚 → 界面与落盘保持一致",
    to:   "  if (!apply()){ DB = JSON.parse(s); if (okMsg) toast(typeof okMsg === \"function\" ? okMsg() : okMsg); return false; }"
  },
  {
    id: "M38",
    desc: "写盘失败时**不**回滚内存（用户再点一次变成撤销而不是重试，DoD 60）",
    file: "prototype/index.html",
    from: "  if (!apply()){ DB = JSON.parse(s); return false; }   // 回滚 → 界面与落盘保持一致",
    to:   "  if (!apply()){ return false; }"
  },
  {
    id: "M39",
    desc: "load() 改回整体搬 parsed（导出回读后根对象变 12 键，「恒为 11 键」成伪不变量，DoD 58）",
    file: "prototype/index.html",
    from: "    const db = {\n      schemaVersion: parsed.schemaVersion !== undefined ? parsed.schemaVersion : DEFAULTS.schemaVersion,",
    to:   "    const db = Object.assign({}, DEFAULTS, parsed, {\n      schemaVersion: parsed.schemaVersion !== undefined ? parsed.schemaVersion : DEFAULTS.schemaVersion,"
  },
  {
    id: "M40",
    desc: "影子键恢复 threshold 不做闭集校验（脏值固化进主键 → 统计卡与台账对不上，DoD 60）",
    file: "prototype/index.html",
    from: "    threshold: [3,7,15,30].indexOf(prefs.threshold) >= 0 ? prefs.threshold : DEFAULTS.threshold,",
    to:   "    threshold: prefs.threshold !== undefined ? prefs.threshold : DEFAULTS.threshold,"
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
        old_in_new = old in new
        if cn == 1 and (co == 0 or old_in_new):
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
    apply(PROTO, PROTO_REPS, "PROTO")
    apply(PRD, PRD_REPS, "PRD")
    apply(SELF, SELF_REPS, "SELF")
    apply(MUT, MUT_REPS, "MUT")
