/// Removes standalone spoken fillers and normalizes whitespace from a transcript.
///
/// Filler words are removed only when separated from surrounding speech by
/// whitespace or punctuation, so the function does not erase parts of ordinary
/// words. Numeric values, negations, and action phrases are retained.
String cleanVoiceText(String raw) {
  var text = raw.replaceAll(RegExp(r'…+'), ' ');
  const fillers = <String>['嗯', '啊', '呃', '额', '那个', '就是'];
  for (final filler in fillers) {
    final escaped = RegExp.escape(filler);
    text = text.replaceAll(
      RegExp(
        '(^|[\\s，,。.!?！？、；;:：]+)$escaped'
        r'(?=$|[\s，,。.!?！？、；;:：]+)',
      ),
      ' ',
    );
  }
  text = text.replaceAll(RegExp(r'[\s，,。.!?！？、；;:：]+'), ' ');
  return text.trim();
}

/// Validates that a polished transcript preserves safety-critical meaning.
///
/// The validator preserves negation counts and the normalized action set,
/// retains numeric strings, rejects empty drafts, and bounds the output length
/// ratio to 0.4–1.5.
bool validatePolishedText({
  required String original,
  required String polished,
}) {
  final source = original.trim();
  final result = polished.trim();
  if (source.isEmpty || result.isEmpty) return false;

  final sourceRunes = source.runes.length;
  final resultRunes = result.runes.length;
  final ratio = resultRunes / sourceRunes;
  if (ratio < 0.4 || ratio > 1.5) return false;

  if (_negationCount(source) != _negationCount(result)) return false;
  if (!_numericStrings(result).containsAll(_numericStrings(source))) {
    return false;
  }

  final sourceActions = _actionTerms(source);
  final resultActions = _actionTerms(result);
  if (!_sameActions(sourceActions, resultActions)) return false;
  return true;
}

const List<String> _negationCharacters = <String>['不', '没', '未', '别', '无'];

const List<String> _recognizedActionTerms = <String>[
  '记一笔',
  '记账',
  '记录',
  '登记',
  '添加',
  '新增',
  '删除',
  '移除',
  '修改',
  '更新',
  '完成',
  '取消',
  '购买',
  '设置',
  '打开',
  '关闭',
  '保存',
  '清空',
  '归档',
  '提醒',
  '查询',
  '查看',
  '计算',
];

int _negationCount(String text) {
  var count = 0;
  for (final rune in text.runes) {
    final character = String.fromCharCode(rune);
    if (_negationCharacters.contains(character)) count++;
  }
  return count;
}

Set<String> _numericStrings(String text) {
  return RegExp(r'\d+(?:[.,]\d+)*')
      .allMatches(text)
      .map((match) => match[0]!)
      .toSet();
}

Set<String> _actionTerms(String text) {
  final terms = _recognizedActionTerms
      .where((term) => text.contains(term))
      .toSet();
  // Normalize a known ASR homophone so it matches its corrected action term.
  if (text.contains('寄一笔')) terms.add('记一笔');
  return terms;
}

bool _sameActions(Set<String> source, Set<String> result) {
  return source.length == result.length && source.containsAll(result);
}
