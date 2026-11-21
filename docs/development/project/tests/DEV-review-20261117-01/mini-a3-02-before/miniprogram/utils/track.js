/**
 * 埋点层（PRD §12 —— 28 个元事件）
 * ============================================================================
 * **只用 `wx.reportEvent`，不用 `wx.reportAnalytics`**（§14.4 / 官方口径 OF-13）：
 *   官方原文「从基础库 2.31.1 开始，本接口停止维护，请使用 wx.reportEvent 代替」。
 *
 * **上报字段白名单（硬约束）**：上报值只允许五类 ——
 *   ① 分类 ID（`c_med` / `c_cos` / 自定义分类 ID）
 *   ② 物品 ID
 *   ③ 固定枚举
 *   ④ 数值
 *   ⑤ **字符型布尔**（`'true'` / `'false'` 字符串）
 *   **禁止任何用户自填字符串进入上报字段** —— 分类名、物品名、备注、生产日期、数量一律不得上报。
 *   ⚠️ **语音识别的文本同样属于「用户自填字符串」** → 只许报**长度**（`text_len`）与**枚举**（`result`）。
 *   ⚠️ 这里用**逐事件字段白名单**把这条从「纪律」变成**代码**：不在白名单里的字段**直接丢弃**。
 *
 * **布尔必须转字符串**：WE分析后台的元事件属性类型只有「**字符、整数**」两种，**没有布尔型** ——
 *   上报真 boolean 会被判为无效数据。故一律用 `'true'` / `'false'`。
 * **禁止上报 `null`**：字段无值时**不上报该字段**，而不是上报 `null`。
 *
 * **两道门**：
 *   ① 「使用数据」开关关闭 → 不上报任何事件（**唯一例外**是 `analytics_toggle`，用 `opts.force` 旁路）；
 *   ② `device_id` 未就绪 → 不上报（**永远不旁路**）——
 *      原实现兜底成 `"d-unknown"` → 所有设备同值 → 后台按 device_id 去重时被**聚合成一台设备** → 北极星分母被污染。
 *      → 宁可不报（少一条事件），也不污染口径。
 *
 * ⚠️ **`opts.force` 只旁路第一道门**；**绝不临时改 `DB.analytics`** ——
 *   那是「改用户的真实状态去凑一次上报」→ 隐私承诺被自己弄假（§12）。
 */
"use strict";

const core = require("./core.js");
const storage = require("./storage.js");
const i18n = require("../i18n/index.js");

/** 本次启动的会话标识（§12：每个事件统一附带 `session_id`）。 */
const SESSION_ID = "s-" + Math.random().toString(16).slice(2, 10);

/**
 * 逐事件字段白名单 —— **只允许这些字段进上报**。
 * ⚠️ **这份表就是 §12 的「上报字段白名单」的可执行版本**：
 *   字段名不在表里 → **直接丢弃**（不是「应该没人传错」）。
 * ⚠️ **r30：表在共享层 `core.js` 里**（`TRACK_ALLOWED` / `TRACK_ENUMS`）——
 *   **两端共用同一份**（原型也从那儿取）→ 改 §12 时两端一起变 → **杜绝上报字段分叉**。
 *   → **本文件不得再私藏一份副本**（第四闸有断言守这条）。
 */
const ALLOWED = core.TRACK_ALLOWED;

/** 28 个事件 id（与 §12 的表逐名一致；`tools/minicheck.js` 会核对数量与名称）。 */
const EVENT_IDS = Object.keys(ALLOWED);

/** 只允许这些枚举值出现在对应字段上（防止「分类名」被塞进 `filter`）。** —— 同在共享层（r30）。 */
const ENUMS = core.TRACK_ENUMS;

/** 上报日志（本地可观测；真机上打不出来，靠开发者工具的 console）。 */
const EVENT_LOG = [];

/**
 * 上报一个事件。
 *
 * @param {string} name  事件 id（必须在 `ALLOWED` 里）
 * @param {Object} [data] 事件字段（**不在白名单里的字段会被丢弃**）
 * @param {Object} [opts] `{force:boolean, omitItemCount:boolean}`
 * @returns {boolean} 是否真的发了（false = 被某道门拦下）
 */
function track(name, data, opts){
  if (!storage.canWrite()) return false;
  const o = opts || {};
  const db = core.getDB();
  // ① 使用数据开关（唯一例外是 `analytics_toggle`，用 `opts.force` 旁路这一道门）
  if (!o.force && db && db.analytics === false) return false;
  // ② `device_id` 未就绪 → 不上报（**永远不旁路**：数据没就绪就上报 = 污染口径）
  const devId = db && db.deviceId;
  if (!devId) return false;
  const allow = ALLOWED[name];
  if (!allow) return false;          // 未登记的事件 → 不发（防止拼错事件名静默发出去）

  const payload = {
    session_id: SESSION_ID,
    device_id: devId,
    // ⚠️ **所有事件的 `item_count` 均剔除 `demo: true` 的示例物品**（§1.5 北极星口径）
    item_count: db.items.filter(function(x){ return x.demo !== true; }).length
  };
  // ⚠️ `analytics_toggle`（「我关掉了」这条）**不得带物品件数** ——
  //   否则「关闭后不再上报台账件数」这句对外承诺是**假的**（关闭这一次恰恰报了件数）。
  if (o.omitItemCount) delete payload.item_count;

  const src = data || {};
  for (const key in src){
    if (!Object.prototype.hasOwnProperty.call(src, key)) continue;
    if (key === "session_id" || key === "device_id" || key === "item_count") continue;
    if (allow.indexOf(key) < 0) continue;            // ⚠️ 不在白名单 → 丢弃
    const v = src[key];
    if (v === null || v === undefined) continue;        // ⚠️ 禁止上报 null → 不报该字段
    // 布尔 → 字符型（后台属性类型只有字符/整数）
    if (typeof v === "boolean"){ payload[key] = v ? "true" : "false"; continue; }
    // 枚举字段 → 只允许闭集内的值
    const enumKey = name + "." + key;
    if (ENUMS[enumKey]){
      if (ENUMS[enumKey].indexOf(v) < 0) continue;
      payload[key] = String(v);
      continue;
    }
    if (typeof v === "number"){ payload[key] = v; continue; }
    // 其余按字符串处理（分类 ID / 物品 ID —— 都是系统生成、不含用户自填内容）
    payload[key] = String(v);
  }

  EVENT_LOG.push(Object.assign({ name: name, ts: Date.now() }, payload));
  // ⚠️ `wx.reportEvent` **无 success/fail/complete 回调**（fire-and-forget，失败零通知）——
  //   这个 try/catch 只挡得住「接口不存在 / 基础库过低」，**挡不住真实上报失败**（§12）。
  //   → 「上报失败不阻塞主流程」天然成立（不同步等、不 await）。
  try{
    if (typeof wx !== "undefined" && wx && wx.reportEvent) wx.reportEvent(name, payload);
  }catch(e){}
  return true;
}

/** 埋点是否开启（设置页「使用数据」开关用）。 */
function analyticsOn(){ const db = core.getDB(); return !(db && db.analytics === false); }

module.exports = {
  track: track,
  analyticsOn: analyticsOn,
  EVENT_IDS: EVENT_IDS,
  ALLOWED: ALLOWED,
  ENUMS: ENUMS,
  EVENT_LOG: EVENT_LOG,
  SESSION_ID: SESSION_ID,
  i18n: i18n
};
