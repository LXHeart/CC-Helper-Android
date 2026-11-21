/**
 * P8 百宝箱 · 证件照页（`pages/kit/photo`）—— 换底色 / 相纸排版打印
 * ============================================================================
 * - 两个工具**共用一个页面**，靠 `mode` 切换（`?mode=bgcolor|print`）。
 * - 判据一律走 L1（`utils/kit.js`）：尺寸表 / 相纸表 / 色板 / mm→px 换算 /
 *   **背景色估计** / **底色替换（含羽化带）** / **cover 裁切** / **相纸排版几何**。
 *   （页面层不得另写一份 → 两份 = 两套真相。）
 *
 * ⚠️ **只做「纯色背景 → 目标色」的替换，不做人像抠图**：
 *   人像分割要模型（拖后端 or 把大模型塞进包）→ 与零后端铁律冲突。
 *   「在纯色墙/布前拍 → 把那片底色换成证件底色」是纯像素计算，本地就能做完。
 * ⚠️ **替换比例过低必须诚实提示**（不许假装成功）→ 判据用 L1 的 `PHOTO_BG_MIN_RATIO`。
 * ⚠️ **证件照必须 cover 裁切、不能拉伸**（拉伸 = 人变形 = 证件照作废）。
 * ⚠️ **先缩放到目标尺寸再逐像素处理**（原图动辄千万像素 → 纯 JS 会卡住界面）。
 *
 * ⚠️ **文案全部走 i18n**（A5 断言：页面层零中文字面量）。
 */
