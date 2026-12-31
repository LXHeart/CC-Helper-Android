import 'dart:typed_data';

import '../memory/memory_policy.dart';
import '../memory/personal_memory.dart';
import '../outreach/experience_rules.dart';

/// BGE-small-zh v1.5 的中文 BERT 词表。保留首尾特殊标记，未知词整词回退。
class WordPiece {
  /// 与固定模型版本配套的词表。
  WordPiece(List<String> vocabulary)
    : ids = {for (var i = 0; i < vocabulary.length; i++) vocabulary[i]: i};

  /// 从标记到模型编号的映射。
  final Map<String, int> ids;
  static final _words = RegExp(
    r'[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]|[a-z0-9]+|[^\s\x00-\x1f]',
    unicode: true,
  );

  /// 按词拆分，截断到包含边界符的 512 个标记。
  Int32List encode(String text) {
    final result = <int>[101];
    for (final match in _words.allMatches(text.toLowerCase())) {
      final word = match[0]!;
      final pieces = <int>[];
      var start = 0;
      while (start < word.length && word.length <= 100) {
        var end = word.length;
        int? id;
        while (end > start) {
          id = ids[(start == 0 ? '' : '##') + word.substring(start, end)];
          if (id != null) break;
          end--;
        }
        if (id == null) break;
        pieces.add(id);
        start = end;
      }
      result.addAll(start == word.length ? pieces : [100]);
      if (result.length >= 511) break;
    }
    return Int32List.fromList([...result.take(511), 102]);
  }
}

/// 只在搜索期间使用的归一化编码函数。
typedef Embed = Future<Float32List> Function(String text);

/// 不保留向量或正文。展示时再从当前授权的记录中取原文。
typedef MemoryHit = ({String id, int revision, int updated, bool exact});

/// 本机助手仅查用户允许普通对话使用的普通条目。
bool searchable(PersonalMemory item, int now) =>
    item.privacy == MemoryPrivacy.ordinary &&
    item.allows(MemoryUse.conversation, now) &&
    !ExperienceFact.excluded.hasMatch(item.title) &&
    !ExperienceFact.excluded.hasMatch(item.content);

typedef _Key = ({String id, int revision, int updated, int? expires});
_Key _key(PersonalMemory m) => (
  id: m.id,
  revision: m.revision,
  updated: m.updatedAt,
  expires: m.expiresAt,
);

/// 仅属当前页面的向量。查询文本和原文均不入缓存。
class MemoryVectors {
  final _vectors = <_Key, Float32List>{};
  int _generation = 0;

  /// 撤权、切换存储、更新模型或进入后台后，迟到结果不可重新写回。
  void clear() {
    _generation++;
    _vectors.clear();
  }

  /// 只保留当前快照中仍可使用的记录。
  void retain(Iterable<PersonalMemory> items, int now) {
    _generation++;
    final keep = items.where((m) => searchable(m, now)).map(_key).toSet();
    _vectors.removeWhere((k, _) => !keep.contains(k));
  }
}

// 相似度只用于召回。询问具体属性时，原文还要有相应的证据。
bool _supports(String term, String source) {
  if (RegExp(r'(?:几|多少)[次回趟]|次数|趟数').hasMatch(term) &&
      !RegExp(
        r'(?<![上下第每\d零一二两三四五六七八九十百千万])(?:\d+|[零一二两三四五六七八九十百千万]+)\s*(?:次|回(?!家|来|去|到|头|想)|趟)',
      ).hasMatch(source)) {
    return false;
  }
  if (RegExp(r'哪年|哪一年|几几年|年份').hasMatch(term) &&
      !RegExp(
        r'(?<!\d)(?:19|20)\d{2}(?:\s*年|[-/.]\d{1,2}|(?!\d|\s*(?:次|回|趟|元|块|公里|千米|米|分钟|小时|天|km)))|[〇零一二三四五六七八九]{4}年',
      ).hasMatch(source)) {
    return false;
  }
  if (RegExp(r'几点|时刻|什么时间').hasMatch(term) &&
      !RegExp(
            r'(?<!\d)(?:[01]?\d|2[0-3])(?:[:：][0-5]\d|点|时(?!长))|[零一二两三四五六七八九十]+点',
          )
          .allMatches(source)
          .any(
            (match) =>
                !RegExp(r'(?:耗时|用时|历时|持续|时长)[：:\s]*$')
                    .hasMatch(source.substring(0, match.start)),
          )) {
    return false;
  }
  if (RegExp(r'几号|哪天|哪一天|日期').hasMatch(term) &&
      !RegExp(
        r'(?:\d{1,2}|[一二三四五六七八九十]+)\s*(?:日|号)|\d{4}[-/.]\d{1,2}[-/.]\d{1,2}',
      ).hasMatch(source)) {
    return false;
  }
  // 询问具体单位时，其他数字不能作为答案。例如骑行花销不能证明里程。
  const number = r'(?:\d+(?:\.\d+)?|[零一二两三四五六七八九十百千万]+)\s*';
  if (RegExp(r'(?:几|多少)(?:公里|千米)').hasMatch(term) &&
      !RegExp('$number(?:公里|千米)').hasMatch(source)) {
    return false;
  }
  if (RegExp(r'(?:几|多少)分钟').hasMatch(term) &&
      !RegExp('$number分钟').hasMatch(source)) {
    return false;
  }
  if (RegExp(r'(?:几|多少)(?:元|块|钱)').hasMatch(term) &&
      !RegExp('$number(?:元|块)').hasMatch(source)) {
    return false;
  }
  if (RegExp(r'多少(?!次|回|趟|公里|千米|分钟|元|块|钱)').hasMatch(term) &&
      !RegExp(r'[\d零一二两三四五六七八九十百千万]+\s*(?:元|块|点|时|分|秒|次|公里|号|天|米|个)')
          .hasMatch(source)) {
    return false;
  }
  final target = RegExp(
    r'(?:哪[间家台款本辆]|什么牌子的?|哪种牌子的?)([\u4e00-\u9fff]{2,6})[呢吗呀？?。]*$',
  ).firstMatch(term);
  return target == null || source.contains(target[1]!);
}

