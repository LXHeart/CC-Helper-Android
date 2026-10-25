/**
 * P8 百宝箱 · 二维码生成页（`pages/kit/qrcode`）
 * ============================================================================
 * - 文本 / 链接 → **可扫**的二维码（只生成，**不解码**：解码要相机 + 图像识别 → 真机不可验）。
 * - 判据一律走 L1（`utils/kit.js`）：`devQrEncode`（编码 / 版本 / 掩模 / 错误判定）+
 *   `DEV_QR_CAPACITY`（容量登记表）。
 *   ⚠️ **页面不得自己算矩阵**（不自己写 RS 纠错、不自己选掩模、不自己画定位图形）→ 一律走 L1。
 * - ⚠️ **文案全部走 i18n**（A5 断言：页面层零中文字面量）。
 *
 * ⚠️ **本族最大的风险不是「画不出来」，是「画出来了但扫不出」**：
 *   用户拿到一张扫不出东西的二维码，**比没有这个工具更糟**（他会把它印出来、发给别人）。
 *   → 三条底线：
 *   ① **静默区必须够**（四周 ≥ 4 个模块的空白，ISO/IEC 18004）→ 少一格就可能扫不出；
 *   ② **模块宽必须是整数倍**（预览按整数倍缩放并居中）→ 缩放成小数 → 边缘糊 → 可能扫不出；
 *   ③ **超容量如实报错**（不截断内容）→ 截断 = 扫出来是另一段话 = 界面说谎。
 */
