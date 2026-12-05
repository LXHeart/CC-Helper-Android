// ============================================================================
// tool/redesign_capture_index.dart —— 由 manifest.json / overflow-sweep.json 生成画廊
// ----------------------------------------------------------------------------
// 用法（在 cc_helper_app/ 下，通常由 tool/redesign_capture.sh 自动调用）：
//   dart run tool/redesign_capture_index.dart ../docs/design/redesign-2026-11-30/before
//
// 产物：<目录>/index.html —— 按页面清单的页面 id 分组，每个站点一张卡：
//   站点 id / 呈现的状态 / 浅色图 / 深色图 / 文字抄录链接 / 运行期错误；
//   页末附「320dp + 2.0 倍字号」溢出扫描表。全部相对路径引用。
// ============================================================================
import 'dart:convert';
import 'dart:io';

/// 页面清单（与 redesign-2026-11-30 的页面 id / 标题一致；顺序即画廊顺序）。
const List<(String, String)> kPages = <(String, String)>[
  ('chat-home', '对话页（主流程）'),
  ('chat-cards', '对话流内结果卡族'),
  ('chat-composer', '对话页输入区与语音'),
  ('dc-home', '数据中心入口'),
  ('dc-list', '模块列表页'),
  ('dc-category-manager', '分类管理对话框'),
  ('dc-detail', '模块详情页'),
  ('habit-calendar', '习惯历史日历'),
  ('dc-form', '模块表单页'),
  ('settings', '设置页'),
  ('settings-dialogs', '设置页对话框与底部面板'),
  ('strong-confirm-dialog', '强确认对话框'),
  ('home-widgets', '桌面小组件面'),
  ('launch-splash', '启动页'),
];

String esc(Object? text) => htmlEscape.convert('${text ?? ''}').replaceAll('\n', '<br>');

