/**
 * P8 百宝箱 · 拼豆图纸页（`pages/kit/beads`）
 * ============================================================================
 * - 照片 → 拼豆图纸（**Mard 221 色色号**）+ 用料清单（每色颗数）。
 * - 判据一律走 L1（`utils/kit.js`）：`beadGridSize`（图纸格数几何）/
 *   `beadPattern`（采样 + 最近色 + 用色收敛）/ `BEAD_PALETTE`（色卡）。
 *   （页面层不得另写一份格数算法或另一份配色表 → 两份 = 两套真相。）
 *
 * ⚠️ **色号是「Mard」这一套**（A~M 九系 221 色）—— 拼豆色号**跟品牌走**
 *   （Perler 用 P…、Hama 用 H…）→ 界面必须说清是哪家的色号，
 *   否则用户拿 Perler 豆子照着 Mard 色号去买 → 买不到 = 界面说谎。
 * ⚠️ **不报「成品物理尺寸」**：珠径有 2.6 / 5 / 10mm 三档，各来源对 Mard 属哪一档
 *   说法不一 → 只报「格数」与「颗数」，打印按格子对照豆板（每 5/10 格画加粗线）。
 * ⚠️ **先缩放到采样尺寸再逐像素处理**（r42 教训：原图动辄千万像素 → 会卡住界面）。
 * ⚠️ **用色数超限且合并不了 → 如实上报**（不许假装成功）。
 * ⚠️ **文案全部走 i18n**（A5 断言：页面层零中文字面量）。
 */
