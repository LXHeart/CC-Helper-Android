/**
 * PRD §12「上报字段白名单」的**唯一解析口径**（r30 新增共享模块）。
 * ============================================================================
 * ⚠️ **为什么抽成共享模块**：
 *   `tools/selfcheck.js`（原型侧）与 `tools/minicheck.js`（小程序侧）**都要**
 *   拿 §12 的事件表去和共享层的 `TRACK_ALLOWED` 对账。
 *   → 此前 `prd12Fields` / `prd12Table` 只住在 minicheck.js 里 → selfcheck 侧若另写一份，
 *     两份**解析口径**迟早漂移（一边多抽一个字段、另一边少抽一个）
 *     → 对账变成「两套口径互相比」= **恒真的假绿**（比没有对账更危险）。
 *   → 现在**只有这一份**实现，两端 require 同一个文件。
 *
 * ⚠️ **口径本身（为什么不能按「所有 ASCII 词」抽）**：
 *   §12 事件表的一格里塞着大量噪声词（`number` / `demo` / `true` / `c_med` …）。
 *   实测：按「所有 ASCII 词」抽 → **17/21 个事件误报**；
 *   按下面的**语法位置**抽 → 22/22 个事件**逐名精确相等**。
 *   语法位置有两种：
 *     ① 「标识符（用 `、` 或 `/` 连接）+ 紧跟 ( / （」
 *     ② 「标识符 + 全角冒号」
 *   → 先剥掉行内代码块（枚举值 / 函数名不是字段）。
 *
 * ⚠️ **这个模块只读 `docs/requirements/expiry/prd.md`（2026-11-02 迁移：原 docs/PRD.md），不含任何业务判断** —— 纯解析。
 */
"use strict";

const fs = require("fs");
const path = require("path");

/** 仓库根（`tools/` 的上一级）。⚠️ 用 `__dirname` 定位 → 变异闸把整仓复制到临时目录后仍然指向**那一份**的 PRD。 */
const ROOT = path.join(__dirname, "..");
const PRD_PATH = path.join(ROOT, "docs", "requirements", "expiry", "prd.md");   // 2026-11-02 迁移

/**
 * 从 PRD §12 的一行里解析出「这个事件声明了哪些字段」。
 * @param {string} body 事件表某一行的「关键参数」列（含后续说明列）
 * @returns {Set<string>} 字段名集合
 */
function prd12Fields(body){
  const b = body.replace(/`[^`]*`/g, "");
  const out = new Set();
  for (const m of b.matchAll(/((?:[a-z][a-z0-9_]*\s*[、\/]\s*)*[a-z][a-z0-9_]*)\s*[（(]/g)){
    for (const part of m[1].split(/[、\/]/)) out.add(part.trim());
  }
  for (const m of b.matchAll(/([a-z][a-z0-9_]*)\s*：/g)) out.add(m[1]);
  return out;
}

/**
 * PRD §12 的事件表：{ 事件 id → 该行声明的字段集合 }。
 * ⚠️ 事件行以 `| \`event_id\` |` 开头；**只有以反引号包住的事件 id 才算事件行**
 *   （§12 里还有「可测性复核清单」那张表，行首是 `#` / 数字 → 天然不匹配）。
 * @returns {Object<string, Set<string>>}
 */
function prd12Table(){
  const prd = fs.readFileSync(PRD_PATH, "utf8");
  const i12 = prd.indexOf("## 12.");
  const i13 = prd.indexOf("## 13.");
  assert(i12 >= 0 && i13 > i12, "expiry/prd.md 里找不到 §12 / §13 的区间（标题被改了？）");
  const sec12 = prd.slice(i12, i13);
  const out = {};
  for (const line of sec12.split("\n")){
    const m = /^\|\s*`([a-z_]+)`\s*\|/.exec(line);
    if (!m) continue;
    // ⚠️ 列切分：第 1 列 = 事件 id，第 2 列 = 触发时机，第 3 列起 = 关键参数 → 取「关键参数 + 后续说明」
    out[m[1]] = prd12Fields(line.split("|").slice(1, -1).slice(2).join("|"));
  }
  return out;
}

/** 断言（这个模块也要能自己说「哪里不对」）。 */
function assert(cond, msg){
  if (!cond) throw new Error(msg || "断言失败");
}

module.exports = { prd12Fields, prd12Table, PRD_PATH, ROOT };
