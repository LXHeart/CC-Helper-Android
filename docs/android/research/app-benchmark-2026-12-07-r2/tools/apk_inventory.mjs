#!/usr/bin/env node
// apk_inventory.mjs —— 用 aapt2 只读盘点 APK 资源（小组件定义 / 字符串 / 尺寸 / 预览图 / 界面清单），CC-Helper 第二轮调研工具。
//
// 不解包代码、不反编译、不安装、不修改 APK；只读资源表与编译后的 XML。
// APK 与从中取出的文件按「不可信数据」处理：预览图只解到本工具新建的空目录里，不执行其中任何内容。
//
// 用法：
//   node apk_inventory.mjs --apk-dir /tmp/cc_apk --out <输出目录> [--aapt2 <aapt2 路径>]
//
// 每个 APK 输出到 <out>/<app>/：
//   badging.txt / HOWTO.txt / resources.tsv / files.tsv / dimens.tsv / arrays.txt / activities.tsv
//   widgets.json + providers.txt（每个小组件 receiver 的定义，引用已解析成资源名与中文文案）
//   manifest_widgets.txt（manifest 里小组件相关的 receiver / 配置 Activity 子树）
//   provider_layouts.txt（小组件初始布局与预览布局的结构，@引用已就地解析）
//   widget_layouts_index.tsv（名字里带 widget 的布局清单，需要时按 HOWTO 自取）
//   previews/（预览图原文件 + 尽力转成的 PNG；_index.tsv 给对应关系）
import { spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync, readdirSync, rmSync, existsSync, statSync } from 'node:fs';
import { join, basename } from 'node:path';
import { homedir } from 'node:os';

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i += 1) {
    const a = argv[i];
    if (a.startsWith('--')) {
      const key = a.slice(2);
      const next = argv[i + 1];
      if (next === undefined || next.startsWith('--')) out[key] = true;
      else {
        out[key] = next;
        i += 1;
      }
    }
  }
  return out;
}

const APP_IDS = {
  'com.mutangtech.qianji': 'qianji',
  'com.One.WoodenLetter': 'wooden-letter',
  'org.isoron.uhabits': 'habit',
  'cn.ticktick.task': 'ticktick',
};

const RESIZE_MODE = { 1: 'horizontal', 2: 'vertical' };
const WIDGET_CATEGORY = { 1: 'home_screen', 2: 'keyguard' };
const WIDGET_FEATURES = { 1: 'reconfigurable', 2: 'configuration_optional', 4: 'hidden_from_picker' };

function findAapt2(explicit) {
  const candidates = [];
  if (explicit && explicit !== true) candidates.push(explicit);
  const roots = [process.env.ANDROID_HOME, process.env.ANDROID_SDK_ROOT, join(homedir(), 'Library/Android/sdk'), join(homedir(), 'Android/Sdk')].filter(Boolean);
  for (const root of roots) {
    const bt = join(root, 'build-tools');
    if (!existsSync(bt)) continue;
    for (const v of readdirSync(bt).sort((a, b) => b.localeCompare(a, 'en', { numeric: true }))) {
      const p = join(bt, v, 'aapt2');
      if (existsSync(p)) candidates.push(p);
    }
  }
  return candidates.length > 0 ? candidates[0] : null;
}

function run(cmd, argv, maxBuffer = 1024 * 1024 * 512) {
  const r = spawnSync(cmd, argv, { maxBuffer });
  if (r.error) throw r.error;
  return { status: r.status, stdout: r.stdout ? r.stdout.toString('utf8') : '', stderr: r.stderr ? r.stderr.toString('utf8') : '', bytes: r.stdout };
}

