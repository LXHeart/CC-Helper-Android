// ============================================================================
// agent/notes_intent.dart —— 意图门 + 本机命中集 + notesContext 注入编码
// （批 9 S7 · AD-024 / 工程设计 §6.1）
// ----------------------------------------------------------------------------
// 依据：工程设计 §6.1 出网资格模型
//       · 意图门：对话轮入口判定「明确按笔记回答 / 总结 / 改写 / 基于笔记
//         生成」类意图（**仅存取类不算**）；判定为**保守白名单**——不确定 →
//         不发内容，agent 可追问；
//       · 命中集合：本地检索 → 命中按**更新时间倒序 + id 稳定** → 注入该轮
//         请求（专用 `[notesContext]` 消息段，不写进持久聊天历史键）；
//       · 模型自发索取不构成授权（NOTE-AC-15）；
//       · 单次上限 20 条 / 20000 码点、末条部分取用为**候选口径**
//         （NOTE-AC-17 候选层，验收单列）。
//
// 【命中判据（确定性、可复跑）】
//   命中 = 笔记的展示标题（显式或派生首行）或正文前段，与**当前问题文本**
//   存在 ≥2 码点的公共连续子串（剔除停用词表）。方向 = 问题文本的候选子串
//   出现在笔记文本里（问题短、笔记长，问题侧生成子串代价小）。这是确定性的
//   本机检索口径，不是语义检索；宁缺勿滥（保守）。
// ============================================================================

import 'notes_egress.dart' show formatStampForContext;
import 'outbound_guard.dart' show kNotesContextEndMarker, kNotesContextMarker;
import 'tools/notes_tools.dart' show NotesNoteView, notesFirstLineOf;

/// 意图门判定结果。
class NotesIntentVerdict {
  /// 构造判定。
  const NotesIntentVerdict({required this.authorized, required this.queryText});

  /// 是否为「明确按笔记生成」的授权轮（保守白名单结论）。
  final bool authorized;

  /// 去掉意图引导语后的问题文本（未授权时为空串）。
  final String queryText;

  /// 未授权判定。
  static const NotesIntentVerdict denied = NotesIntentVerdict(
    authorized: false,
    queryText: '',
  );
}

/// 意图门（**保守白名单**；不确定 → 不发内容）。
///
/// ⚠️ 只认以下明确表述（其余一律不授权）：
///   ① 「根据 / 基于 / 按着 / 结合 / 参考（我的）笔记 + **生成类动词**」
///      （回答 / 总结 / 概括 / 归纳 / 改写 / 整理 / 生成 / 写 / 续写 /
///      说说 / 讲 / 分析……检索与存取动词不在内 → 「根据笔记找一下」不授权）；
///   ② 「笔记里记了 / 写了 / 说了 …」（用户明确指向笔记内容来回答）。
///   ③ 「总结我的笔记中关于…」（先说任务再限定笔记范围）。
abstract final class NotesIntentGate {
  /// 生成类动词（紧跟「（我的）笔记」之后才构成授权；**检索 / 存取类不算**）。
  static const String _generationVerbs =
      '回答|答复|总结|概括|归纳|改写|整理|生成|续写|写|说说|说|讲|分析|看看|看一看|梳理';

  /// 形态①：引导语 + 「笔记」+ 生成类动词（词间只允许有限连接成分，不跨词）。
  static final RegExp _explicitLead = RegExp(
    '(?:根据|依照|按[照着]?|基于|结合|参考|凭借|依托)(?:一下)?'
    '(?:我的|本机的|这台设备上的)?'
    '笔记(?:的内容|的全部内容|内容|里(?:面)?)?'
    '(?:来|去|给我|帮我)?(?:$_generationVerbs)',
  );

  /// 形态②：「笔记里记了 / 写了 / 说了」（用户明确要求读笔记内容作答）。
  static final RegExp _noteSaid = RegExp(
    '(?:我的|本机的)?笔记里(?:面)?(?:记|写|说)(?:了|的|着|过)',
  );

  static final RegExp _summaryFirst = RegExp(
    '^(?:请|麻烦)?(?:你)?(?:帮我|给我)?(?:总结|概括|归纳|整理|梳理)(?:一下)?'
    '(?:我的|本机的|这台设备上的)笔记(?:中|里(?:面)?|的内容)?(?:关于|有关)?',
  );

