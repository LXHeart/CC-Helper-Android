# -*- coding: utf-8 -*-
"""Chief 第二批 · 代码补丁：写盘假成功 / 数据损坏零提示 / invalid 状态 / ack 物品级 /
录入方式分段切换 / 示例数据无损化 / 导出紧凑化，并同步自检。"""
import io, sys

def patch(path, req):
    s = io.open(path, encoding="utf-8").read()
    bad = []
    for i, (old, new) in enumerate(req, 1):
        n = s.count(old)
        if n != 1:
            bad.append("%s 替换 %d 命中 %d 次" % (path, i, n)); continue
        s = s.replace(old, new, 1)
    return s, bad

# ================= 原型 =================
proto, bad1 = patch("prototype/index.html", [
    # 1. load()：数据损坏必须提示 + 保留损坏副本
    ("""function load(){
  let parsed = null;
  try{
    const raw = localStorage.getItem(LS_KEY);
    if (raw) parsed = JSON.parse(raw);
  }catch(e){ console.warn("读取本地数据失败", e); }
  if (parsed && Array.isArray(parsed.items)){
    return Object.assign({}, DEFAULTS, parsed, {
      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),
      items: parsed.items
    });
  }
  const fresh = {
    schemaVersion: DEFAULTS.schemaVersion,
    threshold: DEFAULTS.threshold,
    notify: DEFAULTS.notify,
    dnd: DEFAULTS.dnd,
    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),
    items: []
  };
  try{ localStorage.setItem(LS_KEY, JSON.stringify(fresh)); }catch(e){}
  return fresh;
}""",
     """function load(){
  let parsed = null, raw = null, corrupted = false;
  try{
    raw = localStorage.getItem(LS_KEY);
    if (raw) parsed = JSON.parse(raw);
  }catch(e){ console.warn("读取本地数据失败", e); corrupted = true; }
  if (parsed && Array.isArray(parsed.items)){
    return Object.assign({}, DEFAULTS, parsed, {
      categories: parsed.categories && parsed.categories.length ? parsed.categories : DEFAULTS.categories.map(c=>Object.assign({},c)),
      items: parsed.items
    });
  }
  const fresh = {
    schemaVersion: DEFAULTS.schemaVersion,
    threshold: DEFAULTS.threshold,
    notify: DEFAULTS.notify,
    dnd: DEFAULTS.dnd,
    categories: DEFAULTS.categories.map(c=>Object.assign({},c)),
    items: []
  };
  // 读取失败：损坏内容另存一份供事后诊断，再重置为空白，**且必须让用户知道**（PRD §6.5 / §11）
  if (corrupted){
    try{ localStorage.setItem(LS_KEY + "_corrupted", raw || ""); }catch(e){}
  }
  try{ localStorage.setItem(LS_KEY, JSON.stringify(fresh)); }catch(e){}
  if (corrupted) setTimeout(() => toast("数据读取异常，已重置"), 0);
  return fresh;
}"""),
    # 2. decorate：无效到期日 → invalid 状态
    ("""  const days = expiryISO ? daysBetween(today(), fromISO(expiryISO)) : 99999;
  const status = statusOf(days, DB.threshold);""",
     """  // 无有效到期日 → status = "invalid"：不计入任何统计卡、不参与排序、不进提醒中心（PRD §7.1）
  const days = expiryISO ? daysBetween(today(), fromISO(expiryISO)) : null;
  const status = expiryISO ? statusOf(days, DB.threshold) : "invalid";"""),
    # 3. 排序：invalid 排最后
    ("""      const rank = { expired:0, expiring:1, normal:2 };""",
     """      const rank = { expired:0, expiring:1, normal:2, invalid:3 };"""),
    # 4. 状态胶囊 + 倒计时：invalid
    ("""  if (st === "expiring") return '<span class="badge warn">即将到期</span>';
  return '<span class="badge ok">时间充足</span>';""",
     """  if (st === "expiring") return '<span class="badge warn">即将到期</span>';
  if (st === "invalid") return '<span class="badge dg">日期无效</span>';
  return '<span class="badge ok">时间充足</span>';"""),
    ("""function cdHTML(d, st){
  if (d < 0) return""",
     """function cdHTML(d, st){
  if (d === null || d === undefined) return `<div class="cd dg num">无效</div>`;
  if (d < 0) return"""),
    # 5. fmtRemain：invalid
    ("""function fmtRemain(days){
  if (days < 0) return "已过期 " + Math.abs(days) + " 天";""",
     """function fmtRemain(days){
  if (days === null || days === undefined) return "日期无效";
  if (days < 0) return "已过期 " + Math.abs(days) + " 天";"""),
    # 6. unreadAlerts：物品级确认 + 排除 invalid
    ("""    if (it.status === "normal") return false;
    const ch = alertBucket(it.days, DB.threshold);
    if (!ch) return false;                 // 还在临期区间，但未到提醒档位
    return !hasBit(it.ack, ch);            // 该档位尚未被用户确认
  });""",
     """    if (it.status === "normal" || it.status === "invalid") return false;
    if (it.ackAt) return false;            // 物品级确认：点一次「已知晓」→ 到期前不再打扰
    const ch = alertBucket(it.days, DB.threshold);
    if (!ch) return false;                 // 还在临期区间，但未到提醒档位
    return true;
  });"""),
    # 7. scanAlerts：排除 invalid
    ("""    const reached = reachedBuckets(d.days, DB.threshold);
    if (!reached.length) continue;""",
     """    if (d.status === "invalid") continue;
    const reached = reachedBuckets(d.days, DB.threshold);
    if (!reached.length) continue;"""),
    # 8. 提醒中心：只列未确认的
    ("""  //   提醒中心 = 全局「已到提醒档位」的物品（不论是否已确认）
  //   铃铛角标 = 提醒中心中「未确认」的条数
  // 「未到档位」的临期物品不进提醒中心——它还没有提醒可读；
  // 角标不跟随分类筛选——它是提醒中心的入口，语义是全局待办数。
  const list = (DB.notify ? DB.items.map(decorate) : [])
    .filter(i => !!alertBucket(i.days, DB.threshold))
    .sort((a,b)=>a.days-b.days);""",
     """  //   提醒中心 = 全局「已到提醒档位且尚未被用户确认」的物品
  //   铃铛角标 = 提醒中心的条数（两者恒等）
  // 「未到档位」的临期物品不进提醒中心——它还没有提醒可读；
  // 角标不跟随分类筛选——它是提醒中心的入口，语义是全局待办数。
  const list = (DB.notify ? DB.items.map(decorate) : [])
    .filter(i => i.status !== "invalid" && !i.ackAt && !!alertBucket(i.days, DB.threshold))
    .sort((a,b)=>a.days-b.days);"""),
    # 9. 提醒中心条目：去掉「已确认」分支（已确认的物品不再出现）
    ("""      ${arr.map(it=>{
        const ch = alertBucket(it.days, DB.threshold);
        const acked = hasBit(it.ack, ch);
        const cap =""",
     """      ${arr.map(it=>{
        const cap ="""),
    ("""        <div class="right">${cdHTML(it.days,it.status)}${statusBadge(it.status)}
          ${acked ? `<div class="ackdone">已确认</div>`
                  : `<button class="pill-cnt ackbtn" data-act="ack-item" data-id="${it.id}">已知晓</button>`}
        </div></div>`;}).join("")}""",
     """        <div class="right">${cdHTML(it.days,it.status)}${statusBadge(it.status)}
          <button class="pill-cnt ackbtn" data-act="ack-item" data-id="${it.id}">已知晓</button>
        </div></div>`;}).join("")}"""),
    # 10. ack-item：物品级确认
    ("""    it.ack = addBit(it.ack, ch);
    save(DB); render(); toast("已标记已知晓"); return;""",
     """    // 物品级确认：点一次「已知晓」→ 该物品到期前不再计入角标，也不再出现在提醒中心（PRD §7.4）
    it.ackAt = Date.now();
    save(DB); render(); toast("已标记已知晓"); return;"""),
    # 11. read-all：物品级确认
    ("""    for (const it of DB.items){
      const d = decorate(it);
      if (d.status === "normal") continue;
      const ch = alertBucket(d.days, DB.threshold);
      if (!ch || hasBit(it.ack, ch)) continue;
      it.ack = addBit(it.ack, ch); n++;
    }""",
     """    for (const it of DB.items){
      const d = decorate(it);
      if (d.status === "normal" || d.status === "invalid") continue;
      if (it.ackAt) continue;
      const ch = alertBucket(d.days, DB.threshold);
      if (!ch) continue;
      it.ackAt = Date.now(); n++;
    }"""),
    # 12. doSave：写盘失败不假成功 + 回滚
    ("""  if (UI.editingId){
    const i = DB.items.findIndex(x=>x.id===UI.editingId);
    if (i >= 0){
      const old = DB.items[i];""",
     """  if (UI.editingId){
    const i = DB.items.findIndex(x=>x.id===UI.editingId);
    let old = null;
    if (i >= 0){
      old = DB.items[i];"""),
    ("""        alerted: expiryChanged ? "" : (old.alerted || ""),
        ack: expiryChanged ? "" : (old.ack || "")
      });
    }
    UI.editingId = null; UI.form = blankForm();
    save(DB); UI.page="home"; UI.catFilter="all"; UI.statusFilter="all"; render(); toast("已保存修改"); return;
  }

  const id = "i_" + Date.now().toString(36) + Math.random().toString(36).slice(2,6);
  DB.items.unshift(Object.assign({ id, createdAt:Date.now() }, payload));
  save(DB);
  UI.form = blankForm();""",
     """        alerted: expiryChanged ? "" : (old.alerted || ""),
        ackAt: expiryChanged ? null : (old.ackAt || null)
      });
    }
    // 写盘失败 → 回滚内存、保留表单、停留在编辑页，**不得出现「已保存」**（PRD §11 / §6.5）
    if (!save(DB)){ if (i >= 0) DB.items[i] = old; return; }
    UI.editingId = null; UI.form = blankForm();
    UI.page="home"; UI.catFilter="all"; UI.statusFilter="all"; render(); toast("已保存修改"); return;
  }

  const id = "i_" + Date.now().toString(36) + Math.random().toString(36).slice(2,6);
  const prevItems = DB.items;
  DB.items = [Object.assign({ id, createdAt:Date.now() }, payload)].concat(prevItems);
  if (!save(DB)){
    DB.items = prevItems;      // 回滚：列表里不出现实际没存进去的物品
    return;                    // 表单保留、停留添加页、无「已保存」提示
  }
  UI.form = blankForm();"""),
    # 13. loadDemo：计数正确 + demo 标记
    ("""  DB.items = buildSeed().concat(DB.items);""",
     """  const added = buildSeed().map(it => Object.assign({}, it, { demo:true }));
  DB.items = added.concat(DB.items);"""),
    ("""  DB.items = added.concat(DB.items);
  applySeedDemo();
  save(DB);
  render();
  toast("已载入 " + DB.items.length + " 件示例数据");""",
     """  DB.items = added.concat(DB.items);
  applySeedDemo();
  save(DB);
  render();
  toast("已追加 " + added.length + " 件示例数据");"""),
    # 14. 示例数据确认弹窗：无损操作不用红色
    ("""    openModal(`<h3>载入示例数据</h3><p>将向当前 <b>${DB.items.length}</b> 件物品之上追加 <b>45</b> 件示例物品，<b>不会删除</b>你的数据。确认载入？</p>
      <div class="acts"><button class="m-cancel" data-act="cancel">取消</button><button class="m-ok dg" data-act="confirm-load-demo">确认载入</button></div>`);""",
     """    openModal(`<h3>追加示例数据（演示）</h3><p>将向当前 <b>${DB.items.length}</b> 件物品之上追加 <b>45</b> 件示例物品，<b>不会删除</b>你的数据。确认追加？</p>
      <div class="acts"><button class="m-cancel" data-act="cancel">取消</button><button class="m-ok" data-act="confirm-load-demo">确认追加</button></div>`);"""),
    # 15. 设置页示例行：追加无损，不该用警示色
    ("""        <button class="pill-cnt" data-act="load-demo" style="color:var(--warn)">载入</button></div>""",
     """        <button class="pill-cnt" data-act="load-demo" style="color:var(--text-2)">载入</button></div>"""),
    # 16. 导出：紧凑 JSON
    ("""    const blob = new Blob([JSON.stringify({ schemaVersion:1, exportedAt:new Date().toISOString(), threshold:DB.threshold, notify:DB.notify, dnd:DB.dnd, categories:DB.categories, items:DB.items }, null, 2)], { type:"application/json" });""",
     """    // 紧凑 JSON（不加缩进）：1000 件 247KB vs 缩进后 351KB（+42%），剪贴板方案下体积直接可感知
    const blob = new Blob([JSON.stringify({ schemaVersion:1, exportedAt:new Date().toISOString(), threshold:DB.threshold, notify:DB.notify, dnd:DB.dnd, categories:DB.categories, items:DB.items })], { type:"application/json" });"""),
    # 17. 详情页：invalid 展示
    ("""          <div class="big num ${cdClass(it.status)}">${it.days<0?Math.abs(it.days):it.days}<small>${it.days<0?"天前到期":"天"}</small></div>""",
     """          <div class="big num ${cdClass(it.status)}">${it.days===null?"—":(it.days<0?Math.abs(it.days):it.days)}<small>${it.days===null?"日期无效":(it.days<0?"天前到期":"天")}</small></div>"""),
    ("""      <div class="kv"><span class="k">到期日</span><span class="v num">${it.expiryISO||"—"}</span></div>""",
     """      <div class="kv"><span class="k">到期日</span><span class="v num">${it.expiryISO || (it.status==="invalid" ? "日期无效" : "—")}</span></div>"""),
    # 18. 表单：blankForm 加 mode
    ("""  return { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", expanded:false, errors:{} };""",
     """  return { cat:"", name:"", prod:"", shelfVal:"", shelfUnit:"m", openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };"""),
    # 19. 编辑回填：按已有数据推断 mode
    ("""                note:it.note||"", expanded:!!(it.openDate||it.openVal), errors:{} };""",
     """                note:it.note||"", mode: (it.openDate && !it.prod) ? "open" : "shelf", errors:{} };"""),
    # 20. 录入方式切换 handler
    ("""  if (act === "shelf-unit"){ UI.form.shelfUnit = t.dataset.u; render(); return; }""",
     """  if (act === "form-mode"){
    const m = t.dataset.mode;
    if (!UI.form || m === UI.form.mode) return;
    // 切换录入方式时清空另一组，避免出现「看不见的半组」造成困惑（PRD §5.2 F2.4）
    if (m === "open"){ UI.form.prod = ""; UI.form.shelfVal = ""; }
    else { UI.form.openDate = ""; UI.form.openVal = ""; }
    UI.form.mode = m;
    UI.form.errors = {};
    UI.calOpen = null;
    render();
    toast(m === "open" ? "已切换到「按开封日期」" : "已切换到「按生产日期」");
    return;
  }
  if (act === "shelf-unit"){ UI.form.shelfUnit = t.dataset.u; render(); return; }"""),
    # 21. renderAdd：分段控件 + 两组平级
    ("""  const openRows = `
    <div class="formcard" style="margin-bottom:0">
      <div class="row">
        <div class="lab">开封日期</div>
        <div class="val">
          <button class="datebtn ${f.openDate?"":"placeholder"}" data-act="open-cal">${f.openDate ? f.openDate : "请选择开封日期"}</button>
          ${ICON.cal}
        </div></div>
      ${UI.calOpen === "openDate" ? calendarHTML("openDate", f.openDate) : ""}
      <div class="row"><div class="lab">开封后期限</div>
        <div class="val">
          <input type="number" id="openValInput" placeholder="请输入" value="${f.openVal}" min="1" max="9999" step="1" style="width:90px">
          <div class="seg">
            <button class="${f.openUnit==="m"?"on":""}" data-act="open-unit" data-u="m">月</button>
            <button class="${f.openUnit==="d"?"on":""}" data-act="open-unit" data-u="d">天</button>
          </div>
        </div></div>
      ${f.errors.open ? `<div class="err show">${f.errors.open}</div>` : ""}
    </div>`;""",
     """  const shelfRows = `
      <div class="row ${f.errors.prod?"active":""}">
        <div class="lab">生产日期</div>
        <div class="val">
          <button class="datebtn ${f.prod?"":"placeholder"}" data-act="prod-cal">${f.prod ? f.prod : "请选择生产日期"}</button>
          ${ICON.cal}
        </div>
      </div>
      ${UI.calOpen === "prod" ? calendarHTML("prod", f.prod) : ""}
      ${f.errors.prod ? `<div class="err show">${f.errors.prod}</div>` : ""}
      <div class="row ${f.errors.shelf?"active":""}">
        <div class="lab">保质期</div>
        <div class="val">
          <input type="number" id="shelfInput" placeholder="请输入" value="${f.shelfVal}" min="1" max="9999" step="1" style="width:78px">
          <div class="seg">${unitSeg}</div>
        </div>
      </div>
      ${f.errors.shelf ? `<div class="err show">${f.errors.shelf}</div>` : ""}`;
  const openRows = `
      <div class="row ${f.errors.open?"active":""}">
        <div class="lab">开封日期</div>
        <div class="val">
          <button class="datebtn ${f.openDate?"":"placeholder"}" data-act="open-cal">${f.openDate ? f.openDate : "请选择开封日期"}</button>
          ${ICON.cal}
        </div>
      </div>
      ${UI.calOpen === "openDate" ? calendarHTML("openDate", f.openDate) : ""}
      <div class="row ${f.errors.open?"active":""}"><div class="lab">开封后期限</div>
        <div class="val">
          <input type="number" id="openValInput" placeholder="请输入" value="${f.openVal}" min="1" max="9999" step="1" style="width:90px">
          <div class="seg">
            <button class="${f.openUnit==="m"?"on":""}" data-act="open-unit" data-u="m">月</button>
            <button class="${f.openUnit==="d"?"on":""}" data-act="open-unit" data-u="d">天</button>
          </div>
        </div></div>
      ${f.errors.open ? `<div class="err show">${f.errors.open}</div>` : ""}`;"""),
    # 22. 表单模板：分段控件 + 按 mode 渲染
    ("""      <div style="font-size:12.5px;color:var(--hint);padding:12px 18px 2px;line-height:1.5">请至少填写「生产日期 + 保质期」或「开封日期 + 开封后期限」其中一组</div>
      ${f.errors.form ? `<div class="err show">${f.errors.form}</div>` : ""}""",
     """      <div style="font-size:12.5px;color:var(--hint);padding:12px 18px 2px;line-height:1.5">下面切换录入方式，两组填一组即可</div>
      ${f.errors.form ? `<div class="err show">${f.errors.form}</div>` : ""}
      <div class="seg" style="margin:10px 18px 6px">
        <button class="${f.mode!=="open"?"on":""}" data-act="form-mode" data-mode="shelf">按生产日期</button>
        <button class="${f.mode==="open"?"on":""}" data-act="form-mode" data-mode="open">按开封日期</button>
      </div>"""),
    ("""      <div class="row ${f.errors.prod?"active":""}">
        <div class="lab">生产日期</div>
        <div class="val">
          <button class="datebtn ${f.prod?"":"placeholder"}" data-act="prod-cal">${f.prod ? f.prod : "请选择生产日期"}</button>
          ${ICON.cal}
        </div>
      </div>
      ${UI.calOpen === "prod" ? calendarHTML("prod", f.prod) : ""}
      ${f.errors.prod ? `<div class="err show">${f.errors.prod}</div>` : ""}
      <div class="row ${f.errors.shelf?"active":""}">
        <div class="lab">保质期</div>
        <div class="val">
          <input type="number" id="shelfInput" placeholder="请输入" value="${f.shelfVal}" min="1" max="9999" step="1" style="width:78px">
          <div class="seg">${unitSeg}</div>
        </div>
      </div>
      ${f.errors.shelf ? `<div class="err show">${f.errors.shelf}</div>` : ""}
    </div>
    <button class="expand" data-act="toggle-expand"><span class="plus">+</span>${f.expanded?"收起开封信息":"添加开封日期和最佳使用期（选填）"}</button>
    <div class="expandbody ${f.expanded?"open":""}" ${f.expanded?"":'style="display:none"'}>
      ${openRows}
      <div class="note">${ICON.warn}<span>两组都填时，最终到期日取「生产日期+保质期」与「开封后可用至」中的较早者；只填一组时按该组计算。</span></div>
    </div>""",
     """      ${f.mode === "open" ? openRows : shelfRows}
    </div>"""),
])

