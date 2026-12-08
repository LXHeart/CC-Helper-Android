import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/domain_models.dart';
import '../agent/l1_kit_service.dart';
import '../core_logic/kit/kit.dart' show kitUnits;
import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';

/// Local tool destinations shared by the app and desktop shortcuts.
class LocalToolsPage extends StatefulWidget {
  /// Opens the local catalog; no account, model or business write is required.
  const LocalToolsPage({super.key, this.embedded = false});

  /// Shows tools directly in a hub tab.
  final bool embedded;

  @override
  State<LocalToolsPage> createState() => _LocalToolsPageState();
}

class _LocalToolsPageState extends State<LocalToolsPage> {
  String _query = '';
  static const _tools = <(String, String, String, String)>[
    ('convert', '单位换算', '长度、重量、面积、体积、温度、存储、时间', 'filter'),
    ('date', '日期间隔', '计算两个日期相隔多少天', 'calendar'),
    ('bmi', 'BMI 计算', '填写身高和体重，查看计算结果', 'scale'),
    ('random', '随机选择', '列出候选项，随机抽取一个', 'spark'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(Theme.of(context).brightness);
    final matches = _tools.where(
      (item) => '${item.$2} ${item.$3}'.toLowerCase().contains(
        _query.toLowerCase().trim(),
      ),
    );
    return Scaffold(
      appBar: SettingsTopBar(title: '本地工具', embedded: widget.embedded),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            decoration: const InputDecoration(
              labelText: '搜索工具或用途',
              prefixIcon: LineIcon('search'),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 16),
          Text('可直接离线使用', style: TextStyle(color: t.color('sub'))),
          const SizedBox(height: 12),
          if (matches.isEmpty) const Text('没有匹配的工具'),
          for (final item in matches)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: t.color('card'),
                borderRadius: BorderRadius.all(t.radius('r-xl')),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  leading: LineIcon(item.$4, color: t.color('text')),
                  title: Text(item.$2),
                  subtitle: Text(item.$3),
                  trailing: LineIcon('chev', color: t.color('sub'), size: 18),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          LocalToolFormPage(kind: item.$1, title: item.$2),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small typed form around the existing L1 calculation service.
class LocalToolFormPage extends StatefulWidget {
  /// [kind] is one of convert/date/bmi/random.
  const LocalToolFormPage({super.key, required this.kind, required this.title});

  /// Stable local calculation family.
  final String kind;

  /// User-visible page title.
  final String title;
  @override
  State<LocalToolFormPage> createState() => _LocalToolFormPageState();
}

class _LocalToolFormPageState extends State<LocalToolFormPage> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  String _category = 'length';
  String _from = 'cm';
  String _to = 'm';
  KitOutcome? _result;
  static const _service = L1KitService();
  static const _categories = {
    'length': '长度',
    'weight': '重量',
    'area': '面积',
    'volume': '体积',
    'temp': '温度',
    'storage': '存储',
    'time': '时间',
  };
  static const _names = {
    'mm': '毫米',
    'cm': '厘米',
    'm': '米',
    'km': '千米',
    'in': '英寸',
    'ft': '英尺',
    'li': '市里',
    'chi': '市尺',
    'g': '克',
    'kg': '千克',
    't': '吨',
    'jin': '斤',
    'liang': '两',
    'lb': '磅',
    'oz': '盎司',
    'mm2': '平方毫米',
    'cm2': '平方厘米',
    'm2': '平方米',
    'km2': '平方千米',
    'mu': '亩',
    'ft2': '平方英尺',
    'ml': '毫升',
    'l': '升',
    'm3': '立方米',
    'gal': '加仑',
    'cup': '杯',
    'b': '字节',
    'kb': '千字节',
    'mb': '兆字节',
    'gb': '吉字节',
    'tb': '太字节',
    'ms': '毫秒',
    's': '秒',
    'min': '分钟',
    'h': '小时',
    'd': '天',
    'wk': '周',
    'c': '摄氏度',
    'f': '华氏度',
    'k': '开尔文',
  };
  List<String> get _units => _category == 'temp'
      ? ['c', 'f', 'k']
      : kitUnits[_category]!.items.map((unit) => unit.id).toList();
  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    final first = double.tryParse(_first.text.trim());
    final second = double.tryParse(_second.text.trim());
    final invalidNumber = first == null || !first.isFinite;
    final result = switch (widget.kind) {
      'convert' =>
        invalidNumber
            ? const KitOutcome(ok: false, value: '', error: '请输入有效数值')
            : _service.convert(from: _from, to: _to, value: first),
      'date' => _service.dateDiff(
        from: _first.text.trim(),
        to: _second.text.trim(),
      ),
      'bmi' =>
        invalidNumber || second == null || !second.isFinite
            ? const KitOutcome(ok: false, value: '', error: '请填写有效的身高和体重')
            : _service.bmi(heightCm: first, weightKg: second),
      'random' => _service.randomPick(
        options: _first.text
            .split('\n')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
      ),
      _ => const KitOutcome(ok: false, value: '', error: '暂不支持这个工具'),
    };
    setState(() => _result = result);
  }

  Widget _input(
    TextEditingController controller,
    String label, {
    String? hint,
    bool number = false,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextField(
      controller: controller,
      maxLines: lines,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : lines > 1
          ? TextInputType.multiline
          : TextInputType.text,
      decoration: InputDecoration(labelText: label, hintText: hint),
      onChanged: (_) => setState(() => _result = null),
    ),
  );

  Widget _choice(
    String label,
    String value,
    Map<String, String> options,
    ValueChanged<String> changed,
  ) => DropdownButtonFormField<String>(
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final entry in options.entries)
        DropdownMenuItem(value: entry.key, child: Text(entry.value)),
    ],
    onChanged: (value) {
      if (value != null) {
        setState(() {
          changed(value);
          _result = null;
        });
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(Theme.of(context).brightness);
    final result = _result;
    return Scaffold(
      appBar: SettingsTopBar(title: widget.title),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.kind == 'convert') ...[
            _choice('类别', _category, _categories, (value) {
              _category = value;
              _from = _units.first;
              _to = _units.length > 1 ? _units[1] : _units.first;
            }),
            _input(_first, '数值', number: true),
            const SizedBox(height: 16),
            KeyedSubtree(
              key: ValueKey('from-$_category-$_from'),
              child: _choice('从', _from, {
                for (final unit in _units)
                  unit: '${_names[unit] ?? unit} ($unit)',
              }, (value) => _from = value),
            ),
            const SizedBox(height: 16),
            KeyedSubtree(
              key: ValueKey('to-$_category-$_to'),
              child: _choice('换算为', _to, {
                for (final unit in _units)
                  unit: '${_names[unit] ?? unit} ($unit)',
              }, (value) => _to = value),
            ),
          ] else if (widget.kind == 'date') ...[
            _input(_first, '开始日期', hint: '例如 2026-12-07'),
            _input(_second, '结束日期', hint: '例如 2026-12-14'),
            const SizedBox(height: 8),
            Text(
              '格式为 YYYY-MM-DD，按自然日计算。',
              style: TextStyle(color: t.color('sub')),
            ),
          ] else if (widget.kind == 'bmi') ...[
            _input(_first, '身高（厘米）', number: true),
            _input(_second, '体重（千克）', number: true),
          ] else if (widget.kind == 'random')
            _input(_first, '候选项', hint: '每行一个选项', lines: 5),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _calculate,
            child: Text(widget.kind == 'random' ? '随机选择' : '计算'),
          ),
          TextButton(
            onPressed: () {
              _first.clear();
              _second.clear();
              setState(() => _result = null);
            },
            child: const Text('清空输入'),
          ),
          if (result != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: t.color('card'),
                borderRadius: BorderRadius.all(t.radius('r-xl')),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    result.ok ? '计算结果' : '请检查输入',
                    style: TextStyle(
                      color: t.color(result.ok ? 'sub' : 'danger'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    result.ok ? result.value : (result.error ?? '计算未完成'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: t.color('text'),
                    ),
                  ),
                  if (result.note?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 12),
                    Text(result.note!, style: TextStyle(color: t.color('sub'))),
                  ],
                  if (result.ok)
                    TextButton(
                      onPressed: () async {
                        try {
                          await Clipboard.setData(
                            ClipboardData(text: result.value),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('已复制结果')),
                            );
                          }
                        } on Object {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('复制失败，请重试')),
                            );
                          }
                        }
                      },
                      child: const Text('复制结果'),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