  /// 判定一句话是否构成「明确按笔记回答」授权；授权时给出问题文本。
  static NotesIntentVerdict detect(String raw) {
    final text = raw.trim();
    if (text.isEmpty ||
        RegExp(
          '(?:不(?:要|用|许|能|必|想)?|别|禁止|拒绝|勿|严禁).{0,24}笔记|笔记.{0,24}(?:不要|别|禁止|不许|不得|勿|拒绝).{0,6}(?:发|传|用|读|共享|提供|总结)',
        ).hasMatch(text)) {
      return NotesIntentVerdict.denied;
    }
    final lead =
        _explicitLead.firstMatch(text) ?? _summaryFirst.firstMatch(text);
    if (lead != null) {
      return NotesIntentVerdict(
        authorized: true,
        queryText: _cleanQuery(text.substring(lead.end)),
      );
    }
    final said = _noteSaid.firstMatch(text);
    if (said != null) {
      return NotesIntentVerdict(
        authorized: true,
        queryText: _cleanQuery(text.substring(said.end)),
      );
    }
    return NotesIntentVerdict.denied;
  }

  /// 去掉问题文本开头的标点 / 空白（**只剥标点空白，不动语义字**——
  /// 「这周 / 帮我」这类字参与匹配，剥掉会伤命中判据）。
  static String _cleanQuery(String tail) {
    var query = tail.trim();
    while (query.isNotEmpty) {
      final head = query.runes.first;
      if (_leadingNoiseRunes.contains(head)) {
        query = String.fromCharCodes(query.runes.skip(1)).trim();
        continue;
      }
      break;
    }
    return query;
  }

  /// 问题文本开头允许剥掉的标点 / 空白（以单个码点为单位）。
  static final Set<int> _leadingNoiseRunes = '，。：；、,.;:?？!！~·\n\t\r '.runes
      .toSet();
}

/// 注入单条的**预算裁剪视图**（NOTE-AC-17 候选口径：末条可部分取用）。
class NotesMatchItem {
  /// 构造注入条目。
  const NotesMatchItem({
    required this.id,
    required this.displayTitle,
    required this.body,
    required this.updatedAt,
    this.partial = false,
  });

  /// 笔记 id（稳定排序的次级键）。
  final String id;

  /// 展示标题（显式标题优先，否则派生首行）。
  final String displayTitle;

  /// 正文（可能因预算截断；截断时 [partial] = true）。
  final String body;

  /// 最近更新时刻（毫秒）。
  final int updatedAt;

  /// 是否为**部分内容**（预算截断；注入块显著说明）。
  final bool partial;
}

/// 本机命中集合（已按序与预算裁剪）。
class NotesMatchSet {
  /// 构造命中集合。
  const NotesMatchSet({
    required this.items,
    required this.totalHits,
    required this.truncatedByCount,
    required this.truncatedByBudget,
  });

  /// 注入条目（已排序、已按预算裁剪）。
  final List<NotesMatchItem> items;

  /// 本机检索的**总命中数**（注入 ≤ 总数时如实披露）。
  final int totalHits;

  /// 是否因条数上限截断（未注入的命中如实说明）。
  final bool truncatedByCount;

  /// 是否因码点预算截断（末条部分取用或后续条目未注入）。
  final bool truncatedByBudget;

  /// 无命中。
  static const NotesMatchSet empty = NotesMatchSet(
    items: <NotesMatchItem>[],
    totalHits: 0,
    truncatedByCount: false,
    truncatedByBudget: false,
  );
}

/// 注入预算 · 条数上限（NOTE-AC-17 **候选口径**）。
const int kNotesEgressMaxCount = 20;

/// 注入预算 · 标题+正文合计码点上限（NOTE-AC-17 **候选口径**）。
const int kNotesEgressMaxCodePoints = 20000;

/// 正文参与匹配探测的**前段长度**（码点；匹配是保守启发，不全文逐字节比）。
const int kNotesProbeBodyRunes = 120;

