#!/usr/bin/env node
// ============================================================================
// capture.mjs —— 六项体验优化方案比对图 · 出图与自检
// ----------------------------------------------------------------------------
// · 逐张串行启动一个无头 Chrome（同一时刻只有一个实例）；
// · 先用 --dump-dom 量页面内容高度（画布高度 = 内容高度，不出现页面滚动）；
// · 再按 <画布高度> 出 2 倍图；
// · 最后在补偿了 Chrome 窗口 UI 高度后的视口再 dump 一次，检查
//   横向 / 纵向滚动、手机外框是否完整落在画布内、面板标题是否为空；
// · 自检结果写入 shots/audit.json，stdout 最后一行打印 AUDIT 开头的 JSON。
//   任一张不过 → ok=false，进程退出码 1。
//
// Chrome 窗口 UI 高度说明：--dump-dom 模式下 --window-size 的高度含
// 浏览器窗口装饰（本机实测比 innerHeight 多 87px），而 --screenshot 模式
// 按视口高度出图。因此用第一次 dump 的 (4000 - innerHeight) 校准，第二次
// dump 用 “目标高度 + 偏移” 让 innerHeight 正好等于目标高度。
// ============================================================================

import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const CANVAS_WIDTH = 1500;
const SCALE = 2;
const MEASURE_WINDOW_HEIGHT = 4000;

const SHEETS = [
  { id: 'decision-1', file: 'decision-1.html', panels: 3 },
  { id: 'decision-2', file: 'decision-2.html', panels: 4 },
  { id: 'decision-3', file: 'decision-3.html', panels: 3 },
  { id: 'decision-4', file: 'decision-4.html', panels: 4 },
  { id: 'decision-5', file: 'decision-5.html', panels: 3 },
];

const shotsDir = path.join(here, 'shots');
fs.mkdirSync(shotsDir, { recursive: true });

/** 单次 Chrome 调用；调用返回前不会启动下一个。 */
function runChrome(args) {
  const result = spawnSync(CHROME, args, {
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
    timeout: 120000,
  });
  return {
    status: result.status,
    stdout: result.stdout ?? '',
    stderr: result.stderr ?? '',
    error: result.error ? String(result.error) : null,
  };
}

/** Chrome 的 CVDisplayLink 噪声不算错误。 */
function meaningfulStderr(text) {
  return String(text)
    .split(/\r?\n/)
    .filter((line) => line.trim() && !line.includes('CVDisplayLink'))
    .slice(-6)
    .join('\n');
}

function commonArgs(windowHeight) {
  return [
    '--headless=new',
    '--disable-gpu',
    '--hide-scrollbars',
    `--force-device-scale-factor=${SCALE}`,
    `--window-size=${CANVAS_WIDTH},${windowHeight}`,
    '--virtual-time-budget=1500',
    '--run-all-compositor-stages-before-draw',
  ];
}

/** 读取页面自检脚本写进 <html data-audit="…"> 的 JSON。 */
function readAudit(htmlPath, windowHeight) {
  const url = pathToFileURL(htmlPath).href;
  const run = runChrome([...commonArgs(windowHeight), '--dump-dom', url]);
  if (run.error) throw new Error(`Chrome 启动失败：${run.error}`);
  if (run.status !== 0) {
    throw new Error(`dump-dom 退出码 ${run.status}${meaningfulStderr(run.stderr) ? `：${meaningfulStderr(run.stderr)}` : ''}`);
  }
  const match = run.stdout.match(/data-audit="([^"]*)"/s);
  if (!match) throw new Error('页面没有写出 data-audit（内联自检脚本未执行）');
  const raw = match[1]
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&');
  try {
    return JSON.parse(raw);
  } catch (error) {
    throw new Error(`data-audit 不是合法 JSON：${error.message}`);
  }
}

/** 从 PNG 文件头读宽高（IHDR 固定偏移 16 / 20）。 */
function readPngHeader(file) {
  const buffer = fs.readFileSync(file);
  if (buffer.length < 24 || buffer.toString('ascii', 1, 4) !== 'PNG') {
    throw new Error('不是合法 PNG 文件');
  }
  return {
    width: buffer.readUInt32BE(16),
    height: buffer.readUInt32BE(20),
    bytes: fs.statSync(file).size,
  };
}

function checkPageAudit(audit, sheet, errors, label) {
  if (!Array.isArray(audit.titles)) {
    errors.push(`${label}: 缺少面板标题数组`);
    return;
  }
  if (audit.titles.length !== sheet.panels) {
    errors.push(`${label}: 面板标题 ${audit.titles.length} 个，预期 ${sheet.panels} 个`);
  }
  if (audit.emptyTitles !== 0 || audit.titles.some((text) => !String(text).trim())) {
    errors.push(`${label}: 存在空面板标题`);
  }
  if (!Array.isArray(audit.phones) || audit.phones.length !== sheet.panels) {
    errors.push(`${label}: 手机外框 ${audit.phones?.length ?? 0} 个，预期 ${sheet.panels} 个`);
  }
  if (Array.isArray(audit.outside) && audit.outside.length) {
    errors.push(`${label}: 手机外框超出画布：${audit.outside.join(', ')}`);
  }
  if (audit.overflowX) {
    errors.push(`${label}: 出现横向滚动（scrollWidth ${audit.docScrollW} > innerWidth ${audit.vw}）`);
  }
}

const report = {
  ok: true,
  checkedAt: new Date().toISOString(),
  chrome: CHROME,
  canvas: { width: CANVAS_WIDTH, scale: SCALE },
  sheets: [],
};

