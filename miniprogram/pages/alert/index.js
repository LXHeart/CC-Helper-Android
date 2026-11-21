/**
 * P6 提醒中心（PRD §5.6）
 * ============================================================================
 * **三层口径，各司其职、不得互相冒充**：
 * | 层 | 口径 | 跟随分类筛选？ |
 * | --- | --- | --- |
 * | 首页统计卡 | 当前筛选下的状态概览 | **是** |
 * | 提醒中心 | **全局**「已到提醒档位且未被用户停止提醒」的物品 | **否** |
 * | 铃铛角标 | 提醒中心待处理条目数（与提醒中心**恒等**） | **否** |
 *
 * **「先别提醒」**：写 `item.ackAt`（**物品级**时间戳）→ 该物品到期前不再计入角标、
 *   不再出现在待处理列表，**但仍留在首页列表与三张统计卡里**。
 * **可撤销**：底部「已停止提醒（N 件）」分区可「恢复提醒」→ 清空 `ackAt`。
 * **终局提示**：被「先别提醒」的物品到期后给**一次**终局提示 → 写 `item.handledAt`
 *   → 此后不再出现在提醒中心、**不再计入任何统计卡**（含「已到期」卡）。
 *
 * ⚠️ **空态按原因分叉**（§5.6）：三种原因**不共用一句**「都在保质期内，安心」。
 */
const core = require("../../utils/core.js");
const storage = require("../../utils/storage.js");
const track = require("../../utils/track.js");
const fmt = require("../../utils/format.js");
const alerts = require("../../utils/alerts.js");
const i18n = require("../../i18n/index.js");

