/**
 * P8 百宝箱 · 计算页（`pages/kit/calc`）—— 单位换算 / 日期间隔 / 选择困难 / BMI
 * ============================================================================
 * - 四个工具**共用一个页面**，靠 `mode` 切换（`?mode=unit|datediff|choose|bmi`）。
 * - **全部纯本地计算**（零出网、零权限、零存储）。
 * - 判据一律走 L1（`utils/kit.js`）：换算表 / BMI 阈值 / 工作日口径 / 种子随机
 *   **页面层不得另写一份**（两份 = 两套真相）。
 *
 * ⚠️ **文案全部走 i18n**（A5 断言：页面层零中文字面量）。
 */
const kit = require("../../utils/kit.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

function todayYMD(){ return kit.ymd(new Date()); }

Page({
  data: {
    L: {},
    /** 子模式。 */
    mode: "unit",
    /** —— 单位换算 —— */
    unitCatNames: [], unitCatIdx: 0, unitValue: "1",
    fromList: [], toList: [], fromIdx: 0, toIdx: 1,
    unitResult: "", unitResultName: "",
    /** —— 日期间隔 —— */
    start: "", end: "", birthday: "",
    days: "", workdays: "", daysToBday: "", bdayCaption: "",
    /** —— 选择困难 —— */
    candText: "", picked: "", pickIndex: "", candCount: 0, seed: 1,
    /** —— BMI —— */
    kg: "70", cm: "175", bmi: "", levelName: "", levelRange: "", bmiInvalid: ""
  },

  onLoad(options){
    const mode = (options && options.mode) || "unit";
    this.setData({ L: i18n.ns("kit"), mode: mode });
  },

  onShow(){
    fmt.setNavTitle("kit.items." + (this.data.mode || "unit") + ".name");
    if (this.data.mode === "unit") this.renderUnit();
    if (this.data.mode === "datediff") this.renderDate();
    if (this.data.mode === "choose") this.renderPick();
    if (this.data.mode === "bmi") this.renderBMI();
  },

  /* ---------------- 单位换算 ---------------- */

  unitName(catId, unitId){
    const L = i18n.ns("kit");
    const u = L.units && L.units[catId];
    return (u && u[unitId]) ? u[unitId] : unitId;
  },

  renderUnit(){
    const L = i18n.ns("kit");
    const cats = kit.unitCats();
    const catIdx = Math.max(0, Math.min(cats.length - 1, this.data.unitCatIdx || 0));
    const cat = cats[catIdx];
    const g = kit.UNITS[cat];
    const fromIdx = Math.max(0, Math.min(g.items.length - 1, this.data.fromIdx || 0));
    const toIdx = Math.max(0, Math.min(g.items.length - 1, this.data.toIdx == null ? 1 : this.data.toIdx));
    const v = Number(this.data.unitValue);
    const r = kit.convert(v, cat, g.items[fromIdx].id, g.items[toIdx].id);
    this.setData({
      unitCatNames: cats.map(function(c){ return (L.unitCats && L.unitCats[c]) ? L.unitCats[c] : c; }),
      unitCatIdx: catIdx,
      fromList: g.items.map(function(u){ return this.unitName(cat, u.id); }, this),
      toList: g.items.map(function(u){ return this.unitName(cat, u.id); }, this),
      fromIdx: fromIdx,
      toIdx: toIdx,
      unitResult: r == null ? "" : kit.fmtNum(r),
      unitResultName: this.unitName(cat, g.items[toIdx].id)
    });
  },

  onUnitCat(e){
    const idx = Number(e.detail.value);
    // ⚠️ 换分类 → **重置**单位下标（不同分类的单位表不同，旧的索引会指到别的单位）。
    this.setData({ unitCatIdx: idx, fromIdx: 0, toIdx: 1 });
    this.renderUnit();
  },

  onUnitValue(e){
    this.setData({ unitValue: e.detail.value });
    this.renderUnit();
  },

  onFrom(e){
    this.setData({ fromIdx: Number(e.detail.value) });
    this.renderUnit();
  },

  onTo(e){
    this.setData({ toIdx: Number(e.detail.value) });
    this.renderUnit();
  },

  /* ---------------- 日期间隔 ---------------- */

  renderDate(){
    const L = i18n.ns("kit");
    const start = this.data.start || todayYMD();
    const end = this.data.end || todayYMD();
    const d = kit.dateDiff(start, end);
    let days = "", workdays = "";
    if (d){
      days = d.days < 0 ? String(-d.days) : String(d.days);
      workdays = String(d.workdays);
    }
    let toBday = "", bdayCaption = "";
    if (this.data.birthday){
      const n = kit.daysToBirthday(todayYMD(), this.data.birthday);
      if (n != null){
        toBday = String(n);
        bdayCaption = i18n.fmt(L.calc.birthdayCaption, { n: n });
      }
    }
    this.setData({ start: start, end: end, days: days, workdays: workdays, daysToBday: toBday, bdayCaption: bdayCaption });
  },

  onStart(e){ this.setData({ start: e.detail.value }); this.renderDate(); },
  onEnd(e){ this.setData({ end: e.detail.value }); this.renderDate(); },
  onBirthday(e){ this.setData({ birthday: e.detail.value }); this.renderDate(); },

  /* ---------------- 选择困难 ---------------- */

  renderPick(){
    const L = i18n.ns("kit");
    const items = String(this.data.candText || "")
      .split(/[\s,，、;；]+/).filter(function(x){ return !!x; });
    const seed = this.data.seed || 1;
    const p = kit.pickBySeed(items, seed);
    this.setData({
      picked: p ? p.item : "",
      pickIndex: p ? i18n.fmt(L.calc.pickIndex, { i: p.index + 1, n: p.total, seed: p.seed }) : "",
      candCount: items.length
    });
  },

  onCandText(e){
    this.setData({ candText: e.detail.value });
    this.renderPick();
  },

  onRepick(){
    this.setData({ seed: kit.nextSeed(this.data.seed || 1) });
    this.renderPick();
  },

  onCopy(){
    const L = i18n.ns("kit");
    const text = this.data.picked;
    if (!text){ return; }
    wx.setClipboardData({
      data: text,
      success: function(){ wx.showToast({ title: L.calc.copied, icon: "none" }); },
      fail: function(){ wx.showToast({ title: L.calc.copyFailed, icon: "none" }); }
    });
  },

  /* ---------------- BMI ---------------- */

  renderBMI(){
    const L = i18n.ns("kit");
    const b = kit.calcBMI(this.data.kg, this.data.cm);
    if (b == null){
      this.setData({
        bmi: "", levelName: "", levelRange: "",
        bmiInvalid: i18n.fmt(L.calc.bmiInvalid, { min: kit.BMI_MIN_CM, max: kit.BMI_MAX_CM })
      });
      return;
    }
    const lv = kit.bmiLevel(b);
    this.setData({
      bmi: b.toFixed(1),
      levelName: L.bmiLevels[lv.key] || lv.key,
      levelRange: lv.range,
      bmiInvalid: ""
    });
  },

  onKg(e){ this.setData({ kg: e.detail.value }); this.renderBMI(); },
  onCm(e){ this.setData({ cm: e.detail.value }); this.renderBMI(); }
});
