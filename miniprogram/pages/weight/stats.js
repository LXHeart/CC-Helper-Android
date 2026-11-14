/**
 * P20 瘦了么 · 趋势与统计（F-04）
 * ============================================================================
 * **只给数据，不给结论**（F04-B11 / G6）：
 *   页面不出现「你胖了 / 超标 / 反弹 / 继续加油」这类**结论式文案**，
 *   BMI 也**只给色阶序号 + 数值区间**（B5.7）—— 不出现「偏瘦 / 标准 / 超重 / 肥胖」。
 *
 * ⚠️ **统计口径永远从记录列表现算**（F04-B1）：所有数字都是 `utils/weight.js` 现算的，
 *   **页面层不缓存、不自己算** → 改一条记录，返回本页数字立刻变。
 *
 * ⚠️ **缺测不补零、不插值**（B5.2 / F04-B2）：
 *   没有记录的日期**不画点**；两点之间**直接连一条线**，中间**不补点**。
 *   同一天两条记录 → **画两个点**（各画各的，不取平均、不合并 · F04-B10）。
 *
 * ⚠️ **曲线必须有坐标轴刻度与单位**（B5.8 / F04-AC-15）：
 *   Y 轴刻度来自 `axisTicks()`，**无数据的区间显示空白、不画 0 线**。
 *
 * ⚠️ **不足 2 条就不显示那一项**：变化量 / MA7 / 区间变化都**整块不显示**
 *   （不显示「0」也不显示「—」· F04-AC-02 / F04-AC-05）。
 */
const core = require("../../utils/core.js");
const fmt = require("../../utils/format.js");
const track = require("../../utils/track.js");
const i18n = require("../../i18n/index.js");
const weight = require("../../utils/weight.js");

/** 补零。 */
function pad(n){ return n < 10 ? "0" + n : "" + n; }

