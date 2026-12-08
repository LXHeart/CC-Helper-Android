import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/domain_models.dart';
import '../agent/l1_kit_service.dart';
import '../core_logic/kit/dev_tools.dart';
import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';

/// 开发与文本工具统一页。
class KitDevToolPage extends StatefulWidget {
  /// 创建工具页；[kind] 为注册表中的工具类型。
  const KitDevToolPage({super.key, required this.kind});

  /// 工具类型。
  final String kind;

  @override
  State<KitDevToolPage> createState() => _KitDevToolPageState();
}

class _KitDevToolPageState extends State<KitDevToolPage> {
  final _input = TextEditingController();
  final _count = TextEditingController(text: '1');
  final _service = const L1KitService();
  String _direction = 'encode';
  String _hashAlgorithm = 'sha256';
  String _fromBase = '10';
  String _toBase = '16';
  String _sortDirection = 'asc';
  bool _compact = false;
  bool _upper = false;
  bool _removeDashes = false;
  bool _ignoreCase = true;
  KitOutcome? _result;
  Color? _preview;

  String get _title => switch (widget.kind) {
    'jsonfmt' => 'JSON 格式化',
    'base64' => 'Base64 编解码',
    'urlcode' => 'URL 编解码',
    'timestamp' => '时间戳转换',
    'cron' => 'Cron 表达式解析',
    'colorconv' => '颜色格式转换',
    'hash' => '哈希摘要',
    'uuid' => 'UUID 生成器',
    'radix' => '进制转换',
    'fullwidth' => '全角半角转换',
    'dedupe' => '文本去重与排序',
    'charcount' => '字数与字符统计',
    _ => '开发文本工具',
  };

  @override
  void dispose() {
    _input.dispose();
    _count.dispose();
    super.dispose();
  }

  void _run() {
    FocusScope.of(context).unfocus();
    final value = _input.text;
    KitOutcome result;
    Color? preview;
    switch (widget.kind) {
      case 'jsonfmt':
        final parsed = devJsonFormat(value, <String, dynamic>{'spaces': _compact ? 0 : 2});
        result = parsed['ok'] == true
            ? KitOutcome(ok: true, value: '${parsed['out']}', note: _compact ? 'JSON 已压缩并校验通过。' : 'JSON 已格式化并校验通过。')
            : KitOutcome(ok: false, value: '', error: 'JSON 格式无效（位置 ${parsed['pos']}，第 ${parsed['line']} 行第 ${parsed['col']} 列）。');
        break;
      case 'base64':
        result = _service.text(<String, Object>{'action': _direction == 'encode' ? 'base64_encode' : 'base64_decode', 'value': value});
        break;
      case 'urlcode':
        result = _service.text(<String, Object>{'action': _direction == 'encode' ? 'url_encode' : 'url_decode', 'value': value});
        break;
      case 'timestamp':
        result = _timestamp(value);
        break;
      case 'cron':
        result = _cron(value);
        break;
      case 'colorconv':
        final color = _parseColor(value);
        result = color.$1;
        preview = color.$2;
        break;
      case 'hash':
        final alg = _hashAlgorithm == 'all' ? devHashAll(value) : devHash(value, _hashAlgorithm);
        if (_hashAlgorithm == 'all') {
          result = KitOutcome(ok: true, value: 'MD5 ${alg['md5']}\nSHA1 ${alg['sha1']}\nSHA256 ${alg['sha256']}', note: '对 ${alg['bytes']} 个 UTF-8 字节计算摘要。');
        } else if (alg['ok'] == true) {
          result = KitOutcome(ok: true, value: '${alg['hex']}', note: '${_hashAlgorithm.toUpperCase()} 摘要。');
        } else {
          result = const KitOutcome(ok: false, value: '', error: '无法计算所选哈希摘要。');
        }
        break;
      case 'uuid':
        result = _uuid();
        break;
      case 'radix':
        result = _radix(value);
        break;
      case 'fullwidth':
        final converted = _direction == 'encode' ? devHalfToFull(value) : devFullToHalf(value);
        result = converted['ok'] == true
            ? KitOutcome(ok: true, value: '${converted['text']}', note: '转换了 ${converted['changed']} 个字符。')
            : const KitOutcome(ok: false, value: '', error: '文本过长，无法处理。');
        break;
      case 'dedupe':
        result = _dedupe(value);
        break;
      case 'charcount':
        final counted = devCharCount(value);
        result = counted['ok'] == true
            ? KitOutcome(ok: true, value: '总字符数：${counted['codePoints']}\n中文字符：${counted['han']}\n英文及其他词段：${counted['words']}\n行数：${counted['lines']}\nUTF-8 字节数：${counted['bytes']}\n空白字符：${counted['spaces']}')
            : const KitOutcome(ok: false, value: '', error: '文本过长，无法统计。');
        break;
      default:
        result = const KitOutcome(ok: false, value: '', error: '暂不支持这个工具。');
    }
    setState(() { _result = result; _preview = preview; });
  }