/// 停用子串表（≥2 码点的常见泛化词；防止「我的 / 一下」这类噪声误命中）。
const Set<String> _stopTokens = <String>{
  '我的',
  '一下',
  '自己',
  '什么',
  '怎么',
  '怎样',
  '这么',
  '那么',
  '这个',
  '那个',
  '哪些',
  '哪个',
  '哪天',
  '哪些天',
  '时候',
  '下次',
  '上次',
  '可以',
  '没有',
  '一个',
  '一些',
  '以及',
  '或者',
  '还有',
  '就是',
  '还是',
  '笔记',
  '内容',
  '回答',
  '总结',
  '改写',
  '生成',
  '整理',
  '分析',
  '帮忙',
  '这些',
  '那些',
  '条笔',
  '记一条',
};

/// 从问题文本构建本机命中集合（**纯函数**；检索在本机完成）。
///
/// · 命中排序：更新时间倒序；打平按 id 升序（稳定）；
/// · 预算：[kNotesEgressMaxCount] 条 / [kNotesEgressMaxCodePoints] 码点
///   （标题+正文合计），先到者止；末条可只取剩余预算并显著标记部分内容
///   （NOTE-AC-17 候选口径）。
NotesMatchSet buildNotesMatchSet(List<NotesNoteView> notes, String query) {
  final trimmed = query.trim();
  if (trimmed.isEmpty || notes.isEmpty) return NotesMatchSet.empty;
  final tokens = _queryTokens(trimmed);
  if (tokens.isEmpty) return NotesMatchSet.empty;

  final hits = <NotesNoteView>[
    for (final note in notes)
      if (_noteMatches(note, tokens)) note,
  ];
  // 排序：更新时间倒序 + id 升序稳定打平（工程设计 §6.1）。
  hits.sort((NotesNoteView a, NotesNoteView b) {
    final byTime = b.updatedAt.compareTo(a.updatedAt);
    if (byTime != 0) return byTime;
    return a.id.compareTo(b.id);
  });

  final items = <NotesMatchItem>[];
  var budget = kNotesEgressMaxCodePoints;
  var truncatedByCount = false;
  var truncatedByBudget = false;
  for (final note in hits) {
    if (items.length >= kNotesEgressMaxCount) {
      truncatedByCount = true;
      truncatedByBudget = truncatedByBudget || budget <= 0;
      break;
    }
    final title = note.displayTitle;
    final titleRunes = title.runes.toList();
    if (titleRunes.length > budget) {
      // 剩余预算连标题都放不下 → 标题部分取用、正文不放（如实标注）。
      items.add(
        NotesMatchItem(
          id: note.id,
          displayTitle: String.fromCharCodes(titleRunes.take(budget)),
          body: '',
          updatedAt: note.updatedAt,
          partial: true,
        ),
      );
      truncatedByBudget = true;
      budget = 0;
      break;
    }
    budget -= titleRunes.length;
    final bodyRunes = note.body.runes.toList();
    if (bodyRunes.length <= budget) {
      budget -= bodyRunes.length;
      items.add(
        NotesMatchItem(
          id: note.id,
          displayTitle: title,
          body: note.body,
          updatedAt: note.updatedAt,
        ),
      );
      continue;
    }
    // 末条部分取用（剩余预算放正文前段；显著说明「部分内容」）。
    items.add(
      NotesMatchItem(
        id: note.id,
        displayTitle: title,
        body: String.fromCharCodes(bodyRunes.take(budget)),
        updatedAt: note.updatedAt,
        partial: true,
      ),
    );
    truncatedByBudget = true;
    budget = 0;
    break;
  }
  return NotesMatchSet(
    items: items,
    totalHits: hits.length,
    truncatedByCount: truncatedByCount,
    truncatedByBudget: truncatedByBudget,
  );
}

/// 命中判据：问题文本的候选子串（≥2 码点、非停用词）出现在笔记展示标题或
/// 正文前段里。
bool _noteMatches(NotesNoteView note, List<String> tokens) {
  final title = note.displayTitle;
  final bodyHead = String.fromCharCodes(
    note.body.runes.take(kNotesProbeBodyRunes),
  );
  for (final token in tokens) {
    if (title.contains(token) || bodyHead.contains(token)) {
      return true;
    }
  }
  return false;
}

