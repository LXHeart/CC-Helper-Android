/**
 * P23 瘦了么 · 设置（F-07 · 目标部分 F-05）
 * ============================================================================
 * **本页只放「瘦了么自己的设置」**：身高 / 显示单位 / 目标。
 * ⚠️ **刻意不新增任何新入口**（F-07-B12 / O10）：
 *   - **AI 识别密钥** → 跳到**项目既有的密钥设置页**（`/pages/settings/index`），
 *     **不新增第二个密钥输入框**（与保质期管家共用同一份 · F07-B3）；
 *   - **导出备份 / 清空数据** → 同样跳到既有的设置页（体重记录随主键一起带走 / 一起清空）。
 *
 * ⚠️ **体重是敏感个人信息**（R-04 / B6.5）→ 隐私说明**必须写清楚**：
 *   「数据只存在这台设备上；只有语音识别时，你说的那句话会发给识别服务」（F07-B11）。
 *
 * ⚠️ **显示单位是显示层偏好**（F07-B5 / B1.7）：
 *   切换后所有展示按新单位换算，**历史数据不变**（存的是整数克）。
 *
 * ⚠️ **目标不套记录区间**（F05-B3）：`validateTarget()` 只要求 **> 0 且 ≤ 500 公斤**
 *   → 目标 60 公斤**合法**（记录区间是 10~500，目标是另一回事）。
 *
 * ⚠️ **目标日期允许过去**（F05-B4 / F-05 异常表）：
 *   与记录的「不许未来」不同 —— 目标本就是面向未来的；
 *   **过去 → 不显示剩余天数**（`daysToTarget()` 返回 null，首页那一行就不显示）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");
const weight = require("../../utils/weight.js");
/* ⚠️ **密钥只读**：本页**不新增第二个密钥入口**，只显示掩码 + 跳既有设置页（F07-B3）。 */
const ai = require("../../utils/ai.js");

