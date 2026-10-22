#!/usr/bin/env node
/**
 * 本地 ASR 端到端自测（r22 新增）—— 一条命令证明「语音识别这条路真的通」。
 *
 * 链路：**TTS 合成示例句（或你自己的音频）→ 本地代理 → MiniMax ASR → 纯文本 → `parseVoiceText` 解析**
 *   → 打印「识别文本 + 解析出的生产日期/保质期」。
 *
 * 为什么要有它：
 *   ① 实施者拿到 key 后，**先跑这一条**就知道自己的 key / 网络 / 代理是否可用（不用先搭小程序）；
 *   ② 它证明**解析规则不用改** —— 识别来源换了，§5.2 F2.7.4 的规则解析照旧能用；
 *   ③ 它是「本地私有配置」这个形态的**第一个真实消费者**（PRD §14.6 ①），
 *      此前仓库里没有任何代码读 `config/minimax.local.json`。
 *
 * ⚠️ 边界（与 `tools/asr-proxy.js`、DoD 90 一致）：
 *   不落盘音频、不打印密钥、不打印识别文本内容到日志以外的任何地方。
 * ⚠️ **本文件不得出现 apiKey 字面量** —— 密钥只能从本地配置读。
 *
 * 用法：
 *   node tools/asr-selftest.js                 # TTS 合成示例句 → 全链路
 *   node tools/asr-selftest.js --file a.wav    # 用自己的音频（wav/mp3）跑后半段
 *   node tools/asr-selftest.js --no-network    # 只体检配置与依赖，不发网络请求
 */
const fs = require("fs");
const path = require("path");
const { spawn } = require("child_process");

const ROOT = path.join(__dirname, "..");
const CFG_PATH = path.join(ROOT, "config", "minimax.local.json");
const PROXY_PATH = path.join(ROOT, "tools", "asr-proxy.js");
const SENTENCE = "纯牛奶，生产日期是 2026 年 10 月 1 日，保质期 6 个月";

function die(msg){ console.error("[asr-selftest] ✗ " + msg); process.exit(1); }
function say(...a){ console.log("[asr-selftest]", ...a); }

function loadConfig(){
  if (!fs.existsSync(CFG_PATH)){
    die("找不到 " + path.relative(ROOT, CFG_PATH) +
        "\n  先复制模板并填入真实密钥：cp config/minimax.example.json config/minimax.local.json");
  }
  const cfg = JSON.parse(fs.readFileSync(CFG_PATH, "utf8"));
  if (!cfg.apiKey || !/^sk-/.test(cfg.apiKey)) die("config/minimax.local.json 里的 apiKey 还没填");
  return cfg;
}

async function tts(cfg, text){
  const r = await fetch(cfg.baseUrl.replace(/\/+$/, "") + "/t2a_v2", {
    method: "POST",
    headers: { "Authorization": "Bearer " + cfg.apiKey, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: "speech-2.8-hd", text: text, stream: false,
      voice_setting: { voice_id: "male-qn-qingse", speed: 1.0, vol: 1.0, pitch: 0 },
      audio_setting: { sample_rate: 32000, bitrate: 128000, format: "mp3", channel: 1 }
    })
  });
  const j = await r.json();
  const hex = j && j.data && j.data.audio;
  if (!hex) die("TTS 合成失败：" + JSON.stringify(j && j.base_resp ? j.base_resp : j).slice(0, 200));
  return Buffer.from(hex, "hex");
}

async function waitHealth(base, tries){
  for (let i = 0; i < tries; i++){
    try{
      const r = await fetch(base + "/health", { cache:"no-store" });
      if (r.ok) return await r.json();
    }catch(e){ /* 还没起来 */ }
    await new Promise(r => setTimeout(r, 400));
  }
  return null;
}

async function main(){
  const args = process.argv.slice(2);
  const noNetwork = args.includes("--no-network");
  const fileIdx = args.indexOf("--file");
  const cfg = loadConfig();
  const model = (cfg.models && cfg.models.asr) || "asr-1.0";
  say("配置就绪 provider=" + cfg.provider + " model=" + model + "（apiKey 已加载，**不显示**）");

  // 解析器来自 L1 纯逻辑层 —— **与小程序端同一份**
  const core = require(path.join(ROOT, "prototype", "core.js"));
  if (typeof core.parseVoiceText !== "function") die("core.js 里找不到 parseVoiceText");

  if (noNetwork){
    const h = await waitHealth("http://127.0.0.1:" + (process.env.ASR_PROXY_PORT || 18788), 1);
    say(h ? "✓ 本地代理已在运行（/health 通）" : "（未检测到本地代理；--no-network 模式不发起网络请求）");
    say("解析器可用：parseVoiceText = " + typeof core.parseVoiceText);
    return;
  }

  // ① 音频
  let audio, format;
  const fileArg = fileIdx >= 0 ? args[fileIdx + 1] : "";
  if (fileArg){
    if (!fs.existsSync(fileArg)) die("音频文件不存在：" + fileArg);
    audio = fs.readFileSync(fileArg);
    format = (path.extname(fileArg).replace(/^\./, "") || "wav").toLowerCase();
    say("用你的音频：" + fileArg + "（" + audio.length + " 字节，格式 " + format + "）");
  } else {
    audio = await tts(cfg, SENTENCE);
    format = "mp3";
    say("TTS 合成示例句完成（" + audio.length + " 字节）");
  }

  // ② 起代理（子进程）
  const port = Number(process.env.ASR_PROXY_PORT || 18788);
  const base = "http://127.0.0.1:" + port;
  const child = spawn(process.execPath, [PROXY_PATH], {
    env: Object.assign({}, process.env, { ASR_PROXY_PORT: String(port) }),
    stdio: ["ignore", "pipe", "pipe"]
  });
  let proxyLog = "";
  child.stdout.on("data", d => { proxyLog += d.toString(); });
  child.stderr.on("data", d => { proxyLog += d.toString(); });
  const bye = () => { try { child.kill(); } catch(e){} };
  process.on("exit", bye);

  const health = await waitHealth(base, 40);
  if (!health){
    bye();
    die("本地代理起不来（端口 " + port + "）。\n  代理日志：\n" + proxyLog.trim());
  }
  say("本地代理就绪 model=" + health.model + "（hasKey=" + health.hasKey + "）");

  // ③ 走代理识别
  const r = await fetch(base + "/asr", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ audioBase64: audio.toString("base64"), format: format })
  });
  const j = await r.json();
  bye();
  if (!j || !j.ok) die("代理返回失败：" + JSON.stringify(j).slice(0, 300));
  say("✓ ASR 识别完成，文本长度 " + (j.text || "").length + "，音频时长 " + (j.duration || "?") + "s");
  say("  识别文本：" + (j.text || "（空）"));

  // ④ 用**同一份**解析器解析（§5.2 F2.7.4：换的只是识别来源，解析规则不动）
  const p = core.parseVoiceText(j.text || "");
  say("  解析：名称=" + JSON.stringify(p.name) + " 生产日期=" + JSON.stringify(p.prod) +
      " 保质期=" + JSON.stringify(p.shelfVal) + p.shelfUnit);
  const ok = !!(p.prod && p.shelfVal);
  say(ok ? "✅ 端到端通过：识别文本能被既有规则解析出日期与保质期" :
           "⚠️ 端到端跑通了，但这条音频没解析出日期/保质期（换一句再说一次；规则解析是**故意**不猜的）");
  process.exit(ok ? 0 : 2);
}

main().catch(e => { console.error("[asr-selftest] ✗ " + (e && e.message ? e.message : e)); process.exit(1); });
