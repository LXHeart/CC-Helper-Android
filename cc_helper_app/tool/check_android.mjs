import { spawnSync } from 'node:child_process';

const checks = [
  'analyze:android',
  'test:android',
  'check:tokens',
  'check:contrast',
  'check:bare-colors',
];
const npm = process.platform === 'win32' ? 'npm.cmd' : 'npm';
const results = [];
for (const check of checks) {
  console.log('\n== ' + check + ' ==');
  const { status, error, signal } = spawnSync(npm, ['run', check], {
    stdio: 'inherit',
    shell: process.platform === 'win32',
  });
  results.push([check, error?.message ?? signal ?? status ?? '未运行']);
}

console.log('\n== Android 检查汇总 ==');
for (const [check, result] of results) {
  console.log(result === 0 ? 'PASS ' + check : 'FAIL ' + check + ' (' + result + ')');
}
process.exitCode = results.some(([, result]) => result !== 0) ? 1 : 0;