for (const sheet of SHEETS) {
  const htmlPath = path.join(here, sheet.file);
  const pngRel = `shots/${sheet.id}.png`;
  const pngPath = path.join(here, 'shots', `${sheet.id}.png`);
  const errors = [];
  let width = null;
  let height = null;
  let bytes = null;
  let measured = null;
  let finalAudit = null;

  try {
    if (!fs.existsSync(htmlPath)) throw new Error(`缺少页面：${sheet.file}`);
    if (!fs.existsSync(CHROME)) throw new Error(`找不到 Chrome：${CHROME}`);

    // 1) 量内容高度（用高视口，页头/页脚都在自然文档流里）。
    measured = readAudit(htmlPath, MEASURE_WINDOW_HEIGHT);
    checkPageAudit(measured, sheet, errors, 'measure');

    const canvasHeight = Math.ceil(measured.bodyH);
    if (!Number.isFinite(canvasHeight) || canvasHeight < 400 || canvasHeight > 3000) {
      throw new Error(`画布高度异常：${canvasHeight}`);
    }
    if (measured.docScrollW > CANVAS_WIDTH + 0.5) {
      errors.push(`measure: 文档横向溢出（${measured.docScrollW} > ${CANVAS_WIDTH}）`);
    }
    if (measured.bodyW > CANVAS_WIDTH + 0.5) {
      errors.push(`measure: 文档宽度超出画布（${measured.bodyW}）`);
    }

    // 2) 出图：严格按约定的无头 Chrome 参数，一次一张。
    const url = pathToFileURL(htmlPath).href;
    const shot = runChrome([
      ...commonArgs(canvasHeight),
      `--screenshot=${pngPath}`,
      url,
    ]);
    if (shot.error) throw new Error(`截图 Chrome 启动失败：${shot.error}`);
    if (shot.status !== 0) {
      throw new Error(`截图退出码 ${shot.status}${meaningfulStderr(shot.stderr) ? `：${meaningfulStderr(shot.stderr)}` : ''}`);
    }
    if (!fs.existsSync(pngPath)) throw new Error('截图文件没有生成');

    const png = readPngHeader(pngPath);
    width = png.width;
    height = png.height;
    bytes = png.bytes;

    if (width !== CANVAS_WIDTH * SCALE) {
      errors.push(`PNG 宽度 ${width}，预期 ${CANVAS_WIDTH * SCALE}`);
    }
    if (Math.abs(height - canvasHeight * SCALE) > 2) {
      errors.push(`PNG 高度 ${height}，预期 ${canvasHeight * SCALE}`);
    }
    if (bytes <= 30000) {
      errors.push(`PNG 字节数 ${bytes}，应大于 30000`);
    }

    // 3) 在与截图相同的视口高度上复检滚动 / 外框 / 标题。
    //    dump-dom 的窗口高度含浏览器 UI，先按第一次测量校准。
    const uiOffset = MEASURE_WINDOW_HEIGHT - measured.vh;
    const finalDumpHeight = canvasHeight + Math.max(0, uiOffset);
    finalAudit = readAudit(htmlPath, finalDumpHeight);
    checkPageAudit(finalAudit, sheet, errors, 'final');
    if (Math.abs(finalAudit.vh - canvasHeight) > 1) {
      errors.push(`final: 视口高度 ${finalAudit.vh}，预期 ${canvasHeight}`);
    }
    if (finalAudit.overflowY) {
      errors.push(`final: 出现纵向滚动（scrollHeight ${finalAudit.docScrollH} > innerHeight ${finalAudit.vh}）`);
    }
    if (Math.abs(finalAudit.bodyH - canvasHeight) > 1) {
      errors.push(`final: 内容高度 ${finalAudit.bodyH} 与出图高度 ${canvasHeight} 不一致`);
    }
    if (finalAudit.docScrollW > CANVAS_WIDTH + 0.5) {
      errors.push(`final: 文档横向溢出（${finalAudit.docScrollW} > ${CANVAS_WIDTH}）`);
    }
  } catch (error) {
    errors.push(error.message);
  }

  const sheetReport = {
    id: sheet.id,
    png: pngRel,
    width,
    height,
    bytes,
    errors,
    canvasHeight: measured ? Math.ceil(measured.bodyH) : null,
    measured: measured
      ? {
          titles: measured.titles,
          chips: measured.chips,
          phones: measured.phones,
          outside: measured.outside,
          vw: measured.vw,
          vh: measured.vh,
          bodyH: measured.bodyH,
          scrollW: measured.docScrollW,
        }
      : null,
    final: finalAudit
      ? {
          vw: finalAudit.vw,
          vh: finalAudit.vh,
          bodyH: finalAudit.bodyH,
          scrollW: finalAudit.docScrollW,
          scrollH: finalAudit.docScrollH,
          overflowX: finalAudit.overflowX,
          overflowY: finalAudit.overflowY,
          outside: finalAudit.outside,
          emptyTitles: finalAudit.emptyTitles,
        }
      : null,
  };
  report.sheets.push(sheetReport);
  if (errors.length) report.ok = false;
  process.stderr.write(
    `${sheet.id}: ${errors.length ? 'FAIL' : 'ok'} ${width ?? '-'}x${height ?? '-'} ${bytes ?? '-'}B${errors.length ? ` — ${errors.join(' | ')}` : ''}\n`,
  );
}

fs.writeFileSync(
  path.join(shotsDir, 'audit.json'),
  `${JSON.stringify(report, null, 2)}\n`,
  'utf8',
);

const stdoutPayload = {
  ok: report.ok,
  sheets: report.sheets.map(({ id, png, width, height, bytes, errors }) => ({
    id,
    png,
    width,
    height,
    bytes,
    errors,
  })),
};
process.stdout.write(`AUDIT ${JSON.stringify(stdoutPayload)}\n`);
if (!report.ok) process.exitCode = 1;