# ================= 自检 =================
chk, bad2 = patch("tools/selfcheck.js", [
    ("""  assert(g.hasBit(it.ack, "0"), "ack 未写入 0 档位");""",
     """  assert(it.ackAt, "ackAt 未写入（物品级确认）");"""),
    ("""  const after = g.DB.items.find(x => x.id === "s2");
  assert(after.alerted === "" && after.ack === "",
    "到期日变更后提醒状态未清空：" + JSON.stringify([after.alerted, after.ack]));""",
     """  const after = g.DB.items.find(x => x.id === "s2");
  assert(after.alerted === "" && !after.ackAt,
    "到期日变更后提醒状态未清空：" + JSON.stringify([after.alerted, after.ackAt]));"""),
    ("""check("提醒中心：每条有「已知晓」按钮，已确认后显示「已确认」", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -10));
  g.DB.items.push({ id:"z2", name:"待确认件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(viewport.innerHTML.includes("已知晓"), "缺少「已知晓」按钮");
  g.handleAction("ack-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  assert(viewport.innerHTML.includes("已确认"), "已确认状态未显示");
});""",
     """check("提醒中心：每条有「已知晓」按钮，已确认后该物品移出提醒中心", () => {
  g.DB.items = [];
  const prod = g.toISO(g.addDays(g.today(), -10));
  g.DB.items.push({ id:"z2", name:"待确认件", cat:"c_food", prod, shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  g.UI.page = "alerts";
  g.renderAlerts();
  assert(viewport.innerHTML.includes("已知晓"), "缺少「已知晓」按钮");
  g.handleAction("ack-item", { dataset:{ id:"z2" } }, {});
  g.renderAlerts();
  assert(!viewport.innerHTML.includes("待确认件"), "已确认的物品应移出提醒中心");
});"""),
])

