/**
 * 识别通道：设备直连 MiniMax（PRD §5.2 F2.7 / F2.8 / §14.6 · r27）
 * ============================================================================
 * **零云函数**（DoD 97）：本项目**不部署任何服务端代码** →
 * 识别请求由**用户设备**直接发往 MiniMax；**密钥由用户自己在设置页配置**，存在设备本地。
 *
 * ⚠️ **边界（DoD 98，全部由第四闸断言机器可检）**：
 * ① **密钥只在设备本地** → **不并进 `DB`** → 结构上进不了导出；不进埋点、不进日志；
 * ② **未配置密钥时一律不发请求**（语音**连麦克风都不申请**）→ 诚实降级为手填，**不得**假装识别成功；
 * ③ **音频 / 照片不落盘、不入库、不进导出、不进埋点**；
 * ④ **识别文本不外传**（只用于回填表单）。
 *
 * ⚠️ **端点与模型必须写死**（DoD 101，§14.6 实测）：
 *  - 语音：`POST https://api.minimaxi.com/v1/speech_to_text`，model **`asr-1.0`**（multipart）
 *    ⚠️ **该端点只接受 `asr-1.0`** —— 传别的模型返回 `400 invalid model`。
 *  - 图片：`POST https://api.minimaxi.com/v1/chat/completions`，model **`MiniMax-M3.1-Flash`**（JSON）
 *    ⚠️ **对话端点不收音频**（实测音频块被静默忽略）→ **音频绝不能走这条**。
 *
 * ⚠️ **发布前置**：后台「服务器域名 → request 合法域名」必须加 `https://api.minimaxi.com`，
 * 否则真机请求直接被拦（症状：点了没反应）。见 §14.5 L3 清单 #15。
 */
const BASE = "https://api.minimaxi.com/v1";
const ASR_URL = BASE + "/speech_to_text";
const CHAT_URL = BASE + "/chat/completions";
const ASR_MODEL = "asr-1.0";
const OCR_MODEL = "MiniMax-M3.1-Flash";
/** ⚠️ 必须为 true —— 否则 M3.1-Flash 的思维链 `<think>…` 会混进 `content`（§14.6 实测）。 */
const OCR_REASONING_SPLIT = true;
/** ⚠️ 必须 ≥ 1024 —— 否则思维链吃光预算 → `finish_reason:"length"` → 正文为空（§14.6 实测）。 */
const OCR_MAX_TOKENS = 2048;
/**
 * ⚠️ **固定提示词**（§5.2 F2.8.2）—— 换成开放式提示词，模型会开始解释画面 →
 * **污染待解析文本**（实测：开放式提示词下输出里混着大段解释）。
 */
const OCR_PROMPT = "只输出图片里印刷的文字，逐行输出，不要解释、不要总结、不要改写。";
/**
 * ⚠️ **语义抽取**（PRD §5.2 F2.7.4 / §16.2 #23 已决 A · r36）——
 * 模型与端点**与图片识别完全相同**（项目已经在用 MiniMax → 不新增服务商 / 密钥 / 成本结构）。
 */
const EXTRACT_MODEL = "MiniMax-M3.1-Flash";
/** ⚠️ 必须 ≥ 1024 —— 同 OCR：思维链吃光预算 → 正文为空（§14.6 实测）。 */
const EXTRACT_MAX_TOKENS = 2048;
/** ⚠️ 必须为 true —— 否则思维链混进 content → **污染 JSON**（§14.6 实测）。 */
const EXTRACT_REASONING_SPLIT = true;
/**
 * ⚠️ **抽取请求的超时（毫秒）**（PRD §5.2 F2.7.4 · r36）。
 * ⚠️ **必须有上限**：抽取是「兜底之上的主路径」，但**兜底必须能及时接管** ——
 *   `wx.request` 的默认超时是 **60 秒** → 网络不通时用户要干等一分钟才看到回填。
 *   → 超过 **8 秒**就当抽取失败 → **静默回落规则解析器**（识别本身已成功，**不得**报「识别失败」）。
 */
const EXTRACT_TIMEOUT = 8000;
/**
 * ⚠️ **ASR / OCR 请求的超时（毫秒）**（r37 · 与 EXTRACT_TIMEOUT 同一动机）：
 *   `wx.uploadFile` / `wx.request` 的默认超时都是 **60 秒** → 网络挂起时用户
 *   最长干等一分钟才看到失败提示。识别链路没有兜底可接管，但也不该让用户无限等
 *   → 上限 30 秒（30 秒录音 + 识别处理的合理上界）。
 */