const kit = require("../../utils/kit.js");
const kitimg = require("../../utils/kit-img.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

/** 预览画布的最大显示宽度（px）—— 真机按屏幕宽自适应，这里给个上限。 */
const PREVIEW_MAX_W = 320;

/** mode → 目录项 id（导航标题走目录项的名字）。 */
const MODE_ITEM = { bgcolor: "photo", print: "printsheet" };

Page({
  data: {
    L: {},
    mode: "bgcolor",
    /** 已选图。 */
    hasImg: false,
    origText: "",
    /** 画布显示尺寸（px）—— 与导出分辨率无关。 */
    canvasW: 0, canvasH: 0,
    /** —— 证件照尺寸 —— */
    sizes: [], sizeIdx: 0,
    /** —— 底色 —— */
    colors: [], colorIdx: 0,
    tolerance: "32",
    /** —— 结果 —— */
    bgText: "", outText: "",
    ratioText: "", okText: "", warnText: "",
    /** —— 相纸 —— */
    papers: [], paperIdx: 0,
    sheetText: "", dpiText: ""
  },

  onLoad(options){
    const mode = (options && options.mode) === "print" ? "print" : "bgcolor";
    const L = i18n.ns("kit");
    this.setData({
      L: L,
      mode: mode,
      // ⚠️ **尺寸名 / 相纸名 / 底色名全在 i18n**（L1 层零中文）→ 名字在页面层注入。
      sizes: kit.PHOTO_SIZES.map(function(s){
        const px = kit.photoSizePx(s.id);
        return {
          id: s.id, name: L.photo.sizes[s.id] || s.id,
          mmw: s.mmW, mmh: s.mmH, w: px.w, h: px.h
        };
      }),
      colors: kit.PHOTO_COLORS.map(function(c){
        return { id: c.id, name: L.photo.colors[c.id] || c.id, r: c.r, g: c.g, b: c.b };
      }),
      papers: kit.PHOTO_PAPERS.map(function(p){
        return { id: p.id, name: L.photo.papers[p.id] || p.id, mmw: p.mmW, mmh: p.mmH };
      })
    });
  },

  onReady(){ this.initCanvas(); },

  onShow(){
    const item = MODE_ITEM[this.data.mode] || "photo";
    fmt.setNavTitle("kit.items." + item + ".name");
  },

  /**
   * 取 2d canvas 节点（**不用**废弃的 createCanvasContext）。
   * ⚠️ **画布在「已选图」分支里** —— 空态时页面里**根本没有 `#cv`** →
   *   首次选图时画布是**后来才出现**的，而 `createSelectorQuery` 是**异步**的 →
   *   `after` 回调用来把「解码」推迟到画布就绪之后（**否则解码不会执行 → 预览一片空白**）。
   * @param {?function(boolean)} after 画布就绪后的回调（参数 = 是否就绪）
   */
  initCanvas(after){
    const self = this;
    wx.createSelectorQuery().in(this).select("#cv").fields({ node:true, size:true }).exec(function(res){
      if (!res || !res[0] || !res[0].node){ if (after) after(false); return; }
      self.canvas = res[0].node;
      self.ctx = self.canvas.getContext("2d");
      if (self.img) self.render();
      if (after) after(true);
    });
  },

  /* ---------------- 选图 ---------------- */

  onPick(){
    const self = this;
    kitimg.pickImages(1).then(function(list){
      const it = list[0];
      if (!it) return;
      const L = i18n.ns("kit");
      self.img = { path: it.path, w: it.w, h: it.h, img: null };
      self.setData({
        hasImg: true,
        origText: i18n.fmt(L.img.original, { w: it.w, h: it.h })
      });
      self.decodeAndDraw();
    }).catch(function(err){
      const code = (err && err.message) || "";
      // ⚠️ **用户取消不是错误** → 静默回到空态，不弹提示。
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
        self.img.w = d.img.width || self.img.w;
        self.img.h = d.img.height || self.img.h;
        self.render();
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

  /* ---------------- 渲染（两个 mode 分开） ---------------- */

  render(){
    if (this.data.mode === "print") this.renderSheet();
    else this.renderPhoto();
  },

  /** 当前选中的尺寸 / 底色 / 相纸。 */
  curSize(){ return this.data.sizes[this.data.sizeIdx] || null; },
  curColor(){ return this.data.colors[this.data.colorIdx] || null; },
  curPaper(){ return this.data.papers[this.data.paperIdx] || null; },

  /** 换底色模式：把原图 **cover 裁切**（不拉伸）到证件照尺寸后画上画布。 */
  renderPhoto(){
    if (!this.ctx || !this.img || !this.img.img) return;
    const L = i18n.ns("kit");
    const s = this.curSize();
    if (!s) return;
    const cv = this.canvas;
    cv.width = s.w;
    cv.height = s.h;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, s.w, s.h);
    const rect = kit.coverRect(this.img.w, this.img.h, s.w, s.h);
    kitimg.drawCropped(ctx, this.img.img, 0, 0, s.w, s.h, rect);
    // 预览按显示宽度缩放（**不改变导出分辨率**）。
    const scale = Math.min(1, PREVIEW_MAX_W / s.w);
    this.setData({
      canvasW: Math.round(s.w * scale),
      canvasH: Math.round(s.h * scale),
      outText: i18n.fmt(L.photo.outText, {
        mmw: s.mmw, mmh: s.mmh, w: s.w, h: s.h, dpi: kit.PHOTO_DPI
      }),
      bgText: "", ratioText: "", okText: "", warnText: ""
    });
    this.analyzeBg();
  },

  /** 估计背景色（四边中位色）→ 显示给用户看「我们认为背景是这个颜色」。 */
  analyzeBg(){
    const L = i18n.ns("kit");
    const s = this.curSize();
    if (!s || !this.ctx) return;
    const px = kitimg.readPixels(this.ctx, s.w, s.h);
    if (!px){ this.setData({ bgText: "" }); return; }
    const bg = kit.estimateBackground(px.data, px.w, px.h);
    if (!bg){ this.setData({ bgText: "" }); return; }
    this.setData({ bgText: i18n.fmt(L.photo.bgText, { r: bg.r, g: bg.g, b: bg.b }) });
  },

  /** 换底色：读像素 → 按估计背景色替换 → 写回画布 → **如实报告替换比例**。 */
  applyColor(){
    if (!this.ctx || !this.img || !this.img.img) return;
    const L = i18n.ns("kit");
    const s = this.curSize();
    const c = this.curColor();
    if (!s || !c) return;
    // ⚠️ **先从原图重画**（画布上可能已经是上一次换过色的结果 → 必须重来一遍）。
    const ctx = this.ctx;
    const rect = kit.coverRect(this.img.w, this.img.h, s.w, s.h);
    ctx.clearRect(0, 0, s.w, s.h);
    kitimg.drawCropped(ctx, this.img.img, 0, 0, s.w, s.h, rect);
    const px = kitimg.readPixels(ctx, s.w, s.h);
    if (!px){ wx.showToast({ title: L.toast.pickFailed, icon:"none" }); return; }
    const bg = kit.estimateBackground(px.data, px.w, px.h);
    if (!bg){ wx.showToast({ title: L.toast.pickFailed, icon:"none" }); return; }
    const tol = Number(this.data.tolerance);
    const res = kit.replaceBackground(px.data, px.w, px.h, {
      from: bg,
      to: { r: c.r, g: c.g, b: c.b },
      tolerance: isFinite(tol) ? tol : 32
    });
    if (!res){ wx.showToast({ title: L.toast.pickFailed, icon:"none" }); return; }
    if (!kitimg.writePixels(ctx, px.data, s.w, s.h)){
      wx.showToast({ title: L.toast.exportFailed, icon:"none" });
      return;
    }
    // ⚠️ **比例过低必须说**（背景可能不是纯色 → 换出来的效果不干净）。
    const pct = Math.round(res.ratio * 1000) / 10;
    const low = res.ratio < kit.PHOTO_BG_MIN_RATIO;
    this.setData({
      bgText: i18n.fmt(L.photo.bgText, { r: bg.r, g: bg.g, b: bg.b }),
      ratioText: i18n.fmt(L.photo.ratioText, { pct: pct, replaced: res.replaced, total: res.total }),
      okText: low ? "" : i18n.fmt(L.photo.okText, { color: c.name }),
      warnText: low ? L.photo.lowRatio : ""
    });
  },

  /** 排版模式：把同一张底片按行列排到相纸上，并画出裁切线。 */
  renderSheet(){
    if (!this.ctx || !this.img || !this.img.img) return;
    const L = i18n.ns("kit");
    const s = this.curSize();
    const p = this.curPaper();
    if (!s || !p) return;
    const plan = kit.photoSheetPlan({ paperId: p.id, photoId: s.id });
    if (!plan) return;
    const cv = this.canvas;
    cv.width = plan.sheetW;
    cv.height = plan.sheetH;
    const ctx = this.ctx;
    ctx.fillStyle = "#FFFFFF";
    ctx.fillRect(0, 0, plan.sheetW, plan.sheetH);
    for (const it of plan.items){
      const rect = kit.coverRect(this.img.w, this.img.h, it.w, it.h);
      kitimg.drawCropped(ctx, this.img.img, it.x, it.y, it.w, it.h, rect);
    }
    // ⚠️ **裁切线 2px**（导出 150dpi → 2px ≈ 0.34mm → 打印后看得见）。
    ctx.strokeStyle = "rgba(0,0,0,.35)";
    ctx.lineWidth = 2;
    for (const c of plan.cuts){
      ctx.strokeRect(c.x1, c.y1, c.x2 - c.x1, c.y2 - c.y1);
    }
    const scale = Math.min(1, PREVIEW_MAX_W / plan.sheetW);
    this.setData({
      canvasW: Math.round(plan.sheetW * scale),
      canvasH: Math.round(plan.sheetH * scale),
      sheetText: i18n.fmt(L.photo.paperText, {
        paper: p.name, cols: plan.cols, rows: plan.rows, count: plan.count
      }),
      dpiText: i18n.fmt(L.photo.dpiText, { dpi: plan.dpi })
    });
  },

  /* ---------------- 交互 ---------------- */

  onSize(e){
    const idx = Number(e.currentTarget.dataset.idx);
    if (isNaN(idx)) return;
    this.setData({ sizeIdx: idx });
    this.render();
  },

  onColor(e){
    const idx = Number(e.currentTarget.dataset.idx);
    if (isNaN(idx)) return;
    this.setData({ colorIdx: idx });
    if (this.data.hasImg) this.applyColor();
  },

  onTolerance(e){
    this.setData({ tolerance: e.detail.value });
  },

  onPaper(e){
    const idx = Number(e.currentTarget.dataset.idx);
    if (isNaN(idx)) return;
    this.setData({ paperIdx: idx });
    this.render();
  },

  onApply(){
    this.applyColor();
  },

  /* ---------------- 导出 ---------------- */

  onSave(){
    const self = this;
    const L = i18n.ns("kit");
    if (!this.img){ wx.showToast({ title: L.photo.needImg, icon:"none" }); return; }
    // ⚠️ 换底色模式下**导出前先按当前底色换一遍** → 存出来的图和界面上的选择一致。
    if (this.data.mode === "bgcolor") this.applyColor();
    else this.renderSheet();
    kitimg.exportCanvas(this.canvas, "jpg", 0.92).then(function(path){
      return kitimg.saveToAlbum(path);
    }).then(function(){
      wx.showToast({ title: L.photo.save, icon:"none" });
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