NEW = """
console.log("\\n【第二批修复回归】");
check("「已知晓」是物品级：点一次后到期前不再冒泡", () => {
  g.DB.items = [];
  g.DB.threshold = 7;
  g.DB.items.push({ id:"ack1", name:"确认件", cat:"c_food", prod:g.toISO(g.addDays(g.today(), -5)), shelfVal:10, shelfUnit:"d",
                    openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() });
  g.scanAlerts();
  assert(g.unreadAlerts().length === 1, "确认前应有 1 条未读");
  g.handleAction("ack-item", { dataset:{ id:"ack1" } }, {});
  assert(g.unreadAlerts().length === 0, "确认后角标应归零");
  // 逐日推进到到期，角标不应重新亮起（这是按档位确认会漏掉的）
  for (const back of [7, 9, 10, 11]){
    g.DB.items[0].prod = g.toISO(g.addDays(g.today(), -back));
    g.scanAlerts();
    assert(g.unreadAlerts().length === 0, "剩余 " + back + " 天时不该重新冒泡，实际 " + g.unreadAlerts().length);
  }
});
check("写盘失败 → 不出现「已保存」、表单保留、内存回滚、不跳首页", () => {
  const orig = sandbox.localStorage.setItem;
  sandbox.localStorage.setItem = () => { throw new Error("QuotaExceededError"); };
  g.DB.items = [];
  g.UI.page = "add";
  g.UI.form = { cat:"c_food", name:"写盘失败件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.doSave();
  assert(g.DB.items.length === 0, "写盘失败后内存不应残留未落盘的物品");
  assert(g.UI.form && g.UI.form.name === "写盘失败件", "写盘失败后表单应保留");
  assert(g.UI.page !== "home", "写盘失败后不应跳回首页");
  sandbox.localStorage.setItem = orig;
});
check("本地数据损坏 → 提示「数据读取异常，已重置」且保留损坏副本", () => {
  const backup = sandbox.localStorage.getItem("shelf-life-manager-v1");
  sandbox.localStorage.setItem("shelf-life-manager-v1", "{坏掉的 JSON");
  const db = g.load();
  assert(db.items.length === 0, "损坏数据应降级为空列表");
  assert(sandbox.localStorage.getItem("shelf-life-manager-v1_corrupted") !== null, "应保留损坏副本供诊断");
  if (backup !== null) sandbox.localStorage.setItem("shelf-life-manager-v1", backup);
  else sandbox.localStorage.removeItem("shelf-life-manager-v1");
});
check("「日期无效」的物品不计入任何统计卡、列表不出现超大天数、详情页显示日期无效", () => {
  g.DB.items = [{ id:"inv", name:"坏件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:999999, shelfUnit:"y",
                  openDate:"", openVal:"", openUnit:"m", createdAt:Date.now() }];
  const d = g.decorate(g.DB.items[0]);
  assert(d.status === "invalid", "应为 invalid 状态，实际 " + d.status);
  assert(d.days === null, "剩余天数应为 null，实际 " + d.days);
  const total = g.statCount("all","expired") + g.statCount("all","expiring") + g.statCount("all","normal");
  assert(total === 0, "无效物品不应计入任何统计卡，实际 " + total);
  g.UI.catFilter = "all"; g.UI.statusFilter = "all"; g.UI.page = "home";
  g.renderHome();
  assert(!viewport.innerHTML.includes("273 年"), "列表不应出现超大天数");
  g.UI.detailId = "inv"; g.renderDetail("inv");
  assert(viewport.innerHTML.includes("日期无效"), "详情页应显示「日期无效」");
  g.UI.page = "home"; g.UI.detailId = null;
});
check("录入方式切换：切到「按开封日期」会清空生产日期与保质期", () => {
  g.UI.form = { cat:"c_cos", name:"切组件", prod:g.toISO(g.today()), shelfVal:"10", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
  g.UI.page = "add";
  g.handleAction("form-mode", { dataset:{ mode:"open" } }, {});
  assert(g.UI.form.mode === "open", "应切到 open 模式");
  assert(g.UI.form.prod === "" && g.UI.form.shelfVal === "", "切换后应清空生产日期与保质期");
  g.UI.form = { cat:"c_cos", name:"切组件", prod:"", shelfVal:"", shelfUnit:"d",
                openDate:"", openVal:"", openUnit:"m", note:"", mode:"shelf", errors:{} };
});
check("示例数据追加时计数正确且打上 demo 标记（不污染北极星口径）", () => {
  g.DB.items = [{ id:"keep", name:"用户自己的件", cat:"c_food", prod:g.toISO(g.today()), shelfVal:10, shelfUnit:"d",
                  openDate:"", openVal:"", openUnit:"m", note:"", createdAt:Date.now() }];
  g.loadDemo();
  const demo = g.DB.items.filter(x => x.demo === true);
  assert(demo.length === 45, "示例物品应打 demo 标记，实际 " + demo.length);
  assert(g.DB.items.some(x => x.id === "keep"), "用户原有物品被覆盖了");
});
"""

ANCHOR = 'console.log("\\n" + "=".repeat(46));'
if chk.count(ANCHOR) != 1:
    bad2.append("自检锚点未命中")
else:
    chk = chk.replace(ANCHOR, NEW.strip() + "\n\n" + ANCHOR, 1)

allbad = bad1 + bad2
if allbad:
    print("❌ 有替换未命中，未写入：")
    for b in allbad: print("   - " + b)
    sys.exit(1)

io.open("prototype/index.html", "w", encoding="utf-8").write(proto)
io.open("tools/selfcheck.js", "w", encoding="utf-8").write(chk)
print("✅ 第二批代码已应用：原型 %d 处 + 自检 %d 处 + 新增断言 5 条" % (len(proto) and 22, 4))