/// 优先匹配原词，使用向量补充相关条目。
Future<List<MemoryHit>> findMemories(
  String query,
  List<PersonalMemory> items, {
  required bool Function() active,
  required int Function() now,
  Embed? embed,
  MemoryVectors? cache,
}) async {
  if (!active()) return [];
  cache?.retain(items, now());
  final generation = cache?._generation;
  bool current() => active() && generation == cache?._generation;
  final term = query.trim().toLowerCase();
  if (term.isEmpty || ExperienceFact.excluded.hasMatch(term) || !active()) {
    return [];
  }
  final eligible = items
      .where(
        (m) =>
            searchable(m, now()) && _supports(term, '${m.title}\n${m.content}'),
      )
      .toList();
  if (eligible.isEmpty) return [];
  final exactCount = eligible
      .where((m) => '${m.title}\n${m.content}'.toLowerCase().contains(term))
      .length;
  final q = exactCount < 3 && exactCount < eligible.length
      ? await embed?.call(term)
      : null;
  final ranked = <({MemoryHit hit, double score})>[];
  for (final m in eligible) {
    if (!current()) return [];
    if (!searchable(m, now())) continue;
    final text = '${m.title}\n${m.content}';
    final exact = text.toLowerCase().contains(term);
    double score = 0;
    if (exact) {
      score = m.title.toLowerCase().contains(term) ? 3 : 2;
    } else if (q != null && embed != null) {
      final key = _key(m);
      final v = cache?._vectors[key] ?? await embed(text);
      if (!current()) return [];
      if (!searchable(m, now())) continue;
      if (q.length != 512 || v.length != 512) throw const FormatException();
      for (var i = 0; i < v.length; i++) {
        score += v[i] * q[i];
      }
      if (!score.isFinite) continue;
      cache?._vectors[key] = v;
      if (score < 0.46) continue;
    } else {
      continue;
    }
    ranked.add((
      hit: (id: m.id, revision: m.revision, updated: m.updatedAt, exact: exact),
      score: score,
    ));
  }
  ranked.sort(
    (a, b) => b.score.compareTo(a.score) != 0
        ? b.score.compareTo(a.score)
        : b.hit.updated.compareTo(a.hit.updated),
  );
  if (!current()) return [];
  final top = ranked.where((r) => !r.hit.exact).firstOrNull?.score;
  return [
    for (final row in ranked)
      if (row.hit.exact || (top != null && row.score >= top - 0.08)) row.hit,
  ];
}

/// 展示时复核版本、授权及有效期，最多三条。
List<PersonalMemory> resolveHits(
  List<MemoryHit> hits,
  List<PersonalMemory> items,
  int now,
) {
  if (hits.isEmpty) return [];
  final byId = {for (final item in items) item.id: item};
  final results = <PersonalMemory>[];
  for (final hit in hits) {
    final item = byId[hit.id];
    if (item != null &&
        item.revision == hit.revision &&
        item.updatedAt == hit.updated &&
        searchable(item, now)) {
      results.add(item);
      if (results.length == 3) break;
    }
  }
  return results;
}
