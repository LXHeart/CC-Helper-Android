/**
 * P8 百宝箱 · 农历 / 干支生肖 / 节气 / 星座页（`pages/kit/lunar`）
 * ============================================================================
 * - 公历 → 农历日期 / 干支（年月日柱）/ 生肖 / 星座 / 节气（今天 + 上一个 + 下一个）。
 * - 判据一律走 L1（`utils/lunar.js`）：`lunarFromDate`
 *   ⚠️ **页面层不得自己算农历**（不自己推月首、不自己排干支、不自己判节气）→ 一律走 L1。
 * - ⚠️ **页面层零中文字面量**（A5 断言）：干支/生肖/节气/月名/日名/星座的中文
 *   全在 `i18n/lunar-data.js`；页面只做「索引 → 中文」的查表，**不新增任何中文词条**。
 * - ⚠️ **零出网 / 零权限 / 零存储**：纯计算，不落盘任何输入。
 */
const lunar = require("../../utils/lunar.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

/** 表的覆盖范围（**与 L1 的 `LUNAR_ERR.E_LUNAR_RANGE` 判定同口径**）。 */
const MIN_DATE = "1900-01-31";
const MAX_DATE = "2100-12-31";

/** 补零。 */
function pad(n){ return n < 10 ? "0" + n : "" + n; }

/** 本机今天（本地时区）。 */
function todayYmd(){
  const d = new Date();
  return { y: d.getFullYear(), m: d.getMonth() + 1, d: d.getDate() };
}

Page({
  data: {
    L: {},
    /** 当前查看的公历日期。 */
    dateStr: "",
    minDate: MIN_DATE,
    maxDate: MAX_DATE,
    /** 结果。 */
    gregText: "",
    weekday: "",
    lunarText: "",
    lunarDayText: "",
    isLeap: false,
    ganzhiYear: "",
    ganzhiMonth: "",
    ganzhiDay: "",
    zodiac: "",
    constellation: "",
    termToday: "",
    termNone: "",
    nextTermText: "",
    prevTermText: "",
    err: "",
    hasResult: false
  },

  onLoad(){
    const L = i18n.ns("kit");
    this.setData({ L: L, termNone: L.lunar.termNone });
    const t = todayYmd();
    this.show(t.y, t.m, t.d);
    // ⚠️ **标题取目录项的 i18n 名**（与开发者工具页同一套做法 → 不另写一份标题映射）
    fmt.setNavTitle("kit.items.lunar.name");
  },

  /** 日期选择器。 */
  onPick(e){
    const v = String(e.detail.value || "");
    const p = v.split("-");
    if (p.length !== 3) return;
    this.show(Number(p[0]), Number(p[1]), Number(p[2]));
  },

  /** 回到今天。 */
  onToday(){
    const t = todayYmd();
    this.show(t.y, t.m, t.d);
  },

  /** 前一天。 */
  onPrev(){
    const d = this.data.dateStr.split("-");
    if (d.length !== 3) return;
    const dt = new Date(Number(d[0]), Number(d[1]) - 1, Number(d[2]) - 1);
    this.show(dt.getFullYear(), dt.getMonth() + 1, dt.getDate());
  },

  /** 后一天。 */
  onNext(){
    const d = this.data.dateStr.split("-");
    if (d.length !== 3) return;
    const dt = new Date(Number(d[0]), Number(d[1]) - 1, Number(d[2]) + 1);
    this.show(dt.getFullYear(), dt.getMonth() + 1, dt.getDate());
  },

  /** 算一遍（**一切都走 L1**）。 */
  show(y, m, d){
    const L = this.data.L;
    const res = lunar.lunarFromDate(y, m, d);
    if (!res.ok){
      this.setData({
        dateStr: y + "-" + pad(m) + "-" + pad(d),
        hasResult: false,
        err: L.lunar.err[res.err] || L.lunar.errUnknown,
        gregText: "", weekday: "", lunarText: "", lunarDayText: "",
        isLeap: false, ganzhiYear: "", ganzhiMonth: "", ganzhiDay: "",
        zodiac: "", constellation: "", termToday: "", nextTermText: "", prevTermText: ""
      });
      return;
    }

    const D = L.lunar;

    // —— 农历日期 ——
    const monthName = D.monthNames[res.lunarMonth];
    const dayName = D.dayNames[res.lunarDay];
    const lunarDayText = (res.isLeapMonth ? D.leapPrefix : "") + monthName + dayName;

    // —— 干支 / 生肖 / 星座 ——
    const ganzhiYear = D.ganzhi[res.ganzhiYear];
    const ganzhiMonth = D.ganzhi[res.ganzhiMonth];
    const ganzhiDay = D.ganzhi[res.ganzhiDay];
    const zodiac = D.zodiac[res.zodiac];
    const constellation = D.constellations[res.constellation];

    // —— 节气 ——
    const termToday = res.termIndex >= 0 ? D.terms[res.termIndex] : "";
    const nextTermText = res.nextTermIndex >= 0
      ? i18n.fmt(D.termInDays, { term: D.terms[res.nextTermIndex], n: res.nextTermDays })
      : "";
    const prevTermText = res.prevTermIndex >= 0
      ? i18n.fmt(D.termAgoDays, { term: D.terms[res.prevTermIndex], n: res.prevTermDays })
      : "";

    this.setData({
      dateStr: y + "-" + pad(m) + "-" + pad(d),
      hasResult: true,
      err: "",
      gregText: i18n.fmt(D.gregFormat, { y: y, m: m, d: d }),
      weekday: D.weekdays[weekdayIndex(y, m, d)],
      lunarText: i18n.fmt(D.lunarYearFormat, { y: res.lunarYear, lunar: lunarDayText }),
      lunarDayText: lunarDayText,
      isLeap: res.isLeapMonth,
      ganzhiYear: ganzhiYear,
      ganzhiMonth: ganzhiMonth,
      ganzhiDay: ganzhiDay,
      zodiac: zodiac,
      constellation: constellation,
      termToday: termToday,
      nextTermText: nextTermText,
      prevTermText: prevTermText
    });
  }
});

/** 星期几（0 = 周日）。用纯算术，避免时区/Date 解析差异。 */
function weekdayIndex(y, m, d){
  // 1970-01-01 = 星期四 → 4
  const days = lunar.daysFromUnix(y, m, d);
  return ((days + 4) % 7 + 7) % 7;
}