  (KitOutcome, Color?) _parseColor(String value) {
    final parsed = devColorParse(value);
    if (parsed['ok'] != true) {
      return (
        const KitOutcome(
          ok: false,
          value: '',
          error: '无法识别颜色格式，请输入 HEX、RGB 或 HSL 格式。',
        ),
        null,
      );
    }
    final rgb = (parsed['rgb']! as List).cast<int>();
    final hsl = (parsed['hsl']! as List).cast<int>();
    return (
      KitOutcome(
        ok: true,
        value: 'HEX ${parsed['hex']}\nRGB rgb(${rgb.join(', ')})\n'
            'HSL hsl(${hsl[0]}, ${hsl[1]}%, ${hsl[2]}%)',
      ),
      // 动态输入是转换结果，不是界面设计色；其余界面色仍取自令牌。
      Color.fromARGB(255, rgb[0], rgb[1], rgb[2]),
    );
  }

  void _inputChanged(String value) {
    if (widget.kind == 'colorconv') {
      if (value.trim().isEmpty) {
        setState(() { _result = null; _preview = null; });
        return;
      }
      final color = _parseColor(value);
      setState(() {
        _result = color.$1;
        _preview = color.$2;
      });
      return;
    }
    setState(() {
      _result = null;
      _preview = null;
    });
  }

  KitOutcome _timestamp(String value) {
    if (_direction == 'encode') {
      return _service.text(<String, Object>{'action': 'timestamp', 'direction': 'to_unix', 'value': value});
    }
    final result = _service.text(<String, Object>{'action': 'timestamp', 'direction': 'to_date', 'value': value});
    if (!result.ok) return result;
    final parsed = devTimestampToMs(value);
    if (parsed['ok'] != true) return result;
    final formatted = devFormatDateTime(
      parsed['ms'],
      <String, Object>{'tzOffsetMinutes': DateTime.now().timeZoneOffset.inMinutes},
    );
    return formatted['ok'] == true
        ? KitOutcome(ok: true, value: '${formatted['out']}', note: result.note)
        : result;
  }

  void _currentTimestamp() {
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    final seconds = milliseconds ~/ 1000;
    final result = _service.text(<String, Object>{
      'action': 'timestamp',
      'direction': 'to_date',
      'value': '$seconds',
    });
    setState(() {
      _input.text = '$seconds';
      _result = result.ok
          ? KitOutcome(
              ok: true,
              value: '$seconds',
              note: '当前 Unix 时间戳（秒）。对应本地日期：${result.value}',
            )
          : result;
      _direction = 'decode';
    });
  }

  KitOutcome _cron(String expression) {
    if (RegExp(r'\d{19,}').hasMatch(expression)) {
      return const KitOutcome(
        ok: false,
        value: '',
        error: 'Cron 表达式无效，字段数值超出可解析范围。',
      );
    }
    try {
      return _parseCron(expression);
    } on FormatException {
      return const KitOutcome(
        ok: false,
        value: '',
        error: 'Cron 表达式无效，字段数值超出可解析范围。',
      );
    }
  }

