import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/l1_kit_service.dart';
import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';

/// 农历与亲戚称呼工具页。
class KitLifeToolPage extends StatefulWidget {
  /// 创建工具页；[kind] 支持 lunar 或 kinship。
  const KitLifeToolPage({super.key, required this.kind});

  /// 工具类型。
  final String kind;

  @override
  State<KitLifeToolPage> createState() => _KitLifeToolPageState();
}

class _KitLifeToolPageState extends State<KitLifeToolPage> {
  final _date = TextEditingController();
  final _chain = TextEditingController();
  final _lunar = const L1LunarService();
  final _kinship = const L1KinshipService();
  KitComputeOutcome<LunarResult>? _lunarResult;
  KitComputeOutcome<KinshipResult>? _kinshipResult;
  int _sex = -1;
  bool get _isLunar => widget.kind == 'lunar';

  @override
  void dispose() {
    _date.dispose();
    _chain.dispose();
    super.dispose();
  }

  void _lookupLunar({bool today = false}) {
    final now = DateTime.now();
    String p(int value) => value.toString().padLeft(2, '0');
    final isoToday = '${now.year}-${p(now.month)}-${p(now.day)}';
    setState(() {
      _lunarResult = _lunar.lunar(date: today ? null : _date.text, todayIso: isoToday);
    });
  }

  List<String> _chainParts(String text) => text
      .split(RegExp(r'\s*的\s*'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();

  void _lookupKinship() {
    setState(() {
      _kinshipResult = _kinship.kinship(
        chain: _chainParts(_chain.text),
        mySex: _sex,
      );
    });
  }

  void _backspace() {
    final parts = _chainParts(_chain.text);
    if (parts.isNotEmpty) parts.removeLast();
    _chain.text = parts.join(' 的 ');
    _chain.selection = TextSelection.collapsed(offset: _chain.text.length);
    setState(() => _kinshipResult = null);
  }

  String _lunarText(KitComputeOutcome<LunarResult> result) {
    final data = result.data;
    if (result.status != KitComputeStatus.ok || data == null) {
      return result.question ?? result.error ?? '查询未完成';
    }
    final term = data.termToday.isNotEmpty ? '今日节气：${data.termToday}' : '所在节气：${data.termPrev.isEmpty ? '暂无' : '${data.termPrev}（${data.termPrevDays} 天前）'}；下个节气：${data.termNext.isEmpty ? '暂无' : '${data.termNext}（${data.termNextDays} 天后）'}';
    final week = DateTime.parse(data.iso).weekday;
    const weekdays = <String>['星期一', '星期二', '星期三', '星期四', '星期五', '星期六', '星期日'];
    return '公历：${data.iso}（${weekdays[week - 1]}）\n农历：${data.lunarYear} 年 ${data.lunarText}\n干支：${data.ganzhiYear}${data.ganzhiMonth.isEmpty ? '' : '年、${data.ganzhiMonth}月'}${data.ganzhiDay.isEmpty ? '' : '日柱 ${data.ganzhiDay}'}\n生肖：${data.zodiac}\n$term';
  }

  String _kinshipText(KitComputeOutcome<KinshipResult> result) {
    final data = result.data;
    if (result.status != KitComputeStatus.ok || data == null) {
      return result.question ?? result.error ?? '查询未完成';
    }
    return '${data.chainText}\n${data.callLabel}：${data.call}\n${data.reverseLabel}：${data.reverseCall}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final hasResult = _isLunar ? _lunarResult != null : _kinshipResult != null;
    final successful = _isLunar
        ? _lunarResult?.status == KitComputeStatus.ok
        : _kinshipResult?.status == KitComputeStatus.ok;
    final resultText = _isLunar
        ? (_lunarResult == null ? '' : _lunarText(_lunarResult!))
        : (_kinshipResult == null ? '' : _kinshipText(_kinshipResult!));
    final copyText = _isLunar
        ? resultText
        : (_kinshipResult?.data?.chainText ?? resultText);
    final note = _isLunar ? _lunarResult?.note : _kinshipResult?.note;
    final error = hasResult && !successful;
    return Scaffold(
      appBar: SettingsTopBar(title: _isLunar ? '农历与节气' : '亲戚称呼计算器'),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (_isLunar) ...[
            TextField(
              controller: _date,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(labelText: '公历日期', hintText: 'YYYY-MM-DD'),
              onChanged: (_) => setState(() => _lunarResult = null),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(onPressed: () => _lookupLunar(today: true), icon: const Icon(Icons.today), label: const Text('今天')),
            const SizedBox(height: 12),
            FilledButton(onPressed: _lookupLunar, child: const Text('查询')),
          ] else ...[
            TextField(
              controller: _chain,
              decoration: const InputDecoration(labelText: '关系链', hintText: '例如：爸爸 的 哥哥'),
              onChanged: (_) => setState(() => _kinshipResult = null),
            ),
            const SizedBox(height: 12),
            Text('我的性别', style: TextStyle(color: tokens.color('sub'))),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in const <(int, String)>[
                  (-1, '未知'),
                  (1, '男'),
                  (0, '女'),
                ])
                  Semantics(
                    selected: _sex == option.$1,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        backgroundColor: tokens.color(
                          _sex == option.$1 ? 'blue-bg' : 'card',
                        ),
                      ),
                      onPressed: () => setState(() {
                        _sex = option.$1;
                        _kinshipResult = null;
                      }),
                      child: Text(option.$2),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final relation in const <String>['父', '母', '夫', '妻', '兄', '弟', '姐', '妹', '子', '女'])
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () {
                        const mapping = <String, String>{'父': '爸爸', '母': '妈妈', '夫': '丈夫', '妻': '妻子', '兄': '哥哥', '弟': '弟弟', '姐': '姐姐', '妹': '妹妹', '子': '儿子', '女': '女儿'};
                        final old = _chain.text;
                        _chain.text = old.isEmpty ? mapping[relation]! : '$old 的 ${mapping[relation]}';
                        _chain.selection = TextSelection.collapsed(offset: _chain.text.length);
                        setState(() => _kinshipResult = null);
                      },
                      child: Text(relation),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: _backspace,
                  icon: const Icon(Icons.backspace_outlined),
                  label: const Text('退格'),
                ),
                TextButton(onPressed: () { _chain.clear(); setState(() => _kinshipResult = null); }, child: const Text('清空输入')),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _lookupKinship, child: const Text('计算称呼')),
          ],
          const SizedBox(height: 12),
          if (_isLunar)
            TextButton(onPressed: () { _date.clear(); setState(() => _lunarResult = null); }, child: const Text('清空输入')),
          if (hasResult) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: tokens.color('card'), borderRadius: BorderRadius.all(tokens.radius('r-xl'))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(error ? '请检查输入' : '查询结果', style: TextStyle(color: tokens.color(error ? 'danger' : 'sub'))),
                  const SizedBox(height: 12),
                  SelectableText(resultText, style: TextStyle(fontSize: 18, color: tokens.color('text'))),
                  if (note?.isNotEmpty ?? false) ...[const SizedBox(height: 10), Text(note!, style: TextStyle(color: tokens.color('sub')))],
                  if (successful)
                    TextButton(
                      key: const ValueKey('kinship-copy-result'),
                      onPressed: () => unawaited(_copy(copyText)),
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已复制结果')));
    } on Object {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('复制失败，请重试')));
    }
  }
}