/** 本机今天。 */
function todayISO(){
  const d = new Date();
  return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

/** 日期 → 「{m} 月 {d} 日」/ 跨年带年份。 */
function dateText(iso, L){
  const p = String(iso || "").split("-");
  if (p.length !== 3) return "";
  const y = Number(p[0]), m = Number(p[1]), d = Number(p[2]);
  if (y !== new Date().getFullYear()) return i18n.fmt(L.date.dateWithYear, { y: y, m: m, d: d });
  return i18n.fmt(L.date.monthDay, { m: m, d: d });
}

/** 变化量 → 「+0.4」/「-0.4」/「0」（**只写数值与方向**）。 */
function signedValue(grams, unit){
  const v = weight.fromGrams(Math.abs(grams), unit);
  if (grams > 0) return "+" + String(v);
  if (grams < 0) return "-" + String(v);
  return String(v);
}

/** 日期 → 天序号（**只用于摆点，不参与业务口径**）。 */
function dayIndex(iso){
  const p = String(iso || "").split("-");
  if (p.length !== 3) return 0;
  return Math.floor(Date.UTC(Number(p[0]), Number(p[1]) - 1, Number(p[2])) / 86400000);
}

/** 同一天多条记录**各画一个点**（否则两条会叠成一个点 = 被合并了）。 */
function spreadSameDay(points){
  const perDay = {};
  points.forEach(function(p){
    const d = dayIndex(p.date);
    perDay[d] = (perDay[d] || 0) + 1;
  });
  const seen = {};
  return points.map(function(p){
    const d = dayIndex(p.date);
    seen[d] = (seen[d] || 0) + 1;
    const n = perDay[d];
    return d + (n > 1 ? (seen[d] - 1) / n : 0);
  });
}

/**
 * 相邻两点的**日差**（F-04-AC-18 · **缺测断线**）。
 * ⚠️ **日差 > 1 → 断开**（不补点、不插值）：中间没有记录的那几天**没有数据**，
 *   连成一条线 = 谎报「这几天是连着的」。
 * ⚠️ 同一天多条记录日差 = 0 → **照常连**（那不是缺测，是同一天两次称重）。
 */
function dayGap(a, b){
  return Math.abs(dayIndex(b.date) - dayIndex(a.date));
}

/** 画布像素比。 */
function pixelRatio(){
  try{
    const info = wx.getWindowInfo ? wx.getWindowInfo() : wx.getSystemInfoSync();
    return (info && info.pixelRatio) || 1;
  }catch(e){ return 1; }
}

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态。 */
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.4 A-03 / §2.5 改法 2 / 判据 D-1 D-4 D-6）：
     *   本页此前把读盘失败**当成空态**（`.catch` 里 `empty:true`）→
     *   界面对用户说「还没有记录」= **谎报**（用户以为是自己没记过）
     *   → 独立的 `loadError` 态 + 可点的「重试」。
     */
    loadError: false,
    /** 0 条记录 → 空态（**不画空坐标系** · F-04-AC-12）。
     *  ⚠️ **只允许由「记录数为 0」决定**（判据 D-6 / UX-A-09）
     *   —— **绝不**挂在读盘失败路径上。 */
    empty: false,
    /** 当前区间（30 / 90 / 全部）。 */
    rangeKey: "30",
    /** 区间切换项。 */
    ranges: [],
    /** 当前显示单位。 */
    unit: "kg",
    /** Y 轴刻度（**必须有刻度与单位**）。 */
    yTicks: [],
    /** Y 轴单位标注。 */
    axisUnit: "",
    /** X 轴日期标注（首尾各一个）。 */
    xLabels: [],
    /** 画布上的点。 */
    points: [],
    /** 有没有可画的曲线。 */
    hasChart: false,
    /** 当前体重卡。 */
    current: null,
    /** MA7 卡（**不足 2 条 → null → 整块不显示**）。 */
    ma7: null,
    /** 区间变化卡（**区间只含 1 条 → null → 整块不显示**）。 */
    rangeChange: null,
    /** BMI 区块（**未设身高 → null → 整块不显示**）。 */
    bmi: null,
    /** 记录频率（**纯事实，不评价**）。 */
    freqText: "",
    /**
     * ⚠️ **窗口标签**（D-204 · F-04-AC-16）：**近 30 天 / 近 90 天 / 全部**
     *   → 写进「次数」「区间变化」两行的文案里（用户不用猜这一行算的是哪一段）。
     */
    rangeLabel: "",
    /** 窗口空态标题（**{r}已格式化**）。 */
    windowEmptyTitle: "",
    /** 触摸点的气泡。 */
    bubble: null
  },

  onLoad(){
    this.setData({ L: i18n.ns("weight") });
    fmt.setNavTitle("weight.stats.title");
    /** 画布上的点（带像素坐标，供触摸命中用）。 */
    this.chartPts = [];
    /** 画布宽度（px）。 */
    this.chartW = 0;
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      // ⚠️ **r39 · 禁止置 `empty:true`**（体验规范 §2.4 A-03 / 判据 D-6 / UX-A-09）
      .catch(function(){ self.setData({ loading: false, loadError: true, empty: false }); });
  },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const self = this;
    const app = getApp();
    if (!app.globalData.ready){
      this.setData({ loading: false, loadError: true });
      return;
    }
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false, loadError: true, empty: false }); });
  },

  onShow(){
    fmt.setNavTitle("weight.stats.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){
      self.render();
      // ⚠️ **恢复滚动位置**（F-07-AC-14 / AC-17）：去设置页再回来 → **回到原位置**。
      self.restoreScroll();
      // ⚠️ 埋点：**只报「进入趋势页」这件事**，不带任何体重数值（§6.7）。
      track.track("weight_stats_view");
    }).catch(function(){ self.setData({ loading: false, loadError: true, empty: false }); });
  },

  /**
   * 离页（去设置 / 去录入）→ **记下滚动位置**（F-07-AC-14 / AC-17）。
   */
  onHide(){ this.saveScroll(); },

  /* ---------------- 渲染 ---------------- */

  render(){
    const L = i18n.ns("weight");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    // ⚠️ **r39 · 拿不到库 = 读盘失败**（不是「没有记录」）→ 走错误态，**不许**置 `empty:true`。
    if (!db){ this.setData({ loading: false, loadError: true, empty: false }); return; }
    const records = db.weights || [];
    const settings = weight.normSettings(db.weightSettings);
    const today = todayISO();
    const unit = settings.unit;
    const rangeKey = this.data.rangeKey;
    const days = rangeKey === "all" ? null : Number(rangeKey);
    // ⚠️ **窗口标签**（D-204）：写进文案 → 用户不用猜「这一行算的是哪一段」。
    const rangeLabel = rangeKey === "all" ? L.stats.rangeLabelAll
      : (rangeKey === "90" ? L.stats.rangeLabel90 : L.stats.rangeLabel30);

    // —— 区间切换项 ——
    const ranges = [
      { key: "30", label: L.stats.range30, on: rangeKey === "30" },
      { key: "90", label: L.stats.range90, on: rangeKey === "90" },
      { key: "all", label: L.stats.rangeAll, on: rangeKey === "all" }
    ];

    // —— 曲线点（**同一天两条 → 两个点** · F04-B10）——
    const tps = weight.trendPoints(records, days, today);
    const byId = {};
    records.forEach(function(r){ byId[r.id] = r; });
    const pts = tps.map(function(p){
      const rec = byId[p.id] || {};
      return {
        id: p.id, date: p.date, grams: p.grams,
        v: weight.fromGrams(p.grams, unit),
        source: rec.source || ""
      };
    });
    const xs = spreadSameDay(pts);

    // —— Y 轴刻度（**无数据 → 没有刻度，不画 0 线** · F04-B9）——
    let yTicks = [];
    if (pts.length){
      let minG = Infinity, maxG = -Infinity;
      pts.forEach(function(p){ if (p.grams < minG) minG = p.grams; if (p.grams > maxG) maxG = p.grams; });
      const raw = weight.axisTicks(minG, maxG, 4);
      yTicks = raw.map(function(g, i){
        return { key: "t" + i, v: weight.fromGrams(g, unit), text: String(weight.fromGrams(g, unit)) };
      });
    }

    // —— X 轴标注（首尾）——
    let xLabels = [];
    if (pts.length){
      xLabels.push({ key: "x1", text: dateText(pts[0].date, L) });
      if (pts.length > 1) xLabels.push({ key: "x2", text: dateText(pts[pts.length - 1].date, L) });
    }

    // —— 当前体重 + 较上次 ——
    let current = null;
    const ord = weight.canonicalOrder(records);
    if (ord.length){
      const last = ord[ord.length - 1];
      const d = weight.delta(records);
      current = {
        valueText: String(weight.fromGrams(last.weightG, unit)) + " " + L.unit[unit],
        // ⚠️ **没有上一条 → 整行不显示**（F04-B3）
        deltaText: d ? i18n.fmt(L.stats.deltaText, { v: signedValue(d.grams, unit), u: L.unit[unit] }) : ""
      };
    }

    // —— MA7（**不足 2 条 → 整块不显示** · F04-B4）——
    const m7 = weight.ma7(records);
    const ma7 = (m7 === null || m7 === undefined) ? null
      : { text: String(weight.fromGrams(m7, unit)) + " " + L.unit[unit] };

    // —— 区间变化（**区间只含 1 条 → 整块不显示** · F04-B5）——
    const rc = weight.rangeChange(records, days, today);
    const rangeChange = rc ? {
      // ⚠️ **标题写明窗口口径**（D-204 · F-04-AC-18）：不写「区间变化」四个字
      //   → 用户会以为这是全库的变化。
      title: i18n.fmt(L.stats.rangeChangeTitle, { r: rangeLabel }),
      text: i18n.fmt(L.stats.rangeChangeText, { v: signedValue(rc.grams, unit), u: L.unit[unit] })
    } : null;

    // —— BMI（**未设身高 → 整块不显示**，连「请去设置」都不出现 · F04-AC-06）——
    const b = weight.bmi(records, settings.heightCm);
    let bmi = null;
    if (b){
      const bandText = [L.stats.bmiBand0, L.stats.bmiBand1, L.stats.bmiBand2, L.stats.bmiBand3, L.stats.bmiBand4];
      bmi = {
        valueText: i18n.fmt(L.stats.bmiValue, { v: String(b.value) }),
        band: b.band,
        bandText: bandText[b.band] || bandText[0]
      };
    }

    // —— 记录次数（**随窗口** · F-04-AC-16；**纯事实**）——
    const freqCount = weight.inRange(records, days, today).length;
    const freqText = i18n.fmt(L.stats.freqText, { r: rangeLabel, c: freqCount });

    this.setData({
      loading: false,
      empty: records.length === 0,
      rangeKey: rangeKey,
      ranges: ranges,
      unit: unit,
      yTicks: yTicks,
      axisUnit: i18n.fmt(L.stats.axisUnit, { u: L.unit[unit] }),
      xLabels: xLabels,
      points: pts,
      hasChart: pts.length > 0,
      current: current,
      ma7: ma7,
      rangeChange: rangeChange,
      bmi: bmi,
      freqText: freqText,
      rangeLabel: rangeLabel,
      // ⚠️ **窗口空态标题**（F-04-AC-17）：**写窗口，不写「还没有记录」**
      //   → 那是**全库为空**的说法（窗口空 ≠ 全库空）。
      windowEmptyTitle: i18n.fmt(L.stats.windowEmptyTitle, { r: rangeLabel }),
      bubble: null
    });
    // ⚠️ **画布要等视图层更新完再取节点**（`wx:if` 刚翻成真时节点还没建好）→ nextTick。
    if (pts.length){
      const self = this;
      if (typeof wx.nextTick === "function") wx.nextTick(function(){ self.drawChart(xs, yTicks); });
      else this.drawChart(xs, yTicks);
    }
    else this.chartPts = [];
  },

  /** 画曲线（**点按 `trendPoints()` 的顺序连，缺测不补点**）。 */
  drawChart(xs, yTicks){
    const pts = this.data.points;
    if (!pts || !pts.length || !yTicks || yTicks.length < 2) return;
    const self = this;
    wx.createSelectorQuery().in(this).select("#statCv").fields({ node: true, size: true }).exec(function(res){
      const item = res && res[0];
      if (!item || !item.node) return;
      const w = item.width || 300, h = item.height || 240;
      const dpr = pixelRatio();
      const cv = item.node;
      cv.width = Math.round(w * dpr);
      cv.height = Math.round(h * dpr);
      const ctx = cv.getContext("2d");
      ctx.scale(dpr, dpr);
      ctx.clearRect(0, 0, w, h);

      const dMin = yTicks[0].v, dMax = yTicks[yTicks.length - 1].v;
      let x0 = xs[0], x1 = xs[xs.length - 1];
      if (x1 - x0 < 0.001) x1 = x0 + 1;
      const pad = 12;
      const px = function(i){ return pad + (w - pad * 2) * (xs[i] - x0) / (x1 - x0); };
      const py = function(v){ return h - pad - (h - pad * 2) * (v - dMin) / (dMax - dMin); };

      // —— 网格线（每条刻度一条）——
      ctx.strokeStyle = "#ded5c8";
      ctx.lineWidth = 1;
      yTicks.forEach(function(t){
        const y = Math.round(py(t.v)) + 0.5;
        ctx.beginPath();
        ctx.moveTo(0, y);
        ctx.lineTo(w, y);
        ctx.stroke();
      });

      // —— 曲线（**缺测断线**：日差 > 1 → 断开，不补点、不插值 · B5.2 / F-04-AC-18）——
      ctx.strokeStyle = "#4d3045";
      ctx.lineWidth = 2;
      ctx.beginPath();
      pts.forEach(function(p, i){
        const x = px(i), y = py(p.v);
        if (i === 0){ ctx.moveTo(x, y); return; }
        if (dayGap(pts[i - 1], p) > 1){
          ctx.stroke();                 // 收掉上一段
          ctx.beginPath();              // 另起一段（**中间不补点**）
          ctx.moveTo(x, y);
          return;
        }
        ctx.lineTo(x, y);
      });
      ctx.stroke();

      // —— 点（同一天两条 → 两个点）——
      ctx.fillStyle = "#4d3045";
      const hits = [];
      pts.forEach(function(p, i){
        const x = px(i), y = py(p.v);
        ctx.beginPath();
        ctx.arc(x, y, 3.5, 0, Math.PI * 2);
        ctx.fill();
        hits.push({ id: p.id, date: p.date, v: p.v, px: x, py: y, source: p.source });
      });
      self.chartPts = hits;
      self.chartW = w;
    });
  },

  /* ---------------- 交互 ---------------- */

  /** 切换区间（30 / 90 / 全部 · F04-AC-09）。 */
  onRange(e){
    const key = e.currentTarget.dataset.key;
    if (!key || key === this.data.rangeKey) return;
    this.setData({ rangeKey: key });
    this.render();
  },

  /**
   * 窗口空态的恢复出口①：**切到「全部」窗口**（F-04-AC-17）。
   * ⚠️ **窗口选择保留在页面实例里**（`rangeKey`）→ 来回切换不丢。
   */
  onViewAllRange(){
    if (this.data.rangeKey === "all") return;
    this.setData({ rangeKey: "all" });
    this.render();
  },

  /** 窗口空态的恢复出口②：去**记录列表**（那里有全部历史）。 */
  onViewAllRecords(){ wx.navigateTo({ url: "/pages/weight/list" }); },

  /**
   * 空态的「记一笔」。
   * ⚠️ **带来源标记 `?from=stats`**（F-02-AC-22）：保存后回趋势页，
   *   **窗口与滚动位置原样保留**（`rangeKey` 在页面实例里）。
   */
  onAdd(){ wx.navigateTo({ url: "/pages/weight/add?from=stats" }); },

  /* ---------------- 滚动位置（返回后原样恢复） ---------------- */

  /**
   * 记下当前滚动位置（F-07-AC-14 / AC-17 · **去设置再回来要回到原位置**）。
   */
  saveScroll(){
    try{
      wx.createSelectorQuery().in(this).selectViewport().scrollOffset(function(off){
        if (off && typeof off.scrollTop === "number") this.savedScrollTop = off.scrollTop;
      }.bind(this)).exec();
    }catch(e){}
  },

  /** 恢复滚动位置（**没有记过就不动** → 首次进入停在顶部）。 */
  restoreScroll(){
    const top = this.savedScrollTop;
    if (typeof top !== "number" || top <= 0) return;
    const self = this;
    const go = function(){
      try{ wx.pageScrollTo({ scrollTop: top, duration: 0 }); }catch(e){}
    };
    if (typeof wx.nextTick === "function") wx.nextTick(go); else go();
  },

  /**
   * **让本次会话里残留的临时态失效**（设置中心「清空全部数据」之后调用）。
   * ⚠️ **挂接点契约**（T-project-004 定）：清空成功后 → 趋势页**重新读库现算**
   *   （F-07-AC-16 / AC-19：旧数字不残留）。
   */
  invalidateSessionState(){
    this.setData({ loading: true, loadError: false, empty: false, points: [], hasChart: false,
                   current: null, ma7: null, rangeChange: null, bmi: null, freqText: "",
                   yTicks: [], xLabels: [], bubble: null });
    this.render();
  },

  /** 触摸曲线 → 显示该点的气泡（日期 + 体重 + 来源标记）。 */
  onChartTouch(e){
    const t = (e.touches && e.touches[0]) || (e.changedTouches && e.changedTouches[0]);
    if (!t) return;
    const hits = this.chartPts || [];
    if (!hits.length) return;
    let best = null, bestD = Infinity;
    for (let i = 0; i < hits.length; i++){
      const d = Math.abs(hits[i].px - t.x);
      if (d < bestD){ bestD = d; best = hits[i]; }
    }
    if (!best) return;
    const L = i18n.ns("weight");
    const unit = this.data.unit;
    const w = this.chartW || 1;
    this.setData({
      bubble: {
        left: Math.max(0, Math.min(92, (best.px / w) * 100)),
        text: i18n.fmt(L.stats.pointTip, { date: dateText(best.date, L), v: String(best.v), u: L.unit[unit] }),
        source: best.source === weight.WT_SOURCE_VOICE ? L.stats.fromVoice : L.stats.fromManual
      }
    });
  }
});