  KitOutcome _parseCron(String expression) {
    final parsed = devCronParse(expression);
    if (parsed['ok'] != true) return const KitOutcome(ok: false, value: '', error: 'Cron 表达式无效，需要五段分、时、日、月、周字段。');
    final now = DateTime.now();
    final next = devCronNext(expression, now.millisecondsSinceEpoch, 5);
    if (next['ok'] != true) return const KitOutcome(ok: false, value: '', error: '表达式合法，但未来四年内没有匹配的触发时刻。');
    final times = (next['times']! as List).cast<int>();
    final formatted = times.map((ms) {
      final date = devFormatDateTime(ms, <String, Object>{'tzOffsetMinutes': now.timeZoneOffset.inMinutes});
      return '${date['out']}';
    }).join('\n');
    final sets = (parsed['sets']! as List).cast<List<int>>();
    final names = <String>['分钟', '小时', '日期', '月份', '星期'];
    final description = List<String>.generate(sets.length, (index) => '${names[index]} ${sets[index].join(', ')}').join('；');
    return KitOutcome(ok: true, value: '解析结果：$description\n近期触发时间：\n$formatted', note: '按设备本地时区计算，预览最多五次。');
  }

  KitOutcome _uuid() {
    final count = int.tryParse(_count.text.trim());
    if (count == null || count < 1 || count > 10) return const KitOutcome(ok: false, value: '', error: '生成数量请输入 1 至 10 的整数。');
    final values = <String>[];
    for (var index = 0; index < count; index++) {
      final bytes = List<int>.generate(16, (_) => math.Random.secure().nextInt(256));
      final generated = devUuidV4(bytes);
      if (generated['ok'] != true) return const KitOutcome(ok: false, value: '', error: 'UUID 生成失败。');
      var uuid = '${generated['uuid']}';
      if (_upper) uuid = uuid.toUpperCase();
      if (_removeDashes) uuid = uuid.replaceAll('-', '');
      values.add(uuid);
    }
    return KitOutcome(ok: true, value: values.join('\n'), note: 'UUID v4，共 ${values.length} 个。');
  }

  KitOutcome _radix(String value) => _service.text(<String, Object>{
    'action': 'radix',
    'value': value,
    'fromBase': _fromBase,
    'toBase': _toBase,
  });

  KitOutcome _dedupe(String value) {
    final output = devDedupeSort(value, <String, Object>{'ignoreCase': _ignoreCase, 'trim': true});
    if (output['ok'] != true) return const KitOutcome(ok: false, value: '', error: '文本过长，无法去重。');
    final lines = (output['lines']! as List).cast<String>();
    final sorted = _sortDirection == 'desc' ? lines.reversed.toList() : lines;
    return KitOutcome(ok: true, value: sorted.join('\n'), note: '原 ${output['total']} 行，保留 ${output['unique']} 行，去重 ${output['dup']} 行，清理空行 ${output['blank']} 行。');
  }

  Widget _inputCard() => TextField(
    controller: _input,
    minLines: 3,
    maxLines: 8,
    decoration: InputDecoration(labelText: _title, hintText: _hint, alignLabelWithHint: true),
    onChanged: _inputChanged,
  );

  String get _hint => switch (widget.kind) {
    'jsonfmt' => '粘贴 JSON 文本',
    'base64' => '输入待处理文本',
    'urlcode' => '输入待处理文本',
    'timestamp' => _direction == 'encode' ? '输入 YYYY-MM-DD 或日期时间' : '输入秒或毫秒时间戳',
    'cron' => '五段：分 时 日 月 周',
    'colorconv' => '输入 HEX、RGB 或 HSL 表达式',
    'hash' => '输入要计算摘要的文本',
    'radix' => '输入源进制数值',
    'fullwidth' => '输入要转换的文本',
    'dedupe' => '每行一项',
    'charcount' => '输入要统计的文本',
    _ => '输入文本',
  };