Page({
  data: {
    /** i18n 文案。 */
    L: {},
    /** 加载态。 */
    loading: true,
    /** 当前显示单位。 */
    unit: "kg",
    /** 显示单位选项（分段控件）。 */
    unitOptions: [],
    /** 身高输入（**可空** · F07-B6）。 */
    heightText: "",
    /** 目标体重输入（**按当前显示单位**）。 */
    targetText: "",
    /** 目标日期（**可空**）。 */
    targetDate: "",
    /** 错误位。 */
    err: "",
    /** 密钥状态文案（**掩码** / 「未配置 · 去设置」）。 */
    aiKeyText: "",
    /** 目标日期选择器的范围。 */
    minDate: "1970-01-01",
    maxDate: "2099-12-31"
  },

  onLoad(){
    this.setData({ L: i18n.ns("weight") });
    fmt.setNavTitle("weight.settings.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false }); });
  },

  onShow(){
    fmt.setNavTitle("weight.settings.title");
    const self = this;
    const app = getApp();
    if (!app.globalData.ready) return;
    app.globalData.ready.then(function(){ self.render(); })
      .catch(function(){ self.setData({ loading: false }); });
  },

  render(){
    const L = i18n.ns("weight");
    let db = null;
    try{ db = core.getDB(); }catch(e){ db = null; }
    if (!db){ this.setData({ loading: false }); return; }
    const settings = weight.normSettings(db.weightSettings);
    const unit = settings.unit;

    const unitOptions = [
      { key: weight.WT_UNIT_KG, label: L.settings.unitKg, on: unit === weight.WT_UNIT_KG },
      { key: weight.WT_UNIT_JIN, label: L.settings.unitJin, on: unit === weight.WT_UNIT_JIN },
      { key: weight.WT_UNIT_LB, label: L.settings.unitLb, on: unit === weight.WT_UNIT_LB }
    ];

    // 目标体重按**当前显示单位**回显（历史值不变，只是换算展示 · B1.7）
    const targetText = (settings.targetWeightG == null)
      ? ""
      : String(weight.fromGrams(settings.targetWeightG, unit));

    this.setData({
      loading: false,
      unit: unit,
      unitOptions: unitOptions,
      heightText: settings.heightCm == null ? "" : String(settings.heightCm),
      targetText: targetText,
      targetDate: settings.targetDate || "",
      err: "",
      // ⚠️ **密钥绝不明文回显**（DoD 98）：已配置 → 掩码；未配置 → 明说不可用。
      aiKeyText: ai.hasKey()
        ? i18n.fmt(L.settings.aiKeyConfigured, { mask: ai.maskKey() })
        : L.settings.aiKeyNotConfigured
    });
  },

  /* ---------------- 身体数据 ---------------- */

  onHeightInput(e){
    this.setData({ heightText: String(e.detail.value == null ? "" : e.detail.value), err: "" });
  },

  /** 保存身高（**可空**；越界拒绝保存 · F-07-AC-05）。 */
  onSaveHeight(){
    const L = i18n.ns("weight");
    const text = String(this.data.heightText || "").trim();
    let heightCm = null;
    if (text){
      const v = weight.validateHeight(text);
      if (!v.ok){ this.setData({ err: L.err[weight.WT_ERR.HEIGHT] }); return; }
      heightCm = Number(text);
    }
    const self = this;
    storage.commit(function(){
      const db = core.getDB();
      const s = Object.assign({}, db.weightSettings);
      s.heightCm = heightCm;
      db.weightSettings = s;
      return storage.save(db);
    }, function(){ return i18n.t("toast.saved"); })
      .then(function(ok){ if (ok) self.render(); });
  },

  /** 切换显示单位（**只是显示层偏好**，历史数据不变 · F07-B5）。 */
  onUnit(e){
    const key = e.currentTarget.dataset.key;
    if (!key || key === this.data.unit) return;
    const self = this;
    storage.commit(function(){
      const db = core.getDB();
      const s = Object.assign({}, db.weightSettings);
      s.unit = key;
      db.weightSettings = s;
      return storage.save(db);
    }, "")
      .then(function(ok){ if (ok) self.render(); });
  },

  /* ---------------- 目标 ---------------- */

  onTargetInput(e){
    this.setData({ targetText: String(e.detail.value == null ? "" : e.detail.value), err: "" });
  },

  /** 目标日期（**允许过去**；格式非法才拒绝）。 */
  onTargetDate(e){
    const iso = String(e.detail.value || "");
    const L = i18n.ns("weight");
    if (!iso){ this.setData({ targetDate: "", err: "" }); return; }
    const p = iso.split("-");
    if (p.length !== 3 || !weight.isRealDate(Number(p[0]), Number(p[1]), Number(p[2]))){
      this.setData({ err: L.err[weight.WT_ERR.DATE] });
      return;
    }
    this.setData({ targetDate: iso, err: "" });
  },

  /** 保存目标（**校验走 L1 的 `validateTarget`**：> 0 且 ≤ 500 公斤，不套记录区间）。 */
  onSaveTarget(){
    const L = i18n.ns("weight");
    const text = String(this.data.targetText || "").trim();
    const unit = this.data.unit;
    let grams = null;
    if (text){
      const value = Number(text);
      if (!isFinite(value) || value <= 0){
        this.setData({ err: L.err[weight.WT_ERR.TARGET] });
        return;
      }
      grams = weight.toGrams(value, unit);
      const v = weight.validateTarget(grams);
      if (!v.ok){ this.setData({ err: L.err[weight.WT_ERR.TARGET] }); return; }
    }
    const date = this.data.targetDate || "";
    const self = this;
    storage.commit(function(){
      const db = core.getDB();
      const s = Object.assign({}, db.weightSettings);
      s.targetWeightG = grams;
      s.targetDate = date;
      db.weightSettings = s;
      return storage.save(db);
    }, function(){ return i18n.t("toast.saved"); })
      .then(function(ok){
        if (!ok) return;
        // ⚠️ 埋点：**只报「设了目标」这件事**，不带任何数值（§6.7）。
        track.track("weight_target_set");
        self.render();
      });
  },

  /** 清除目标（**清完首页进度区块整块消失** · F-05-AC-13）。 */
  onClearTarget(){
    const L = i18n.ns("weight");
    const self = this;
    storage.commit(function(){
      const db = core.getDB();
      const s = Object.assign({}, db.weightSettings);
      s.targetWeightG = null;
      s.targetDate = "";
      db.weightSettings = s;
      return storage.save(db);
    }, function(){ return L.settings.cleared; })
      .then(function(ok){ if (ok) self.render(); });
  },

  /* ---------------- 识别与隐私 / 数据 ---------------- */

  /**
   * 去**项目既有的**密钥设置页（**不是第二个密钥入口** · F07-B12）。
   * ⚠️ **AS-1 方案 A（D-213）· `/pages/settings/index` 不再是 tabBar 页** →
   *   `wx.navigateTo` **可用**（方案 A 的收益：来源页实例保活 → 返回后表单内容仍在）。
   *   ⚠️ `focus=common` 指到设置中心的**通用组**（共用识别密钥）；T-project-004 重写前该参数被忽略。
   */
  onGoKeySettings(){ wx.navigateTo({ url: "/pages/settings/index?focus=common" }); },

  /**
   * 去**项目既有的**设置页做导出 / 清空（体重记录随主键一起带走 · B6.2）。
   * ⚠️ **同上**：改 `navigateTo`。
   */
  onGoDataSettings(){ wx.navigateTo({ url: "/pages/settings/index?focus=common" }); }
});
