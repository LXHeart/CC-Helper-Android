# -*- coding: utf-8 -*-
"""Chief 第一批修复补丁：把两轮评审的裁决落到原型。
每条替换都必须精确命中 1 次，否则报错退出，避免静默改错。
"""
import io, sys

P = "prototype/index.html"
src = io.open(P, encoding="utf-8").read()

REPL = []

# ---- R1 统计卡：color 提到父级，.stat.on 的 currentColor 才拿到身份色 ----
REPL.append((""".stat.expired{background:var(--danger-bg)}
.stat.expiring{background:var(--warn-bg)}
.stat.normal{background:var(--ok-bg)}
.stat.on{border-color:currentColor}
.stat .n{font-size:32px;font-weight:700;line-height:1.1}
.stat .t{font-size:12.5px;margin-top:5px;font-weight:500}
.stat.expired .n,.stat.expired .t{color:var(--danger)}
.stat.expiring .n,.stat.expiring .t{color:var(--warn)}
.stat.normal .n,.stat.normal .t{color:var(--ok)}""".replace("", ""),
""".stat.expired{background:var(--danger-bg);color:var(--danger)}
.stat.expiring{background:var(--warn-bg);color:var(--warn)}
.stat.normal{background:var(--ok-bg);color:var(--ok)}
.stat.on{border-color:currentColor}
.stat .n{font-size:32px;font-weight:700;line-height:1.1}
.stat .t{font-size:12.5px;margin-top:5px;font-weight:500}"""))

# ---- R2 提醒档位：区间判据 + 阈值档带值 + 分隔符集合判读 ----
REPL.append(("""/**
 * 提醒档位位图：同一物品同一档位只触发一次（PRD §7.4 / §10.1）
 *   T = 阈值档    3 / 1 / 0 = 倒计时里程碑    E = 已过期
 * 返回空字符串表示「本档未到，无需提醒」。
 */
const alertBucket = (days, threshold) => {
  if (days < 0) return "E";
  if (days === 0) return "0";
  if (days === 1) return "1";
  if (days === 3) return "3";
  if (days === threshold) return "T";
  return "";
};
/** 位图里是否已经有某个位 */
const hasBit = (bits, ch) => typeof bits === "string" && bits.indexOf(ch) >= 0;""",
"""/**
 * 提醒档位（PRD §5.6 / §7.4）：同一物品同一档位只提醒一次
 *   T{阈值} = 阈值档（阈值可调，故必须带值：T7 / T15 / T30）
 *   3 / 1 / 0 = 倒计时里程碑      E = 已过期
 * 判据用「区间」而非「点集」：剩余天数 ≤ 档位值即视为到达该档位，
 * 跨档打开（5 天 → 1 天）不再漏掉中间档位。
 * 返回顺序为「最紧迫在前」。
 */
function reachedBuckets(days, threshold){
  const list = [];
  if (days < 0){ list.push("E"); return list; }
  if (days <= 0) list.push("0");
  if (days <= 1) list.push("1");
  if (days <= 3) list.push("3");
  if (days <= threshold) list.push("T" + threshold);
  return list;
}
/** 当前档位 = 最紧迫的已到达档位；空串 = 未到任何提醒档位 */
const alertBucket = (days, threshold) => reachedBuckets(days, threshold)[0] || "";
/**
 * 位集合判读：**必须用分隔符集合匹配，不能用 indexOf 子串匹配**。
 * 子串匹配会让 "T15" 命中 "1"、"T30" 命中 "3" 与 "0"，
 * 导致 1/3/0 里程碑提醒被静默吞掉——一次修改废掉三个功能，
 * 且症状是「提醒不出现」而非报错，验收阶段极难归因。
 */
const hasBit = (bits, ch) => {
  if (bits == null || bits === "") return false;
  return String(bits).split("|").includes(ch);
};
/** 往位集合追加一个位（幂等） */
const addBit = (bits, ch) => hasBit(bits, ch) ? (bits || "") : (bits ? bits + "|" + ch : ch);"""))

# ---- R3 未读提醒：全局口径（不跟随分类筛选）+ 提醒开关 ----
REPL.append(("""/**
 * 未读提醒 = 需要用户处理、且尚未点「已知晓」的临期/过期物品。
 * 角标与提醒中心都以此为准（PRD §5.6）。
 * **跟随分类筛选**：统计卡按筛选统计，角标必须同口径，否则会出现
 * 「筛药品 → 统计卡 0/0/22，但铃铛还亮着 3」的困惑。
 */
function unreadAlerts(){
  return DB.items.map(decorate).filter(it => {
    if (UI.catFilter !== "all" && it.cat !== UI.catFilter) return false;
    if (it.status === "normal") return false;
    const ch = alertBucket(it.days, DB.threshold);
    if (!ch) return false;                 // 还在临期区间，但未到提醒档位
    return !hasBit(it.ack, ch);            // 该档位尚未被用户确认
  });
}""",
"""/**
 * 未读提醒 = 需要用户处理、且尚未点「已知晓」的临期/过期物品。
 * 角标与提醒中心都以此为准（PRD §5.6），两者同源、同口径。
 * **全局口径**：不跟随分类筛选——角标是「提醒中心」的入口，语义是
 * 「不管你看哪个分类，还有 N 件要处理」；统计卡才是当前视图的状态概览。
 * 提醒总开关关闭时不产生任何提醒（PRD §5.5）。
 */
function unreadAlerts(){
  if (!DB.notify) return [];
  return DB.items.map(decorate).filter(it => {
    if (it.status === "normal") return false;
    const ch = alertBucket(it.days, DB.threshold);
    if (!ch) return false;                 // 还在临期区间，但未到提醒档位
    return !hasBit(it.ack, ch);            // 该档位尚未被用户确认
  });
}"""))

