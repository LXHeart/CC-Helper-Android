// actions.mjs —— 假 npm 钩子的一次性动作：由剧本在运行途中安排，例如「这一刻别的会话往远端 main 推了东西」。
// 动作都在夹具的另一个克隆（state.other）里做，模拟「别人」；不认的动作直接报错。
import { appendFileSync, mkdirSync, writeFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { dirname, join } from "node:path";

export async function runHook(state, action) {
  if (action.type !== "remoteAdvance") throw new Error(`dryrun: 未登记的钩子动作 ${JSON.stringify(action)}`);
  const cwd = state.other;
  const git = (...args) => {
    const result = spawnSync("git", args, { cwd, encoding: "utf8" });
    if (result.status !== 0) {
      throw new Error(`钩子 remoteAdvance：git ${args.join(" ")} 失败（${result.status}）：${result.stderr.slice(0, 400)}`);
    }
    return result.stdout;
  };
  git("fetch", "-q", "origin");
  git("merge", "-q", "--ff-only", "origin/main");
  for (const one of action.writes ?? []) {
    const path = join(cwd, one.path);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, one.content);
  }
  for (const one of action.appends ?? []) appendFileSync(join(cwd, one.path), one.line);
  git("add", "-A");
  git("commit", "-q", "-m", action.message);
  git("push", "-q", "origin", "main");
}
