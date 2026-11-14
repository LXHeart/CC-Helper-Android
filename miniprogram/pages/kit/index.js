/**
 * P8 百宝箱 · 目录页（`pages/kit/index`）
 * ============================================================================
 * - **一个工具 + 一张目录**：目录项是百宝箱**内部**的小工具，不占今日总览「模块」抽屉的入口位
 *   （prd.md KIT-B1）；本页是百宝箱的**唯一入口页**。
 * - 搜索：名称 / 说明 / 关键词三处命中（判据在 L1 `kit.searchItems`）。
 * - 占位项（`status:"planned"`）**可见但不可点**，只提示「正在开发中」。
 *
 * ⚠️ **文案全部走 i18n**（A5 断言：页面层零中文字面量）。
 * ⚠️ **搜索时隐藏推荐区**（F-01）：有搜索词时推荐位不参与结果。
 */
const kit = require("../../utils/kit.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

Page({
  data: {
    L: {},
    /** 分类 chips（第一项恒为「全部」）。 */
    cats: [],
    /** 当前分类 id。 */
    cat: "all",
    /** 搜索词。 */
    q: "",
    /** 命中的目录项。 */
    items: [],
    /** 推荐项（仅在无搜索词、分类为「全部」时显示）。 */
    recs: [],
    showRec: true,
    /** 空态。 */
    empty: false
  },

  onLoad(){
    this.setData({ L: i18n.ns("kit") });
  },

  onShow(){
    fmt.setNavTitle("kit.title");
    this.render();
  },

  /** 把 i18n 文案注入目录项（**逻辑层零中文** → 文案只能在页面层注入）。 */
  buildItems(){
    const L = i18n.ns("kit");
    return kit.KIT_ITEMS.map(function(it){
      const t = L.items[it.id] || { name:"", desc:"", kw:[] };
      return {
        id: it.id,
        cat: it.cat,
        route: it.route,
        mode: it.mode,
        status: it.status,
        name: t.name,
        desc: t.desc,
        kw: t.kw || []
      };
    });
  },

  render(){
    const L = i18n.ns("kit");
    const list = this.buildItems();
    const q = this.data.q || "";
    const cat = this.data.cat || "all";
    const items = kit.searchItems(list, q, cat);
    const showRec = cat === "all" && !String(q).trim();
    const recs = showRec ? kit.recommendedItems(list, 6) : [];
    this.setData({
      L: L,
      cats: [{ id:"all", name: L.catAll }].concat(kit.CATS.map(function(c){
        return { id: c, name: L.cats[c] || c };
      })),
      items: items.map(function(x){
        return {
          id: x.id, name: x.name, desc: x.desc,
          planned: x.status !== "live"
        };
      }),
      recs: recs.map(function(x){
        return { id: x.id, name: x.name, desc: x.desc };
      }),
      showRec: showRec,
      empty: items.length === 0
    });
  },

  onSearch(e){
    this.setData({ q: e.detail.value });
    this.render();
  },

  onCat(e){
    this.setData({ cat: e.currentTarget.dataset.id });
    this.render();
  },

  onClear(){
    this.setData({ q: "" });
    this.render();
  },

  onShowAll(){
    this.setData({ q: "", cat: "all" });
    this.render();
  },

  /** 打开一个目录项（占位项不可点）。 */
  onOpen(e){
    const id = e.currentTarget.dataset.id;
    const it = kit.findItem(id);
    if (!it) return;
    const L = i18n.ns("kit");
    if (it.status !== "live" || !it.route){
      // ⚠️ 占位项：**只提示，不跳页**（一个点了没反应的入口 = 用户眼中的故障）。
      const t = L.items[it.id] || { name: id };
      wx.showToast({ title: i18n.fmt(L.plannedToast, { name: t.name }), icon: "none" });
      return;
    }
    wx.navigateTo({ url: "/pages/kit/" + it.route + "?mode=" + it.mode });
  },

  /** 推荐区点击。 */
  onOpenRec(e){
    this.onOpen(e);
  }
});
