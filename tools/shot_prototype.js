#!/usr/bin/env node
/**
 * tools/shot_prototype.js —— **原型多页面视觉走查截图器**（r66）
 * ============================================================================
 *
 * ## 为什么需要它
 * ---------------------------------------------------------------------------
 * 本机**没有 Playwright 模块**（`npx playwright --version` 能返回版本号，但项目
 * `node_modules` 里没有 `playwright`）→ 常规的「脚本驱动浏览器截图」走不通。
 * → 改用 **headless Chrome 的 `--screenshot` 一次性截图** + **URL 片段驱动页面切换**。
 *
 * ## 怎么切页
 * ---------------------------------------------------------------------------
 * 原型是单页应用（`UI.page` 决定渲染哪个页面）。→ 在 `index.html` 里挂一个
 * **仅在 `?shot=` 参数存在时生效**的钩子：读完 URL 参数后切页并注入种子数据。
 * 这个钩子**只在带 `shot` 参数时启动**，正常访问路径完全不受影响。
 *
 * ## 用法
 * ---------------------------------------------------------------------------
 *   node tools/shot_prototype.js [输出目录]
 *   默认输出到 /tmp/shots
 */
"use strict";

const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.resolve(__dirname, "..");
const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const OUT = process.argv[2] || "/tmp/shots";
const PROTO = "file://" + path.join(ROOT, "prototype", "index.html");

/** 走查页面清单 —— 每一项 = [文件名, 原型页面 id, 是否注入种子数据] */
const PAGES = [
  ["01-tools",      "tools",    true],
  ["02-overview",   "overview", true],
  ["03-home",       "home",     true],
  ["04-home-empty", "home",     false]
];

function shot(name, page, seed){
  const url = PROTO + "?shot=" + encodeURIComponent(page) + "&seed=" + (seed ? "1" : "0");
  const out = path.join(OUT, name + ".png");
  execFileSync(CHROME, [
    "--headless", "--disable-gpu", "--no-sandbox", "--hide-scrollbars",
    "--force-device-scale-factor=2",
    "--window-size=1440,1000",
    "--virtual-time-budget=2500",
    "--screenshot=" + out,
    url
  ], { stdio: ["ignore", "ignore", "pipe"] });
  return { name, out, bytes: fs.statSync(out).size };
}

function main(){
  if (!fs.existsSync(CHROME)){
    console.error("✗ 找不到 Chrome：" + CHROME);
    process.exit(2);
  }
  fs.mkdirSync(OUT, { recursive: true });
  for (const [name, page, seed] of PAGES){
    try{
      const r = shot(name, page, seed);
      console.log("✓ " + r.name + "  " + r.bytes + " bytes  " + r.out);
    }catch(e){
      console.log("✗ " + name + " 截图失败：" + String(e.message).slice(0, 120));
    }
  }
}

if (require.main === module) main();
module.exports = { PAGES };