const kit = require("../../utils/kit.js");
const kitimg = require("../../utils/kit-img.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

/** 预览画布的最大显示宽度（px）—— 真机按屏幕宽自适应，这里给个上限。 */
const PREVIEW_MAX_W = 320;

/** 图纸上**一格豆**的画布边长（px）。 */
const CELL = 20;

/** 每隔几格画一条粗线（数格子用；行业惯例：每 5 格 / 每 10 格）。 */
const GRID_EVERY = 5;
const GRID_EVERY_BOLD = 10;

Page({
  data: {
    L: {},
    /** 已选图。 */
    hasImg: false,
    origText: "",
    /** —— 板型（格数）—— */
    boards: [], boardIdx: 2,
    /** —— 用色上限 —— */
    maxColors: "20",
    /** —— 结果 —— */
    hasResult: false,
    canvasW: 0, canvasH: 0,
    sizeText: "", colorText: "", mergedText: "", excessText: "",
    /** 用料清单（色号 + 色块 + 颗数）。 */
    legend: []
  },

  onLoad(){
    const L = i18n.ns("kit");
    this.setData({
      L: L,
      // ⚠️ **板型名是「格数」（纯数字）→ 不需要 i18n**；显示名在页面层拼。
      boards: kit.BEAD_BOARDS.map(function(b){
        return { id: b.id, cols: b.cols, rows: b.rows };
      }),
      maxColors: String(kit.BEAD_DEFAULT_MAX_COLORS)
    });
  },

  onReady(){ this.initCanvas(); },

  onShow(){
    fmt.setNavTitle("kit.items.beads.name");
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
      self.pat = null;
      self.setData({
        hasImg: true,
        hasResult: false,
        legend: [],
        origText: i18n.fmt(L.img.original, { w: it.w, h: it.h })
      });
      self.decodeAndBuild();
    }).catch(function(err){
      const code = (err && err.message) || "";
      // ⚠️ **用户取消不是错误** → 静默回到空态，不弹提示。
      if (code === kitimg.ERR.PICK_CANCEL) return;
      const L = i18n.ns("kit");
      if (code === kitimg.ERR.UNSUPPORTED){ wx.showToast({ title: L.toast.unsupported, icon:"none" }); return; }
      wx.showToast({ title: L.toast.pickFailed, icon:"none" });
    });
  },

  decodeAndBuild(){
    const self = this;
    const decode = function(){
      kitimg.decode(self.canvas, self.img.path).then(function(d){
        self.img.img = d.img;
        self.img.w = d.img.width || self.img.w;
        self.img.h = d.img.height || self.img.h;
        self.build();
      }).catch(function(){
        wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
      });
    };
    // ⚠️ **首次选图时画布还不存在**（它在 `wx:else` 分支里）→ 必须**等画布就绪后再解码**。
    if (!this.canvas){
      this.initCanvas(function(ok){
        if (ok) decode();
        else wx.showToast({ title: i18n.ns("kit").toast.pickFailed, icon:"none" });
      });
      return;
    }
    decode();
  },

  /* ---------------- 生成图纸 ---------------- */

  /** 当前选中的板型。 */
  curBoard(){ return this.data.boards[this.data.boardIdx] || null; },

  /**
   * 全流程：原图 → **缩放到采样尺寸** → 读像素 → L1 生成图纸 → 渲染。
   * ⚠️ **同一个画布分两个阶段用**（设 `canvas.width` 会清空画布 → 可安全复用）：
   *   阶段 A：尺寸 = 格数 × 采样块 → 画原图（cover）→ 读像素；
   *   阶段 B：尺寸 = 格数 × 格宽 → 画图纸。
   */
  build(){
    if (!this.ctx || !this.img || !this.img.img) return;
    const L = i18n.ns("kit");
    const board = this.curBoard();
    if (!board) return;
    // —— 格数几何走 L1（页面不得自己算）——
    const g = kit.beadGridSize(this.img.w, this.img.h, board.cols);
    if (!g){ wx.showToast({ title: L.toast.pickFailed, icon:"none" }); return; }
    const block = kit.BEAD_SAMPLE_BLOCK;
    const sw = g.cols * block, sh = g.rows * block;
    // —— 阶段 A：缩放到采样尺寸 ——
    const cv = this.canvas;
    cv.width = sw; cv.height = sh;
    const ctx = this.ctx;
    ctx.clearRect(0, 0, sw, sh);
    const rect = kit.coverRect(this.img.w, this.img.h, sw, sh);
    kitimg.drawCropped(ctx, this.img.img, 0, 0, sw, sh, rect);
    const px = kitimg.readPixels(ctx, sw, sh);
    if (!px){ wx.showToast({ title: L.toast.pickFailed, icon:"none" }); return; }
    // ⚠️ **用色上限的归一化走 L1**（`beadColorLimit`：区间常量 + 「清空 → 回落到默认」
    //   的判据都在 L1）—— ⚠️ **页面不得自己夹**：
    //   - **清空输入** → `Number("")` = 0 → 若直接传下去，L1 只夹到 **1 色** → 整张图塌成一个色；
    //   - 填 3 → 按 4（下限）；填 100 → 按 60（上限）；非数字 → 默认 20。
    const limit = kit.beadColorLimit(this.data.maxColors);
    const pat = kit.beadPattern(px.data, px.w, px.h, {
      cols: g.cols,
      rows: g.rows,
      block: block,
      maxColors: limit
    });
    if (!pat){ wx.showToast({ title: L.toast.pickFailed, icon:"none" }); return; }
    this.pat = pat;
    this.drawPattern();
    this.setData({
      hasResult: true,
      // ⚠️ **输入框回填「实际生效的值」**（填 100 → 实际按 60 跑 → 框里必须显示 60，
      //   否则用户以为按 100 跑了 = 界面说谎）。
      maxColors: String(limit),
      sizeText: i18n.fmt(L.beads.sizeText, { cols: pat.cols, rows: pat.rows, total: pat.total }),
      colorText: i18n.fmt(L.beads.colorText, { n: pat.colorCount }),
      mergedText: pat.merged ? i18n.fmt(L.beads.mergedText, { n: pat.merged }) : "",
      // ⚠️ **合并不了就说合并不了**（不许假装成功）。
      excessText: pat.excess ? i18n.fmt(L.beads.excessText, { n: pat.excess }) : "",
      legend: pat.legend.map(function(l){
        const sname = (L.beads.series[l.s] || l.s);
        return {
          code: l.id,
          hex: "#" + l.hex,
          count: l.count,
          sname: sname,
          // ⚠️ **图例文案走 i18n**（页面不得自己拼「色号 · 颗数」→ 拼写漂移 + 占位符守卫抓不到）
          text: i18n.fmt(L.beads.legendSeries, { code: l.id, series: sname, n: l.count })
        };
      })
    });
  },

  /** 阶段 B：把图纸画到画布（每格一色 + 每 5/10 格画粗线，便于数格）。 */
  drawPattern(){
    const pat = this.pat;
    if (!pat || !this.ctx) return;
    const w = pat.cols * CELL, h = pat.rows * CELL;
    const cv = this.canvas;
    cv.width = w; cv.height = h;
    const ctx = this.ctx;
    ctx.fillStyle = "#FFFFFF";
    ctx.fillRect(0, 0, w, h);
    for (let y = 0; y < pat.rows; y++){
      for (let x = 0; x < pat.cols; x++){
        const idx = pat.cells[y * pat.cols + x];
        if (idx < 0) continue;
        const p = kit.BEAD_PALETTE[idx];
        if (!p) continue;
        ctx.fillStyle = "#" + p.hex;
        ctx.fillRect(x * CELL, y * CELL, CELL, CELL);
      }
    }
    this.drawGrid(ctx, pat.cols, pat.rows, w, h);
    const scale = Math.min(1, PREVIEW_MAX_W / w);
    this.setData({ canvasW: Math.round(w * scale), canvasH: Math.round(h * scale) });
  },

  /** 网格线：每格细线、每 5 格粗线、每 10 格更粗（数格子用）。 */
  drawGrid(ctx, cols, rows, w, h){
    const line = function(color, width, every){
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      for (let x = 0; x <= cols; x += every){
        if (every === 1 && x === cols) continue;
        const px = x * CELL + 0.5;
        ctx.beginPath(); ctx.moveTo(px, 0); ctx.lineTo(px, h); ctx.stroke();
      }
      for (let y = 0; y <= rows; y += every){
        if (every === 1 && y === rows) continue;
        const py = y * CELL + 0.5;
        ctx.beginPath(); ctx.moveTo(0, py); ctx.lineTo(w, py); ctx.stroke();
      }
    };
    line("rgba(0,0,0,0.18)", 1, 1);
    line("rgba(0,0,0,0.45)", 2, GRID_EVERY);
    line("rgba(0,0,0,0.75)", 3, GRID_EVERY_BOLD);
  },

  /* ---------------- 交互 ---------------- */

  onBoard(e){
    const idx = Number(e.currentTarget.dataset.idx);
    if (isNaN(idx)) return;
    this.setData({ boardIdx: idx });
    if (this.img && this.img.img) this.build();
  },

  onMaxColors(e){
    this.setData({ maxColors: e.detail.value });
  },

  onRun(){
    this.build();
  },

  /* ---------------- 导出 ---------------- */

  onSave(){
    const self = this;
    const L = i18n.ns("kit");
    if (!this.pat){ wx.showToast({ title: L.beads.needImg, icon:"none" }); return; }
    this.drawForExport();
    kitimg.exportCanvas(this.canvas, "png", 1).then(function(path){
      return kitimg.saveToAlbum(path);
    }).then(function(){
      wx.showToast({ title: L.beads.save, icon:"none" });
      // ⚠️ **导出画布比预览高（图例在下）** → 导出后画回预览那张。
      self.drawPattern();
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
        self.drawPattern();
        return;
      }
      wx.showToast({ title: L.toast.saveFailed, icon:"none" });
      self.drawPattern();
    });
  },

  /**
   * 导出用的画布：**图纸 + 用料清单**（色块 + 色号 + 颗数）纵向排。
   * ⚠️ 清单宽度不够就**换行**（色数上限 60 → 必须能排下）。
   */
  drawForExport(){
    const pat = this.pat;
    if (!pat || !this.ctx) return;
    const L = i18n.ns("kit");
    const w = pat.cols * CELL, h = pat.rows * CELL;
    const LEG = 34, SW = 26, PAD = 10;
    const perRow = Math.max(1, Math.floor((w - PAD * 2) / (SW + 60)));
    const rows = Math.ceil(pat.legend.length / perRow);
    const legendH = rows * LEG + PAD * 2;
    const cv = this.canvas;
    cv.width = w; cv.height = h + legendH;
    const ctx = this.ctx;
    ctx.fillStyle = "#FFFFFF";
    ctx.fillRect(0, 0, w, h + legendH);
    for (let y = 0; y < pat.rows; y++){
      for (let x = 0; x < pat.cols; x++){
        const idx = pat.cells[y * pat.cols + x];
        if (idx < 0) continue;
        const p = kit.BEAD_PALETTE[idx];
        if (!p) continue;
        ctx.fillStyle = "#" + p.hex;
        ctx.fillRect(x * CELL, y * CELL, CELL, CELL);
      }
    }
    this.drawGrid(ctx, pat.cols, pat.rows, w, h);
    // —— 用料清单 ——
    ctx.fillStyle = "#29251f";
    ctx.font = "13px sans-serif";
    ctx.textBaseline = "middle";
    for (let i = 0; i < pat.legend.length; i++){
      const l = pat.legend[i];
      const col = i % perRow, row = Math.floor(i / perRow);
      const x = PAD + col * (SW + 60), y = h + PAD + row * LEG;
      ctx.fillStyle = "#" + l.hex;
      ctx.fillRect(x, y - SW / 2, SW, SW);
      ctx.strokeStyle = "rgba(0,0,0,0.35)";
      ctx.lineWidth = 1;
      ctx.strokeRect(x + 0.5, y - SW / 2 + 0.5, SW, SW);
      ctx.fillStyle = "#29251f";
      // ⚠️ **导出图的清单文案也走 i18n**（页面不得自己拼「色号 x 颗数」）
      ctx.fillText(i18n.fmt(L.beads.legendItem, { code: l.id, n: l.count }), x + SW + 6, y);
    }
  }
});
