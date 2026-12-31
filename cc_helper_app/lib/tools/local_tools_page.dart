import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../island/island_page.dart';
import '../data_center/data_center_widgets.dart' show DataCenterChip;
import '../agent/domain_models.dart';
import '../agent/l1_kit_service.dart';
import '../core_logic/kit/kit.dart' show kitUnits;
import '../settings/settings_store.dart';
import '../settings/settings_widgets.dart';
import 'tool_form.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'local_tool_registry.dart';

typedef _Favorites = ({Set<String> ids, Set<String> failures});

final _favoritesProvider = NotifierProvider<_FavoriteController, _Favorites>(
  _FavoriteController.new,
);

// 平台可能先更新进程缓存再写盘。跨页面共享已确认的集合，失败重进也不会读到脏缓存。
class _FavoriteController extends Notifier<_Favorites> {
  Future<void> _pending = Future<void>.value();

  @override
  _Favorites build() => (
    ids: _readFavorites(ref.watch(settingsPrefsProvider).value),
    failures: const {},
  );

  Set<String> _readFavorites(SettingsPrefs? prefs) {
    try {
      final raw = prefs?.getString(SettingsPrefKeys.toolFavorites);
      if (raw == null) return const <String>{};
      final decoded = jsonDecode(raw);
      if (decoded is List && decoded.every((entry) => entry is String)) {
        return <String>{...decoded.cast<String>()};
      }
    } on Object {
      // 非法 JSON：按空收藏如实呈现「无收藏」，不做损坏标记。
    }
    return const <String>{};
  }

  Future<void> toggle(String id) => _pending = _pending.then((_) async {
    if (!ref.mounted) return;
    try {
      final prefs = await ref.read(settingsPrefsProvider.future);
      if (!ref.mounted) return;
      final next = {...state.ids};
      if (!next.remove(id)) next.add(id);
      if (prefs is! UnavailableSettingsPrefs &&
          await prefs.trySetString(
            SettingsPrefKeys.toolFavorites,
            jsonEncode(next.toList()),
          )) {
        if (ref.mounted) {
          state = (ids: next, failures: {...state.failures}..remove(id));
        }
        return;
      }
    } on Object {
      // 抛错和返回 false 都保留原收藏，允许接下来继续重试。
    }
    if (ref.mounted) {
      state = (ids: state.ids, failures: {...state.failures, id});
    }
  });
}

/// 本地离线工具目录。
///
/// P1-7 工具箱收敛：浏览态分两组——「日常工具」（换算、记账类、生活类）
/// 默认展开，「开发文本」默认折叠；设置里关掉「显示开发文本工具」后，
/// 开发文本工具从目录、分类、搜索、最近使用和收藏中隐藏。
/// 恢复显示后仍可使用已有收藏。分组折叠只影响浏览态。
class LocalToolsPage extends ConsumerStatefulWidget {
  /// 打开工具目录。
  const LocalToolsPage({super.key});

  @override
  ConsumerState<LocalToolsPage> createState() => _LocalToolsPageState();
}

class _LocalToolsPageState extends ConsumerState<LocalToolsPage> {
  static final List<String> _recentIds = <String>[];
  final List<LocalToolItem> _allItems = registerLocalTools();
  String _query = '';
  bool _showSearch = false;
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

  List<LocalToolItem> _matches(List<LocalToolItem> items) {
    final query = _query.trim().toLowerCase();
    return items.where((item) {
      final categoryMatches = _category == null || item.category == _category;
      final textMatches =
          query.isEmpty || item.searchText.toLowerCase().contains(query);
      return categoryMatches && textMatches;
    }).toList();
  }