# ---- R4 扫描：一次一条提醒 + 所有已到达档位一并置位 ----
REPL.append(("""function scanAlerts(){
  const fresh = [];
  let changed = false;
  for (const it of DB.items){
    const d = decorate(it);
    if (d.status === "normal") continue;
    const ch = alertBucket(d.days, DB.threshold);
    if (!ch || hasBit(it.alerted, ch)) continue;
    it.alerted = (it.alerted || "") + ch;
    changed = true;
    fresh.push(d);
  }
  if (changed) save(DB);
  return fresh;
}""",
"""function scanAlerts(){
  const fresh = [];
  let changed = false;
  if (!DB.notify) return fresh;            // 提醒关闭时不再生成任何提醒记录
  for (const it of DB.items){
    const d = decorate(it);
    const reached = reachedBuckets(d.days, DB.threshold);
    if (!reached.length) continue;
    let fire = null;
    for (const ch of reached){             // 顺序：最紧迫在前
      if (hasBit(it.alerted, ch)) continue;
      it.alerted = addBit(it.alerted, ch);
      changed = true;
      if (!fire) fire = ch;                 // 一次扫描只发一条提醒（取最紧迫档位）
    }
    if (fire) fresh.push(d);                // 其余越过的档位静默置位，不补发
  }
  if (changed) save(DB);
  return fresh;
}"""))

# ---- R5 提醒中心：与角标同源同口径 ----
REPL.append(("""  const list = DB.items.map(decorate).filter(i=>i.status!=="normal")
    .filter(i=> UI.catFilter === "all" || i.cat === UI.catFilter)
    .sort((a,b)=>a.days-b.days);""",
"""  // 与铃铛角标同源同口径（PRD §5.6）：只列「已到提醒档位且未被用户确认」的物品，
  // **不跟随分类筛选**——提醒中心是全局待办清单。
  const list = DB.items.map(decorate)
    .filter(i => { const ch = alertBucket(i.days, DB.threshold); return !!ch && !hasBit(i.ack, ch); })
    .sort((a,b)=>a.days-b.days);"""))

REPL.append(("""  const curName = UI.catFilter === "all" ? "全部" : (DB.categories.find(c=>c.id===UI.catFilter)||{name:"全部"}).name;
  VP.innerHTML = `
    ${appbar("提醒中心")}
    ${list.length ? block("即将到期", exp) + block("已过期", expired)
      : (UI.catFilter === "all"
          ? `<div class="emptytxt"><div class="big">${ICON.checkBig}</div><p class="t1">暂无需要处理的物品</p><p class="t2">所有物品都在保质期内，安心</p></div>`
          : `<div class="emptytxt"><div class="big">${ICON.filter}</div><p class="t1">该分类下暂无待处理物品</p><p class="t2">当前筛选：${escapeHTML(curName)}</p></div>`)}""",
"""  VP.innerHTML = `
    ${appbar("提醒中心")}
    ${list.length ? block("即将到期", exp) + block("已过期", expired)
      : `<div class="emptytxt"><div class="big">${ICON.checkBig}</div><p class="t1">暂无需要处理的物品</p><p class="t2">${DB.notify ? "所有物品都在保质期内，安心" : "已关闭到期提醒"}</p></div>`}"""))

# ---- R6 添加页不渲染 TabBar：避免误触中央 FAB 静默清空表单 ----
REPL.append(("""    <button class="btn-primary" data-act="save">${editing?"保存修改":"保存物品"}</button>`;
  TAB.innerHTML = tabbar("add");
}""",
"""    <button class="btn-primary" data-act="save">${editing?"保存修改":"保存物品"}</button>`;
  // 添加/编辑页不渲染 TabBar：中央 FAB 与已填表单同屏时会静默清空表单，
  // 且 PRD §8.3 的添加页布局图本就没有 TabBar。
  TAB.innerHTML = "";
}"""))

