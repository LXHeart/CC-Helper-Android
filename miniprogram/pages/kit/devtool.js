/**
 * P8 百宝箱 · 开发者工具页（`pages/kit/devtool`）—— JSON / Base64 / URL / 时间戳 / Cron / 颜色 / 哈希 / UUID / 进制 / 全角半角 / 去重排序 / 字数统计
 * ============================================================================
 * - 十二个工具**共用一个页面**，靠 `mode` 切换（`?mode=json|base64|url|time|cron|color|hash|uuid|radix|fullwidth|dedupe|charcount`）。
 * - **全部纯本地计算**（零出网、零权限、零存储）。
 * - 判据一律走 L1（`utils/kit.js`）：解析规则 / 边界 / 错误判定全在 L1
 *   → 页面层**不另写一份**（两份 = 两套真相）。
 * - ⚠️ **错误一律显示 L1 返回的错误码对应的文案**（i18n）→ 页面层不自己编错误原因。
 * - ⚠️ **页面层零中文字面量**（A5 断言）→ 全部文案走 i18n。
 */
const kit = require("../../utils/kit.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

/** 十二个子模式（**仅用于页面内切换**；与目录项的对应关系由 `kit.KIT_ITEMS` 的 `mode` 字段决定 → 单一事实源）。 */
const MODES = ["json", "base64", "url", "time", "cron", "color", "hash", "uuid", "radix",
               "fullwidth", "dedupe", "charcount"];

/** UUID 一次生成几个（**与 i18n 的 `uuid.countNames` 同序** → 下标即个数）。 */
const UUID_COUNTS = [1, 5, 10];

/** 时区偏移（分钟）→ 显示文本（**纯显示格式**，不是判据 → 允许留在页面层）。 */
function tzLabel(min){
  const n = Number(min);
  if (!isFinite(n)) return "";
  const sign = (n < 0) ? "-" : "+";
  const a = Math.abs(n);
  const h = Math.floor(a / 60), m = a % 60;
  return "UTC" + sign + h + (m ? ":" + (m < 10 ? "0" : "") + m : "");
}

Page({
  data: {
    L: {},
    mode: "json",
    /** 顶部切换条（文案取目录项的 i18n 名 → 不另写一份标题）。 */
    tabs: [],
    /** —— JSON —— */
    jsonText: "", jsonOut: "", jsonErr: "", jsonErrDetail: "",
    jsonSpaceIdx: 0, jsonSpaceNames: [], jsonSpaceValues: [],
    /** —— Base64 —— */
    b64Text: "", b64Out: "", b64Err: "", b64UrlSafe: false, b64Decode: false,
    /** —— URL —— */
    urlText: "", urlOut: "", urlErr: "", urlDecode: false, urlQuery: [], urlQueryErr: "",
    /** —— 时间戳 —— */
    tsText: "", tsOut: "", tsErr: "", tsRel: "", tsTz: "",
    dtText: "", dtOut: "", dtErr: "",
    tzText: "", tzUsed: "", tzErr: "",
    /** —— Cron —— */
    cronExpr: "0 0 * * *", cronOut: [], cronErr: "", cronNote: "", cronTz: "", cronCount: 3,
    /** —— 颜色 —— */
    colorText: "", colorHex: "", colorRgb: "", colorHsl: "",
    colorComp: "", colorBead: "", colorDelta: "", colorErr: "",
    /** —— 哈希（r50）—— */
    hashText: "", hashMd5: "", hashSha1: "", hashSha256: "", hashBytes: 0, hashBytesLabel: "",
    /** —— UUID（r50）—— */
    uuidList: [], uuidCountIdx: 0, uuidCountNames: [], uuidErr: "", uuidWeak: false,
    /** ⚠️ **有没有真的生成过**（成功或失败都算）→ 决定随机源说明怎么说（还没生成过就不许报源名）。 */
    uuidRan: false,
    /** 随机源说明（**页面算好再摆上去** → 界面不许出现「还没生成却宣称用了强随机源」）。 */
    uuidSourceHint: "",
    /** —— 进制（r50）—— */
    radixText: "", radixFromIdx: 2, radixBaseNames: [], radixOut: [], radixErr: "", radixDigits: 0,
    radixDigitsLabel: "",
    /** —— 全角半角（r51）—— */
    fwText: "", fwDirIdx: 0, fwDirNames: [], fwOut: "", fwChangedLabel: "", fwErr: "",
    /** —— 去重排序（r51）—— */
    ddText: "", ddIgnoreCase: true, ddTrim: true, ddLines: [], ddStatLabel: "", ddErr: "",
    /** —— 字数统计（r51）—— */
    ccText: "", ccStats: [], ccErr: ""
  },

  onLoad(options){
    const mode = (options && options.mode) || "json";
    this.setData({ L: i18n.ns("kit"), mode: MODES.indexOf(mode) >= 0 ? mode : "json" });
  },

  onShow(){
    this.refresh();
  },

  /** 刷新（标题 / 切换条 / 各模式的当前结果）。 */
  refresh(){
    const L = i18n.ns("kit");
    // ⚠️ **标题取目录项的 i18n 名**（`kit.KIT_ITEMS` 的 `mode` → 目录项 id → i18n 键）
    //   → 页面不另写一份标题映射（两份 = 会漂）。
    const it = kit.KIT_ITEMS.filter(function(x){ return x.mode === this.data.mode; }, this)[0];
    fmt.setNavTitle("kit.items." + (it ? it.id : "jsonfmt") + ".name");
    this.setData({
      tabs: MODES.map(function(m){
        const item = kit.KIT_ITEMS.filter(function(x){ return x.mode === m; })[0];
        const t = (L.items && L.items[item ? item.id : ""]) || {};
        return { mode: m, name: t.name || m };
      }),
      jsonSpaceNames: [L.devtool.json.spaces2, L.devtool.json.spaces4, L.devtool.json.minified],
      jsonSpaceValues: [2, 4, 0],
      // ⚠️ **进制名与进制表必须同序**（`kit.DEV_RADIX_BASES` 的下标 = L1 返回的 `idx`）
      radixBaseNames: (L.devtool.radix.bases || []),
      uuidCountNames: (L.devtool.uuid.countNames || []),
      // ⚠️ **方向名与 `kit.DEV_FW_DIRS` 必须同序**（页面靠下标取方向语义 → 顺序反了界面就反了）
      fwDirNames: (L.devtool.fullwidth.dirs || [])
    });
    this.render();
  },

  /* ---------------- 通用 ---------------- */

  /** 错误码 → i18n 文案（**页面不自己编错误原因**）。 */
  errText(code){
    const L = i18n.ns("kit");
    const m = (L.devtool && L.devtool.err) || {};
    return m[code] || L.devtool.errUnknown || "";
  },

  /** 复制（复用录入页同一套 API 与提示口径）。 */
  onCopy(e){
    const L = i18n.ns("kit");
    const text = e.currentTarget.dataset.text || this.data.jsonOut;
    if (!text) return;
    wx.setClipboardData({
      data: text,
      success: function(){ wx.showToast({ title: L.devtool.copied, icon: "none" }); },
      fail: function(){ wx.showToast({ title: L.devtool.copyFailed, icon: "none" }); }
    });
  },

  /** 切换子模式（**同页切换**，不跳页 → 返回键仍回到目录页）。 */
  onMode(e){
    const mode = e.currentTarget.dataset.mode;
    if (MODES.indexOf(mode) < 0) return;
    this.setData({ mode: mode });
    this.refresh();
  },

  render(){
    if (this.data.mode === "json") this.renderJson();
    if (this.data.mode === "base64") this.renderBase64();
    if (this.data.mode === "url") this.renderUrl();
    if (this.data.mode === "time") this.renderTime();
    if (this.data.mode === "cron") this.renderCron();
    if (this.data.mode === "color") this.renderColor();
    if (this.data.mode === "hash") this.renderHash();
    if (this.data.mode === "uuid") this.renderUuid();
    if (this.data.mode === "radix") this.renderRadix();
    if (this.data.mode === "fullwidth") this.renderFullwidth();
    if (this.data.mode === "dedupe") this.renderDedupe();
    if (this.data.mode === "charcount") this.renderCharcount();
  },

  /* ---------------- JSON ---------------- */

  renderJson(){
    const r = kit.devJsonFormat(this.data.jsonText, { spaces: this.data.jsonSpaceValues[this.data.jsonSpaceIdx] });
    if (!r.ok){
      // ⚠️ **用 `this.data.L` 而不是 `i18n.ns("kit")`** —— 占位符纪律守卫用
      //   `i18n.fmt(\s*[^,)]+, ...)` 扫描「占位符有没有被用上」→ 嵌套调用里有括号 → 扫不到
      //   → 会误报「{line} 没有任何调用点使用它」。
      this.setData({
        jsonOut: "", jsonErr: this.errText(r.err),
        // ⚠️ **位置未知就不显示位置**（line=0）→ 宁可少说，也不给个错的行列。
        jsonErrDetail: (r.line > 0) ? i18n.fmt(this.data.L.devtool.errPos, { line: r.line, col: r.col }) : ""
      });
      return;
    }
    this.setData({ jsonOut: r.out, jsonErr: "", jsonErrDetail: "" });
  },

  onJsonText(e){ this.setData({ jsonText: e.detail.value }); this.renderJson(); },
  onJsonSpace(e){ this.setData({ jsonSpaceIdx: Number(e.detail.value) }); this.renderJson(); },

  /* ---------------- Base64 ---------------- */

  renderBase64(){
    if (this.data.b64Decode){
      const r = kit.devBase64Decode(this.data.b64Text);
      this.setData({ b64Out: r.ok ? r.out : "", b64Err: r.ok ? "" : this.errText(r.err) });
      return;
    }
    const r = kit.devBase64Encode(this.data.b64Text, { urlSafe: this.data.b64UrlSafe });
    this.setData({ b64Out: r.out, b64Err: "" });
  },

  onB64Text(e){ this.setData({ b64Text: e.detail.value }); this.renderBase64(); },
  onB64UrlSafe(e){ this.setData({ b64UrlSafe: e.detail.value }); this.renderBase64(); },
  onB64Decode(e){ this.setData({ b64Decode: e.detail.value }); this.renderBase64(); },

  /* ---------------- URL ---------------- */

  renderUrl(){
    if (this.data.urlDecode){
      const r = kit.devUrlDecode(this.data.urlText);
      this.setData({ urlOut: r.ok ? r.out : "", urlErr: r.ok ? "" : this.errText(r.err), urlQuery: [], urlQueryErr: "" });
      return;
    }
    const r = kit.devUrlEncode(this.data.urlText);
    this.setData({ urlOut: r.ok ? r.out : "", urlErr: r.ok ? "" : this.errText(r.err), urlQuery: [], urlQueryErr: "" });
  },

  /** 解析 query（**独立于编解码**：用户可能只想看参数）。 */
  onUrlQuery(){
    const r = kit.devUrlQuery(this.data.urlText);
    const items = r.items.map(function(x, i){
      // ⚠️ **带 idx**（`raw` 可能重复 —— 同名参数出现两次 → 用 raw 当 key 会撞）
      return { idx: i, k: x.k, v: x.v, raw: x.rawK + "=" + x.rawV, bad: !!x.bad };
    });
    this.setData({ urlQuery: items, urlQueryErr: r.ok ? "" : this.errText(r.err) });
  },

  onUrlText(e){ this.setData({ urlText: e.detail.value }); this.renderUrl(); },
  onUrlDecode(e){ this.setData({ urlDecode: e.detail.value, urlQuery: [], urlQueryErr: "" }); this.renderUrl(); },

  /* ---------------- 时间戳 ---------------- */

  /**
   * 时区偏移状态（**时间页与 Cron 页共用**）。
   * ⚠️ **时区偏移必须显式且可见**（DoD 111③ / F09-B8）—— 页面**不自己取设备时区**
   *   （那是 minicheck 守的硬约束），而是：**用户填了就用用户的，没填就让 L1 用设备偏移**，
   *   然后**把实际用的偏移显示出来** → 用户拿别处的答案一对就对不上。
   * ⚠️ **填错必须报错，不许悄悄改用别的偏移**（默默忽略用户输入 = 界面说谎）。
   */
  tzState(){
    const raw = String(this.data.tzText || "").trim();
    const num = (raw === "") ? null : Number(raw);
    const bad = (num !== null && (!isFinite(num) || num % 15 !== 0 || Math.abs(num) > 840));
    // ⚠️ **复用 E_TS**（时区偏移也是时间输入）—— 不新增第 9 个错误码（两侧错误码集合必须一致）
    return { opts: (num === null || bad) ? {} : { tzOffsetMinutes: num },
             err: bad ? this.errText("E_TS") : "" };
  },

  renderTime(){
    const L = i18n.ns("kit");
    const tz = this.tzState();
    // 戳 → 日期
    const r = kit.devTimestampToMs(this.data.tsText);
    let out = "", rel = "", tzUsed = "";
    if (r.ok && !tz.err){
      const f = kit.devFormatDateTime(r.ms, tz.opts);
      out = f.out;
      tzUsed = tzLabel(f.tzOffsetMinutes);
      const relObj = kit.devRelativeTime(r.ms, Date.now(), tz.opts);
      const unitName = (L.devtool.time.units && L.devtool.time.units[relObj.unit]) || "";
      rel = (relObj.unit === "now")
        ? L.devtool.time.now
        : i18n.fmt(relObj.past ? L.devtool.time.ago : L.devtool.time.later, { n: relObj.num, u: unitName });
    }
    // 日期 → 戳
    let dtOut = "", dtErr = "";
    const raw = String(this.data.dtText || "").trim();
    if (raw !== ""){
      const d = kit.devDateTimeToMs(raw, tz.opts);
      // ⚠️ **错误走错误框，不走结果框** —— 把错误文案塞进「结果」位 =
      //   界面把一句报错当成一个算出来的值 → **界面说谎**
      if (d.ok){ dtOut = String(d.ms); } else { dtErr = this.errText(d.err); }
    }
    this.setData({ tsOut: out, tsRel: rel, tsErr: r.ok ? "" : this.errText(r.err),
                   dtOut: dtOut, dtErr: dtErr, tzErr: tz.err,
                   tzUsed: tzUsed ? i18n.fmt(this.data.L.devtool.time.tzUsed, { tz: tzUsed }) : "" });
  },

  onTsText(e){ this.setData({ tsText: e.detail.value }); this.renderTime(); },
  onDtText(e){ this.setData({ dtText: e.detail.value }); this.renderTime(); },
  onTzText(e){ this.setData({ tzText: e.detail.value }); this.renderTime(); this.renderCron(); },

  /* ---------------- Cron ---------------- */

  renderCron(){
    const tz = this.tzState();
    // ⚠️ **Cron 也必须按显式偏移算**（算出来的「下次运行」是墙上时间 → 偏移不同结果不同）
    const r = kit.devCronNext(this.data.cronExpr, Date.now(), this.data.cronCount, tz.opts);
    if (!r.ok){
      this.setData({ cronOut: [], cronErr: this.errText(r.err), cronNote: "", cronTz: "", tzErr: tz.err });
      return;
    }
    const L = i18n.ns("kit");
    const out = r.times.map(function(t){
      const f = kit.devFormatDateTime(t, { tzOffsetMinutes: r.tzOffsetMinutes });
      return f.out;
    });
    // ⚠️ **日与星期同时限定时取「或」**（crontab 标准语义）→ 界面必须写明，否则用户会以为算错了。
    // ⚠️ **说明走「说明位」，不走「错误位」** —— 塞进错误框会渲染成红色报错，
    //   而这不是错误（是口径说明）→ 界面把说明当成报错 = 界面说谎。
    const p = kit.devCronParse(this.data.cronExpr);
    const both = p.ok && p.domRestricted && p.dowRestricted;
    // ⚠️ **Cron 的结果也是墙上时间** → 必须显示用的是哪个偏移（否则用户拿别处的答案对不上）
    this.setData({ cronOut: out, cronErr: "", cronNote: both ? L.devtool.cron.orNote : "", tzErr: tz.err,
                   cronTz: i18n.fmt(this.data.L.devtool.time.tzUsed, { tz: tzLabel(r.tzOffsetMinutes) }) });
  },

  onCronExpr(e){ this.setData({ cronExpr: e.detail.value }); this.renderCron(); },
  onCronCount(e){ this.setData({ cronCount: Number(e.detail.value) || 1 }); this.renderCron(); },

  /* ---------------- 颜色 ---------------- */

  renderColor(){
    const L = i18n.ns("kit");
    const c = kit.devColorParse(this.data.colorText);
    if (!c.ok){
      this.setData({ colorHex: "", colorRgb: "", colorHsl: "", colorComp: "", colorBead: "", colorDelta: "", colorErr: this.errText(c.err) });
      return;
    }
    const comp = kit.devColorComplement(this.data.colorText);
    const bead = kit.devColorNearestBead(this.data.colorText);
    this.setData({
      colorHex: c.hex,
      colorRgb: "rgb(" + c.rgb.join(", ") + ")",
      colorHsl: "hsl(" + c.hsl[0] + ", " + c.hsl[1] + "%, " + c.hsl[2] + "%)",
      colorComp: comp.ok ? comp.hex : "",
      colorBead: bead.ok ? (bead.bead.id + " · " + bead.bead.hex) : "",
      colorDelta: bead.ok ? bead.delta.toFixed(2) : "",
      colorErr: ""
    });
  },

  onColorText(e){ this.setData({ colorText: e.detail.value }); this.renderColor(); },

  /* ---------------- 哈希（r50） ---------------- */

  /**
   * 哈希：**一次算三个算法**（MD5 / SHA-1 / SHA-256）。
   * ⚠️ **判据全在 L1**（`kit.devHashAll`）→ 页面只负责把结果摆上去。
   * ⚠️ **空输入也给结果** —— 空串的摘要是个有意义的值（`d41d8cd9…`），不是「没输入」。
   */
  renderHash(){
    const r = kit.devHashAll(this.data.hashText);
    this.setData({
      hashMd5: r.md5, hashSha1: r.sha1, hashSha256: r.sha256, hashBytes: r.bytes,
      // ⚠️ **带占位符的文案必须在页面里 fmt 好**（WXML 不能调 fmt）→ 不然界面上会显示「{n}」
      hashBytesLabel: i18n.fmt(this.data.L.devtool.hash.bytesLabel, { n: r.bytes })
    });
  },

  onHashText(e){ this.setData({ hashText: e.detail.value }); this.renderHash(); },

  /* ---------------- UUID（r50） ---------------- */

  /**
   * UUID：**只渲染当前结果，绝不生成**（生成是明确的用户动作 → `onUuidGenerate`）。
   * ⚠️ **切到本模式时凭空生成一批随机值 = 用户分辨不出「刚生成」还是「上次的残留」**
   *   （随机值没法逐字节对拍）→ 不做。
   * ⚠️ 与原型侧 `renderDevUuid()` 同口径：**渲染不生成**。
   * ⚠️ **随机源说明必须跟着「有没有真的生成过」走**（`uuidRan`）：
   *   还没生成过就先写「随机源：平台的密码学安全随机」= **界面说谎**
   *   （在**没有** `wx.getRandomValues` 的环境里，它会先说「密码学安全」，生成后才翻成「已回落」）。
   */
  renderUuid(){
    this.setData({
      uuidSourceHint: this.uuidSourceText(this.data.uuidRan, this.data.uuidWeak)
    });
  },

  /**
   * 随机源说明文案（**三态**：还没生成 / 用了强随机源 / 回落了弱随机源）。
   * ⚠️ **判据在页面，但文案在 i18n** → 页面层零中文字面量（A5）。
   */
  uuidSourceText(ran, weak){
    const L = i18n.ns("kit");
    const U = ((L.devtool || {}).uuid) || {};
    if (!ran) return U.sourcePending || "";
    return weak ? (U.sourceWeak || "") : (U.sourceStrong || "");
  },

  /**
   * 生成 UUID v4。
   * ⚠️ **随机源要如实上报**：优先用平台的密码学安全随机（`wx.getRandomValues`，基础库 ≥ 2.15.0），
   *   不可用时回落 `Math.random()` —— **回落的那一路不是密码学强度** → 必须在界面上说清，
   *   否则用户会拿它当密钥（= 界面说谎）。
   * ⚠️ **版本位 / 变体位由 L1 钉死**（`kit.devUuidV4`）→ 页面不许自己拼 UUID 字符串。
   */
  onUuidGenerate(){
    const self = this;
    const n = UUID_COUNTS[this.data.uuidCountIdx] || 1;
    const apply = function(bytes, strong){
      const list = [];
      for (let i = 0; i < n; i++){
        const r = kit.devUuidV4(Array.prototype.slice.call(bytes, i * 16, i * 16 + 16));
        if (r.ok) list.push(r.uuid);
      }
      self.setData({
        uuidList: list,
        uuidErr: (list.length === n) ? "" : self.errText("E_UUID"),
        uuidWeak: !strong,
        // ⚠️ **生成过了 → 随机源说明必须改成「实际用了哪个」**（不是「打算用哪个」）。
        uuidRan: true,
        uuidSourceHint: self.uuidSourceText(true, !strong)
      });
    };
    if (typeof wx !== "undefined" && typeof wx.getRandomValues === "function"){
      try{
        wx.getRandomValues({
          length: 16 * n,
          success: function(res){
            try{
              const u8 = new Uint8Array(res && res.randomValues);
              if (!u8 || u8.length < 16 * n){ self.uuidFallback(n); return; }
              apply(u8, true);
            }catch(e){ self.uuidFallback(n); }
          },
          fail: function(){ self.uuidFallback(n); }
        });
        return;
      }catch(e){ /* 落到下面的同步兜底 */ }
    }
    this.uuidFallback(n);
  },

  /** 兜底随机源（`Math.random()` —— **不是密码学强度**，界面上会如实写明）。 */
  uuidFallback(n){
    const bytes = [];
    for (let i = 0; i < 16 * n; i++) bytes.push(Math.floor(Math.random() * 256));
    const list = [];
    for (let i = 0; i < n; i++){
      const r = kit.devUuidV4(bytes.slice(i * 16, i * 16 + 16));
      if (r.ok) list.push(r.uuid);
    }
    this.setData({
      uuidList: list,
      uuidErr: (list.length === n) ? "" : this.errText("E_UUID"),
      uuidWeak: true,
      uuidRan: true,
      uuidSourceHint: this.uuidSourceText(true, true)
    });
  },

  onUuidCount(e){ this.setData({ uuidCountIdx: Number(e.detail.value) || 0 }); },

  /* ---------------- 进制（r50） ---------------- */

  /**
   * 进制转换：**一次给出全部支持进制的表示**。
   * ⚠️ **判据全在 L1**（`kit.devRadixConvert`）→ 页面不自己算。
   * ⚠️ **「它是」这个下标必须与 L1 的进制表同序**（`kit.DEV_RADIX_BASES`）→ 进制名由 i18n 按同序给。
   */
  renderRadix(){
    const fromBase = kit.DEV_RADIX_BASES[this.data.radixFromIdx];
    const r = kit.devRadixConvert(this.data.radixText, fromBase);
    if (!r.ok){
      this.setData({ radixOut: [], radixErr: this.errText(r.err), radixDigits: 0 });
      return;
    }
    this.setData({
      radixOut: r.list, radixErr: "", radixDigits: r.digits,
      radixDigitsLabel: i18n.fmt(this.data.L.devtool.radix.digitsLabel, { n: r.digits })
    });
  },

  onRadixText(e){ this.setData({ radixText: e.detail.value }); this.renderRadix(); },
  onRadixFrom(e){ this.setData({ radixFromIdx: Number(e.detail.value) }); this.renderRadix(); },

  /* ---------------- 全角半角（r51） ---------------- */

  /**
   * 全角 / 半角互转。
   * ⚠️ **方向语义取自 L1 的 `kit.DEV_FW_DIRS`**（页面**不**按「0 就是转半角」硬编码）
   *   → i18n 的方向名数组一改顺序，界面不会跟着反。
   * ⚠️ **判据全在 L1**（`kit.devFullToHalf` / `kit.devHalfToFull`）→ 页面不自己改码位。
   */
  renderFullwidth(){
    const dir = kit.DEV_FW_DIRS[this.data.fwDirIdx] || kit.DEV_FW_DIRS[0];
    const r = (dir === "toFull")
      ? kit.devHalfToFull(this.data.fwText)
      : kit.devFullToHalf(this.data.fwText);
    if (!r.ok){
      this.setData({ fwOut: "", fwChangedLabel: "", fwErr: this.errText(r.err) });
      return;
    }
    this.setData({
      fwOut: r.text,
      fwChangedLabel: i18n.fmt(this.data.L.devtool.fullwidth.changedLabel, { n: r.changed }),
      fwErr: ""
    });
  },

  onFwText(e){ this.setData({ fwText: e.detail.value }); this.renderFullwidth(); },
  onFwDir(e){ this.setData({ fwDirIdx: Number(e.detail.value) }); this.renderFullwidth(); },

  /* ---------------- 去重排序（r51） ---------------- */

  /**
   * 去重 + 排序（**按行**）。
   * ⚠️ **判据全在 L1**（`kit.devDedupeSort`）→ 页面不自己写比较器
   *   （页面自己写 = 排序口径会跟 L1 漂 → 界面显示的和实际口径不是一回事）。
   * ⚠️ **两个开关原样传给 L1** → 口径只在 L1 里有一份。
   */
  renderDedupe(){
    const r = kit.devDedupeSort(this.data.ddText, {
      ignoreCase: this.data.ddIgnoreCase,
      trim: this.data.ddTrim
    });
    if (!r.ok){
      this.setData({ ddLines: [], ddStatLabel: "", ddErr: this.errText(r.err) });
      return;
    }
    this.setData({
      ddLines: r.lines,
      ddStatLabel: i18n.fmt(this.data.L.devtool.dedupe.statLabel, {
        total: r.total, unique: r.unique, dup: r.dup, blank: r.blank
      }),
      ddErr: ""
    });
  },

  onDdText(e){ this.setData({ ddText: e.detail.value }); this.renderDedupe(); },
  onDdIgnoreCase(e){ this.setData({ ddIgnoreCase: e.detail.value }); this.renderDedupe(); },
  onDdTrim(e){ this.setData({ ddTrim: e.detail.value }); this.renderDedupe(); },

  /* ---------------- 字数统计（r51） ---------------- */

  /**
   * 字数统计（**一次给八个口径**）。
   * ⚠️ **判据全在 L1**（`kit.devCharCount`）→ 页面不自己数（自己数 = 两套真相）。
   * ⚠️ **标签按名字取**（不按下标）→ i18n 的顺序变了也不会张冠李戴。
   */
  renderCharcount(){
    const r = kit.devCharCount(this.data.ccText);
    if (!r.ok){
      this.setData({ ccStats: [], ccErr: this.errText(r.err) });
      return;
    }
    // ⚠️ **不要把 `L` 重新绑成「非命名空间的对象」**（`L` 在本文件里是 `ns("kit")` 的约定名）
    //   → 第四闸的 i18n 键守卫按「`L.` 开头 = 命名空间键」来判 → 遮蔽它会让 8 个标签键**判不出来**。
    const CC = this.data.L.devtool.charcount;
    const rows = [
      [CC.codePoints, r.codePoints], [CC.utf16, r.utf16],
      [CC.chars, r.chars], [CC.spaces, r.spaces],
      [CC.words, r.words], [CC.han, r.han],
      [CC.lines, r.lines], [CC.bytes, r.bytes]
    ];
    this.setData({
      ccStats: rows.map(function(x){ return { k: x[0], v: String(x[1]) }; }),
      ccErr: ""
    });
  },

  onCcText(e){ this.setData({ ccText: e.detail.value }); this.renderCharcount(); }
});