  Widget _segmented(
    String selected,
    Map<String, String> choices,
    ValueChanged<String> changed,
  ) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final entry in choices.entries)
            Semantics(
              selected: selected == entry.key,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: tokens.color(
                    selected == entry.key ? 'blue-bg' : 'card',
                  ),
                ),
                onPressed: () => setState(() {
                  changed(entry.key);
                  _result = null;
                }),
                child: Text(entry.value),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final result = _result;
    return Scaffold(
      appBar: SettingsTopBar(title: _title),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.kind == 'jsonfmt')
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('压缩 JSON'), value: _compact, onChanged: (value) => setState(() { _compact = value; _result = null; })),
          if (widget.kind == 'base64' || widget.kind == 'urlcode')
            _segmented(_direction, const <String, String>{'encode': '编码', 'decode': '解码'}, (value) => _direction = value),
          if (widget.kind == 'timestamp') ...[
            _segmented(_direction, const <String, String>{'encode': '日期转时间戳', 'decode': '时间戳转日期'}, (value) => _direction = value),
            OutlinedButton(onPressed: _currentTimestamp, child: const Text('当前时间戳')),
            const SizedBox(height: 10),
          ],
          if (widget.kind == 'colorconv')
            Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('支持 HEX、rgb(...)、hsl(...) 三种输入写法。', style: TextStyle(color: tokens.color('sub')))),
          if (widget.kind == 'hash') ...[
            Text('摘要算法', style: TextStyle(color: tokens.color('sub'))),
            _segmented(_hashAlgorithm, const <String, String>{'md5': 'MD5', 'sha1': 'SHA1', 'sha256': 'SHA256', 'all': '全部三种'}, (value) => _hashAlgorithm = value),
          ],
          if (widget.kind == 'uuid') ...[
            TextField(controller: _count, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '生成数量（1–10）'), onChanged: (_) => setState(() => _result = null)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('大写字母'),
              value: _upper,
              onChanged: (value) => setState(() { _upper = value; _result = null; }),
              secondary: const SizedBox.shrink(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('移除连字符'),
              value: _removeDashes,
              onChanged: (value) => setState(() { _removeDashes = value; _result = null; }),
              secondary: const SizedBox.shrink(),
            ),
          ],
          if (widget.kind == 'radix') ...[
            Text('源进制', style: TextStyle(color: tokens.color('sub'))),
            _segmented(_fromBase, const <String, String>{'2': '2', '8': '8', '10': '10', '16': '16'}, (value) => _fromBase = value),
            Text('目标进制', style: TextStyle(color: tokens.color('sub'))),
            _segmented(_toBase, const <String, String>{'2': '2', '8': '8', '10': '10', '16': '16'}, (value) => _toBase = value),
          ],
          if (widget.kind == 'fullwidth')
            _segmented(_direction, const <String, String>{'encode': '半角转全角', 'decode': '全角转半角'}, (value) => _direction = value),
          if (widget.kind == 'dedupe') ...[
            Text('排序', style: TextStyle(color: tokens.color('sub'))),
            _segmented(_sortDirection, const <String, String>{'asc': '升序', 'desc': '降序'}, (value) => _sortDirection = value),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('忽略大小写去重'), value: _ignoreCase, onChanged: (value) => setState(() { _ignoreCase = value; _result = null; })),
            Text('自动清理空行并去除每行首尾空白。', style: TextStyle(color: tokens.color('sub'))),
          ],
          const SizedBox(height: 8),
          _inputCard(),
          const SizedBox(height: 20),
          FilledButton(onPressed: _run, child: const Text('处理')),
          TextButton(onPressed: () { _input.clear(); if (widget.kind == 'uuid') _count.text = '1'; setState(() { _result = null; _preview = null; }); }, child: const Text('清空输入')),
          if (result != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: tokens.color('card'), borderRadius: BorderRadius.all(tokens.radius('r-xl'))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(result.ok ? '处理结果' : '请检查输入', style: TextStyle(color: tokens.color(result.ok ? 'sub' : 'danger'))),
                  if (_preview != null) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      label: '解析颜色预览',
                      child: Container(
                        key: const ValueKey('local-tool-color-preview'),
                        height: 48,
                        decoration: BoxDecoration(
                          color: _preview,
                          borderRadius: BorderRadius.all(tokens.radius('r-sm')),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SelectableText(result.ok ? result.value : (result.error ?? '处理失败'), style: TextStyle(fontSize: 16, color: tokens.color('text'))),
                  if (result.note?.isNotEmpty ?? false) ...[const SizedBox(height: 10), Text(result.note!, style: TextStyle(color: tokens.color('sub')))],
                  if (result.ok) TextButton(onPressed: () => _copy(result.value), child: const Text('复制结果')),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _copy(String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已复制结果')));
    } on Object {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('复制失败，请重试')));
    }
  }
}
