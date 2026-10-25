/**
 * P8 百宝箱 · 拼图页（`pages/kit/collage`）—— 九宫格切图 / 长图拼接
 * ============================================================================
 * - 两个工具**共用一个页面**，靠 `mode` 切换（`?mode=grid|stitch`）。
 * - **全程本地**：解码 / 切分 / 拼接都在 canvas 2d 里完成，零出网、零识别通道。
 * - 几何判据一律走 L1（`utils/kit.js`）：等分切分（余数像素分给靠前的格子）、
 *   拼接计划（统一宽度 + 间距 + 总高上限）→ 页面层不另写一份。
 *
 * ⚠️ **文案全部走 i18n**（A5 断言：页面层零中文字面量）。
 * ⚠️ **导出宽度有上限**（640px）：长图按像素预算封顶，避免手机上分配过大内存。
 */
const kit = require("../../utils/kit.js");
const kitimg = require("../../utils/kit-img.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

/** 拼接导出的最大宽度（px）—— 防止 8000px 高的画布在手机上分配过大的内存。 */
const EXPORT_MAX_W = 640;
/** 预览画布最大显示宽度（px）。 */
const PREVIEW_MAX_W = 260;

Page({
  data: {
    L: {},
    mode: "grid",
    hasImg: false,
    /** 九宫格：格子数。 */
    cols: 3,
    colOpts: [2, 3, 4],
    /** 拼接：已选图列表。 */
    imgs: [],
    gapPx: 0,
    gapOpts: [0, 10, 20, 40],
    stitchWidth: 0,
    /** 预览画布显示尺寸。 */
    canvasW: 0, canvasH: 0,
    countText: ""
  },

  onLoad(options){
    const mode = (options && options.mode) || "grid";
    this.setData({ L: i18n.ns("kit"), mode: mode });
  },

  onReady(){ this.initCanvas(); },

  onShow(){
    fmt.setNavTitle("kit.items." + (this.data.mode || "grid") + ".name");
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
      if (self.imgs && self.imgs.length) self.drawStitch();
      else if (self.img) self.drawGrid();
      if (after) after(true);
    });
  },

  /* ---------------- 选图 ---------------- */

  onPick(){
    const self = this;
    const many = this.data.mode === "stitch";
    kitimg.pickImages(many ? 20 : 1).then(function(list){
      if (!list || !list.length) return;
      if (!many){
        const it = list[0];
        const fit = kit.fitWithin(it.w, it.h, kit.MAX_SIDE);
        self.img = { path: it.path, w: it.w, h: it.h, fit: fit };
        self.setData({ hasImg: true });
        self.decodeAndDraw();
        return;
      }
      const imgs = self.data.imgs.concat(list).slice(0, 20);
      const L = i18n.ns("kit");
      self.setData({
        imgs: imgs,
        countText: i18n.fmt(L.collage.count, { n: imgs.length })
      });
      self.decodeAll();
    }).catch(function(err){
      const code = (err && err.message) || "";
      if (code === kitimg.ERR.PICK_CANCEL) return;
      wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
    });
  },

  decodeAndDraw(){
    const self = this;
    const decode = function(){
      kitimg.decode(self.canvas, self.img.path).then(function(d){
        self.img.img = d.img;
        self.drawGrid();
      }).catch(function(){
        wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
      });
    };
    // ⚠️ **首次选图时画布还不存在**（它在条件分支里）→ 必须**等画布就绪后再解码**
    //   （旧写法 initCanvas 后直接 return → 解码根本没执行 → 预览一片空白）。
    if (!this.canvas){
      this.initCanvas(function(ok){
        if (ok) decode();
        else wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
      });
      return;
    }
    decode();
  },

  decodeAll(){
    const self = this;
    const decode = function(){
      Promise.all(self.data.imgs.map(function(it){
        return kitimg.decode(self.canvas, it.path).then(function(d){
          return { path: it.path, w: d.w, h: d.h, img: d.img };
        });
      })).then(function(list){
        self.imgs = list;
        self.setData({ stitchWidth: Math.min(EXPORT_MAX_W, list[0].w) });
        self.drawStitch();
      }).catch(function(){
        wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
      });
    };
    // ⚠️ 同上：**首次选图时画布还不存在** → 等画布就绪后再解码。
    if (!this.canvas){
      this.initCanvas(function(ok){
        if (ok) decode();
        else wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
      });
      return;
    }
    decode();
  },

  /* ---------------- 九宫格 ---------------- */

  onCols(e){
    this.setData({ cols: Number(e.currentTarget.dataset.v) });
    this.drawGrid();
  },

  /** 画预览：原图 + 格子边框 + 序号。 */
  drawGrid(){
    if (!this.ctx || !this.img || !this.img.img) return;
    const w = this.img.fit.w, h = this.img.fit.h;
    const cv = this.canvas;
    cv.width = w; cv.height = h;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, w, h);
    ctx.drawImage(this.img.img, 0, 0, w, h);
    const cells = kit.splitGrid(w, h, this.data.cols);
    if (cells){
      ctx.strokeStyle = "rgba(255,255,255,.95)";
      ctx.lineWidth = 2;
      ctx.fillStyle = "rgba(0,0,0,.55)";
      cells.forEach(function(c){
        ctx.strokeRect(c.x + 1, c.y + 1, c.w - 2, c.h - 2);
        ctx.font = "bold 14px sans-serif";
        ctx.fillText(String(c.index), c.x + 8, c.y + 22);
      });
    }
    const scale = Math.min(1, PREVIEW_MAX_W / w);
    this.setData({ canvasW: Math.round(w * scale), canvasH: Math.round(h * scale) });
  },

  /* ---------------- 长图拼接 ---------------- */

  onGap(e){
    this.setData({ gapPx: Number(e.currentTarget.dataset.v) });
    this.drawStitch();
  },

  onStitchWidth(e){
    this.setData({ stitchWidth: Number(e.detail.value) || 0 });
    this.drawStitch();
  },

  onMove(e){
    const i = Number(e.currentTarget.dataset.i);
    const dir = e.currentTarget.dataset.dir;
    const list = this.data.imgs.slice();
    const j = dir === "up" ? i - 1 : i + 1;
    if (j < 0 || j >= list.length) return;
    const tmp = list[i];
    list[i] = list[j];
    list[j] = tmp;
    this.setData({ imgs: list });
    this.drawStitch();
  },

  onRemove(e){
    const i = Number(e.currentTarget.dataset.i);
    const list = this.data.imgs.slice();
    list.splice(i, 1);
    const L = i18n.ns("kit");
    this.setData({
      imgs: list,
      countText: i18n.fmt(L.collage.count, { n: list.length })
    });
    this.drawStitch();
  },

  plan(){
    if (!this.imgs || !this.imgs.length) return null;
    return kit.stitchPlan(this.imgs.map(function(i){ return { w:i.w, h:i.h }; }), {
      gapPx: this.data.gapPx,
      width: this.data.stitchWidth || this.imgs[0].w
    });
  },

  drawStitch(){
    if (!this.ctx || !this.imgs || !this.imgs.length) return;
    const plan = this.plan();
    if (!plan) return;
    const w = plan.width, h = Math.min(plan.totalHeight, 4000);
    const cv = this.canvas;
    cv.width = w; cv.height = h;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = "#FFFFFF";
    ctx.fillRect(0, 0, w, h);
    plan.parts.forEach(function(p, i){
      const im = this.imgs[i];
      if (!im || !im.img) return;
      ctx.drawImage(im.img, 0, p.top, p.w, p.h);
    }, this);
    const scale = Math.min(1, PREVIEW_MAX_W / w);
    this.setData({ canvasW: Math.round(w * scale), canvasH: Math.round(h * scale) });
  },

  /* ---------------- 导出 ---------------- */

  onExport(){
    const self = this;
    const L = i18n.ns("kit");
    if (this.data.mode === "grid"){
      if (!this.img || !this.img.img){ return; }
      const cells = kit.splitGrid(this.img.fit.w, this.img.fit.h, this.data.cols);
      if (!cells) return;
      this.exportGrid(cells, 0);
      return;
    }
    // —— 拼接 ——
    const plan = this.plan();
    if (!plan) return;
    if (plan.overflow){
      wx.showToast({ title: L.collage.overflow, icon:"none" });
      return;
    }
    this.exportStitch(plan);
  },

  exportGrid(cells, idx){
    const self = this;
    const L = i18n.ns("kit");
    if (idx >= cells.length){
      // ⚠️ **r41 修**：此前写的是 `L.collage.export` —— **字典里没有这个键** → 标题是 `undefined`
      //   → 用户看到**空 toast**（还以为没导出成功）。按语义应说「没有可导出的内容」。
      wx.showToast({ title: L.toast.nothingToSave, icon:"none" });
      return;
    }
    const c = cells[idx];
    const cv = this.canvas;
    cv.width = c.w; cv.height = c.h;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, c.w, c.h);
    ctx.drawImage(this.img.img, c.x, c.y, c.w, c.h, 0, 0, c.w, c.h);
    kitimg.exportCanvas(cv, "png", 1).then(function(path){
      return kitimg.saveToAlbum(path);
    }).then(function(){
      self.exportGrid(cells, idx + 1);
    }).catch(function(err){
      const code = (err && err.message) || "";
      if (code === kitimg.ERR.NO_PERMISSION){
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
  },

  exportStitch(plan){
    const self = this;
    const L = i18n.ns("kit");
    const w = Math.min(EXPORT_MAX_W, plan.width);
    const scale = w / plan.width;
    const h = Math.max(1, Math.round(plan.totalHeight * scale));
    const cv = this.canvas;
    cv.width = w; cv.height = h;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = "#FFFFFF";
    ctx.fillRect(0, 0, w, h);
    plan.parts.forEach(function(p, i){
      const im = self.imgs[i];
      if (!im || !im.img) return;
      ctx.drawImage(im.img, 0, Math.round(p.top * scale), p.w, Math.round(p.h * scale));
    });
    kitimg.exportCanvas(cv, "png", 1).then(function(path){
      return kitimg.saveToAlbum(path);
    }).then(function(){
      // ⚠️ **r41 修**：同上，此前是 `L.collage.export`（字典里没有）→ 空 toast。
      //   存相册成功 → 与图片页同一口径（`L.img.save` = 「保存到相册」）。
      wx.showToast({ title: L.img.save, icon:"none" });
    }).catch(function(err){
      const code = (err && err.message) || "";
      if (code === kitimg.ERR.NO_PERMISSION){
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
