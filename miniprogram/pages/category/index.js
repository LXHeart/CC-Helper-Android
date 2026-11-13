/**
 * P5 分类管理（PRD §5.4）
 * ============================================================================
 * - 默认三类（化妆品 / 食品 / 药品）：**不可删除、名称不可改**；
 * - 自定义分类：可重命名、可删除；**分类下有物品时禁止删除**，
 *   toast「该分类下还有 N 件物品，无法删除」（逐字，§5.4 / DoD 8）。
 *
 * ⚠️ **判据只用 L1 的 `canDeleteCategory`**（§7.1 / §5.4 唯一一份）。
 * ⚠️ **写盘失败不跳页、不谎报「已删除」**（DoD 60）。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
// ⚠️ **必须 require** —— `onShow` 里用 `fmt.setNavTitle()`（设置导航栏标题）。
//   漏了它 → `fmt is not defined` → **onShow 抛异常 → 分类管理页整页渲染不出来**
//   （实测 L2 抓到的真 bug：不报错、不崩溃，只是页面一直是白的）。
const fmt = require("../../utils/format.js");
const i18n = require("../../i18n/index.js");

Page({
  data: {
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 改法 2 / 判据 D-1 D-4 D-6）：
     *   读盘失败**必须**显示独立错误态，**不许**落进任何空态分支
     *   （对用户说「还没有」= 谎报 = 用户以为是自己没记过）。
     */
    loadError: false,
    L: {},
    /** 分类列表。 */
    cats: [],
    /** 新建 / 重命名的内联输入。 */
    editing: false,
    editingId: "",
    inputName: ""
  },

  onLoad(){
    this.setData({ L: i18n.ns("category") });
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  onShow(){
    fmt.setNavTitle("category.title");
    // ⚠️ **不再有「取 TabBar 实例」的页面 API**（AS-1 方案 A · D-213）：全仓已无 tab 页 → 框架不再挂载 TabBar
    //   → 原来的「隐藏底栏」是**空操作** → 直接删（分类管理本就无底栏）。
    if (!getApp().globalData.ready) return;
    getApp().globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  /** ⚠️ **r39 · 重试**（判据 D-4：读盘失败态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const app = getApp();
    if (!app.globalData.ready){
      this.setData({ loading: false, loadError: true });
      return;
    }
    app.globalData.ready.then(() => this.render())
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(){
    const db = core.getDB();
    const L = i18n.ns("category");
    const cats = db.categories.slice().sort(function(a, b){
      // 默认三类固定在前；自定义按创建时间倒序（§5.4）
      if (!!a.def !== !!b.def) return a.def ? -1 : 1;
      if (a.def) return (a.order || 0) - (b.order || 0);
      return (b.order || 0) - (a.order || 0);
    }).map(function(c){
      const n = db.items.filter(function(x){ return x.cat === c.id; }).length;
      return {
        id: c.id,
        name: c.name,
        def: !!c.def,
        count: n,
        countText: i18n.fmt(L.countSuffix, { n: n }),
        defBadge: L.defBadge,
        renameBtn: L.renameBtn,
        deleteBtn: L.deleteBtn
      };
    });
    this.setData({ loading: false, cats: cats });
  },

  onOpenNew(){
    this.setData({ editing: true, editingId: "", inputName: "" });
  },

  onStartRename(e){
    const id = e.currentTarget.dataset.id;
    const c = core.getDB().categories.filter(function(x){ return x.id === id; }, this)[0];
    if (!c || c.def) return;                     // 默认分类名称不可改
    this.setData({ editing: true, editingId: id, inputName: c.name || "" });
  },

  onInput(e){
    this.setData({ inputName: e.detail.value });
  },

  onCancel(){
    this.setData({ editing: false, editingId: "", inputName: "" });
  },

  onConfirm(){
    const L = i18n.ns("category");
    const name = (this.data.inputName || "").trim();
    if (!name){ wx.showToast({ title: L.nameEmpty, icon: "none" }); return; }
    if (name.length > 10){ wx.showToast({ title: L.nameTooLong, icon: "none" }); return; }
    const self = this;
    const editingId = this.data.editingId;

    if (!editingId){
      // —— 新建 ——
      const db = core.getDB();
      if (db.categories.some(function(c){ return c.name === name; })){
        wx.showToast({ title: L.nameDup, icon: "none" }); return;
      }
      const id = "c_" + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
      storage.commit(function(){
        const d = core.getDB();
        d.categories = d.categories.concat([{ id: id, name: name, def: false, order: d.categories.length + 1 }]);
        return storage.save(d);
      }, function(){ return i18n.fmt(L.created, { name: name }); })
        .then(function(ok){ if (ok){ self.setData({ editing: false, editingId: "", inputName: "" }); self.render(); } });
      return;
    }

    // —— 重命名 ——
    // ⚠️ **重命名同样要查重**（r37 修）—— 新建有 `nameDup` 检查而重命名没有 →
    //   可把 B 改成与 A 同名 → 列表 / chips 出现两个同名分类，且此后新建该名字反而被拒。
    {
      const db = core.getDB();
      if (db.categories.some(function(c){ return c.name === name && c.id !== editingId; })){
        wx.showToast({ title: L.nameDup, icon: "none" }); return;
      }
    }
    storage.commit(function(){
      const d = core.getDB();
      d.categories = d.categories.map(function(c){ return c.id === editingId ? Object.assign({}, c, { name: name }) : c; });
      return storage.save(d);
    }, function(){ return i18n.fmt(L.renamed, { name: name }); })
      .then(function(ok){ if (ok){ self.setData({ editing: false, editingId: "", inputName: "" }); self.render(); } });
  },

  onDelete(e){
    const id = e.currentTarget.dataset.id;
    const L = i18n.ns("category");
    const chk = core.canDeleteCategory(id);
    if (!chk.ok){
      // ⚠️ **逐字提示**（§5.4）：「该分类下还有 N 件物品，无法删除」
      //   → 文案**走 i18n 字典**（L1 的 `canDeleteCategory` 返回的是判定，不是文案）
      const db = core.getDB();
      const n = db.items.filter(function(x){ return x.cat === id; }).length;
      const msg = n > 0 ? i18n.fmt(L.hasItems, { n: n }) : L.defCannotDelete;
      wx.showToast({ title: msg, icon: "none" });
      return;
    }
    const self = this;
    const c = core.getDB().categories.filter(function(x){ return x.id === id; }, this)[0];
    wx.showModal({
      title: i18n.ns("common").confirmDeleteTitle,
      content: c ? c.name : "",
      confirmColor: "#a5463d",
      success: function(res){
        if (!res.confirm) return;
        storage.commit(function(){
          const d = core.getDB();
          d.categories = d.categories.filter(function(x){ return x.id !== id; });
          // ⚠️ **悬空引用清理（CR-010）**：分类删了，但 `lastCategory`（连续录入预填）与
          //   `lastShelfByCat[id]`（保质期建议）还指向它 → 下一次连续录入静默挂上已删分类。
          //   「分类下有物品不可删」挡住了物品侧，挡不住这两份**引用缓存** → 删除时一并清。
          if (d.lastCategory === id) d.lastCategory = null;
          if (d.lastShelfByCat && d.lastShelfByCat[id]){
            d.lastShelfByCat = Object.assign({}, d.lastShelfByCat);
            delete d.lastShelfByCat[id];
          }
          return storage.save(d);
        }, function(){ return i18n.fmt(L.deleted, { name: c ? c.name : "" }); })
          .then(function(ok){ if (ok) self.render(); });
      }
    });
  }
});
