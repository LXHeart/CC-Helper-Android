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
  text = text.replaceAllMapped(
    RegExp(r'\d+(?:[.,:：，]\d+)*|[\s，,。.!?！？、；;:：]+'),
    (match) {
      final value = match[0]!;
      return RegExp(r'^\d').hasMatch(value) ? value : ' ';
    },
  );
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Validates that a polished transcript preserves safety-critical meaning.
///
/// The validator preserves the whole-text negation count, the negation
/// binding and context of actions and negations, and protected numbers. It is
/// conservative: an ambiguous rewrite falls back to the local transcript.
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
  if (result == source) return true;

  // Whole-text guard: a negation dropped or added anywhere makes the draft
  // untrustworthy, including on verbs outside the action tables.
  if (_negationCount(source) != _negationCount(result)) return false;
  if (!_sameTokens(source, result, _numericStrings)) return false;
  if (!_sameTokens(source, result, _chineseNumerals)) return false;
  final actionSource = _normalizeKnownActionHomophones(source);
  final actionResult = _normalizeKnownActionHomophones(result);
  if (!_sameTokens(actionSource, actionResult, _unrecognizedActions)) {
    return false;
  }
  if (!_sameTokens(actionSource, actionResult, _actionOccurrences)) {
    return false;
  }
  if (!_sameNegationActions(actionSource, actionResult)) return false;
  if (!_sameNegationStructure(actionSource, actionResult)) return false;
  return true;
}

String _normalizeKnownActionHomophones(String text) =>
    text.replaceAll('寄一笔', '记一笔');

final RegExp _negationPattern = RegExp(
  r'没有|不许|不可|不准|不想|禁止|不能|不必|无需|不要|没|未|别|无|勿|免|非|莫|不',
);
final RegExp _chineseTimePattern = RegExp(
  r'[零〇一二两三四五六七八九十百千万亿]+(?:点|时|小时|分钟|秒)',
);
final RegExp _chineseNumberPattern = RegExp(
  r'[零〇一二两三四五六七八九十百千万亿]+'
  r'(?:点[零〇一二三四五六七八九]+)?'
  r'(?:元|块|角|分|点|时|小时|分钟|秒|天|日|月|年|个|件|笔|斤|公斤|克|千克|次|杯|份|公里|岁|号)',
);

/// 子句切分用的 token：数字整体，或一段连续的子句边界（空白与 Unicode 标点、
/// 符号类字符）。
///
/// 两侧同一套：生产上原稿是 [cleanVoiceText] 的输出，标点已被归一成空格，
/// 空白若不算边界，原稿侧每个动作的「子句前缀」就退化成它前面的全文，
/// 前面子句里的否定词会把后面的动作全判成被否定。
/// 数字内部的分隔符（52.5、1,000、18:30）不是边界。
final RegExp _clauseToken = RegExp(
  r'\d+(?:[.,:：，]\d+)*|[\s\p{P}\p{S}]+',
  unicode: true,
);
final RegExp _numberStart = RegExp(r'^\d');

/// 透明内容：去掉数字、语气词与透传词之后为空的文本。
///
/// 否定词与动作之间只剩透明内容，否定才管到那个动作；子句末尾的否定词之后
/// 只剩透明内容，否定才顺延到下一个子句。
/// 语气词不含「了」：「不要了」是否定收尾，不再顺延。
const String _toneParticles = '啊呀吧呢吗哦噢嘛啦哟呗嗯呃额唉哎哇呐呦';
final RegExp _toneParticle = RegExp('[$_toneParticles]');