Page({
  data: {
    loading: true,
    /**
     * ⚠️ **r39 · 读盘失败态**（体验规范 §2.5 改法 2 / 判据 D-1 D-4 D-6）：
     *   读盘失败**必须**显示独立错误态，**不许**落进 `emptyKind` 任一分支
     *   （对用户说「没有需要提醒的物品」= 谎报 = 用户以为提醒坏了）。
     */
    loadError: false,
    L: {},
    /** 即将到期 / 已过期 两个分区。 */
    expiring: [],
    expired: [],
    /** 已停止提醒分区。 */
    muted: [],
    mutedTitle: "",
    /** 空态类型："" / normal / muted / notifyOff。 */
    emptyKind: "",
    emptyText: "",
    /** 终局提示（本次进入时新触发的）。 */
    finals: []
  },

  onLoad(){
    this.setData({ L: i18n.ns("alert") });
  },

  onShow(){
    this._visible = true;
    fmt.setNavTitle("alert.title");
    // ⚠️ **不再有「取 TabBar 实例」的页面 API**（AS-1 方案 A · D-213）：全仓已无 tab 页 → 框架不再挂载 TabBar
    //   → 原来的「隐藏底栏」是**空操作** → 直接删（提醒中心本就无底栏）。
    if (!getApp().globalData.ready) return;
    getApp().globalData.ready.then(() => { if (this._visible) this.render(); })
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  onHide(){ this._visible = false; this._scanVersion = (this._scanVersion || 0) + 1; },
  onUnload(){ this._visible = false; this._scanVersion = (this._scanVersion || 0) + 1; },

  /** ⚠️ **r39 · 重试**（判据 D-4：错误态必须有可点的「重试」元素）。 */
  onRetry(){
    this.setData({ loading: true, loadError: false });
    const app = getApp();

    return app.reloadData({ readOnly: true }).then(() => this.render(true))
      .catch(() => this.setData({ loading: false, loadError: true }));
  },

  render(readOnly){
    if (getApp().globalData.loadError){ this.setData({ loading: false, loadError: true }); return; }
    if (this.data.loadError) this.setData({ loadError: false });
    if (!readOnly){
      const version = this._scanVersion = (this._scanVersion || 0) + 1;
      alerts.scanAll((scan) => {
        if (this._visible === false || version !== this._scanVersion) return;
        try{
          this.render(true);
          if (scan.ok) this.showScanTips(scan);
        }catch(e){ this.setData({ loading: false, loadError: true }); }
      });
      return;
    }
    const db = core.getDB();
    const L = i18n.ns("alert");
    const U = i18n.ns("unit");
    const H = i18n.ns("home");

    const all = db.items.map(core.decorate);
    const unread = core.unreadAlerts();
    const byId = {};
    for (const it of unread) byId[it.id] = it;

    const mk = function(it){
      const dp = fmt.remainParts(it.days, U);
      return {
        id: it.id,
        name: it.name,
        catName: fmt.catName({ id: it.cat, name: it.catName }),
        num: dp.num,
        unit: dp.unit,
        status: it.status,
        statusLabel: H[fmt.statusKey(it.status)],
        bucket: core.alertBucket(it.days, db.threshold),
        ackBtn: L.ackBtn
      };
    };
    const expiring = unread.filter(function(it){ return it.status === "expiring"; }).map(mk);
    const expired = unread.filter(function(it){ return it.status === "expired"; }).map(mk);

    // 「已停止提醒」分区：ackAt 非空且未归档
    const muted = all.filter(function(it){ return !!it.ackAt && !it.handledAt; }).map(function(it){
      const dp = fmt.remainParts(it.days, U);
      return {
        id: it.id,
        name: it.name,
        catName: fmt.catName({ id: it.cat, name: it.catName }),
        num: dp.num,
        unit: dp.unit,
        restoreBtn: L.restoreBtn
      };
    });

    // —— 空态按原因分叉 ——
    let emptyKind = "", emptyText = "";
    if (!unread.length){
      if (!db.notify){
        emptyKind = "notifyOff";
        emptyText = L.emptyNotifyOff;
      } else if (muted.length){
        emptyKind = "muted";
        emptyText = i18n.fmt(L.emptyMuted, { n: muted.length });
      } else {
        emptyKind = "normal";
        emptyText = L.emptyNormal;
      }
    }

    this.setData({
      loading: false,
      expiring: expiring,
      expired: expired,
      muted: muted,
      mutedTitle: i18n.fmt(L.mutedTitle, { n: muted.length }),
      emptyKind: emptyKind,
      emptyText: emptyText,
      finals: []
    });

    track.track("alert_center_view", {
      unread_count: unread.length,
      expired: expired.length,
      expiring: expiring.length
    });
  },

  showScanTips(scan){
    const L = i18n.ns("alert");
    this.setData({ finals: scan.finals.map(function(f){
      const days = Math.abs(f.days || 0);
      return { name: f.name, days: days, text: i18n.fmt(L.finalBody, { name: f.name, days: days }) };
    }) });

    // 终局提示（**优先于**普通提醒提示）
    // ⚠️ 统一免打扰调度（CR-008）：免打扰期间不弹终局 toast。
    //   扫描层（scanFinals）在免打扰期间本就不返回 finals（且不提前写 handledAt），
    //   这里再查一次 inDND() 与首页 showScanTips 走同一个免打扰闸门。
    if (scan.finals.length && !core.inDND()){
      const f0 = scan.finals[0];
      const msg = scan.finals.length > 1
        ? i18n.fmt(i18n.t("toast.finalExpiredMore"), { name: f0.name, n: scan.finals.length - 1 })
        : i18n.fmt(i18n.t("toast.finalExpired"), { name: f0.name });
      wx.showToast({ title: msg, icon: "none", duration: 2500 });
    }
  },

  /** 单条「先别提醒」→ 写 `ackAt`（物品级时间戳）。 */
  onAck(e){
    const id = e.currentTarget.dataset.id;
    const self = this;
    const db = core.getDB();
    const it = db.items.filter(function(x){ return x.id === id; }, this)[0];
    if (!it) return;
    const bucket = core.alertBucket(core.decorate(it).days, db.threshold);
    storage.commit(function(){
      const d = core.getDB();
      d.items = d.items.map(function(x){ return x.id === id ? Object.assign({}, x, { ackAt: Date.now() }) : x; });
      return storage.save(d);
    }, null)
      .then(function(ok){
        if (!ok) return;                       // ⚠️ 失败不谎报「已停止提醒」
        track.track("ack_item", { item_id: id, bucket: bucket });
        wx.showToast({ title: i18n.t("toast.ackItem"), icon: "none" });
        self.render();
      });
  },

  /** 「全部停止提醒」→ 角标归零（**不删除任何物品**）。 */
  onAckAll(){
    const self = this;
    // ⚠️ `L` 必须在本作用域取 —— 此前引用了 render() 里的局部 `L`（undefined）→
    //   写盘成功后 okMsg 抛 ReferenceError → 成功 toast / ack_all 埋点 / render() 全部丢失（数据已落盘）。
    const L = i18n.ns("alert");
    const db = core.getDB();
    const targets = core.unreadAlerts();
    if (!targets.length) return;
    storage.commit(function(){
      const d = core.getDB();
      const ids = {};
      targets.forEach(function(t){ ids[t.id] = true; });
      d.items = d.items.map(function(x){
        return ids[x.id] ? Object.assign({}, x, { ackAt: Date.now() }) : x;
      });
      return storage.save(d);
    }, function(){ return i18n.fmt(L.ackDone, { n: targets.length }); })
      .then(function(ok){
        if (!ok) return;
        track.track("ack_all", { count: targets.length });
        self.render();
      });
  },

  /** 「恢复提醒」→ 清空 `ackAt` → 重新计入角标与待处理列表。 */
  onRestore(e){
    const id = e.currentTarget.dataset.id;
    const self = this;
    storage.commit(function(){
      const d = core.getDB();
      d.items = d.items.map(function(x){ return x.id === id ? Object.assign({}, x, { ackAt: null }) : x; });
      return storage.save(d);
    }, function(){ return i18n.t("toast.restored"); })
      .then(function(ok){ if (ok) self.render(); });
  },

  onTapItem(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    wx.navigateTo({ url: "/pages/detail/index?id=" + id });
  }
});