  void _open(LocalToolItem item) {
    if (!item.category.isDaily &&
        ref
                .read(settingsPrefsProvider)
                .value
                ?.getBool(SettingsPrefKeys.devToolsHidden) ==
            true) {
      return;
    }
    _recentIds.remove(item.id);
    _recentIds.insert(0, item.id);
    if (_recentIds.length > 4) _recentIds.removeLast();
    setState(() {});
    Navigator.of(context).push(IslandRoute<void>(builder: item.builder));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final allItems = _devHidden ? dailyTools(_allItems) : _allItems;
    final matches = _matches(allItems);
    final favorites = ref.watch(_favoritesProvider);
    final browsing = _browsing;
    final dailyItems = dailyTools(allItems);
    final devItems = devTools(allItems);
    final devHidden = _devHidden;
    // 收藏区条目：`registerLocalTools()` 全量顺序里过滤 id ∈ 收藏集展示
    // （设计 3.3.4 / Q4；不做收藏时间序 / 自定义排序，工单 §8.2 风险 2）。
    final favoriteItems = <LocalToolItem>[
      for (final item in allItems)
        if (favorites.ids.contains(item.id)) item,
    ];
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
      appBar: SettingsTopBar(
        title: '本地工具',
        actions: [
          IconButton(
            key: const Key('tool-search-toggle'),
            tooltip: '搜索工具',
            icon: LineIcon('search', size: 18, color: tokens.color('sub')),
            onPressed: () => setState(() {
              _showSearch = !_showSearch;
              if (!_showSearch) _query = '';
            }),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
        children: [
          if (_showSearch) ...[
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '搜索工具或用途',
                prefixIcon: LineIcon('search'),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              DataCenterChip(
                label: '全部',
                selected: _category == null,
                onTap: () => setState(() => _category = null),
              ),
              for (final category in LocalToolCategory.values)
                if (!devHidden || category.isDaily)
                  DataCenterChip(
                    label: category.label,
                    selected: _category == category,
                    onTap: () => setState(() => _category = category),
                  ),
            ],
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
          if (browsing) ...[
            if (favoriteItems.isNotEmpty)
              _group(tokens, favorites, '收藏', favoriteItems),
            for (final category in LocalToolCategory.values.where(
              (c) => c.isDaily,
            ))
              _group(
                tokens,
                favorites,
                category.label,
                dailyItems.where((item) => item.category == category),
              ),
            if (!devHidden) ...[
              const SizedBox(height: 10),
              _devGroupHeader(tokens, devItems.length),
              if (_devExpanded) _group(tokens, favorites, null, devItems),
            ],
          ] else if (matches.isEmpty)
            const Padding(padding: EdgeInsets.all(20), child: Text('没有匹配的工具'))
          else
            _group(tokens, favorites, _category?.label ?? '搜索结果', matches),
        ],
      ),
    );
  }

  Widget _group(
    AppTokenSet tokens,
    _Favorites favorites,
    String? title,
    Iterable<LocalToolItem> items,
  ) => SettingsGroup(
    title: title,
    children: [
      for (final (index, item) in items.indexed) ...[
        if (index > 0)
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: tokens.color('line'),
          ),
        _toolTile(tokens, item, favorites),
      ],
    ],
  );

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

  /// 目录里的一行工具入口；trailing 带收藏星标两态钮（设计 3.3.4 / Q4）。
  ///
  /// 星标态由已确认的收藏集合决定：点亮 `star`（C3 已选中
  /// → `blue-d` 图标通道），空心 `starOutline`（动作图标 → `sub`）。
  /// 两态键名与 `lineIconPaths` 逐字一致——`pathsFor` 对未知名静默回退
  /// `info`，键名错即三处渲染全画错且无报错。日常 / 开发 / 搜索平铺三处
  /// 渲染共用本构造器，星标自动全带。
  Widget _toolTile(
    AppTokenSet tokens,
    LocalToolItem item,
    _Favorites favorites,
  ) {
    final favorite = favorites.ids.contains(item.id);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minLeadingWidth: 32,
      horizontalTitleGap: 10,
      leading: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.color('block'),
          borderRadius: BorderRadius.circular(10),
        ),
        child: LineIcon(item.icon, size: 16, color: tokens.color('green')),
      ),
      title: Text(
        item.title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: tokens.color('text'),
        ),
      ),
      subtitle: Text(
        favorites.failures.contains(item.id)
            ? '收藏保存失败，请再点星标重试。'
            : item.subtitle,
        style: TextStyle(
          fontSize: 12,
          height: 1.55,
          color: tokens.color('sub'),
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: () =>
                ref.read(_favoritesProvider.notifier).toggle(item.id),
            icon: LineIcon(
              favorite ? 'star' : 'starOutline',
              color: tokens.color(favorite ? 'green' : 'sub'),
              size: 16,
            ),
            tooltip: favorite ? '取消收藏' : '收藏',
          ),
          Text(
            '打开',
            style: TextStyle(fontSize: 12, color: tokens.color('sub')),
          ),
        ],
      ),
      onTap: () => _open(item),
    );
  }
}

/// 本地计算和换算表单。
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
    final options = <String, String>{
      if (widget.kind == 'convert')
        for (final unit in _units) unit: '${kitUnitNames[unit] ?? unit} ($unit)',
    };
    return ToolForm(
      title: widget.title,
      children: [
          if (widget.kind == 'convert') ...[
            _choice('类别', _category, _categories, (value) {
              _category = value;
              final units = _units;
              _from = units.first;
              _to = units.length > 1 ? units[1] : units.first;
            }),
            _input(_first, '数值', number: true),
            const SizedBox(height: 16),
            KeyedSubtree(
              key: ValueKey('from-$_category-$_from'),
              child: _choice('从', _from, options, (value) => _from = value),
            ),
            const SizedBox(height: 16),
            KeyedSubtree(
              key: ValueKey('to-$_category-$_to'),
              child: _choice('换算为', _to, options, (value) => _to = value),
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
