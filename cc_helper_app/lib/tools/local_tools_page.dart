import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/domain_models.dart';
import '../agent/l1_kit_service.dart';
import '../core_logic/kit/kit.dart' show kitUnits;
import '../settings/settings_store.dart';
import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'local_tool_registry.dart';

/// 本地离线工具目录。
///
/// P1-7 工具箱收敛：浏览态分两组——「日常工具」（换算、记账类、生活类）
/// 默认展开，「开发文本」默认折叠；设置里关掉「显示开发文本工具」后，
/// 浏览态不再出现开发文本分组。搜索 / 点分类 chip 是显式意图，不受
/// 折叠与隐藏影响，开发类工具仍可搜到、可用。
class LocalToolsPage extends ConsumerStatefulWidget {
  /// 打开工具目录；可嵌入 Hub 标签。
  const LocalToolsPage({super.key, this.embedded = false});

  /// 是否嵌入 Hub 内容区。
  final bool embedded;

  @override
  ConsumerState<LocalToolsPage> createState() => _LocalToolsPageState();
}

class _LocalToolsPageState extends ConsumerState<LocalToolsPage> {
  static final List<String> _recentIds = <String>[];
  String _query = '';
  LocalToolCategory? _category;

  /// 开发文本组是否展开（P1-7：默认折叠，只在浏览态生效）。
  bool _devExpanded = false;

  /// 设置里的「开发文本组隐藏」开关（偏好未读出时按显示处理，不阻塞页面）。
  bool get _devHidden =>
      ref
          .watch(settingsPrefsProvider)
          .value
          ?.getBool(SettingsPrefKeys.devToolsHidden) ??
      false;

  /// 浏览态（无搜索、无分类筛选）才分组展示；搜索 / 筛选走平铺匹配。
  bool get _browsing => _query.trim().isEmpty && _category == null;

  List<LocalToolItem> get _matches {
    final query = _query.trim().toLowerCase();
    return registerLocalTools().where((item) {
      final categoryMatches = _category == null || item.category == _category;
      final textMatches =
          query.isEmpty || item.searchText.toLowerCase().contains(query);
      return categoryMatches && textMatches;
    }).toList();
  }

  void _open(LocalToolItem item) {
    _recentIds.remove(item.id);
    _recentIds.insert(0, item.id);
    if (_recentIds.length > 4) _recentIds.removeLast();
    setState(() {});
    Navigator.of(context).push(MaterialPageRoute<void>(builder: item.builder));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final matches = _matches;
    final allItems = registerLocalTools();
    final browsing = _browsing;
    final dailyItems = dailyTools(allItems);
    final devItems = devTools(allItems);
    final devHidden = _devHidden;
    final recent = <LocalToolItem>[];
    for (final id in _recentIds) {
      for (final item in allItems) {
        // 首屏只放日常类：开发类最近使用不在浏览态出现，搜到后仍可打开。
        if (item.id == id && (!browsing || item.category.isDaily)) {
          recent.add(item);
          break;
        }
      }
    }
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
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _CategoryChip(
                  label: '全部',
                  selected: _category == null,
                  onTap: () => setState(() => _category = null),
                ),
                for (final category in LocalToolCategory.values)
                  _CategoryChip(
                    label: category.label,
                    selected: _category == category,
                    onTap: () => setState(() => _category = category),
                  ),
              ],
            ),
          ),
          if (browsing && recent.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('最近使用', style: TextStyle(color: tokens.color('sub'))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in recent)
                  ActionChip(
                    avatar: LineIcon(item.icon, size: 18),
                    label: Text(item.title),
                    onPressed: () => _open(item),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          if (browsing) ...[
            Text('日常工具', style: TextStyle(color: tokens.color('sub'))),
            const SizedBox(height: 10),
            for (final item in dailyItems) _toolTile(tokens, item),
            if (!devHidden) ...[
              const SizedBox(height: 14),
              _devGroupHeader(tokens, devItems.length),
              if (_devExpanded) ...[
                const SizedBox(height: 10),
                for (final item in devItems) _toolTile(tokens, item),
              ],
            ],
          ] else ...[
            Text('可直接离线使用', style: TextStyle(color: tokens.color('sub'))),
            const SizedBox(height: 10),
            if (matches.isEmpty) const Text('没有匹配的工具'),
            for (final item in matches) _toolTile(tokens, item),
          ],
        ],
      ),
    );
  }

  /// 开发文本分组头（默认折叠；点一下展开 / 收起，只改本地展示态）。
  Widget _devGroupHeader(AppTokenSet tokens, int count) {
    return Material(
      color: tokens.color('card'),
      borderRadius: BorderRadius.all(tokens.radius('r-xl')),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
        leading: LineIcon('file', color: tokens.color('text')),
        title: Text('开发文本 · $count 项'),
        subtitle: Text(_devExpanded ? '开发类与文本处理工具' : '已折叠，点一下展开'),
        trailing: LineIcon(
          _devExpanded ? 'chevDown' : 'chev',
          color: tokens.color('sub'),
          size: 18,
        ),
        onTap: () => setState(() => _devExpanded = !_devExpanded),
      ),
    );
  }

  /// 目录里的一行工具入口。
  Widget _toolTile(AppTokenSet tokens, LocalToolItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: tokens.color('card'),
        borderRadius: BorderRadius.all(tokens.radius('r-xl')),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 7,
          ),
          leading: LineIcon(item.icon, color: tokens.color('text')),
          title: Text(item.title),
          subtitle: Text(item.subtitle),
          trailing: LineIcon('chev', color: tokens.color('sub'), size: 18),
          onTap: () => _open(item),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        selected: selected,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: tokens.color(selected ? 'blue-bg' : 'card'),
          ),
          onPressed: onTap,
          child: Text(label),
        ),
      ),
    );
  }
}

