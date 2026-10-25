/**
 * P8 百宝箱 · 图片工具页（`pages/kit/img`）—— 压缩 / 尺寸格式 / 水印
 * ============================================================================
 * - 三个工具**共用一个页面**，靠 `mode` 切换（`?mode=compress|resize|watermark`）。
 * - **一条管线**：选图 → 解码（必要时降采样）→ 变换 → 体积控制 → 预览 → 导出。
 *   三个工具只是这条管线上不同的「变换 / 参数」。
 *
 * ⚠️ **图片全程本地**：本页零 `wx.request` / 零 `wx.uploadFile` / 不调用识别通道
 *   → 图片不出网（A5 断言守着）。
 * ⚠️ **压不到就诚实说压不到**（prd.md KIT-B10）：
 *   显示**实测体积** + 最接近值 + **按当前图真值算的建议**；达标也要报实测值。
 * ⚠️ **相册写入权限只在用户点保存时申请**（F02-B9）→ 选图时不申请。
 * ⚠️ **权限被拒 ≠ 系统失败**（F02-B7）→ 两种文案不得相同。
 *
 * ⚠️ **文案全部走 i18n**（A5 断言：页面层零中文字面量）。
 */
const kit = require("../../utils/kit.js");
const kitimg = require("../../utils/kit-img.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

/** 预览画布的最大显示宽度（px）—— 真机按屏幕宽自适应，这里给个上限。 */
const PREVIEW_MAX_W = 320;

Page({
  data: {
    L: {},
    mode: "compress",
    /** 已选图。 */
    hasImg: false,
    origW: 0, origH: 0,
    origText: "", shrunkText: "",
    /** 画布显示尺寸（px）。 */
    canvasW: 0, canvasH: 0,
    /** —— 压缩 —— */
    targetKB: "200",
    actualKB: null, ok: null, tries: 0,
    actualText: "", resultText: "", adviceText: "",
    /** —— 尺寸格式 —— */
    rw: 0, rh: 0, fmtIdx: 0,
    fmtList: [],
    presets: [],
    keep: true,
    /** —— 水印 —— */
    wtext: "", pos: "br", opacity: 35, size: 5,
    positions: ["tl","tc","tr","ml","mc","mr","bl","bc","br"]
  },

  onLoad(options){
    const mode = (options && options.mode) || "compress";
    const L = i18n.ns("kit");
    this.setData({
      L: L,
      mode: mode,
      fmtList: kit.OUTPUT_FORMATS.map(function(f){ return f.toUpperCase(); }),
      presets: kit.SIZE_PRESETS.map(function(p){
        return { id: p.id, name: L.sizePresets[p.id] || p.id, w: p.w, h: p.h };
      }),
      positions: ["tl","tc","tr","ml","mc","mr","bl","bc","br"]
    });
  },

  onReady(){ this.initCanvas(); },

  onShow(){
    fmt.setNavTitle("kit.items." + (this.data.mode || "compress") + ".name");
  },

  /**
   * 取 2d canvas 节点（**不用**废弃的 createCanvasContext）。
   * ⚠️ **画布在「已选图」分支里** —— 空态时页面里**根本没有 `#cv`** →
   *   首次选图时画布是**后来才出现**的，而 `createSelectorQuery` 是**异步**的 →
   *   `after` 回调用来把「解码」推迟到画布就绪之后（**旧写法会漏掉解码 → 预览一片空白**）。
   * @param {?function(boolean)} after 画布就绪后的回调（参数 = 是否就绪）
   */
  initCanvas(after){
    const self = this;
    wx.createSelectorQuery().in(this).select("#cv").fields({ node:true, size:true }).exec(function(res){
      if (!res || !res[0] || !res[0].node){ if (after) after(false); return; }
      self.canvas = res[0].node;
      self.ctx = self.canvas.getContext("2d");
      if (self.img) self.draw();
      if (after) after(true);
    });
  },

  /* ---------------- 选图 ---------------- */

  onPick(){
    const self = this;
    kitimg.pickImages(1).then(function(list){
      const it = list[0];
      if (!it) return;
      const fit = kit.fitWithin(it.w, it.h, kit.MAX_SIDE);
      const L = i18n.ns("kit");
      self.img = { path: it.path, w: it.w, h: it.h, fit: fit };
      self.setData({
        hasImg: true,
        origW: it.w, origH: it.h,
        origText: i18n.fmt(L.img.original, { w: it.w, h: it.h }),
        shrunkText: fit.shrunk ? i18n.fmt(L.img.shrunk, { max: kit.MAX_SIDE }) : ""
      });
      if (self.data.mode === "resize"){
        self.setData({ rw: fit.w, rh: fit.h, keep: true });
      }
      self.decodeAndDraw();
    }).catch(function(err){
      const code = (err && err.message) || "";
      // ⚠️ **用户取消不是错误** → 静默回到空态，不弹提示（F02 异常边界①）。
      if (code === kitimg.ERR.PICK_CANCEL) return;
      const L = i18n.ns("kit");
      if (code === kitimg.ERR.UNSUPPORTED){ wx.showToast({ title: L.toast.unsupported, icon:"none" }); return; }
      wx.showToast({ title: L.toast.pickFailed, icon:"none" });
    });
  },

  decodeAndDraw(){
    const self = this;
    const decode = function(){
      kitimg.decode(self.canvas, self.img.path).then(function(d){
        self.img.img = d.img;
        self.draw();
      }).catch(function(){
        wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
      });
    };
    // ⚠️ **首次选图时画布还不存在**（它在 `wx:else` 分支里）→ 必须**等画布就绪后再解码**。
    //   旧写法 `if (!this.canvas){ this.initCanvas(); return; }` → initCanvas 是异步的，
    //   `return` 之后**解码根本没执行** → 用户选完图看到**一片空白**（第二次选才正常）。
    if (!this.canvas){
      this.initCanvas(function(ok){
        if (ok) decode();
        else wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
      });
      return;
    }
    decode();
  },

  /* ---------------- 绘制 ---------------- */

  /** 按当前模式画到画布；`quality` 无关（质量在导出时给）。 */
  draw(targetW, targetH){
    if (!this.ctx || !this.img || !this.img.img) return;
    const mode = this.data.mode;
    let w, h;
    if (mode === "resize"){
      w = Math.max(1, Math.round(this.data.rw || this.img.fit.w));
      h = Math.max(1, Math.round(this.data.rh || this.img.fit.h));
    } else {
      w = this.img.fit.w;
      h = this.img.fit.h;
    }
    const cv = this.canvas;
    cv.width = w;
    cv.height = h;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, w, h);
    if (mode === "resize" && this.data.fmtIdx === 0){
      // ⚠️ 输出 JPG 时透明区域会自动变黑 → 先铺白（F03 提示语）。
      ctx.fillStyle = "#FFFFFF";
      ctx.fillRect(0, 0, w, h);
    }
    ctx.drawImage(this.img.img, 0, 0, w, h);
    if (mode === "watermark") this.drawWatermark(ctx, w, h);
    // 预览按显示宽度缩放（**不改变导出分辨率**）。
    const scale = Math.min(1, PREVIEW_MAX_W / w);
    this.setData({ canvasW: Math.round(w * scale), canvasH: Math.round(h * scale) });
  },

  /** 水印：位置码 = 「行 + 列」两字母（tl/tc/tr/ml/mc/mr/bl/bc/br）。 */
  drawWatermark(ctx, w, h){
    const text = this.data.wtext;
    if (!text) return;
    const size = Math.max(12, Math.round(w * (this.data.size / 100)));
    const row = this.data.pos.charAt(0), col = this.data.pos.charAt(1);
    ctx.save();
    ctx.globalAlpha = Math.max(0.05, Math.min(1, this.data.opacity / 100));
    ctx.fillStyle = "#FFFFFF";
    ctx.strokeStyle = "rgba(0,0,0,.35)";
    ctx.lineWidth = Math.max(1, size / 18);
    ctx.font = "bold " + size + "px sans-serif";
    ctx.textBaseline = "middle";
    const m = size;
    const tw = ctx.measureText(text).width;
    let x = m, y = h - m - size / 2;
    if (row === "t") y = m + size / 2;
    else if (row === "m") y = (h - size) / 2;
    if (col === "c") x = (w - tw) / 2;
    else if (col === "r") x = w - m - tw;
    ctx.strokeText(text, x, y);
    ctx.fillText(text, x, y);
    ctx.restore();
  },

  /* ---------------- 压缩 ---------------- */

  onTargetKB(e){
    this.setData({ targetKB: e.detail.value, actualKB: null, ok: null, tries: 0 });
  },

  /** 试压一次：**逐档降 quality 迭代，最多 5 次**（KIT-B9）。 */
  onTryCompress(){
    const self = this;
    if (!this.img){ return; }
    const L = i18n.ns("kit");
    const plan = kit.squeezePlan(Number(this.data.targetKB));
    if (!plan){
      wx.showToast({ title: L.toast.nothingToSave, icon:"none" });
      return;
    }
    const steps = plan.steps;
    let i = 0;
    const step = function(){
      if (i >= steps.length){ self.finishCompress(plan, false); return; }
      const q = steps[i];
      i++;
      self.draw();
      kitimg.exportCanvas(self.canvas, "jpg", q).then(function(path){
        return self.fileSize(path).then(function(size){
          self.tries++;
          self.lastPath = path;
          self.actual = size / 1024;
          if (self.actual <= plan.targetKB){ self.finishCompress(plan, true); return; }
          step();
        });
      }).catch(function(){ self.finishCompress(plan, false); });
    };
    step();
  },

  fileSize(path){
    return new Promise(function(resolve){
      wx.getFileInfo({
        filePath: path,
        success: function(res){ resolve(res.size || 0); },
        fail: function(){ resolve(0); }
      });
    });
  },

  finishCompress(plan, ok){
    const L = i18n.ns("kit");
    const actual = Math.round((this.actual || 0) * 10) / 10;
    const w = this.img ? this.img.w : 0;
    this.setData({
      actualKB: actual,
      ok: ok,
      tries: this.tries || 0,
      actualText: i18n.fmt(L.img.compressActual, { actual: actual, target: plan.targetKB }),
      resultText: ok ? L.img.compressOk : i18n.fmt(L.img.compressFail, { target: plan.targetKB }),
      adviceText: ok ? "" : i18n.fmt(L.img.compressClosest, {
        actual: actual, w: w, w2: Math.round(w * 0.7)
      }),
      triesText: i18n.fmt(L.img.compressTries, { n: this.tries || 0 })
    });
  },

  /* ---------------- 尺寸格式 ---------------- */

  onWidth(e){
    const w = Number(e.detail.value) || 0;
    const h = (this.data.keep && this.img) ? Math.round(w * this.img.h / this.img.w) : this.data.rh;
    this.setData({ rw: w, rh: h });
    this.draw();
  },

  onHeight(e){
    const h = Number(e.detail.value) || 0;
    const w = (this.data.keep && this.img) ? Math.round(h * this.img.w / this.img.h) : this.data.rw;
    this.setData({ rh: h, rw: w });
    this.draw();
  },

  onFormat(e){
    this.setData({ fmtIdx: Number(e.detail.value) });
    this.draw();
  },

  onPreset(e){
    const p = kit.findPreset(e.currentTarget.dataset.id);
    if (!p) return;
    this.setData({ rw: p.w, rh: p.h, keep: false });
    this.draw();
  },

  onKeep(e){
    this.setData({ keep: e.currentTarget.dataset.v === "1" });
    if (this.data.keep && this.img){
      this.setData({ rh: Math.round(this.data.rw * this.img.h / this.img.w) });
    }
    this.draw();
  },

  /* ---------------- 水印 ---------------- */

  onWText(e){ this.setData({ wtext: e.detail.value }); this.draw(); },
  onPos(e){ this.setData({ pos: e.currentTarget.dataset.v }); this.draw(); },
  onOpacity(e){ this.setData({ opacity: Number(e.detail.value) || 0 }); this.draw(); },
  onSize(e){ this.setData({ size: Number(e.detail.value) || 0 }); this.draw(); },

  /* ---------------- 导出 ---------------- */

  onSave(){
    const self = this;
    const L = i18n.ns("kit");
    if (!this.img){ return; }
    const fmtIdx = this.data.mode === "resize" ? this.data.fmtIdx : 0;
    const outFmt = kit.OUTPUT_FORMATS[fmtIdx] || "jpg";
    const quality = this.data.mode === "compress" && this.lastPath ? 0.9 : 0.92;
    this.draw();
    kitimg.exportCanvas(this.canvas, outFmt, quality).then(function(path){
      return kitimg.saveToAlbum(path);
    }).then(function(){
      wx.showToast({ title: L.img.save, icon:"none" });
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
        return;
      }
      wx.showToast({ title: L.toast.saveFailed, icon:"none" });
    });
  }
});
