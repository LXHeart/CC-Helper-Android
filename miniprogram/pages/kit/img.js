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
    actualText: "", resultText: "", adviceText: "", triesText: "",
    compressHint: "", compressError: "", targetError: "", resultPath: "",
    compressing: false, picking: false, imageReady: false, saving: false,
    /** —— 尺寸格式 —— */
    rw: 0, rh: 0, fmtIdx: 0,
    fmtList: [],
    presets: [],
    keep: true,
    /** —— 水印 —— */
    wtext: "", pos: "br", opacity: 35, size: 5,
    positions: ["tl","tc","tr","ml","mc","mr","bl","bc","br","tile"]
  },

  onLoad(options){
    this._generation = 0;
    this._pickGeneration = 0;
    this._unloaded = false;
    this._tempPaths = new Set();
    const mode = (options && options.mode) || "compress";
    const L = i18n.ns("kit");
    this.setData({
      L: L,
      mode: mode,
      compressHint: i18n.fmt(L.img.compressHint, { n: 5 }),
      fmtList: kit.OUTPUT_FORMATS.map(function(f){ return f.toUpperCase(); }),
      presets: kit.SIZE_PRESETS.map(function(p){
        return { id: p.id, name: L.sizePresets[p.id] || p.id, w: p.w, h: p.h };
      }),
      positions: ["tl","tc","tr","ml","mc","mr","bl","bc","br","tile"]
    });
  },

  onReady(){ this.initCanvas(); },

  onUnload(){
    this._unloaded = true;
    this._pickGeneration++;
    this.invalidateCompress(false);
    this.img = null;
    this.canvas = null;
    this.ctx = null;
  },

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
      if (self._unloaded) return;
      if (!res || !res[0] || !res[0].node){ if (after) after(false); return; }
      self.canvas = res[0].node;
      self.ctx = self.canvas.getContext("2d");
      if (self.img) self.draw();
      if (after) after(true);
    });
  },

  /* ---------------- 选图 ---------------- */

  onPick(){
    if (this.data.saving || this._unloaded) return;
    const self = this;
    const selection = ++this._pickGeneration;
    this.invalidateCompress();
    this.setData({ picking: true });
    kitimg.pickImages(1).then(function(list){
      if (self._unloaded || selection !== self._pickGeneration) return;
      const it = list[0];
      if (!it){ self.setData({ picking: false }); return; }
      const fit = kit.fitWithin(it.w, it.h, kit.MAX_SIDE);
      const L = i18n.ns("kit");
      const source = { path: it.path, w: it.w, h: it.h, fit: fit };
      self.img = source;
      const update = {
        hasImg: true, imageReady: false, picking: false,
        origW: it.w, origH: it.h,
        origText: i18n.fmt(L.img.original, { w: it.w, h: it.h }),
        shrunkText: fit.shrunk ? i18n.fmt(L.img.shrunk, { max: kit.MAX_SIDE }) : ""
      };
      if (self.data.mode === "resize") Object.assign(update, { rw: fit.w, rh: fit.h, keep: true });
      self.setData(update, function(){ self.decodeAndDraw(source); });
    }).catch(function(err){
      if (self._unloaded || selection !== self._pickGeneration) return;
      self.setData({ picking: false });
      const code = (err && err.message) || "";
      if (code === kitimg.ERR.PICK_CANCEL) return;
      const L = i18n.ns("kit");
      wx.showToast({ title: code === kitimg.ERR.UNSUPPORTED ? L.toast.unsupported : L.toast.pickFailed, icon:"none" });
    });
  },

  decodeAndDraw(source){
    const self = this;
    const current = function(){ return !self._unloaded && self.img === source; };
    const failed = function(){
      if (current()) wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
    };
    const decode = function(){
      if (!current()) return;
      kitimg.decode(self.canvas, source.path).then(function(d){
        if (!current()) return;
        source.img = d.img;
        self.draw();
        self.setData({ imageReady: true });
      }).catch(failed);
    };
    if (!this.canvas){
      this.initCanvas(function(ok){ if (ok) decode(); else failed(); });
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
    if (mode !== "resize" || this.data.fmtIdx === 0){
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

  /** 水印：九宫格单点，或固定30度、隔行错半列的平铺。 */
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
    if (this.data.pos === "tile"){
      const stepX = tw + size * 2, stepY = size * 3;
      // 在旋转后的坐标系覆盖整张图，长图/横图也不会漏掉边角。
      const halfW = (w * Math.cos(Math.PI / 6) + h * Math.sin(Math.PI / 6)) / 2;
      const halfH = (w * Math.sin(Math.PI / 6) + h * Math.cos(Math.PI / 6)) / 2;
      ctx.translate(w / 2, h / 2);
      ctx.rotate(-Math.PI / 6);
      let rowIndex = 0;
      for (let y = -halfH - size; y <= halfH + size; y += stepY, rowIndex++){
        const offset = (rowIndex % 2) * stepX / 2;
        for (let x = -halfW - stepX + offset; x <= halfW + stepX; x += stepX){
          ctx.strokeText(text, x, y);
          ctx.fillText(text, x, y);
        }
      }
      ctx.restore();
      return;
    }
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

  targetValid(value){
    return /^\d+$/.test(String(value)) && Number(value) >= 10 && Number(value) <= 5000;
  },

  discardTemp(path){
    if (!path || path === this._savingPath || !this._tempPaths || !this._tempPaths.has(path)) return;
    this._tempPaths.delete(path);
    return kitimg.releaseWorkFile(path);
  },

  invalidateCompress(update){
    this._generation = (this._generation || 0) + 1;
    this.compressedResult = null;
    if (this._tempPaths) Array.from(this._tempPaths).forEach(this.discardTemp.bind(this));
    if (update !== false && !this._unloaded){
      this.setData({ actualKB: null, ok: null, tries: 0, actualText: "", resultText: "",
        adviceText: "", triesText: "", resultPath: "", compressError: "", compressing: false });
    }
  },

  onTargetKB(e){
    this.invalidateCompress();
    this.setData({ targetKB: e.detail.value,
      targetError: this.targetValid(e.detail.value) ? "" : i18n.ns("kit").img.targetInvalid });
  },

  /** 每次最多五档；保存的结果必须属于当前图片和目标。 */
  onTryCompress(){
    if (this._unloaded || !this.img || !this.data.imageReady || this.data.picking || this.data.saving || this.data.compressing) return;
    this.invalidateCompress();
    if (!this.targetValid(this.data.targetKB)){
      this.setData({ targetError: i18n.ns("kit").img.targetInvalid });
      return;
    }
    const self = this;
    const generation = this._generation;
    const source = this.img;
    const plan = kit.squeezePlan(Number(this.data.targetKB));
    const steps = plan.steps.slice(0, Math.min(5, plan.maxTries));
    const current = function(){ return !self._unloaded && self._generation === generation && self.img === source; };
    let tries = 0, best = null;
    this.setData({ compressing: true, targetError: "" });
    const step = function(){
      if (!current()) return;
      const quality = steps[tries++];
      self.setData({ tries: tries });
      self.draw();
      kitimg.exportWorkCanvas(self.canvas, "jpg", quality).then(function(path){
        if (!current()) return kitimg.releaseWorkFile(path);
        return Promise.all([self.fileSize(path).catch(() => 0), kitimg.getImageInfo(path).catch(() => null)]).then(function(values){
          self._tempPaths.add(path);
          if (!current()){ self.discardTemp(path); return; }
          if (!values[0] || !values[1]) throw new Error("invalidArtifact");
          const result = { path: path, bytes: values[0], width: values[1].w, height: values[1].h,
            quality: quality, tries: tries, generation: generation, targetKB: plan.targetKB };
          if (!best || result.bytes < best.bytes){
            if (best) self.discardTemp(best.path);
            best = result;
          } else self.discardTemp(path);
          if (best.bytes <= plan.targetKB * 1024 || tries >= steps.length){
            best.tries = tries;
            self.finishCompress(best);
          } else step();
        });
      }).catch(function(){
        if (!current()) return;
        self.invalidateCompress();
        self.setData({ tries: tries, compressError: i18n.ns("kit").img.compressError });
      });
    };
    step();
  },

  fileSize(path){
    return new Promise(function(resolve, reject){
      wx.getFileInfo({
        filePath: path,
        success: function(res){
          const bytes = res && res.size;
          if (typeof bytes !== "number" || !Number.isFinite(bytes) || bytes <= 0){ reject(new Error("invalidFileSize")); return; }
          resolve(bytes);
        },
        fail: reject
      });
    });
  },

  finishCompress(result){
    if (this._unloaded || result.generation !== this._generation) return;
    const L = i18n.ns("kit");
    const actual = Math.ceil(result.bytes / 1024 * 10) / 10;
    const ok = result.bytes <= result.targetKB * 1024;
    const w = Math.max(result.width, result.height);
    this.compressedResult = result;
    this.setData({
      actualKB: actual, ok: ok, tries: result.tries, resultPath: result.path, compressing: false,
      actualText: i18n.fmt(L.img.compressActual, { actual: actual, target: result.targetKB }),
      resultText: ok ? L.img.compressOk : i18n.fmt(L.img.compressFail, { target: result.targetKB }),
      adviceText: ok ? "" : i18n.fmt(L.img.compressClosest, { actual: actual, w: w, w2: Math.round(w * 0.7) }),
      triesText: i18n.fmt(L.img.compressTries, { n: result.tries })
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
    if (this._unloaded || !this.img || !this.data.imageReady || this.data.picking || this.data.compressing || this.data.saving) return;
    const compressed = this.data.mode === "compress";
    const result = this.compressedResult;
    const generation = this._generation;
    const current = function(){ return !self._unloaded && self._generation === generation; };
    if (compressed && (!result || result.generation !== generation)) return;
    this.setData({ saving: true });
    let output;
    if (compressed){
      this._savingPath = result.path;
      output = this.fileSize(result.path).then(function(bytes){
        if (!current() || self.compressedResult !== result) return null;
        if (bytes !== result.bytes) throw new Error("changedFile");
        return result.path;
      }).catch(function(){
        if (current()){
          self.invalidateCompress();
          self.setData({ compressError: L.img.compressRegenerate });
        }
        return null;
      });
    } else {
      const fmtIdx = this.data.mode === "resize" ? this.data.fmtIdx : 0;
      this.draw();
      output = kitimg.exportWorkCanvas(this.canvas, kit.OUTPUT_FORMATS[fmtIdx] || "jpg", 0.92).then(function(path){
        self._tempPaths.add(path);
        if (!current()){ self.discardTemp(path); return null; }
        return path;
      });
    }
    output.then(function(path){
      if (!path || !current()) return;
      self._savingPath = path;
      return kitimg.saveToAlbum(path).then(function(){
        if (current()) wx.showToast({ title: L.img.save, icon:"none" });
      });
    }).catch(function(err){
      if (!current()) return;
      const code = (err && err.message) || "";
      if (code === kitimg.ERR.NO_PERMISSION){
        wx.showModal({
          title: L.toast.noPermission, content: L.toast.goSetting, confirmText: L.toast.goSetting,
          success: function(res){ if (res.confirm && current()) kitimg.openSetting(); }
        });
      } else wx.showToast({ title: L.toast.saveFailed, icon:"none" });
    }).then(function(){
      const path = self._savingPath;
      self._savingPath = null;
      if (!self.compressedResult || self.compressedResult.path !== path) self.discardTemp(path);
      if (!self._unloaded) self.setData({ saving: false });
    });
  }
});
