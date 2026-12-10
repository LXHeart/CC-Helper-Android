#!/usr/bin/env node
// 空跑用的假 dart：只认 `dart format`。「没格式化」用文件里的 UNFORMATTED 标记行表示——
// 检查模式（--output=none --set-exit-if-changed）见到就退出 1；写入模式把标记行删掉并报处理个数。
// 剧本状态 formatSilent 为 true 时哪个文件都不处理、也不打印 Formatted 行，模拟「报了找不到文件却退出 0」。
import { readFileSync, writeFileSync } from "node:fs";

const args = process.argv.slice(2);
const flags = args.slice(1).filter((one) => one.startsWith("--"));
const checking = flags.includes("--output=none") && flags.includes("--set-exit-if-changed");
const known = new Set(["--output=none", "--set-exit-if-changed"]);
const statePath = process.env.DRYRUN_STATE;
if (args[0] !== "format" || flags.some((one) => !known.has(one)) || (!checking && flags.length > 0) || statePath === undefined) {
  console.error(`dryrun dart: 未预期的调用 ${JSON.stringify(args)}`);
  process.exit(99);
}
const paths = args.slice(1).filter((one) => !one.startsWith("--"));
const messy = (text) => /UNFORMATTED/.test(text);
if (checking) {
  // 提交前的版本经标准输入传入（此时没有路径参数）。
  const sources = paths.length > 0 ? paths.map((one) => readFileSync(one, "utf8")) : [readFileSync(0, "utf8")];
  const dirty = sources.length - sources.filter((text) => !messy(text)).length;
  if (dirty > 0) {
    for (let index = 0; index < dirty; index += 1) console.log(`Changed ${paths[index] ?? "<stdin>"}`);
    process.exit(1);
  }
  process.exit(0);
}
const silent = JSON.parse(readFileSync(statePath, "utf8")).formatSilent === true;
let handled = 0;
let changed = 0;
for (const one of paths) {
  let text;
  try {
    text = readFileSync(one, "utf8");
  } catch {
    console.log(`No file or directory found at '${one}'.`);
    continue;
  }
  if (silent) continue;
  handled += 1;
  if (!messy(text)) continue;
  writeFileSync(one, text.split("\n").filter((line) => !line.includes("UNFORMATTED")).join("\n"));
  changed += 1;
}
if (!silent) {
  const unit = handled === 1 ? "file" : "files";
  console.log(`Formatted ${handled} ${unit} (${changed} changed) in 0.02 seconds.`);
}
process.exit(0);
