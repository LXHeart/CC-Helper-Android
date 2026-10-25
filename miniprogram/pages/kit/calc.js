/**
 * P8 百宝箱 · 计算页（`pages/kit/calc`）—— 单位换算 / 日期间隔 / 选择困难 / BMI / 房贷 / 复利定投
 * ============================================================================
 * - 六个工具**共用一个页面**，靠 `mode` 切换（`?mode=unit|datediff|choose|bmi|mortgage|invest`）。
 * - **全部纯本地计算**（零出网、零权限、零存储）。
 * - 判据一律走 L1（`utils/kit.js`）：换算表 / BMI 阈值 / 工作日口径 / 种子随机 /
 *   **房贷与定投的公式与输入边界**（页面层不得另写一份 → 两份 = 两套真相）。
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
    kg: "70", cm: "175", bmi: "", levelName: "", levelRange: "", bmiInvalid: "",
    /** —— 房贷（二期第一批 · r41）—— */
    mPrincipal: "1000000", mYears: "30", mRate: "3.5",
    mMethodIdx: 0, mMethodNames: [],
    mMonthly: "", mMonthlyCaption: "", mLast: "", mTotalPay: "", mTotalInterest: "",
    mNote: "", mInvalid: "",
    /** —— 复利定投（二期第一批 · r41）—— */
    iMonthly: "1000", iYears: "20", iRate: "5",
    iFuture: "", iContributed: "", iGain: "", iYearly: [],
    iTarget: "1000000", iTargetMonthly: "", iInvalid: "", iTargetInvalid: ""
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
    if (this.data.mode === "mortgage") this.renderMortgage();
    if (this.data.mode === "invest") this.renderInvest();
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
  onCm(e){ this.setData({ cm: e.detail.value }); this.renderBMI(); },

  /* ---------------- 房贷（二期第一批 · r41） ---------------- */

  renderMortgage(){
    const L = i18n.ns("kit");
    const methodNames = [L.calc.methodEqual, L.calc.methodPrincipal];
    const idx = this.data.mMethodIdx === 1 ? 1 : 0;
    const method = idx === 1 ? "principal" : "equal";
    // ⚠️ 判据一律走 L1（公式 + 输入边界都在 `utils/kit.js`）→ 页面层不另写一份。
    const plan = kit.mortgagePlan({
      principal: this.data.mPrincipal,
      years: this.data.mYears,
      annualRate: this.data.mRate,
      method: method
    });
    if (!plan){
      this.setData({
        mMethodNames: methodNames, mMethodIdx: idx,
        mMonthly: "", mMonthlyCaption: "", mLast: "", mTotalPay: "", mTotalInterest: "",
        mNote: "",
        mInvalid: i18n.fmt(L.calc.mortgageInvalid, {
          min: kit.MORTGAGE_MIN_YEARS, max: kit.MORTGAGE_MAX_YEARS, rate: kit.MORTGAGE_MAX_RATE
        })
      });
      return;
    }
    // ⚠️ **大数字的口径随还款方式变**：等额本息 = 每月固定还款；等额本金 = 首月（最高，逐月递减）。
    //   两者都取 `plan.first`，但**标题不同** → 否则等额本息的用户会以为「每月还款」也在递减。
    this.setData({
      mMethodNames: methodNames, mMethodIdx: idx,
      mMonthly: kit.fmtNum(plan.first, 2),
      mMonthlyCaption: idx === 1 ? L.calc.firstPayLabel : L.calc.monthlyPayLabel,
      mLast: kit.fmtNum(plan.last, 2),
      mTotalPay: kit.fmtNum(plan.totalPay, 2),
      mTotalInterest: kit.fmtNum(plan.totalInterest, 2),
      mNote: idx === 1 ? L.calc.principalNote : L.calc.equalNote,
      mInvalid: ""
    });
  },

  onMPrincipal(e){ this.setData({ mPrincipal: e.detail.value }); this.renderMortgage(); },
  onMYears(e){ this.setData({ mYears: e.detail.value }); this.renderMortgage(); },
  onMRate(e){ this.setData({ mRate: e.detail.value }); this.renderMortgage(); },
  onMMethod(e){ this.setData({ mMethodIdx: Number(e.detail.value) }); this.renderMortgage(); },

  /* ---------------- 复利定投（二期第一批 · r41） ---------------- */

  renderInvest(){
    const L = i18n.ns("kit");
    const plan = kit.investPlan({
      monthly: this.data.iMonthly,
      years: this.data.iYears,
      annualRate: this.data.iRate
    });
    if (!plan){
      this.setData({
        iFuture: "", iContributed: "", iGain: "", iYearly: [], iTargetMonthly: "",
        iInvalid: i18n.fmt(L.calc.investInvalid, { max: kit.INVEST_MAX_YEARS, rate: kit.INVEST_MAX_RATE }),
        iTargetInvalid: ""
      });
      return;
    }
    // ⚠️ **目标倒推是独立的输入**（目标金额可能留空）→ 留空就**不算**、也不报错（不该逼用户填）。
    // ⚠️ **目标的错误必须与主结果分开**（`iTargetInvalid` 而不是 `iInvalid`）——
    //   共用一个字段 → 目标填错会把**整个结果区**一起藏掉（用户连终值都看不到）→ 白填。
    const rawTarget = String(this.data.iTarget == null ? "" : this.data.iTarget).trim();
    const tgt = rawTarget === "" ? null : kit.investTarget({
      target: rawTarget, years: this.data.iYears, annualRate: this.data.iRate
    });
    this.setData({
      iFuture: kit.fmtNum(plan.future, 2),
      iContributed: kit.fmtNum(plan.principal, 2),
      iGain: kit.fmtNum(plan.interest, 2),
      iYearly: plan.yearly.map(function(y){
        return { year: String(y.year), value: kit.fmtNum(y.value, 2) };
      }),
      iTargetMonthly: tgt ? kit.fmtNum(tgt.monthly, 2) : "",
      iInvalid: "",
      iTargetInvalid: (rawTarget !== "" && !tgt) ? L.calc.targetInvalid : ""
    });
  },

  onIMonthly(e){ this.setData({ iMonthly: e.detail.value }); this.renderInvest(); },
  onIYears(e){ this.setData({ iYears: e.detail.value }); this.renderInvest(); },
  onIRate(e){ this.setData({ iRate: e.detail.value }); this.renderInvest(); },
  onITarget(e){ this.setData({ iTarget: e.detail.value }); this.renderInvest(); }
});
