part of 'extra_tools_pages.dart';

/// 行级 LCS 文本差异对比。
class ExtraTextDiffPage extends StatefulWidget {
  /// 创建文本对比页面。
  const ExtraTextDiffPage({super.key});

  @override
  State<ExtraTextDiffPage> createState() => _TextDiffState();
}

class _TextDiffState extends _FormState<ExtraTextDiffPage> {
  TextDiffResult? _diff;

  @override
  void onFieldChanged(String id) {
    _diff = null;
    super.onFieldChanged(id);
  }

  void _compare() {
    run(() {
      _diff = compareTextLines(controller('original').text, controller('updated').text);
      return _diff!.report;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = _tokens(context);
    final lines = _diff?.lines ?? const <DiffLine>[];
    final inputs = <Widget>[
      field('original', '原文', lines: 4, hint: '粘贴原始文本'),
      field('updated', '新文', lines: 4, hint: '粘贴修改后的文本'),
      _button('逐行对比', _compare, id: 'compare', primary: true),
      if (failed) ...output,
      if (_diff != null) ...[
        Wrap(spacing: 12, runSpacing: 8, children: [
          Text('新增 ${_diff!.added}', key: const ValueKey('diff-added-count')),
          Text('删除 ${_diff!.removed}', key: const ValueKey('diff-removed-count')),
          Text('未变 ${_diff!.unchanged}', key: const ValueKey('diff-unchanged-count')),
        ]),
        _button('复制差异报告', () => unawaited(_copy(context, _diff!.report)), id: 'copy-diff'),
      ],
      const Text('按原始行顺序输出 LCS 最短编辑差异；超出 600 行或总计 200000 字符会提示拒绝计算。'),
    ];
    return ToolForm(
      title: '文本差异对比',
      resultCount: lines.length,
      resultBuilder: (context, index) {
        final line = lines[index];
        return Container(
            key: ValueKey('diff-line-$index'),
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: t.color(switch (line.kind) { DiffKind.added => 'ok-bg', DiffKind.removed => 'danger-bg', DiffKind.unchanged => 'card' }),
              borderRadius: BorderRadius.all(t.radius('r-sm')),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 28, child: Text(line.marker, style: TextStyle(fontWeight: FontWeight.w700, color: t.color(switch (line.kind) { DiffKind.added => 'ok', DiffKind.removed => 'danger', DiffKind.unchanged => 'sub' })))),
              Expanded(child: Text(line.text.isEmpty ? '（空行）' : line.text, softWrap: true)),
            ]),
        );
      },
      children: [
        for (final input in inputs)
          Padding(padding: const EdgeInsets.only(bottom: 16), child: input),
      ],
    );
  }
}

/// 汉字与半角英文、数字之间自动加入空格。
class ExtraPanguPage extends StatefulWidget {
  /// 创建盘古之白页面。
  const ExtraPanguPage({super.key});

  @override
  State<ExtraPanguPage> createState() => _PanguState();
}

class _PanguState extends _FormState<ExtraPanguPage> {
  PanguResult? _pangu;

  @override
  void onFieldChanged(String id) {
    _pangu = null;
    super.onFieldChanged(id);
  }

  @override
  Widget build(BuildContext context) => _toolPage(context, '盘古之白', [
    field('input', '待排版文本', lines: 5, hint: '支持多行，保留原有换行'),
    _button('插入中英文空格', () => run(() {
      _pangu = addPanguSpacing(controller('input').text);
      return '共调整 ${_pangu!.adjustments} 处\n${_pangu!.text}';
    }), id: 'format', primary: true),
    if (_pangu != null) ...[
      SelectableText('调整处数：${_pangu!.adjustments}'),
      SelectableText(_pangu!.text, key: const ValueKey('pangu-output')),
      _button('复制排版结果', () => unawaited(_copy(context, _pangu!.text)), id: 'copy-pangu'),
    ],
    const Text('只在汉字与半角英文字母或数字的直接交界处插入空格；既有空格与换行保留。'),
  ]);
}

/// 英文、数字与常用标点的摩斯编码双向转换。
class ExtraMorsePage extends StatefulWidget {
  /// 创建摩斯电码页面。
  const ExtraMorsePage({super.key});

  @override
  State<ExtraMorsePage> createState() => _MorseState();
}

class _MorseState extends _FormState<ExtraMorsePage> {
  bool _encode = true;

  @override
  Widget build(BuildContext context) => _toolPage(context, '摩斯电码', [
    _toggle('文本 → 摩斯（关闭为摩斯 → 文本）', _encode, (value) { setState(() => _encode = value); clearResult(); }),
    field('morse-input', _encode ? '待编码文本' : '待解码摩斯电码', lines: 4,
      hint: _encode ? '仅支持 A–Z、0–9 和常用半角标点' : '字母间空格，单词间用 / 分隔'),
    _button(_encode ? '编码' : '解码', () => run(() => _encode ? encodeMorse(text('morse-input')) : decodeMorse(text('morse-input'))), id: 'convert-morse', primary: true),
    ...output,
    const Text('遇到不支持字符或码組会明确提示，不会静默跳过。摩斯输出字母间空格、单词间斜线。'),
  ]);
}