/// 站点 id → 所属页面 id（最长的匹配前缀：等于页面 id，或「页面id-」开头）。
String pageOf(String stationId) {
  for (final (id, _) in kPages) {
    if (stationId == id) return id;
  }
  for (final (id, _) in kPages) {
    if (stationId.startsWith('$id-')) return id;
  }
  return '(未归组)';
}

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tool/redesign_capture_index.dart <output-dir>');
    exit(2);
  }
  final dir = Directory(args.first);
  final manifestFile = File('${dir.path}/manifest.json');
  if (!manifestFile.existsSync()) {
    stderr.writeln('manifest.json not found in ${dir.path}');
    exit(1);
  }
  final manifest = jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
  final stations = (manifest['stations'] as List<dynamic>? ?? <dynamic>[])
      .cast<Map<String, dynamic>>();

  final sweepFile = File('${dir.path}/overflow-sweep.json');
  Map<String, dynamic>? sweep;
  if (sweepFile.existsSync()) {
    sweep = jsonDecode(sweepFile.readAsStringSync()) as Map<String, dynamic>;
  }

  // 分组。
  final groups = <String, List<Map<String, dynamic>>>{};
  for (final station in stations) {
    groups.putIfAbsent(pageOf(station['id'] as String), () => <Map<String, dynamic>>[]).add(station);
  }

  final buf = StringBuffer();
  buf.write('''<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>CC Helper 改版前基线 · 逐页截图</title>
<style>
  :root { color-scheme: light dark; }
  body { margin: 0; padding: 24px; font: 15px/1.6 -apple-system, "PingFang SC", "Helvetica Neue", sans-serif; background: #f6f3ee; color: #2b2530; }
  h1 { font-size: 22px; margin: 0 0 4px; }
  h2 { font-size: 18px; margin: 40px 0 12px; padding-top: 16px; border-top: 1px solid #d9d2c7; }
  h2 code { font-size: 14px; color: #6b4e71; }
  .meta { color: #6d6570; font-size: 13px; margin-bottom: 8px; }
  .station { display: grid; grid-template-columns: 1fr 1fr; gap: 16px; background: #fff; border: 1px solid #e3dcd2; border-radius: 12px; padding: 16px; margin: 0 0 20px; }
  .station .head { grid-column: 1 / -1; }
  .station .id { font-family: ui-monospace, Menlo, monospace; font-size: 14px; color: #6b4e71; }
  .station .state { display: block; margin-top: 2px; }
  .station img { width: 100%; height: auto; border: 1px solid #e3dcd2; border-radius: 8px; background: #fff; }
  .shot figure { margin: 0; }
  .shot figcaption { font-size: 12px; color: #6d6570; margin-top: 6px; }
  .shot figcaption a { color: #6b4e71; }
  .err { color: #a33a2e; font-size: 13px; margin-top: 6px; }
  table { border-collapse: collapse; background: #fff; font-size: 13px; }
  th, td { border: 1px solid #e3dcd2; padding: 6px 10px; text-align: left; vertical-align: top; }
  td.num { text-align: right; font-variant-numeric: tabular-nums; }
  .bad { color: #a33a2e; font-weight: 600; }
  .none { color: #6d6570; }
</style>
</head>
<body>
<h1>CC Helper 改版前基线 · 逐页截图</h1>
''');
  buf.write(
    '<div class="meta">拍摄时间 ${esc(manifest['capturedAt'])} · 设备逻辑尺寸 '
    '${(manifest['logicalWidth'] as num?)?.toStringAsFixed(1)}×${(manifest['logicalHeight'] as num?)?.toStringAsFixed(1)} dp'
    ' · dpr ${(manifest['devicePixelRatio'] as num?)?.toStringAsFixed(2)} · '
    '${stations.length} 个站点 · 左浅色 / 右深色 · 重跑：<code>cc_helper_app\$ ./tool/redesign_capture.sh -d &lt;serial&gt;</code></div>\n',
  );

  var lightCount = 0;
  var darkCount = 0;
  final ungrouped = groups['(未归组)'];
  for (final (pageId, title) in kPages) {
    final list = groups[pageId] ?? <Map<String, dynamic>>[];
    buf.write('<h2>$title <code>$pageId</code> · ${list.length} 站</h2>\n');
    if (list.isEmpty) {
      buf.write('<p class="none">本页没有装置截图（原因见交付说明 notCovered）。</p>\n');
      continue;
    }
    for (final station in list) {
      final id = station['id'] as String;
      final light = station['light'] as Map<String, dynamic>?;
      final dark = station['dark'] as Map<String, dynamic>?;
      if (light != null) lightCount++;
      if (dark != null) darkCount++;
      buf.write('<section class="station" id="${esc(id)}"><div class="head">');
      buf.write('<span class="id">${esc(id)}</span>');
      buf.write('<span class="state">${esc(station['state'])}</span>');
      for (final error in (station['errors'] as List<dynamic>? ?? <dynamic>[])) {
        buf.write('<div class="err">运行期错误：${esc(error)}</div>');
      }
      buf.write('</div>');
      buf.write(_shot(id, '浅色', light, ''));
      buf.write(_shot(id, '深色', dark, '-dark'));
      buf.write('</section>\n');
    }
  }
  if (ungrouped != null && ungrouped.isNotEmpty) {
    buf.write('<h2>未归组</h2>\n');
    for (final station in ungrouped) {
      buf.write('<p><code>${esc(station['id'])}</code></p>\n');
    }
  }
  buf.write('<div class="meta">共 ${stations.length} 站：浅色 $lightCount 张、深色 $darkCount 张。</div>\n');

  // 溢出扫描表。
  if (sweep != null) {
    final sweepStations = (sweep['stations'] as List<dynamic>? ?? <dynamic>[]).cast<Map<String, dynamic>>();
    buf.write('<h2>溢出扫描基线 <code>320dp · 2.0 倍字号</code></h2>\n');
    buf.write(
      '<div class="meta">逻辑宽 ${(sweep['sweepLogicalWidth'] as num?)} × 高 '
      '${(sweep['sweepLogicalHeight'] as num?)?.toStringAsFixed(1)} dp · 字号 ${(sweep['sweepTextScale'] as num?)} 倍 · '
      'RenderFlex 溢出共 ${sweep['overflowCount']} 处 · 扫描 ${sweepStations.length} 站'
      '${((sweep['otherErrors'] as List<dynamic>?)?.isEmpty ?? true) ? '' : ' · 另有非溢出错误 ${((sweep['otherErrors'] as List<dynamic>).length)} 条'}</div>\n',
    );
    buf.write('<table><tr><th>站点</th><th class="num">溢出处数</th><th class="num">最大像素</th><th>明细</th><th>站点错误</th></tr>\n');
    for (final s in sweepStations) {
      final count = s['overflowCount'] as int? ?? 0;
      final maxPx = s['maxPixels'] as num? ?? 0;
      final overflows = (s['overflows'] as List<dynamic>? ?? <dynamic>[]).cast<Map<String, dynamic>>();
      final errors = (s['errors'] as List<dynamic>? ?? <dynamic>[]).cast<String>();
      buf.write('<tr><td><a href="#${esc(s['id'])}"><code>${esc(s['id'])}</code></a></td>');
      buf.write('<td class="num ${count > 0 ? 'bad' : ''}">$count</td>');
      buf.write('<td class="num ${count > 0 ? 'bad' : ''}">${maxPx.toStringAsFixed(1)}</td><td>');
      for (final o in overflows) {
        buf.write('<div>${esc(o['message'])}<br><small>${esc(o['creator'])}</small></div>');
      }
      buf.write('</td><td>');
      for (final e in errors) {
        buf.write('<div class="err">${esc(e)}</div>');
      }
      buf.write('</td></tr>\n');
    }
    buf.write('</table>\n');
  }

  buf.write('</body>\n</html>\n');
  File('${dir.path}/index.html').writeAsStringSync(buf.toString());
  stdout.writeln('index.html written: ${dir.path}/index.html (${stations.length} stations)');
}

String _shot(String id, String label, Map<String, dynamic>? info, String suffix) {
  if (info == null) {
    return '<figure class="shot"><figcaption>$label：未拍到</figcaption></figure>';
  }
  return '<figure class="shot"><a href="${esc(id)}$suffix.png"><img loading="lazy" src="${esc(id)}$suffix.png" alt="$label ${esc(id)}"></a>'
      '<figcaption>$label · ${info['width']}×${info['height']} · ${info['bytes']} 字节 · '
      '<a href="${esc(id)}$suffix.txt">文字抄录（${info['textLines']} 行）</a></figcaption></figure>';
}