/// 四项历史工具的兼容表单页。
class LocalToolFormPage extends StatefulWidget {
  /// 创建兼容表单；[kind] 为 convert/date/bmi/random。
  const LocalToolFormPage({super.key, required this.kind, required this.title});

  /// 工具类型。
  final String kind;

  /// 页面标题。
  final String title;

  @override
  State<LocalToolFormPage> createState() => _LocalToolFormPageState();
}

class _LocalToolFormPageState extends State<LocalToolFormPage> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  final _age = TextEditingController();
  String _category = 'length';
  String _from = 'cm';
  String _to = 'm';
  String _sex = 'male';
  String _activity = '1.2';
  KitOutcome? _result;
  static const _service = L1KitService();
  static const _categories = <String, String>{
    'length': '长度',
    'weight': '重量',
    'area': '面积',
    'volume': '体积',
    'temp': '温度',
    'storage': '存储',
    'time': '时间',
  };
  static const _names = <String, String>{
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
      ? <String>['c', 'f', 'k']
      : kitUnits[_category]!.items.map((unit) => unit.id).toList();

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    _age.dispose();
    super.dispose();
  }

  void _calculate() {
    FocusScope.of(context).unfocus();
    final first = double.tryParse(_first.text.trim());
    final second = double.tryParse(_second.text.trim());
    final invalid = first == null || !first.isFinite;
    final result = switch (widget.kind) {
      'convert' =>
        invalid
            ? const KitOutcome(ok: false, value: '', error: '请输入有效数值')
            : _service.convert(from: _from, to: _to, value: first),
      'date' => _service.dateDiff(
        from: _first.text.trim(),
        to: _second.text.trim(),
      ),
      'bmi' => _bmiOutcome(first, second),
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

  KitOutcome _bmiOutcome(double? height, double? weight) {
    if (height == null ||
        !height.isFinite ||
        weight == null ||
        !weight.isFinite) {
      return const KitOutcome(ok: false, value: '', error: '请填写有效的身高和体重');
    }
    final bmi = _service.bmi(heightCm: height, weightKg: weight);
    if (!bmi.ok || _age.text.trim().isEmpty) return bmi;
    final age = int.tryParse(_age.text.trim());
    if (age == null || age <= 0 || age > 120) {
      return const KitOutcome(ok: false, value: '', error: '年龄请输入 1 至 120 的整数');
    }
    final base =
        10 * weight + 6.25 * height - 5 * age + (_sex == 'male' ? 5 : -161);
    final tdee = base * double.parse(_activity);
    return KitOutcome(
      ok: true,
      value:
          '${bmi.value}\n基础代谢（BMR）约 ${base.round()} 千卡/日\n每日消耗（TDEE）约 ${tdee.round()} 千卡/日',
      note: '${bmi.note ?? ''}；基础代谢按 Mifflin-St Jeor 公式估算，活动系数仅供参考。',
    );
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
    onChanged: (next) {
      if (next != null) {
        setState(() {
          changed(next);
          _result = null;
        });
      }
    },
  );

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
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
              style: TextStyle(color: tokens.color('sub')),
            ),
          ] else if (widget.kind == 'bmi') ...[
            _input(_first, '身高（厘米）', number: true),
            _input(_second, '体重（千克）', number: true),
            const SizedBox(height: 12),
            Text(
              '可选：基础代谢（BMR / TDEE）',
              style: TextStyle(color: tokens.color('sub')),
            ),
            _input(_age, '年龄（留空仅计算 BMI）', number: true),
            _choice('性别', _sex, const <String, String>{
              'male': '男性',
              'female': '女性',
            }, (value) => _sex = value),
            const SizedBox(height: 16),
            _choice('活动系数', _activity, const <String, String>{
              '1.2': '久坐 · 1.2',
              '1.375': '轻量活动 · 1.375',
              '1.55': '中等活动 · 1.55',
              '1.725': '高强度活动 · 1.725',
              '1.9': '非常高活动 · 1.9',
            }, (value) => _activity = value),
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
              _age.clear();
              setState(() => _result = null);
            },
            child: const Text('清空输入'),
          ),
          if (result != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: tokens.color('card'),
                borderRadius: BorderRadius.all(tokens.radius('r-xl')),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    result.ok ? '计算结果' : '请检查输入',
                    style: TextStyle(
                      color: tokens.color(result.ok ? 'sub' : 'danger'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    result.ok ? result.value : (result.error ?? '计算未完成'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: tokens.color('text'),
                    ),
                  ),
                  if (result.note?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 12),
                    Text(
                      result.note!,
                      style: TextStyle(color: tokens.color('sub')),
                    ),
                  ],
                  if (result.ok)
                    TextButton(
                      onPressed: () => _copy(result.value),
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

  Future<void> _copy(String value) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已复制结果')));
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('复制失败，请重试')));
      }
    }
  }
}