const kit = require("../../utils/kit.js");
const kitimg = require("../../utils/kit-img.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

/**
 * **静默区 / 模块宽 / 居中余量一律走 L1**（`kit.devQrLayout` + `kit.DEV_QR_QUIET`）
 * —— 那是**规格的一部分**（ISO/IEC 18004 要求四周 ≥ 4 个模块的空白）；
 * 页面自己写就可能写小 → **画出来扫不出**。
 * ⚠️ 页面层**只留「台面边长」**（纯显示尺寸）与 L1 给出的绘制参数。
 */

/** 预览画布的边长（px）—— 白底方块，矩阵按整数倍缩放后**居中**在里面。 */
const STAGE = 300;

Page({
  data: {
    L: {},
    /** 输入内容。 */
    text: "",
    /** 纠错等级（L / M）。 */
    eccIdx: 0, eccNames: [], eccVals: ["L", "M"],
    /** 结果。 */
    hasQr: false,
    canvasW: STAGE, canvasH: STAGE,
    /** 错误位（L1 的错误码经 i18n 翻译）；口径说明位（**说明不是错误**）。 */
    err: "", info: "", maxNote: ""
  },

  onLoad(){
    const L = i18n.ns("kit");
    this.setData({
      L: L,
      eccNames: [L.qrcode.eccL, L.qrcode.eccM],
      maxNote: i18n.fmt(L.qrcode.maxNote, {
        max: kit.DEV_QR_MAX_VERSION,
        maxSize: kit.DEV_QR_MAX_VERSION * 4 + 17
      })
    });
  },

  onReady(){ this.initCanvas(); },

  onShow(){
    fmt.setNavTitle("kit.items.qr.name");
  },

  /**
   * 取 2d canvas 节点（**不用**废弃的 createCanvasContext）。
   * ⚠️ **画布始终在页面里**（不做条件渲染）→ `onReady` 就能拿到 → 首次输入不会「画不出来」。
   */
  initCanvas(){
    const self = this;
    wx.createSelectorQuery().in(this).select("#cv").fields({ node:true, size:true }).exec(function(res){
      if (!res || !res[0] || !res[0].node) return;
      self.canvas = res[0].node;
      self.ctx = self.canvas.getContext("2d");
      self.draw();          // 画布就绪后补画一次（onReady 之前输入的内容）
    });
  },

  /* ---------------- 生成 ---------------- */

  /** 错误码 → i18n 文案（**页面不自己编错误原因**）。 */
  errText(code){
    const L = this.data.L;
    const m = (L.qrcode && L.qrcode.err) || {};
    return m[code] || "";
  },

  /**
   * 生成（或重新生成）二维码。
   * ⚠️ **实时生成**（边输入边出码）—— 二维码是个「看一眼就知道对不对」的东西，
   *   让用户再点一次按钮才看到 = 多余一步。
   */
  render(){
    const text = this.data.text;
    const ecc = this.data.eccVals[this.data.eccIdx] || "L";
    const r = kit.devQrEncode(text, { ecc: ecc });
    if (!r.ok){
      this.qr = null;
      this.setData({ hasQr: false, err: this.errText(r.err), info: "" });
      this.clearStage();
      return;
    }
    this.qr = r;
    const bytes = kit.devUtf8Bytes(text).length;
    const cap = (kit.DEV_QR_CAPACITY[ecc] || [])[r.version] || 0;
    this.setData({
      hasQr: true,
      err: "",
      // ⚠️ **口径说明走「说明位」**（不是错误位）—— 它是这次结果的说明，不是报错。
      info: i18n.fmt(this.data.L.qrcode.infoText, {
        version: r.version, size: r.size, mask: r.mask, bytes: bytes, cap: cap
      })
    });
    this.draw();
  },

  onText(e){ this.setData({ text: e.detail.value }); this.render(); },
  onEcc(e){ this.setData({ eccIdx: Number(e.detail.value) }); this.render(); },

  /* ---------------- 绘图 ---------------- */

  /**
   * 把矩阵画到预览画布。
   * ⚠️ **模块宽由 L1 取整**（`kit.devQrLayout`）→ 边缘不糊 → 屏幕上也可能扫出来；
   *   若按比例缩成小数倍，边缘会被插值 → 部分扫码器扫不出。
   */
  draw(){
    const r = this.qr;
    if (!r || !this.ctx) return;
    const lay = kit.devQrLayout(r.size, { stage: STAGE });
    if (!lay.cell) return;
    this.paint(STAGE, lay);
  },

  /** 清空预览（出错时不留上一张码 → 免得用户把上一张当成这次的）。 */
  clearStage(){
    if (!this.ctx) return;
    const cv = this.canvas;
    cv.width = STAGE; cv.height = STAGE;
    this.ctx.fillStyle = "#FFFFFF";
    this.ctx.fillRect(0, 0, STAGE, STAGE);
  },

  /**
   * 真正落笔：白底 + 深色模块。
   * @param {number} side 画布边长（px）
   * @param {{cell:number,quiet:number,off:number}} lay L1 给出的布局
   */
  paint(side, lay){
    const r = this.qr;
    if (!r || !this.ctx || !lay || !lay.cell) return;
    const cv = this.canvas;
    cv.width = side; cv.height = side;
    const ctx = this.ctx;
    ctx.fillStyle = "#FFFFFF";
    ctx.fillRect(0, 0, side, side);
    ctx.fillStyle = "#000000";
    for (let y = 0; y < r.size; y++){
      for (let x = 0; x < r.size; x++){
        if (!r.modules[y][x]) continue;
        ctx.fillRect(lay.off + (x + lay.quiet) * lay.cell,
                     lay.off + (y + lay.quiet) * lay.cell, lay.cell, lay.cell);
      }
    }
  },

  /* ---------------- 导出 ---------------- */

  onSave(){
    const self = this;
    const L = this.data.L;
    if (!this.qr){ wx.showToast({ title: L.toast.nothingToSave, icon: "none" }); return; }
    // ⚠️ **导出用更大的模块宽**（L1 的 `DEV_QR_EXPORT_CELL` = 10px/模块
    //   → v1 是 290px、v10 是 650px）→ 印出来也扫得出。
    const lay = kit.devQrLayout(this.qr.size, { cell: kit.DEV_QR_EXPORT_CELL });
    this.paint(lay.span, lay);
    kitimg.exportCanvas(this.canvas, "png", 1).then(function(path){
      return kitimg.saveToAlbum(path);
    }).then(function(){
      wx.showToast({ title: L.qrcode.save, icon: "none" });
      // ⚠️ **导出画布比预览大** → 导出后画回预览那张。
      self.draw();
    }).catch(function(err){
      const code = (err && err.message) || "";
      if (code === kitimg.ERR.NO_PERMISSION){
        // ⚠️ 权限被拒 → **单独文案 + 去设置引导**（不得与系统失败用同一句）。
        wx.showModal({
          title: L.toast.noPermission,
          content: L.toast.goSetting,
          confirmText: L.toast.goSetting,
          success: function(res){ if (res.confirm) kitimg.openSetting(); }
        });
        self.draw();
        return;
      }
      wx.showToast({ title: L.toast.saveFailed, icon: "none" });
      self.draw();
    });
  }
});
