#!/usr/bin/env node
/**
 * 本地 ASR 代理（r22 新增）—— 让 H5 原型**真能语音识别**，且**密钥永不进前端包**。
 *
 * 为什么要它：
 *   PRD §14.6 定了「密钥只允许存在于云函数环境变量 或 本地私有配置文件」，
 *   但仓库里**没有任何代码消费** `config/minimax.local.json` → 原型的语音录入一直是**模拟识别**。
 *   本脚本就是那份本地配置的第一个**真实消费者**：它在本机读密钥、转发 ASR、**只把纯文本回给页面**。
 *
 * 边界（与 §14.6「服务端只做转发，不做处理」一致，且被 DoD 90 断言钉住）：
 *   ① **只监听 127.0.0.1**（回环）—— 绝不监听 0.0.0.0（那会把密钥变成局域网服务）；
 *   ② **不落盘**：音频只在内存里过一遍，不写任何文件（`fs.writeFile` 等一律不用）；
 *   ③ **不泄密钥**：日志与响应都不含 apiKey；`/health` 只回 `hasKey:true`；
 *   ④ **不存识别文本**：日志只打文本**长度**（与 §12 埋点口径一致）；
 *   ⑤ **只转发不做处理**：不做文本解析、不做字段抽取 —— 解析规则留在前端 `parseVoiceText`（§5.2 F2.7.4）。
 *
 * 用法：
 *   node tools/asr-proxy.js                 # 起服务（默认 127.0.0.1:18788）
 *   node tools/asr-proxy.js --check         # 只体检配置（不发网络请求），退出码 0 = 配置就绪
 *   ASR_PROXY_PORT=9000 node tools/asr-proxy.js
 *
 * ⚠️ 本文件**不得**出现 apiKey 字面量 —— 密钥只能从 `config/minimax.local.json` 读（DoD 90 断言守着）。
 */
const fs = require("fs");
const path = require("path");
const http = require("http");

const ROOT = path.join(__dirname, "..");
const CFG_PATH = path.join(ROOT, "config", "minimax.local.json");
const CFG_TEMPLATE = path.join(ROOT, "config", "minimax.example.json");

/* ⚠️ **只监听回环** —— 监听 0.0.0.0 等于把「带密钥的转发服务」暴露到局域网。 */
const HOST = "127.0.0.1";
/**
 * 默认端口 18788 —— ⚠️ **实测 8787 / 8788 已被本机其它服务占用**（起服务报 EADDRINUSE，
 * 打到它上面的 /health 返回 404、/asr 返回 405 —— 看起来像「代理坏了」，其实是撞端口）。
 * → 端口可用 `ASR_PROXY_PORT` 覆盖；启动报 EADDRINUSE 时**照原样报出来**，别吞。
 */
const PORT = Number(process.env.ASR_PROXY_PORT || 18788);
/** 请求体上限（音频 base64）—— 防止一个坏请求把内存吃光。 */
const MAX_BODY = 12 * 1024 * 1024;

/** 读本地私有配置；缺文件/缺密钥 → 明确报错（不静默、不回退到模板里的占位符）。 */
function loadConfig(){
  if (!fs.existsSync(CFG_PATH)){
    throw new Error("找不到本地私有配置 " + path.relative(ROOT, CFG_PATH) +
      "\n  先复制模板并填入真实密钥：cp " + path.relative(ROOT, CFG_TEMPLATE) + " " +
      path.relative(ROOT, CFG_PATH) + " && 编辑其中的 apiKey");
  }
  const cfg = JSON.parse(fs.readFileSync(CFG_PATH, "utf8"));
  if (!cfg.apiKey || !/^sk-/.test(cfg.apiKey)){
    throw new Error(path.relative(ROOT, CFG_PATH) + " 里的 apiKey 还没填（或格式不对，应为 sk- 开头）");
  }
  if (!cfg.baseUrl) throw new Error("本地配置缺少 baseUrl");
  return cfg;
}

/** 日志：**只打方法/路径/状态/字节数/文本长度** —— 绝不打密钥、绝不打用户说的内容。 */
function log(...args){ console.log("[asr-proxy]", ...args); }

function sendJson(res, code, obj){
  const body = JSON.stringify(obj);
  res.writeHead(code, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(body),
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "Content-Type",
    "Access-Control-Allow-Methods": "GET,POST,OPTIONS"
  });
  res.end(body);
}

function readBody(req){
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on("data", c => {
      size += c.length;
      if (size > MAX_BODY){ reject(new Error("请求体过大（上限 " + MAX_BODY + " 字节）")); req.destroy(); return; }
      chunks.push(c);
    });
    req.on("end", () => resolve(Buffer.concat(chunks)));
    req.on("error", reject);
  });
}

/**
 * 转发到 MiniMax `POST {baseUrl}/speech_to_text`（multipart/form-data）。
 * 字段（r22 实测确认）：model / file / language / response_format。
 * ⚠️ 音频**只在内存里**：不写文件、不进日志。
 */