const ASR_TIMEOUT = 30000;
const OCR_TIMEOUT = 30000;
/**
 * ⚠️ **固定提示词** —— 只输出 JSON，不要解释。
 * ⚠️ **必须写明「抽不到就留空，不要猜」** —— 否则模型会**编一个看起来合理的日期**
 *   （§16.1：错值比空值危险）。
 * ⚠️ **必须写明「相对日期不要算」** —— 基准是设备本地日期，模型算日期会错且不易察觉（F2.7.4 底线②）。
 */
const EXTRACT_PROMPT = [
  "你从一段中文口语里抽取保质期信息。只输出一个 JSON 对象，不要解释、不要 Markdown 代码块。",
  "字段：name(物品名称字符串，没有就空字符串)、prodDate(生产日期 YYYY-MM-DD，没有就空字符串)、",
  "openDate(开封日期 YYYY-MM-DD，没有就空字符串)、shelfVal(保质期数字)、shelfUnit(保质期单位 y/m/d)、",
  "openVal(开封后可用期限数字)、openUnit(单位 m 或 d)、directDate(直接到期日 YYYY-MM-DD)、",
  "compoundShelf(保质期是多个单位连说则为 true)、compoundOpen(开封后期限是多个单位连说则为 true)。",
  "规则：只输出听到的内容，抽不到的字段一律留空或省略，绝对不要推测或补全日期；",
  "「还有 3 天」「下周三」这类相对日期不要换算，原样留空；数字单位连说（如两年三个月）请标记 compound 为 true。"
].join("");
/** 密钥的**独立** storage key（§7.3）—— 不并进 `DB` → 结构上就进不了导出。 */
const KEY_STORAGE = "shelf-life-manager-v1_aikey";
const storageRuntime = require("./storage-runtime.js");

/* ---------------- 密钥（设备本地） ---------------- */

/**
 * 读密钥。⚠️ **读取必须容错**（DoD 98）：
 * 空 / 非字符串 / 不以 `sk-` 开头 → 一律按「**未配置**」处理，**不得**拿脏值去发请求。
 */
function getKey(){
  let k = "";
  if (!storageRuntime.isOpen()){
    const saved = storageRuntime.view(KEY_STORAGE);
    k = saved.state === storageRuntime.PRESENT ? saved.raw : "";
  }else{
    try {
      k = wx.getStorageSync(KEY_STORAGE) || "";
      storageRuntime.remember(KEY_STORAGE, { state: storageRuntime.PRESENT, raw: k });
    } catch(e){ k = ""; }
  }
  if (typeof k !== "string") return "";
  k = k.trim();
  if (!k || !/^sk-/.test(k)) return "";
  return k;
}

/** 是否已配置密钥（页面据此决定「发请求」还是「诚实降级」，DoD 98）。 */
function hasKey(){
  return !!getKey();
}

/**
 * 掩码（**绝不明文回显**，DoD 98）—— 只显示末尾 4 位。
 * @param {string} [k] 传入则以传入值为准（用于保存后立刻回显），否则读本地
 */
function maskKey(k){
  const key = (typeof k === "string" && k) ? k : getKey();
  if (!key) return "";
  return "sk-••••••" + key.slice(-4);
}

/**
 * 保存密钥（**只落本地**）。
 * @returns {{ok:boolean, msg?:string}} 失败时给出**可读**的原因（不静默）
 */
function setKey(raw){
  if (!storageRuntime.isOpen()) return { ok: false, msg: storageRuntime.reason() };
  const k = typeof raw === "string" ? raw.trim() : "";
  if (!k) return { ok: false, msg: "empty" };
  if (!/^sk-/.test(k)) return { ok: false, msg: "format" };
  try{
    wx.setStorageSync(KEY_STORAGE, k);
    return { ok: true };
  }catch(e){
    return { ok: false, msg: "write" };
  }
}

/** 清除密钥（**一键清除**，DoD 98）。
 *  ⚠️ 返回「密钥是否真的不在了」（CR-009）：同步删除抛错**不得**被吞成成功 ——
 *    删完回读一次，还在就返回 false，调用方（设置页）据此如实提示并展示真实配置状态。 */
function clearKey(){
  if (!storageRuntime.isOpen()) return false;
  try{ wx.removeStorageSync(KEY_STORAGE); return true; }catch(e){
    // Only confirmed key absence can turn a reported failure into success.
    try{
      const info = wx.getStorageInfoSync();
      return !!info && Array.isArray(info.keys) && info.keys.indexOf(KEY_STORAGE) < 0;
    }catch(ignore){ return false; }
  }
}

/* ---------------- 语音识别 ---------------- */

