#!/usr/bin/env node
// 空跑用的假 date：剧本状态文件里没有 clock 时原样转给真的 /bin/date（时区等行为与真实一致）；
// 有 clock 时按它报——起点 clock.from（秒），每问一次「现在几点」（+%s）往前拨 clock.tick 秒。
// 单批脚本用 +%s 量每个子代理与每条检查命令的用时，真的 date 在空跑里量出来永远是 0 秒，「用时」一列验不到。
// 当前读数记在状态文件旁边的 <状态文件>.clock 里（没有就按 from 新建）：每次调用都是新进程，不落盘就永远停在起点；
// 不写回状态文件本身，免得与执行器改状态时互相覆盖。
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, renameSync, writeFileSync } from "node:fs";

const statePath = process.env.DRYRUN_STATE;
const args = process.argv.slice(2);
const real = () => {
  const result = spawnSync("/bin/date", args, { encoding: "utf8" });
  process.stdout.write(result.stdout ?? "");
  process.stderr.write(result.stderr ?? "");
  process.exit(result.status ?? 1);
};
if (statePath === undefined || args.length !== 1) real();
const state = JSON.parse(readFileSync(statePath, "utf8"));
const clock = state.clock;
if (clock === undefined) real();
if (!Number.isInteger(clock.from) || !Number.isInteger(clock.tick)) {
  console.error("dryrun date: clock 要有整数 from 与 tick");
  process.exit(99);
}
const counter = `${statePath}.clock`;
const saved = existsSync(counter) ? Number(readFileSync(counter, "utf8").trim()) : clock.from;
const current = Number.isInteger(saved) ? saved : clock.from;
// TZ 由执行器设成 Asia/Shanghai：先按本机时区算出偏移，再把钟拨到本机时区，下面统一用 UTC 的取值函数读。
const offset = new Date(current * 1000).getTimezoneOffset();
const now = new Date(current * 1000 - offset * 60000);
const pad = (n) => String(n).padStart(2, "0");
const text = (d) => `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())} ${pad(d.getUTCHours())}:${pad(d.getUTCMinutes())}:${pad(d.getUTCSeconds())}`;
const tz = () => `+${pad(Math.floor(-offset / 60))}${pad(-offset % 60)}`;
const format = { "+%s": String(current), "+%z": tz(now), "+%Y-%m-%d %H:%M:%S %z": `${text(now)} ${tz(now)}` }[args[0]];
if (format === undefined) {
  console.error(`dryrun date: 未预期的调用 ${JSON.stringify(args)}`);
  process.exit(99);
}
// 只有「现在几点」拨快时钟：时区与时间戳的问法不拨，免得同一次记时前后问法不同就对不上。
if (args[0] === "+%s") {
  const temporary = `${counter}.${process.pid}`;
  writeFileSync(temporary, `${current + clock.tick}\n`);
  renameSync(temporary, counter);
}
process.stdout.write(`${format}\n`);