async function forwardAsr(cfg, audioBuffer, filename, contentType){
  const form = new FormData();
  form.append("model", (cfg.models && cfg.models.asr) || "asr-1.0");
  form.append("language", "zh");
  form.append("response_format", "json");
  form.append("file", new Blob([audioBuffer], { type: contentType }), filename);

  const r = await fetch(cfg.baseUrl.replace(/\/+$/, "") + "/speech_to_text", {
    method: "POST",
    headers: { Authorization: "Bearer " + cfg.apiKey },
    body: form
  });
  const text = await r.text();
  if (!r.ok){
    let detail = text.slice(0, 300);
    try { detail = JSON.stringify(JSON.parse(text)).slice(0, 300); } catch (e) { /* 非 JSON 就原样 */ }
    const err = new Error("ASR 上游返回 HTTP " + r.status + "：" + detail);
    err.status = 502;
    throw err;
  }
  let data;
  try { data = JSON.parse(text); }
  catch (e){ const err = new Error("ASR 上游返回的不是 JSON"); err.status = 502; throw err; }
  if (data.base_resp && data.base_resp.status_code){
    const err = new Error("ASR 上游返回错误：" + (data.base_resp.status_msg || data.base_resp.status_code));
    err.status = 502;
    throw err;
  }
  return data;
}

function start(){
  let cfg;
  try { cfg = loadConfig(); }
  catch (e){ console.error("[asr-proxy] 配置不可用：" + e.message); process.exit(1); }

  const model = (cfg.models && cfg.models.asr) || "asr-1.0";
  log("配置就绪 provider=" + cfg.provider + " model=" + model + "（apiKey 已加载，**不显示**）");
  log("监听 http://" + HOST + ":" + PORT + "（仅回环）");

  const server = http.createServer(async (req, res) => {
    /* 只接受本机来源（双保险：即使有人改了 HOST 也不至于对外服务） */
    const remote = req.socket.remoteAddress || "";
    if (remote && !/^(::1|::ffff:127\.0\.0\.1|127\.0\.0\.1)$/.test(remote)){
      sendJson(res, 403, { ok: false, error: "只接受本机调用" });
      return;
    }
    if (req.method === "OPTIONS"){ sendJson(res, 204, {}); return; }

    try{
      if (req.method === "GET" && req.url === "/health"){
        sendJson(res, 200, {
          ok: true, provider: cfg.provider, model: model,
          hasKey: true,                    // ⚠️ 只回「有没有」，**不回密钥本身**
          formats: (cfg.limits && cfg.limits.asrFormats) || []
        });
        return;
      }

      if (req.method === "POST" && req.url === "/asr"){
        const raw = await readBody(req);
        let payload;
        try { payload = JSON.parse(raw.toString("utf8")); }
        catch (e){ sendJson(res, 400, { ok: false, error: "请求体不是 JSON" }); return; }
        const b64 = payload.audioBase64;
        if (!b64 || typeof b64 !== "string"){
          sendJson(res, 400, { ok: false, error: "缺少 audioBase64" });
          return;
        }
        const audio = Buffer.from(b64, "base64");
        if (!audio.length){ sendJson(res, 400, { ok: false, error: "音频为空" }); return; }
        const format = (payload.format || "wav").replace(/[^a-z0-9]/gi, "") || "wav";
        const ctype = format === "wav" ? "audio/wav" : ("audio/" + format);

        const data = await forwardAsr(cfg, audio, "sample." + format, ctype);
        const recognized = typeof data.text === "string" ? data.text : "";
        log("识别完成 音频字节=" + audio.length + " 文本长度=" + recognized.length + " 耗时=" + (data.duration || "?") + "s");
        /* ⚠️ **不回传 trace_id 之外的任何上游字段**，也不回传音频 */
        sendJson(res, 200, { ok: true, text: recognized, duration: data.duration || null });
        return;
      }

      sendJson(res, 404, { ok: false, error: "未知路径" });
    } catch (e){
      log("失败：" + e.message);
      sendJson(res, e.status || 500, { ok: false, error: e.message });
    }
  });

  server.listen(PORT, HOST, () => log("就绪：GET /health · POST /asr"));
  server.on("error", e => { console.error("[asr-proxy] 启动失败：" + e.message); process.exit(1); });
}

/** `--check`：只体检配置，不起服务、不发网络请求（实施者排查用）。 */
if (process.argv.includes("--check")){
  try{
    const cfg = loadConfig();
    log("✓ 配置就绪 provider=" + cfg.provider + " model=" + ((cfg.models && cfg.models.asr) || "asr-1.0") +
        " baseUrl=" + cfg.baseUrl + "（apiKey 已加载，**不显示**）");
    process.exit(0);
  } catch (e){
    console.error("[asr-proxy] ✗ " + e.message);
    process.exit(1);
  }
} else {
  start();
}