/**
 * 音频 → 纯文本。
 * ⚠️ **必须用 `wx.uploadFile`**（multipart）—— `wx.request` 的 JSON 序列化会毁掉二进制。
 * @param {string} filePath 录音临时文件路径
 * @param {string} [format]  音频格式（默认 aac）
 * @returns {Promise<{text:string, duration:number}>}
 */
function asr(filePath, format){
  return new Promise(function(resolve, reject){
    const key = getKey();
    if (!key){ reject(new Error("no_key")); return; }     // ⚠️ 绝不发请求（DoD 98）
    wx.uploadFile({
      url: ASR_URL,
      filePath: filePath,
      name: "file",
      timeout: ASR_TIMEOUT,
      header: { Authorization: "Bearer " + key },
      formData: {
        model: ASR_MODEL,
        language: "zh",
        response_format: "json"
      },
      success: function(res){
        if (res.statusCode !== 200){
          reject(new Error("http_" + res.statusCode));
          return;
        }
        let j = null;
        try { j = JSON.parse(res.data); } catch(e){ reject(new Error("bad_json")); return; }
        // ⚠️ MiniMax 用 `base_resp.status_code` 表达业务错误（HTTP 仍是 200）
        if (j && j.base_resp && j.base_resp.status_code && j.base_resp.status_code !== 0){
          reject(new Error("upstream_" + j.base_resp.status_code));
          return;
        }
        const text = (j && typeof j.text === "string") ? j.text : "";
        resolve({ text: text, duration: (j && j.duration) || 0 });
      },
      fail: function(err){ reject(new Error(networkFailCode(err))); }
    });
  });
}

/* ---------------- 图片识别 ---------------- */

/**
 * 网络失败的错误码（**必须区分「域名未配置」与「网络不通」**，r33 · DoD 104④）。
 *
 * ⚠️ **为什么必须区分**：`wx.request` / `wx.uploadFile` 在**域名不在后台白名单**时，
 *   失败回调的 `errMsg` 里带 `not in domain list` ——
 *   这是**发布前置没做**（后台没把 `api.minimaxi.com` 加进 request 合法域名，见 §14.5 L3 #15）
 *   的**唯一信号**。
 *   → 混成 `network` 的话，用户看到的只是「网络不通，重试」→
 *   他会反复重试、反复失败，**永远不知道自己撞上了没配域名的那个版本**。
 *   → 区分开后，页面才能告诉他「这是应用侧的配置问题，请反馈给开发者」。
 *
 * @param {Object} [err] 失败回调的 err（小程序给的是 `{errMsg}`）
 * @returns {string} `"domain_blocked"` 或 `"network"`
 */
function networkFailCode(err){
  const msg = (err && typeof err.errMsg === "string") ? err.errMsg : "";
  return msg.indexOf("not in domain list") >= 0 ? "domain_blocked" : "network";
}

/**
 * 图片 → 纯文本。
 * ⚠️ **图像必须用 data URL**（`image_url` 不接受普通 https URL，§14.6 实测）。
 * @param {string} imageBase64 纯 base64（**不含** `data:` 前缀）
 * @param {string} [mime]      图片 MIME（默认 image/jpeg）
 * @returns {Promise<{text:string}>}
 */
function ocr(imageBase64, mime){
  return new Promise(function(resolve, reject){
    const key = getKey();
    if (!key){ reject(new Error("no_key")); return; }     // ⚠️ 绝不发请求（DoD 98）
    if (!imageBase64){ reject(new Error("no_image")); return; }
    const dataUrl = "data:" + (mime || "image/jpeg") + ";base64," + imageBase64;
    wx.request({
      url: CHAT_URL,
      method: "POST",
      // ⚠️ **超时上限**（r37）：默认 60 秒太长 → 网络挂起时用户干等一分钟。
      timeout: OCR_TIMEOUT,
      header: {
        Authorization: "Bearer " + key,
        "Content-Type": "application/json"
      },
      data: {
        model: OCR_MODEL,
        messages: [{
          role: "user",
          content: [
            { type: "image_url", image_url: { url: dataUrl, detail: "default" } },
            { type: "text", text: OCR_PROMPT }
          ]
        }],
        max_tokens: OCR_MAX_TOKENS,
        reasoning_split: OCR_REASONING_SPLIT
      },
      success: function(res){
        if (res.statusCode !== 200){ reject(new Error("http_" + res.statusCode)); return; }
        const j = res.data;
        if (!j || !j.choices || !j.choices[0] || !j.choices[0].message){
          reject(new Error("bad_shape"));
          return;
        }
        const text = typeof j.choices[0].message.content === "string" ? j.choices[0].message.content : "";
        resolve({ text: text });
      },
      fail: function(err){ reject(new Error(networkFailCode(err))); }
    });
  });
}