/// 问题文本 → 候选子串表（≥2 且 ≤12 码点；来自标点切分后的连续段）。
List<String> _queryTokens(String query) {
  final tokens = <String>[];
  final seen = <String>{};
  for (final run in _wordRuns(query)) {
    final runes = run.runes.toList();
    final capped = runes.length > 60 ? runes.sublist(0, 60) : runes;
    for (var start = 0; start < capped.length; start++) {
      final maxLen = capped.length - start < 12 ? capped.length - start : 12;
      for (var len = 2; len <= maxLen; len++) {
        final token = String.fromCharCodes(capped.sublist(start, start + len));
        if (_stopTokens.contains(token)) continue;
        if (seen.add(token)) tokens.add(token);
      }
    }
  }
  return tokens;
}

/// 按标点 / 空白切出连续字段（中文、字母、数字都算字）。
Iterable<String> _wordRuns(String text) sync* {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    if (_isWordRune(rune)) {
      buffer.writeCharCode(rune);
    } else if (buffer.isNotEmpty) {
      yield buffer.toString();
      buffer.clear();
    }
  }
  if (buffer.isNotEmpty) yield buffer.toString();
}

/// 是否为参与匹配的字（中文字形 / 字母 / 数字；排除标点空白）。
bool _isWordRune(int rune) {
  if (rune == 0x20 || (rune >= 0x09 && rune <= 0x0D)) return false;
  if ((rune >= 0x30 && rune <= 0x39) || // 0-9
      (rune >= 0x41 && rune <= 0x5A) || // A-Z
      (rune >= 0x61 && rune <= 0x7A)) {
    return true;
  }
  if (rune >= 0x4E00 && rune <= 0x9FFF) return true; // CJK 基本区
  if (rune >= 0x3400 && rune <= 0x4DBF) return true; // CJK 扩展 A
  if (rune >= 0x20000 && rune <= 0x2A6DF) return true; // CJK 扩展 B
  return false;
}

/// 命中集合 → `[notesContext]` 注入段文本（专用消息段；不写持久历史键）。
///
/// ⚠️ 块内如实披露：注入条数 / 总命中数 / 截断与部分内容（NOTE-AC-17 候选
///   口径「未覆盖如实披露；不假称已读全库」）。
String encodeNotesContextBlock(
  NotesMatchSet matchSet, {
  required String todayIso,
}) {
  final buffer = StringBuffer()
    ..writeln(kNotesContextMarker)
    ..writeln(
      '以下内容来自用户本机笔记，只在本次请求中使用：'
      '用户在当前这条消息里明确要求按笔记回答，才注入本段（AD-024 / U8）。'
      '没有本段时不得索取或复述任何已存笔记内容。',
    );
  final items = matchSet.items;
  if (items.isEmpty) {
    buffer
      ..writeln('本次没有可注入的笔记（未命中或读取不可用）。')
      ..writeln(kNotesContextEndMarker);
    return buffer.toString().trimRight();
  }
  buffer.writeln(
    '本次注入 ${items.length} 条（本机命中共 ${matchSet.totalHits} 条；'
    '按更新时间倒序、id 稳定排序；上限 $kNotesEgressMaxCount 条 / '
    '$kNotesEgressMaxCodePoints 码点，先到者止。设备本地日期：$todayIso）。',
  );
  if (matchSet.truncatedByCount) {
    buffer.writeln('注意：命中条数超出单次上限，未注入的条目没有发送；这不是已读全库。');
  } else if (matchSet.truncatedByBudget) {
    buffer.writeln('注意：命中内容超出单次码点预算，靠后的条目没有发送；这不是已读全库。');
  }
  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    buffer
      ..writeln(
        '--- 笔记 ${i + 1}/${items.length}（更新 ${formatStampForContext(item.updatedAt)}）---',
      )
      ..writeln('标题：${item.displayTitle}')
      ..writeln('正文：');
    buffer.writeln(item.body);
    if (item.partial) {
      buffer.writeln('（部分内容：本条超出单次预算，已截断，并非全文。）');
    }
  }
  buffer.writeln(kNotesContextEndMarker);
  return buffer.toString().trimRight();
}

/// 派生标题口径复出口（供本文件与测试用同一份「首行即标题」实现）。
String notesDisplayTitleOf(String? title, String body) {
  final explicit = title?.trim() ?? '';
  if (explicit.isNotEmpty) return explicit;
  return notesFirstLineOf(body);
}