/// 透传词：人称、助动词、副词、介词、时间词等不改变否定归属的词。
/// 长词在前，短的词只能等长词去掉之后再匹配（「一会儿」先于「一会」）。
const List<String> _passThroughWords = <String>[
  '一会儿',
  '需要',
  '应该',
  '应当',
  '可以',
  '能够',
  '可能',
  '愿意',
  '打算',
  '准备',
  '继续',
  '顺便',
  '一起',
  '马上',
  '立刻',
  '我们',
  '你们',
  '他们',
  '她们',
  '它们',
  '咱们',
  '大家',
  '今天',
  '明天',
  '昨天',
  '现在',
  '等会',
  '等下',
  '待会',
  '稍后',
  '回头',
  '早上',
  '上午',
  '中午',
  '下午',
  '晚上',
  '凌晨',
  '周末',
  '这会',
  '那会',
  '一会',
  '我',
  '你',
  '您',
  '他',
  '她',
  '它',
  '也',
  '再',
  '都',
  '就',
  '还',
  '先',
  '想',
  '要',
  '用',
  '能',
  '会',
  '需',
  '须',
  '得',
  '愿',
  '肯',
  '该',
  '敢',
  '把',
  '被',
  '给',
  '让',
  '使',
  '请',
  '帮',
  '替',
  '跟',
  '与',
  '及',
  '或',
  '而',
  '并',
  '去',
  '来',
  '在',
  '到',
  '向',
  '对',
  '为',
  '是',
  '和',
];

const List<String> _negationCharacters = <String>['不', '没', '未', '别', '无'];

