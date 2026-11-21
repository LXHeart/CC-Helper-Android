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

/**
 * **六个计算模式的 id 清单**（切模式的白名单）。
 * ⚠️ **口径取自 L1 的目录项**（`kit.itemsOfCat("calc")`）—— 页面**不得**自己另写一份模式表
 *   （两份 = 两套真相 → 目录里加了个新工具，这页没有那个分支 → 点进去是空白页）。
 * ⚠️ **不得新增路由**（PRD DoD 108）：模式挂在**既有计算页**上，只是页内切 `mode`。
 */
function calcModes(){
  return kit.itemsOfCat("calc").map(function(i){ return i.mode || i.id; });
}

/**
 * **模式 → 目录项 id**（导航标题的 i18n 键用）。
 * ⚠️ **不假设「mode 就等于 id」** —— 目录项的 `mode` 字段才是权威（devtool 页同口径）。
 */
function calcItemId(mode){
  const it = kit.itemsOfCat("calc").filter(function(x){ return (x.mode || x.id) === mode; })[0];
  return it ? it.id : null;
}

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
    candText: "", picked: "", pickIndex: "", candCount: 0,
    seed: 1, seedText: "", seedInvalid: "",
    candCappedText: "", canRepick: false,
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
    const modes = calcModes();
    const wanted = (options && options.mode) || "unit";
    // ⚠️ **未知模式一律回落到第一个真实模式**（目录里没有的模式 → 空白页 = 界面说谎）。
    const mode = modes.indexOf(wanted) >= 0 ? wanted : modes[0];
    this.setData({ L: i18n.ns("kit"), mode: mode });
    // ⚠️ 选择困难：首屏给一个**定下来的**随机种子（同步）→ 界面不会「自己变一次」
    if (mode === "choose") this.ensureSeed();
  },

  onShow(){
    this.renderFor(this.data.mode);
  },

  /**
   * **按当前模式渲染**（标题 + 该模式的结果区）。
   * ⚠️ **模式清单来自 L1**（`calcModes()`）→ 目录里加了新工具，这页自动跟着走。
   */
  renderFor(mode){
    const m = mode || "unit";
    const itemId = calcItemId(m);
    fmt.setNavTitle("kit.items." + (itemId || "unit") + ".name");
    if (m === "unit") this.renderUnit();
    if (m === "datediff") this.renderDate();
    if (m === "choose") this.renderPick();
    if (m === "bmi") this.renderBMI();
    if (m === "mortgage") this.renderMortgage();
    if (m === "invest") this.renderInvest();
  },

  /**
   * **页首模式切换器**（体验规范 §2.4 E-05 · UX-A-20）。
   * ⚠️ **同页切换，不跳页** → 返回键仍回到目录页（不新增路由 · PRD DoD 108）。
   * ⚠️ **白名单防护**：`data-mode` 是渲染出来的属性 → 未知值直接忽略（不切到一个不存在的分支 → 空白页）。
   */
  onTapMode(e){
    const mode = e.currentTarget.dataset.mode;
    if (calcModes().indexOf(mode) < 0) return;
    if (mode === this.data.mode) return;
    // ⚠️ **选择困难必须先有种子**（切进来时若还没有种子 → 给一个定下来的，
    //   否则首屏是空的「候选不足」→ 界面说谎）。
    if (mode === "choose") this.ensureSeed();
    this.setData({ mode: mode });
    this.renderFor(mode);
  },

  /**
   * **确保有一个定下来的种子**（还没有就补一个）。
   * ⚠️ **只在「一个都没有」时补**（用户手填的种子不许被覆盖 → 那等于抹掉用户输入）。
   * ⚠️ **判据看 `seedText`**（界面上显示的那个）而不是 `seed` ——
   *   `seed` 的初值是 1（页面 data 的默认值），拿它当「已有种子」会让界面显示空白。
   */
  ensureSeed(){
    const text = String(this.data.seedText || "");
    if (text.trim()) return;
    const seed = this.randomSeed();
    this.setData({ seed: seed, seedText: String(seed) });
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

  /**
   * 候选项管线（**口径一律走 L1**）：拆分（页面做）→ 去重 + 上限（L1 做）。
   * ⚠️ **拆分留在页面**：分隔符含中文标点，而 L1 层必须零中文（A5 断言）。
   * ⚠️ **上限 20 是 PRD 的输入约定**（F05 输入表「候选列表（≤ 20 个）」）→ 超出部分
   *    **不参与抽取**，但界面**必须明说**（默默丢掉用户写的候选 = 界面说谎）。
   */
  pickCandidates(){
    const raw = String(this.data.candText || "")
      .split(/[\s,，、;；]+/).filter(function(x){ return !!x; });
    return kit.prepareCandidates(raw);
  },

  renderPick(){
    const L = i18n.ns("kit");
    const prep = this.pickCandidates();
    const items = prep.items;
    const p = kit.pickBySeed(items, this.data.seed >>> 0);
    this.setData({
      picked: p ? p.item : "",
      pickIndex: p ? i18n.fmt(L.calc.pickIndex, { i: p.index + 1, n: p.total, seed: p.seed }) : "",
      candCount: items.length,
      candCappedText: prep.capped ? i18n.fmt(L.calc.pickCapped, { n: prep.total }) : "",
      canRepick: items.length >= 2
    });
  },

  onCandText(e){
    this.setData({ candText: e.detail.value });
    this.renderPick();
  },

  /**
   * 种子输入：**合法 → 立刻换种子重算**；非法 → 就地提示、**保留上一次的种子**
   * （不许静默改成别的数 → 界面说谎）。
   * ⚠️ 输入为空**不在这里回填随机数**（每敲一个键就回填会把人打字打断）→ 交给 onSeedBlur。
   */
  onSeedText(e){
    const L = i18n.ns("kit");
    const text = e.detail.value;
    const parsed = kit.parseSeed(text);
    if (!parsed.ok){
      this.setData({ seedText: text, seedInvalid: L.calc.seedInvalid });
      return;
    }
    this.setData({ seedText: text, seedInvalid: "" });
    if (!parsed.empty){
      this.setData({ seed: parsed.seed });
      this.renderPick();
    }
  },

  /** 种子输入框失焦：**留空 = 随机**（PRD 输入表「种子（可留空）」）→ 补一个随机种子并回填。 */
  onSeedBlur(e){
    const parsed = kit.parseSeed(e.detail.value);
    if (parsed.ok && !parsed.empty) return;      // 合法且非空 → onSeedText 已经处理过了
    const seed = this.randomSeed();
    this.setData({ seed: seed, seedText: String(seed), seedInvalid: "" });
    this.renderPick();
  },

  /**
   * 「换一个」：**保证换得掉**（L1 的 `pickNext` 是构造保证，不是概率）。
   * ⚠️ 旧实现（种子 +1）在 n = 2 时有 **48.71%** 的概率换不掉 → 直接违反 F05-AC-04。
   * ⚠️ 候选不足 2 个时**如实说换不了**（PRD 异常表：候选只有一个 → 直接返回它，不随机）。
   */
  onRepick(){
    const items = this.pickCandidates().items;
    if (items.length < 2) return;
    const p = kit.pickBySeed(items, this.data.seed >>> 0);
    if (!p) return;
    const nx = kit.pickNext(items, p.seed, p.index);
    if (!nx) return;
    this.setData({ seed: nx.seed, seedText: String(nx.seed) });
    this.renderPick();
  },

  /**
   * 「随机种子」：用平台的**密码学安全**随机数（`wx.getRandomValues`，基础库 ≥ 2.15.0；
   * 本项目兼容线 ≥ 2.32.3）→ 不可用时回落 `Math.random()`。
   * ⚠️ **失败必须回落**：接口不可用不能变成「按钮点了没反应」。
   */
  onRandomSeed(){
    const self = this;
    const apply = function(seed){
      self.setData({ seed: seed >>> 0, seedText: String(seed >>> 0), seedInvalid: "" });
      self.renderPick();
    };
    if (typeof wx !== "undefined" && typeof wx.getRandomValues === "function"){
      try{
        wx.getRandomValues({
          length: 4,
          success: function(res){
            try{
              const u8 = new Uint8Array(res && res.randomValues);
              apply((((u8[0] << 24) | (u8[1] << 16) | (u8[2] << 8) | u8[3]) >>> 0) || 1);
            }catch(e){ apply(self.randomSeed()); }
          },
          fail: function(){ apply(self.randomSeed()); }
        });
        return;
      }catch(e){ /* 落到下面的同步兜底 */ }
    }
    apply(this.randomSeed());
  },

  /**
   * 同步随机种子（**首次进入**用）。
   * ⚠️ **为什么首次不用 `wx.getRandomValues`**：它是**异步**的 → 页面会先渲染一个
   *   「马上要变的」结果（用户以为界面在抽风）。首屏要**立刻给一个定下来的结果**。
   */
  randomSeed(){
    return ((Math.random() * 4294967296) >>> 0) || 1;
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