# ---- R7 到期日越界防御：杜绝 NaN-NaN-NaN 被持久化 ----
REPL.append(("""function calcExpiry(prodISO, value, unit){
  const d = fromISO(prodISO);
  if (!value || value <= 0) return null;
  if (unit === "y") return addYears(d, value);
  if (unit === "m") return addMonths(d, value);
  return addDays(d, value);
}""",
"""function calcExpiry(prodISO, value, unit){
  const d = fromISO(prodISO);
  if (!value || value <= 0) return null;
  let r = null;
  if (unit === "y") r = addYears(d, value);
  else if (unit === "m") r = addMonths(d, value);
  else r = addDays(d, value);
  // 防御：超大值会越界成 Invalid Date，进而 toISO 出 "NaN-NaN-NaN" 并被持久化
  if (!r || isNaN(r.getTime())) return null;
  return r;
}"""))

# ---- R8 保质期输入：整数 + 上限 ----
REPL.append(("""<input type="number" id="shelfInput" placeholder="请输入" value="${f.shelfVal}" style="width:78px">""",
"""<input type="number" id="shelfInput" placeholder="请输入" value="${f.shelfVal}" min="1" max="9999" step="1" style="width:78px">"""))

# ---- R9 保存校验：保质期必须是 1–9999 的整数 ----
REPL.append(("""  const sv = Number(f.shelfVal);
  if (!f.shelfVal || !Number.isFinite(sv) || sv <= 0) errs.shelf = "请填写保质期";""",
"""  const sv = Number(f.shelfVal);
  if (!f.shelfVal || !Number.isFinite(sv) || sv <= 0) errs.shelf = "请填写保质期";
  else if (!Number.isInteger(sv)) errs.shelf = "保质期需为整数";
  else if (sv > 9999) errs.shelf = "保质期不能超过 9999";"""))

# ---- R10 写盘失败必须让用户看见 ----
REPL.append(("""function save(db){
  DB = db;
  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); }catch(e){ console.warn("保存失败", e); }
}""",
"""function save(db){
  DB = db;
  try{ localStorage.setItem(LS_KEY, JSON.stringify(db)); return true; }
  catch(e){
    console.warn("保存失败", e);
    toast("保存失败，请重试");   // 写盘失败不能静默：否则界面显示已保存、重启数据消失
    return false;
  }
}"""))

# ---- R11 载入示例数据：追加而非替换 + 二次确认 ----
REPL.append(("""function loadDemo(){
  DB.items = buildSeed();
  applySeedDemo();
  save(DB);
  render();
  toast("已载入 " + DB.items.length + " 件示例数据");
}""",
"""function loadDemo(){
  // **追加而非替换**：永远不删除用户已有数据（一次误点即永久损失数据的路径）
  DB.items = buildSeed().concat(DB.items);
  applySeedDemo();
  save(DB);
  render();
  toast("已载入 " + DB.items.length + " 件示例数据");
}"""))

REPL.append(("""  if (act === "load-demo"){ loadDemo(); return; }""",
"""  if (act === "load-demo"){
    openModal(`<h3>载入示例数据</h3><p>将向当前 <b>${DB.items.length}</b> 件物品之上追加 <b>45</b> 件示例物品，<b>不会删除</b>你的数据。确认载入？</p>
      <div class="acts"><button class="m-cancel" data-act="cancel">取消</button><button class="m-ok dg" data-act="confirm-load-demo">确认载入</button></div>`);
    return;
  }
  if (act === "confirm-load-demo"){ closeModal(); loadDemo(); return; }"""))

REPL.append(("""<div class="d">演示用，${DB.items.length ? "将覆盖当前数据" : "45 件示例物品"}</div></div>""",
"""<div class="d">演示用，追加 45 件示例物品（不覆盖现有数据）</div></div>"""))

REPL.append(("""<button class="pill-cnt" data-act="load-demo">载入</button>""",
"""<button class="pill-cnt" data-act="load-demo" style="color:var(--warn)">载入</button>"""))

# ---- R12 ack 位集合用幂等追加 ----
REPL.append(("""    it.ack = (it.ack || "") + ch;
    save(DB); render(); toast("已标记已知晓"); return;""",
"""    it.ack = addBit(it.ack, ch);
    save(DB); render(); toast("已标记已知晓"); return;"""))

REPL.append(("""      it.ack = (it.ack || "") + ch; n++;""",
"""      it.ack = addBit(it.ack, ch); n++;"""))

# ---- R13 导出调试 API ----
REPL.append(("""    alertBucket, hasBit, scanAlerts, inDND, loadDemo, applySeedDemo,""",
"""    alertBucket, hasBit, addBit, reachedBuckets, scanAlerts, inDND, loadDemo, applySeedDemo,"""))

fail = []
for i, (old, new) in enumerate(REPL, 1):
    n = src.count(old)
    if n != 1:
        fail.append("替换 %d 命中 %d 次（应为 1）" % (i, n))
        continue
    src = src.replace(old, new, 1)

if fail:
    print("❌ 未应用：")
    for f in fail:
        print("   - " + f)
    sys.exit(1)

io.open(P, "w", encoding="utf-8").write(src)
print("✅ 已应用 %d 处替换" % len(REPL))