const List<String> _recognizedActionTerms = <String>[
  '记一笔',
  '记账',
  '记录',
  '登记',
  '添加',
  '新增',
  '新建',
  '删除',
  '移除',
  '修改',
  '更新',
  '完成',
  '取消',
  '撤销',
  '打卡',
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

List<String> _numericStrings(String text) => <String>[
  for (final match in RegExp(r'\d+(?:[.,:：，]\d+)*').allMatches(text)) match[0]!,
];

List<String> _chineseNumerals(String text) => <String>[
  for (final match in _chineseNumberPattern.allMatches(text)) match[0]!,
  for (final match in RegExp(r'[元块]\s*[零〇一二两三四五六七八九](?:毛|角)?').allMatches(text))
    match[0]!,
];

List<String> _actionOccurrences(String text) {
  final occurrences = <(int, String)>[];
  for (final term in _recognizedActionTerms) {
    for (final match in RegExp(RegExp.escape(term)).allMatches(text)) {
      occurrences.add((match.start, term));
    }
  }
  occurrences.sort((left, right) => left.$1.compareTo(right.$1));
  return <String>[for (final occurrence in occurrences) occurrence.$2];
}

List<String> _unrecognizedActions(String text) {
  const actions = <String>[
    '打卡',
    '撤销',
    '退回',
    '恢复',
    '增加',
    '减少',
    '创建',
    '新增',
    '删除',
    '移除',
    '修改',
    '更新',
    '完成',
    '取消',
    '购买',
    '设置',
    '关闭',
    '开启',
    '添加',
    '保存',
    '清空',
    '归档',
    '登记',
    '记录',
    '记账',
    '提醒',
    '通知',
    '计算',
    '查询',
    '查看',
    '编辑',
    '导出',
    '导入',
    '分享',
    '打开',
  ];
  final matches = <(int, String)>[];
  for (final term in actions) {
    for (final match in RegExp(RegExp.escape(term)).allMatches(text)) {
      matches.add((match.start, term));
    }
  }
  matches.sort((left, right) => left.$1.compareTo(right.$1));
  final recognizedMatches = <(int, String)>[];
  for (final term in _recognizedActionTerms) {
    for (final match in RegExp(RegExp.escape(term)).allMatches(text)) {
      recognizedMatches.add((match.start, term));
    }
  }
  return <String>[
    for (final match in matches)
      if (!recognizedMatches.any(
        (recognized) => recognized.$1 == match.$1 && recognized.$2 == match.$2,
      ))
        match.$2,
  ];
}

/// 判定否定范围用的动作词：表内动作词加上 [text] 里出现的表外动作词。
Set<String> _actionTerms(String text) => <String>{
  ..._recognizedActionTerms,
  ..._unrecognizedActions(text),
};

/// 切出非空子句：[起点, 正文]。相邻两段边界之间的非空文本是一个子句。
///
/// 否定只作用于它所在子句内、位于它之后的动作。子句末尾的否定词之后没有
/// 动作、只剩透明内容时，否定顺延到下一个子句（见 [_negationActionPairs]）；
/// 没有动作、否定或实义词的中间子句继续顺延；实义词会终止顺延。
List<(int, String)> _negationClauses(String text) {
  final clauses = <(int, String)>[];
  var start = 0;
  for (final match in _clauseToken.allMatches(text)) {
    // 数字整体不是边界，其内部的分隔符不切开子句。
    if (_numberStart.hasMatch(match[0]!)) continue;
    if (match.start > start) {
      clauses.add((start, text.substring(start, match.start)));
    }
    start = match.end;
  }
  if (start < text.length) {
    clauses.add((start, text.substring(start)));
  }
  return clauses;
}

/// [text] 是否为透明内容：去掉数字、语气词与透传词之后为空。
///
/// 透传词可以反复去除：去完一轮后新相邻的字若又拼成透传词，同样去掉。
bool _isTransparent(String text) {
  final rest = text
      .replaceAll(RegExp(r'\d+(?:[.,:：，]\d+)*'), '')
      .replaceAll(_chineseTimePattern, '');
  return _removeTransparentWords(rest).isEmpty;
}

String _removeTransparentWords(String text) {
  var rest = text.replaceAll(_toneParticle, '');
  var removed = true;
  while (removed && rest.isNotEmpty) {
    removed = false;
    for (final word in _passThroughWords) {
      if (!rest.contains(word)) continue;
      rest = rest.replaceAll(word, '');
      removed = true;
    }
  }
  return rest;
}

/// 子句内 [start] 处开始的动作是否被否定。
///
/// 取子句内结束位置不超过动作起点的否定词（[negations]）里最靠后的一个；子句
/// 里没有、但接住了上一子句的顺延（[carried]）时，否定词视作位于子句开头。
/// 否定词与动作之间若有别的动作词开始（[actions] 是子句内各动作词的起点），
/// 或这段文本不是透明内容，否定就不管到这个动作。
bool _isNegated(
  String clause,
  int start,
  bool carried,
  List<RegExpMatch> negations,
  List<int> actions,
) {
  var negationEnd = 0;
  var found = carried;
  for (final negation in negations) {
    if (negation.end > start) break;
    negationEnd = negation.end;
    found = true;
  }
  if (!found) return false;
  for (final action in actions) {
    if (action >= negationEnd && action < start) return false;
  }
  return _isTransparent(clause.substring(negationEnd, start));
}

/// [terms] 里各动作词在 [text] 中的「起点, 词, 是否被否定」，按起点排序。
///
/// [strict] 是严格读法：子句末尾的否定词之前另有实义词时，否定不顺延到下一个
/// 子句；宽松读法不要求这一点。
List<(int, String, bool)> _negationActionPairs(
  String text,
  Set<String> terms,
  bool strict,
) {
  final matches = <(int, String)>[];
  for (final term in terms) {
    for (final match in RegExp(RegExp.escape(term)).allMatches(text)) {
      matches.add((match.start, match[0]!));
    }
  }
  matches.sort((left, right) => left.$1.compareTo(right.$1));
  final actionStarts = <int>[];
  for (final term in _actionTerms(text)) {
    for (final match in RegExp(RegExp.escape(term)).allMatches(text)) {
      actionStarts.add(match.start);
    }
  }
  final pairs = <(int, String, bool)>[];
  var carried = false;
  var next = 0;
  for (final (start, clause) in _negationClauses(text)) {
    final end = start + clause.length;
    final negations = _negationPattern.allMatches(clause).toList();
    final actions = <int>[];
    for (final actionStart in actionStarts) {
      if (actionStart >= start && actionStart < end) {
        actions.add(actionStart - start);
      }
    }
    while (next < matches.length && matches[next].$1 < end) {
      final (position, term) = matches[next];
      final local = position - start;
      final negated = _isNegated(clause, local, carried, negations, actions);
      pairs.add((position, term, negated));
      next++;
    }
    // 顺延到下一个子句：否定词之后没有动作词开始，且只剩透明内容。
    if (negations.isEmpty) {
      carried = carried && actions.isEmpty && _isTransparent(clause);
      continue;
    }
    carried = false;
    final lastNegation = negations.last;
    if (actions.any((action) => action >= lastNegation.end)) continue;
    if (!_isTransparent(clause.substring(lastNegation.end))) continue;
    // 严格读法还要求否定词之前只有透传词、语气词、数字与「请」「麻烦」。
    final before = clause.substring(0, lastNegation.start);
    carried = !strict || _isTransparent(before.replaceAll('麻烦', ''));
  }
  return pairs;
}

bool _sameNegationActions(String source, String result) {
  List<String> sequence(String text, bool strict) {
    final pairs = _negationActionPairs(text, _actionTerms(text), strict);
    return <String>[for (final pair in pairs) '${pair.$2}:${pair.$3}'];
  }

  // 原稿与整理稿各按严格、宽松两种读法算出「动作词:是否被否定」序列（未被
  // 否定的动作也写成「词:false」），四个序列完全相同才通过。任何一侧两种读法
  // 不一致，说明否定归属有歧义，回退原文。
  final sourceStrict = sequence(source, true);
  final sourceLoose = sequence(source, false);
  final resultStrict = sequence(result, true);
  final resultLoose = sequence(result, false);
  if (sourceStrict.length != resultStrict.length) return false;
  // Each pair is "<action>:<negated>", so comparing the whole pair keeps the
  // negation bound to the same action occurrence, not merely somewhere.
  for (var index = 0; index < sourceStrict.length; index++) {
    final pair = sourceStrict[index];
    if (pair != sourceLoose[index]) return false;
    if (pair != resultStrict[index]) return false;
    if (pair != resultLoose[index]) return false;
  }
  return _negationsRemainWithActions(source, result);
}

bool _negationsRemainWithActions(String source, String result) {
  const actionTerms = <String>{
    ..._recognizedActionTerms,
    '增加',
    '减少',
    '创建',
    '开启',
    '编辑',
    '导出',
    '导入',
    '分享',
    '通知',
    '退回',
    '恢复',
    '禁止删除',
    '勿删',
    '不能删除',
    '不必删除',
    '未删除',
  };

  // 严格、宽松两种读法各比一次；被否定的动作按 [_negationActionPairs] 判定，
  // 不再按「动作之前出现过否定词」判定。以否定词开头的复合词不做特殊处理。
  void collect(String text, List<String> target, bool strict) {
    final pairs = _negationActionPairs(text, actionTerms, strict);
    for (final pair in pairs) {
      if (pair.$3) target.add(pair.$2);
    }
  }

  for (final strict in const <bool>[true, false]) {
    final sourcePairs = <String>[];
    final resultPairs = <String>[];
    collect(source, sourcePairs, strict);
    collect(result, resultPairs, strict);
    if (sourcePairs.length != resultPairs.length) return false;
    for (final action in sourcePairs) {
      final index = resultPairs.indexOf(action);
      if (index < 0) return false;
      resultPairs.removeAt(index);
    }
  }
  return true;
}

/// 动作归属之外还保护否定词的位置、实义内容与边界。尤其不能把“不支配任何
/// 动作”当作可自由移动的否定：它仍可能否定一个表外动作或修饰语。
bool _sameNegationStructure(String source, String result) {
  List<(int, String)> actions(String text) {
    final found = <(int, String)>[
      for (final term in _actionTerms(text))
        for (final match in RegExp(RegExp.escape(term)).allMatches(text))
          (match.start, term),
    ];
    found.sort((a, b) => a.$1.compareTo(b.$1));
    return found;
  }

  final sourceActions = actions(source);
  final resultActions = actions(result);
  final sourceNegations = _negationPattern.allMatches(source).toList();
  final resultNegations = _negationPattern.allMatches(result).toList();
  if (sourceNegations.length != resultNegations.length) return false;
  if (sourceNegations.isEmpty) return true;
  for (var i = 0; i < sourceNegations.length; i++) {
    final a = sourceNegations[i];
    final b = resultNegations[i];
    final ai = sourceActions.where((action) => action.$1 < a.start).length;
    final bi = resultActions.where((action) => action.$1 < b.start).length;
    if (ai != bi || _negationKind(a[0]!) != _negationKind(b[0]!)) {
      return false;
    }
    final aEnd = ai < sourceActions.length
        ? sourceActions[ai].$1
        : source.length;
    final bEnd = bi < resultActions.length
        ? resultActions[bi].$1
        : result.length;
    final aGap = source.substring(a.end, aEnd);
    final bGap = result.substring(b.end, bEnd);
    final opaque = _opaqueContent(aGap);
    if (opaque != _opaqueContent(bGap)) return false;
    if (opaque.isNotEmpty &&
        !_sameList(_boundaryOffsets(aGap), _boundaryOffsets(bGap))) {
      // 未识别的修饰语不允许被新标点切断。可识别为独立描述或金额约束时，
      // 只允许在整段末尾补分隔，不允许在实义内容内部插入边界。
      final body = _withoutBoundaries(aGap);
      final descriptive =
          a[0] == '不' &&
          _opaqueContent(source.substring(0, a.start)).isNotEmpty &&
          // 仅对已知可独立成句的状态谓词放行；未知词可能是动作修饰语。
          RegExp(r'^(?:新鲜|好喝)(?:了)?$').hasMatch(body);
      final numeric =
          a[0] == '不' &&
          RegExp(r'^(?:超过|到)\d+(?:[.,:：，]\d+)*(?:元|块|个|件)?$').hasMatch(body);
      final terminal = <int>[
        ..._boundaryOffsets(aGap),
        ..._boundaryOffsets(bGap),
      ].every((offset) => offset == body.length);
      // “不要把牛奶 删除”可去掉识别空格；显式标点不在此例外中。
      final objectGap =
          body.startsWith('把') &&
          !RegExp(r'[\p{P}\p{S}]', unicode: true).hasMatch(aGap + bGap);
      if (!((descriptive || numeric) && terminal || objectGap)) return false;
    }
  }

  if (sourceActions.length > 1) {
    // 同名动作也按出现次序保留宾语，不能只比较“删除:true”等布尔序列。
    List<String> contexts(String text, List<(int, String)> occurrences) {
      final parts = <String>[];
      var start = 0;
      for (final (position, term) in occurrences) {
        final part = text.substring(start, position);
        parts.add(
          parts.isEmpty ? _leadingActionContext(part) : _actionContext(part),
        );
        start = position + term.length;
      }
      return parts..add(_actionContext(text.substring(start)));
    }

    if (!_sameList(
      contexts(source, sourceActions),
      contexts(result, resultActions),
    )) {
      return false;
    }
    for (var i = 0; i < sourceActions.length - 1; i++) {
      String bridge(String text, List<(int, String)> occurrences) =>
          text.substring(
            occurrences[i].$1 + occurrences[i].$2.length,
            occurrences[i + 1].$1,
          );
      final a = bridge(source, sourceActions);
      final b = bridge(result, resultActions);
      final connectors = RegExp('[和或并与及而]');
      final aConnectors = <String>[
        for (final match in connectors.allMatches(a)) match[0]!,
      ];
      final bConnectors = <String>[
        for (final match in connectors.allMatches(b)) match[0]!,
      ];
      if (!_sameList(aConnectors, bConnectors)) return false;
      // 并列结构不猜测逗号是否终止否定：连词或边界变化一律回退。
      if (aConnectors.isNotEmpty &&
          !_sameList(_boundaryOffsets(a), _boundaryOffsets(b))) {
        return false;
      }
    }
  } else if (sourceActions.length == 1) {
    String context(
      String text,
      (int, String) action,
      List<RegExpMatch> negations,
    ) {
      final before = negations.where((n) => n.end <= action.$1);
      final prefix = _leadingActionContext(text.substring(0, action.$1));
      final suffix = _actionContext(
        text.substring(action.$1 + action.$2.length),
      );
      final topic = before.isEmpty
          ? ''
          : _actionContext(text.substring(0, before.first.start));
      // 单一动作允许宾语前置，以及“牛奶不要了，删除”补全同一个宾语。
      return suffix.isNotEmpty && suffix == topic ? prefix : prefix + suffix;
    }

    if (context(source, sourceActions.single, sourceNegations) !=
        context(result, resultActions.single, resultNegations)) {
      return false;
    }
  } else if (_actionContext(source) != _actionContext(result)) {
    return false;
  }
  return true;
}

String _negationKind(String text) => switch (text) {
  '没有' => '没',
  '不想' => '不要',
  _ => text,
};

String _withoutBoundaries(String text) => text.replaceAllMapped(
  _clauseToken,
  (match) => _numberStart.hasMatch(match[0]!) ? match[0]! : '',
);

String _opaqueContent(String text) => _removeTransparentWords(
  _withoutBoundaries(text)
      .replaceAll(RegExp(r'\d+(?:[.,:：，]\d+)*'), '')
      .replaceAll(_chineseTimePattern, ''),
);

// 宾语中的人称、日期及 C++、a_b、-35 等标识是实义内容。只去掉动作之间的
// 句末分隔和否定词周围的识别空格，保留宾语内部的符号与空白。
String _actionContext(String text) => text
    // “删除牛奶，好不好”末尾的征询语气可单独补逗号。
    .replaceAll(RegExp(r'[\s，,。.!?！？、；;:：…]+(?=好不好$)'), '')
    .replaceAll(RegExp(r'\s*(?:' + _negationPattern.pattern + r')\s*'), '')
    .replaceAll(RegExp(r'^[\s，,。.!?！？、；;:：…]+|[\s，,。.!?！？、；;:：…]+$'), '');

String _leadingActionContext(String text) {
  final raw = _actionContext(text);
  final context = _withoutBoundaries(raw);
  // 只有整个动作前缀是语法修饰语时，允许省略语气词与礼貌开头；时间、他人
  // 人称等仍保留。含有宾语时完全按原文比较，避免抹掉“我的/明天的”。
  if (!_isTransparent(context.replaceFirst(RegExp(r'^麻烦'), ''))) {
    return raw;
  }
  return context
      .replaceAll(_toneParticle, '')
      .replaceFirst(RegExp(r'^(?:我|请|麻烦)'), '')
      .replaceFirst(RegExp(r'^在(?=\d)'), '');
}

/// 边界在去掉分隔后的正文中的位置；数字内部的点、逗号和冒号仍是正文。
List<int> _boundaryOffsets(String text) {
  final offsets = <int>[];
  var removed = 0;
  for (final match in _clauseToken.allMatches(text)) {
    if (_numberStart.hasMatch(match[0]!)) continue;
    offsets.add(match.start - removed);
    removed += match.end - match.start;
  }
  return offsets;
}

bool _sameList<T>(List<T> left, List<T> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

bool _sameTokens(
  String source,
  String result,
  List<String> Function(String) tokenize,
) {
  final sourceTokens = tokenize(source);
  final resultTokens = tokenize(result);
  if (sourceTokens.length != resultTokens.length) return false;
  final remaining = List<String>.of(sourceTokens);
  for (final token in resultTokens) {
    final index = remaining.indexOf(token);
    if (index < 0) return false;
    remaining.removeAt(index);
  }
  return true;
}