/**
 * **文本 → 结构化字段**（语义抽取，PRD §5.2 F2.7.4 / §16.2 #23 已决 A · r36）。
 *
 * ⚠️ **本函数只负责「拿到模型的结构化输出」**，**不负责校验** ——
 *   校验在 `core.js` 的 `normalizeExtracted`（L1 纯逻辑，**客户端**做，F2.7.4 三条底线）。
 * ⚠️ **坏结构必须 reject**（`bad_json` / `bad_shape`）→ 由调用方**回落规则解析器**。
 *   **绝不能**在这里偷偷兜一个假结果 —— 那等于给用户一句他没说过的话（§16.1）。
 *
 * @param {string} text 转写文本
 * @param {string} [prompt] **可选**：本次抽取用的提示词。
 *   ⚠️ **缺省 = 保质期管家的 `EXTRACT_PROMPT`**（调用点逐字不变 → 老行为零变化）。
 *   → 瘦了么（S3）传自己的提示词（字段完全不同，**不能共用**）→ **不改这份提示词**，
 *     避免动到保质期管家已实测的抽取口径。
 * @returns {Promise<{raw:Object}>} `raw` = 模型返回的**原始对象**（未校验）
 */
function extract(text, prompt){
  return new Promise(function(resolve, reject){
    const key = getKey();
    if (!key){ reject(new Error("no_key")); return; }
    if (!text){ reject(new Error("bad_shape")); return; }
    wx.request({
      url: CHAT_URL,
      method: "POST",
      // ⚠️ **超时上限**（r36）：抽取迟迟不回 → 兜底接管，别让用户干等 60 秒
      timeout: EXTRACT_TIMEOUT,
      header: {
        Authorization: "Bearer " + key,
        "Content-Type": "application/json"
      },
      data: {
        model: EXTRACT_MODEL,
        messages: [{ role: "user", content: (prompt || EXTRACT_PROMPT) + "\n\n用户说的原话：" + String(text) }],
        max_tokens: EXTRACT_MAX_TOKENS,
        reasoning_split: EXTRACT_REASONING_SPLIT
      },
      success: function(res){
        if (res.statusCode !== 200){ reject(new Error("http_" + res.statusCode)); return; }
        const j = res.data;
        if (!j || !j.choices || !j.choices[0] || !j.choices[0].message){
          reject(new Error("bad_shape"));
          return;
        }
        const content = typeof j.choices[0].message.content === "string" ? j.choices[0].message.content : "";
        if (!content){ reject(new Error("bad_shape")); return; }
        // ⚠️ **模型可能包一层 ```json 代码块** → 先剥掉（实测 M3.1-Flash 有此倾向）
        let s = content.replace(/^\s*```(?:json)?/i, "").replace(/```\s*$/, "").trim();
        const i = s.indexOf("{"), j2 = s.lastIndexOf("}");
        if (i >= 0 && j2 > i) s = s.slice(i, j2 + 1);
        let obj;
        try{ obj = JSON.parse(s); }
        catch(e){ reject(new Error("bad_json")); return; }
        if (!obj || typeof obj !== "object" || Array.isArray(obj)){
          reject(new Error("bad_shape"));
          return;
        }
        resolve({ raw: obj });
      },
      fail: function(err){ reject(new Error(networkFailCode(err))); }
    });
  });
}

module.exports = {
  KEY_STORAGE: KEY_STORAGE,
  ASR_URL: ASR_URL,
  CHAT_URL: CHAT_URL,
  ASR_MODEL: ASR_MODEL,
  OCR_MODEL: OCR_MODEL,
  OCR_MAX_TOKENS: OCR_MAX_TOKENS,
  OCR_REASONING_SPLIT: OCR_REASONING_SPLIT,
  OCR_PROMPT: OCR_PROMPT,
  ASR_TIMEOUT: ASR_TIMEOUT,
  OCR_TIMEOUT: OCR_TIMEOUT,
  EXTRACT_MODEL: EXTRACT_MODEL,
  EXTRACT_MAX_TOKENS: EXTRACT_MAX_TOKENS,
  EXTRACT_REASONING_SPLIT: EXTRACT_REASONING_SPLIT,
  EXTRACT_PROMPT: EXTRACT_PROMPT,
  networkFailCode: networkFailCode,
  getKey: getKey,
  hasKey: hasKey,
  maskKey: maskKey,
  setKey: setKey,
  clearKey: clearKey,
  asr: asr,
  ocr: ocr,
  extract: extract
};