/** 解析 `aapt2 dump resources`：返回 id → 资源、键 → 资源 两张表。 */
function parseResources(text) {
  const byId = new Map();
  const byKey = new Map();
  let cur = null;
  let curVal = null;
  for (const line of text.split('\n')) {
    const res = /^    resource (0x[0-9a-fA-F]+) (\w+)\/(\S+)/.exec(line);
    if (res) {
      cur = { id: res[1].toLowerCase(), type: res[2], name: res[3], values: [] };
      curVal = null;
      byId.set(cur.id, cur);
      byKey.set(`${cur.type}/${cur.name}`, cur);
      continue;
    }
    if (!cur) continue;
    const val = /^      \(([^)]*)\) ?(.*)$/.exec(line);
    if (val) {
      const config = val[1] === 'default' ? '' : val[1];
      curVal = { config, text: val[2] };
      cur.values.push(curVal);
      continue;
    }
    // 数组等资源的续行（缩进更深）并入上一条值。
    if (curVal && /^\s+\S/.test(line)) curVal.text += ` ${line.trim()}`;
  }
  return { byId, byKey };
}

function fileOf(resource, preferDpi = true) {
  if (!resource) return null;
  const files = resource.values
    .map((v) => {
      const m = /\(file\) (\S+) type=(\S+)/.exec(v.text);
      return m ? { config: v.config, path: m[1], kind: m[2] } : null;
    })
    .filter(Boolean);
  if (files.length === 0) return null;
  if (!preferDpi || files.length === 1) return files.find((f) => f.config === '') || files[0];
  const dpi = (f) => (/\((?:xxx|xx|x|hdpi|tvdpi|mdpi|ldpi)/.test(f.config) ? { xxxhdpi: 5, xxhdpi: 4, xhdpi: 3, hdpi: 2, tvdpi: 2, mdpi: 1, ldpi: 0 }[(/\w+/.exec(f.config) || [''])[0]] || 0 : 0);
  return [...files].sort((a, b) => dpi(b) - dpi(a))[0];
}

/** 取某个语言配置下的取值；值若是指向别的字符串资源（别名），最多跟 3 跳解析到底。 */
function textOf(resource, localeRe, tables, hops = 0) {
  if (!resource) return null;
  const pick = resource.values.find((v) => localeRe.test(v.config));
  if (!pick) return null;
  let text = pick.text;
  const m = /^"(.*)"$/.exec(text);
  if (m) text = m[1];
  if (hops < 3 && tables) {
    const named = /^@(\w+)\/([\w.]+)$/.exec(text);
    const byRef = /^@(0x[0-9a-fA-F]+)$/.exec(text);
    const next = named ? tables.byKey.get(`${named[1]}/${named[2]}`) : byRef ? tables.byId.get(byRef[1].toLowerCase()) : null;
    if (next && next !== resource) return textOf(next, localeRe, tables, hops + 1);
  }
  return text;
}

function zhOf(resource, tables) {
  if (!resource) return null;
  for (const re of [/^zh-rCN$/, /^zh-CN$/, /^zh$/, /^zh-rHK$/, /^zh-rTW$/]) {
    const v = textOf(resource, re, tables);
    if (v !== null) return v;
  }
  return null;
}

function parseXmlTree(text) {
  const root = { tag: '#root', attrs: {}, children: [], depth: -1 };
  const stack = [root];
  for (const line of text.split('\n')) {
    const el = /^(\s*)E: ([\w.$-]+) \(line=\d+\)/.exec(line);
    if (el) {
      const node = { tag: el[2], attrs: {}, children: [], depth: el[1].length / 2 };
      while (stack.length > 0 && stack[stack.length - 1].depth >= node.depth) stack.pop();
      (stack[stack.length - 1] || root).children.push(node);
      stack.push(node);
      continue;
    }
    // 属性名可能是 `android:label`，也可能是完整命名空间 `http://schemas.android.com/apk/res/android:label`（manifest 用后者）。
    const at = /^(\s*)A: ([\w:./-]+?)\(0x[0-9a-fA-F]+\)=(.*)$/.exec(line);
    if (at && stack.length > 1) {
      const name = at[2].split(':').pop();
      stack[stack.length - 1].attrs[name] = at[3].trim();
    }
  }
  return root;
}

function attrValue(raw) {
  if (raw === undefined || raw === null) return null;
  const q = /^"(.*)"(?: \(Raw: .*\))?$/.exec(raw);
  if (q) return { kind: 'literal', value: q[1] };
  const ref = /^@(0x[0-9a-fA-F]+)$/.exec(raw);
  if (ref) return { kind: 'ref', id: ref[1].toLowerCase() };
  const named = /^@(\w+)\/([\w.]+)$/.exec(raw);
  if (named) return { kind: 'named', key: `${named[1]}/${named[2]}` };
  const num = /^(0x[0-9a-fA-F]+|-?\d+(?:\.\d+)?)(dp|sp|px|)?$/.exec(raw);
  if (num) return { kind: 'number', value: Number(num[1].startsWith('0x') ? parseInt(num[1], 16) : Number(num[1])), unit: num[3] || '' };
  return { kind: 'other', value: raw };
}

function findNodes(node, tag) {
  const out = [];
  for (const child of node.children) {
    if (child.tag === tag) out.push(child);
    out.push(...findNodes(child, tag));
  }
  return out;
}

function childrenNamed(node, tag) {
  return node.children.filter((c) => c.tag === tag);
}

function tsvEscape(v) {
  return v === null || v === undefined ? '' : String(v).replace(/[\t\r\n]+/g, ' ');
}

/** 位标志 → 名称；表里只取单一位（2 的幂）的项，组合值由它们拼出来。 */
function decodeIntFlags(value, table) {
  if (!value || value.kind !== 'number') return value && value.kind === 'literal' ? value.value : '';
  const bits = value.value;
  const names = Object.entries(table)
    .filter(([bit]) => Number(bit) !== 0 && (Number(bit) & (Number(bit) - 1)) === 0 && (bits & Number(bit)) !== 0)
    .map(([, name]) => name);
  return names.length > 0 ? names.join('|') : String(bits);
}

/** 把解析后的引用文本压成表格单元格里要的值：`@dimen/x [320dp]` → `320dp`，`@string/y 「文案」` → `文案`。 */
function plain(text) {
  if (text === undefined || text === null) return '';
  const b = /^@[\w/.$]+ \[(.*)\]$/.exec(String(text));
  if (b) return b[1].replace(/\.000000/g, '');
  const q = /^@[\w/.$]+ 「(.*)」$/.exec(String(text));
  if (q) return q[1];
  return String(text).replace(/\.000000/g, '');
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (!args['apk-dir'] || !args.out) {
    console.error('用法: node apk_inventory.mjs --apk-dir <APK 目录> --out <输出目录> [--aapt2 <路径>]');
    process.exit(2);
  }
  const aapt2 = findAapt2(args.aapt2);
  const summary = { aapt2, apps: [], errors: [] };
  if (!aapt2) {
    summary.errors.push('找不到 aapt2（请用 --aapt2 指定，或设置 ANDROID_HOME）');
    console.log(JSON.stringify(summary));
    process.exit(1);
  }
  const apks = readdirSync(args['apk-dir']).filter((f) => f.endsWith('.apk')).sort();
  for (const apkName of apks) {
    const apk = join(args['apk-dir'], apkName);
    const info = { apk: apkName, app: apkName.replace(/\.apk$/, ''), package: '', versionName: '', providers: 0, strings: 0, previews: 0, errors: [] };
    try {
      const badging = run(aapt2, ['dump', 'badging', apk]);
      if (badging.status !== 0) throw new Error(`aapt2 dump badging 失败: ${badging.stderr.slice(0, 300)}`);
      const pkg = /package: name='([^']+)' versionCode='[^']*' versionName='([^']+)'/.exec(badging.stdout);
      info.package = pkg ? pkg[1] : '';
      info.versionName = pkg ? pkg[2] : '';
      info.app = APP_IDS[info.package] || info.package || info.app;
      const outDir = join(args.out, info.app);
      mkdirSync(outDir, { recursive: true });
      writeFileSync(join(outDir, 'badging.txt'), badging.stdout);

      const resDump = run(aapt2, ['dump', 'resources', apk]);
      if (resDump.status !== 0) throw new Error(`aapt2 dump resources 失败: ${resDump.stderr.slice(0, 300)}`);
      const tables = parseResources(resDump.stdout);
      const { byId, byKey } = tables;

      // resources.tsv：字符串 / 尺寸 / 颜色 / 布尔（默认值 + 中文）；files.tsv：文件型资源 → 混淆后的真实路径。
      const resLines = ['id\t资源\t类型\t默认值\t中文(zh-rCN 优先)\t其它配置数'];
      const fileLines = ['id\t资源\t类型\t配置\t文件\t格式'];
      const dimenLines = ['资源\t默认值\t其它配置'];
      const arrayLines = ['# 字符串数组 / 复数资源（只列默认与中文配置；每行：资源名 | 配置 | 项，以 ｜ 分隔）'];
      for (const res of byId.values()) {
        if (['string', 'dimen', 'color', 'bool', 'integer'].includes(res.type)) {
          const def = textOf(res, /^$/, tables);
          const zh = zhOf(res, tables);
          const others = res.values.filter((v) => v.config !== '').length;
          resLines.push([res.id, `${res.type}/${res.name}`, res.type, tsvEscape(def), tsvEscape(zh), others].join('\t'));
          if (res.type === 'dimen') {
            dimenLines.push([`${res.type}/${res.name}`, tsvEscape(def), tsvEscape(res.values.filter((v) => v.config !== '').map((v) => `${v.config || 'default'}=${v.text}`).join('; '))].join('\t'));
          }
          if (res.type === 'string') info.strings += 1;
        } else if (['array', 'plurals'].includes(res.type)) {
          arrayLines.push(`## ${res.type}/${res.name}`);
          for (const v of res.values) {
            if (v.config !== '' && !/^zh/.test(v.config)) continue;
            arrayLines.push(`${v.config || 'default'} | ${v.text.replace(/\s+/g, ' ').slice(0, 3000)}`);
          }
        } else if (['xml', 'layout', 'drawable', 'mipmap', 'raw', 'font', 'animator', 'anim', 'menu', 'navigation', 'color'].includes(res.type)) {
          for (const v of res.values) {
            const m = /\(file\) (\S+) type=(\S+)/.exec(v.text);
            if (m) fileLines.push([res.id, `${res.type}/${res.name}`, res.type, v.config || 'default', m[1], m[2]].join('\t'));
          }
        }
      }
      writeFileSync(join(outDir, 'resources.tsv'), `${resLines.join('\n')}\n`);
      writeFileSync(join(outDir, 'files.tsv'), `${fileLines.join('\n')}\n`);
      writeFileSync(join(outDir, 'dimens.tsv'), `${dimenLines.join('\n')}\n`);
      writeFileSync(join(outDir, 'arrays.txt'), `${arrayLines.join('\n')}\n`);

      const resolveRef = (raw) => {
        const v = attrValue(raw);
        if (!v) return { raw: raw ?? '', text: '' };
        if (v.kind === 'ref' && byId.has(v.id)) {
          const r = byId.get(v.id);
          const key = `${r.type}/${r.name}`;
          if (r.type === 'string') return { raw, text: `@${key} 「${zhOf(r, tables) ?? textOf(r, /^$/, tables) ?? ''}」`, res: r };
          if (['dimen', 'color', 'bool', 'integer'].includes(r.type)) return { raw, text: `@${key} [${textOf(r, /^$/, tables) ?? ''}]`, res: r };
          if (r.type === 'layout' || r.type === 'xml') return { raw, text: `@${key} (${(fileOf(r) || {}).path || '?'})`, res: r };
          return { raw, text: `@${key}`, res: r };
        }
        if (v.kind === 'number') return { raw, text: `${v.value}${v.unit}`, num: v };
        if (v.kind === 'literal') return { raw, text: v.value };
        return { raw, text: raw };
      };
      // 某属性真正的数值：字面数字，或指向 integer / dimen 资源时取其默认值。
      const numOf = (r) => {
        if (r.num) return r.num.value;
        if (r.res && ['integer', 'dimen'].includes(r.res.type)) {
          const n = Number.parseFloat(String(textOf(r.res, /^$/, tables)));
          return Number.isFinite(n) ? n : NaN;
        }
        return NaN;
      };

      // manifest：界面清单、小组件 receiver 与配置 Activity。
      const man = run(aapt2, ['dump', 'xmltree', '--file', 'AndroidManifest.xml', apk]);
      if (man.status !== 0) throw new Error(`aapt2 dump xmltree AndroidManifest.xml 失败: ${man.stderr.slice(0, 300)}`);
      const manifest = parseXmlTree(man.stdout);
      const actLines = ['类型\t类名\t中文名\t默认名\t导出\t启用\t上级 Activity\tintent-filter 动作'];
      for (const tag of ['activity', 'activity-alias']) {
        for (const node of findNodes(manifest, tag)) {
          const name = attrValue(node.attrs.name)?.value || '';
          const label = resolveRef(node.attrs.label);
          const labelZh = label.res ? zhOf(label.res, tables) : null;
          const parentMeta = childrenNamed(node, 'meta-data').find((m) => attrValue(m.attrs.name)?.value === 'android.support.PARENT_ACTIVITY');
          actLines.push(
            [
              tag,
              name,
              tsvEscape(labelZh ?? plain(label.text)),
              tsvEscape(label.res ? textOf(label.res, /^$/, tables) ?? '' : ''),
              attrValue(node.attrs.exported)?.value ?? '',
              attrValue(node.attrs.enabled)?.value ?? 'true',
              parentMeta ? attrValue(parentMeta.attrs.value)?.value ?? '' : '',
              tsvEscape(findNodes(node, 'action').map((a) => attrValue(a.attrs.name)?.value || '').filter(Boolean).join(' ｜ ')),
            ].join('\t'),
          );
        }
      }
      writeFileSync(join(outDir, 'activities.tsv'), `${actLines.join('\n')}\n`);

      const widgets = [];
      for (const receiver of findNodes(manifest, 'receiver')) {
        const metas = childrenNamed(receiver, 'meta-data');
        const providerMeta = metas.find((m) => attrValue(m.attrs.name)?.value === 'android.appwidget.provider');
        if (!providerMeta) continue;
        const ref = attrValue(providerMeta.attrs.resource);
        const key = ref && ref.kind === 'ref' && byId.has(ref.id) ? `${byId.get(ref.id).type}/${byId.get(ref.id).name}` : ref && ref.key ? ref.key : null;
        const label = resolveRef(receiver.attrs.label);
        widgets.push({
          receiver: attrValue(receiver.attrs.name)?.value || '',
          receiverLabel: plain(label.text) || null,
          receiverLabelZh: label.res ? zhOf(label.res, tables) : null,
          exported: attrValue(receiver.attrs.exported)?.value ?? null,
          enabled: attrValue(receiver.attrs.enabled)?.value ?? 'true',
          providerKey: key,
          actions: findNodes(receiver, 'action').map((a) => attrValue(a.attrs.name)?.value).filter(Boolean),
        });
      }
      const configureActivities = findNodes(manifest, 'activity')
        .filter((a) => findNodes(a, 'action').some((x) => attrValue(x.attrs.name)?.value === 'android.appwidget.action.APPWIDGET_CONFIGURE'))
        .map((a) => attrValue(a.attrs.name)?.value || '');

      // 每个 provider：解析定义、布局、预览图。
      const previewDir = join(outDir, 'previews');
      rmSync(previewDir, { force: true, recursive: true });
      mkdirSync(previewDir, { recursive: true });
      const previewIndex = ['小组件\tprovider 类\t预览资源\t原文件\t格式\tPNG'];
      const layoutSeen = new Set();
      const layoutOut = [];
      const dumpLayout = (res, depth) => {
        const f = fileOf(res);
        if (!f || layoutSeen.has(f.path)) return;
        layoutSeen.add(f.path);
        const tree = run(aapt2, ['dump', 'xmltree', '--file', f.path, apk]);
        if (tree.status !== 0) {
          layoutOut.push(`## ${res.type}/${res.name} → ${f.path}（aapt2 读取失败）`);
          return;
        }
        const parsed = parseXmlTree(tree.stdout);
        const lines = [`## ${res.type}/${res.name} → ${f.path}`];
        const walk = (node, indent) => {
          lines.push(`${indent}<${node.tag}>`);
          for (const [name, raw] of Object.entries(node.attrs)) lines.push(`${indent}  ${name} = ${resolveRef(raw).text}`);
          for (const child of node.children) walk(child, `${indent}  `);
        };
        for (const top of parsed.children) walk(top, '');
        layoutOut.push(lines.join('\n'));
        if (depth > 0) {
          for (const inc of findNodes(parsed, 'include')) {
            const lay = attrValue(inc.attrs.layout);
            if (lay && lay.kind === 'ref' && byId.has(lay.id)) dumpLayout(byId.get(lay.id), depth - 1);
          }
        }
      };
      for (const w of widgets) {
        const provider = w.providerKey ? byKey.get(w.providerKey) || null : null;
        const pf = provider ? fileOf(provider, false) : null;
        w.providerFile = pf ? pf.path : null;
        w.attrs = {};
        w.attrsResolved = {};
        w.attrsNum = {};
        w.layouts = [];
        if (pf) {
          const tree = run(aapt2, ['dump', 'xmltree', '--file', pf.path, apk]);
          if (tree.status !== 0) info.errors.push(`${w.providerKey}: xmltree ${pf.path} 失败`);
          else {
            const node = parseXmlTree(tree.stdout).children[0];
            for (const [name, raw] of Object.entries(node ? node.attrs : {})) {
              const r = resolveRef(raw);
              w.attrs[name] = raw;
              w.attrsResolved[name] = r.text;
              w.attrsNum[name] = numOf(r);
              if (name === 'resizeMode') w.attrsResolved[name] = decodeIntFlags(attrValue(raw), RESIZE_MODE);
              if (name === 'widgetCategory') w.attrsResolved[name] = decodeIntFlags(attrValue(raw), WIDGET_CATEGORY);
              if (name === 'widgetFeatures') w.attrsResolved[name] = decodeIntFlags(attrValue(raw), WIDGET_FEATURES);
              if ((name === 'initialLayout' || name === 'previewLayout') && r.res) {
                w.layouts.push({ role: name, key: `${r.res.type}/${r.res.name}`, file: (fileOf(r.res) || {}).path || null });
                dumpLayout(r.res, 1);
              }
              if (name === 'previewImage' && r.res) {
                const f = fileOf(r.res) || null;
                w.preview = { key: `${r.res.type}/${r.res.name}`, file: f ? f.path : null, kind: f ? f.kind : null };
                if (f) {
                  const ext = (/\w+$/.exec(f.kind) || ['bin'])[0].toLowerCase();
                  const base = (w.providerKey || w.receiver).replace(/^xml\//, '');
                  const target = join(previewDir, `${base}.${ext}`);
                  const got = run('unzip', ['-p', apk, f.path]);
                  if (got.status === 0 && got.bytes.length > 0) {
                    writeFileSync(target, got.bytes);
                    let png = '';
                    if (ext === 'png') png = basename(target);
                    else if (ext !== 'xml') {
                      const pngPath = join(previewDir, `${base}.png`);
                      const conv = run('sips', ['-s', 'format', 'png', target, '--out', pngPath]);
                      if (conv.status === 0 && existsSync(pngPath)) png = basename(pngPath);
                    }
                    w.preview.local = basename(target);
                    w.preview.png = png || null;
                    previewIndex.push([base, w.receiver, w.preview.key, f.path, f.kind, png || '（未转换）']);
                    info.previews += 1;
                  } else w.preview.error = 'unzip 取文件失败';
                }
              }
            }
          }
        }
        w.configureActivities = configureActivities;
      }
      info.providers = widgets.length;
      writeFileSync(join(outDir, 'widgets.json'), `${JSON.stringify({ package: info.package, versionName: info.versionName, configureActivities, widgets }, null, 1)}\n`);
      writeFileSync(join(outDir, 'previews', '_index.tsv'), `${previewIndex.join('\n')}\n`);
      writeFileSync(join(outDir, 'provider_layouts.txt'), `${layoutOut.join('\n\n')}\n`);

      // providers.txt：人读的小组件定义表。
      const pLines = [
        `# ${info.package} ${info.versionName} —— 桌面小组件定义（aapt2 静态读取，共 ${widgets.length} 个 provider）`,
        `# 配置 Activity（APPWIDGET_CONFIGURE）：${configureActivities.length > 0 ? configureActivities.join('；') : '未声明'}`,
        '',
        '| # | provider 资源 | receiver | 名称 | 一句话说明 | 最小宽×高 | 目标格数 | 可缩放 | 刷新 | 重新配置 | 配置 Activity | 预览图 |',
        '|---|---|---|---|---|---|---|---|---|---|---|---|',
      ];
      widgets.forEach((w, i) => {
        const a = w.attrsResolved;
        const size = [plain(a.minWidth), plain(a.minHeight)].filter((v) => v !== '').join(' × ') || '—';
        const cells = plain(a.targetCellWidth) && plain(a.targetCellHeight) ? `${plain(a.targetCellWidth)}×${plain(a.targetCellHeight)}` : '未声明';
        const period = w.attrsNum.updatePeriodMillis;
        const refresh = Number.isFinite(period) ? `${Math.round(period / 60000)} 分钟` : '未声明';
        const features = a.widgetFeatures === '' ? '否' : a.widgetFeatures || '否';
        const previewFile = w.preview && w.preview.png ? `previews/${w.preview.png}` : '无';
        pLines.push(
          `| ${i + 1} | ${w.providerKey || '（未解析）'} | ${w.receiver.split('.').pop()}${w.enabled === 'false' ? '（已停用）' : ''} | ${w.receiverLabelZh || w.receiverLabel || '—'} | ${plain(a.description) || '—'} | ${size} | ${cells} | ${a.resizeMode || '—'} | ${refresh} | ${features} | ${a.configure ? a.configure.split('.').pop() : '无'} | ${previewFile} |`,
        );
      });
      pLines.push('', '## 逐个定义', '');
      widgets.forEach((w, i) => {
        pLines.push(`### ${i + 1}. ${w.receiverLabelZh || w.receiverLabel || w.providerKey || w.receiver}`);
        pLines.push(`- receiver: ${w.receiver}（exported=${w.exported ?? '未声明'}，enabled=${w.enabled}）`);
        for (const [name, text] of Object.entries(w.attrsResolved)) pLines.push(`- ${name}: ${text}`);
        pLines.push('');
      });
      writeFileSync(join(outDir, 'providers.txt'), `${pLines.join('\n')}\n`);

      // manifest 相关子树（原文行）：小组件 receiver 与配置 Activity。
      const manLines = man.stdout.split('\n');
      const keep = new Set();
      const keepElement = (idx) => {
        const indent = manLines[idx].search(/\S/);
        keep.add(idx);
        for (let k = idx + 1; k < manLines.length; k += 1) {
          if (manLines[k].search(/\S/) <= indent) break;
          keep.add(k);
        }
      };
      // 元素名在 `E: xxx` 行，类名在其后的属性行，所以先找到属性行再向上找最近的元素起始行。
      const elementStart = (attrIdx, tag) => {
        for (let k = attrIdx; k >= 0; k -= 1) {
          if (new RegExp(`\\bE: ${tag}\\b`).test(manLines[k])) return k;
        }
        return -1;
      };
      for (const w of widgets) {
        const attrIdx = manLines.findIndex((l) => /:name\(0x01010003\)=/.test(l) && l.includes(`="${w.receiver}"`));
        const idx = attrIdx === -1 ? -1 : elementStart(attrIdx, 'receiver');
        if (idx !== -1) keepElement(idx);
      }
      for (const name of configureActivities) {
        const attrIdx = manLines.findIndex((l) => /:name\(0x01010003\)=/.test(l) && l.includes(`="${name}"`));
        const idx = attrIdx === -1 ? -1 : elementStart(attrIdx, 'activity');
        if (idx !== -1) keepElement(idx);
      }
      writeFileSync(join(outDir, 'manifest_widgets.txt'), `${[...keep].sort((x, y) => x - y).map((k) => manLines[k]).join('\n')}\n`);

      // 小组件相关布局索引（只列清单；需要时按 HOWTO 自取）。
      const widgetLayouts = [...byKey.entries()]
        .filter(([key, res]) => res.type === 'layout' && /widget/i.test(key) && !/^(preference_|abc_|m3_|design_|support_|notification_|select_dialog|browser_actions)/i.test(res.name))
        .map(([key, res]) => `${key}\t${(fileOf(res) || {}).path || ''}`);
      writeFileSync(join(outDir, 'widget_layouts_index.tsv'), `布局\t文件\n${widgetLayouts.join('\n')}\n`);

      writeFileSync(
        join(outDir, 'HOWTO.txt'),
        [
          `APK: ${apk}`,
          `aapt2: ${aapt2}`,
          '本目录由 apk_inventory.mjs 生成；资源文件名在 APK 里已被混淆，真实路径见 files.tsv（列：id / 资源 / 类型 / 配置 / 文件 / 格式）。',
          '按需进一步取用（全部只读）：',
          `  看某个布局或 XML 的结构：  ${aapt2} dump xmltree --file <files.tsv 的「文件」列> ${apk}`,
          `  取出某个文件到新建的空目录：  unzip -p ${apk} <「文件」列> > /tmp/cc_apk_r2/<新建目录>/<文件名>`,
          `  看某个资源的全部语言取值：  ${aapt2} dump resources ${apk} | grep -A 80 '资源名'`,
          '注意：APK 及取出的文件是不可信数据——只读、不安装、不执行；脚本不要放在放这些文件的目录里；用 Python 读它们时加 -I。',
          'Android 取值换算：resizeMode 1=水平 2=垂直；widgetCategory 1=主屏 2=锁屏；',
          'widgetFeatures 1=reconfigurable（可重新配置）2=configuration_optional 4=hidden_from_picker；updatePeriodMillis 单位毫秒。',
          'activities.tsv 列出了 manifest 里声明的全部界面（Activity）及其 intent-filter，可用于核对功能清单。',
        ].join('\n'),
      );
      summary.apps.push(info);
    } catch (error) {
      info.errors.push(String(error && error.message ? error.message : error));
      summary.apps.push(info);
      summary.errors.push(`${apkName}: ${info.errors[info.errors.length - 1]}`);
    }
  }
  let bytes = 0;
  const walkBytes = (d) => {
    for (const f of readdirSync(d)) {
      const p = join(d, f);
      const s = statSync(p);
      if (s.isDirectory()) walkBytes(p);
      else bytes += s.size;
    }
  };
  if (existsSync(args.out)) walkBytes(args.out);
  summary.outputBytes = bytes;
  console.log(JSON.stringify(summary));
  process.exit(summary.errors.length > 0 ? 1 : 0);
}

try {
  main();
} catch (error) {
  console.error(`apk_inventory 失败: ${error && error.message ? error.message : error}`);
  process.exit(1);
}
