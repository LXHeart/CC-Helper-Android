// ============================================================================
// lib/core_logic/rule/rule_todo.dart —— L1 `utils/todo-ai.js` 移植
// ----------------------------------------------------------------------------
// 【权威】原 JS 实现（`cc_helper_app/tool/l1_golden/source/utils/todo-ai.js`）是权威，本文件逐值对齐。
// 【职责】只做两件事：① 提供**发给模型的抽取提示词**；② 把模型返回的东西**归一化**。
//
// ⚠️ **本文件不做网络请求**（识别通道只在 `ai/` 层）→ 只提供提示词常量与纯函数。
//
// ⚠️ **三条硬要求**（缺一条就会出现一类静默错误）：
//   ① **相对日期只转述、不换算**（R-03）：基准是**设备本地日期**，模型算日期会错
//      且不易察觉 → **客户端换算**；
//   ② **抽不到就留空、不要猜**：错值比空值危险；
//   ③ **重复规则只能四档**：daily / weekly / monthly / yearly。
//
// ⚠️ **中文关键词**：JS 侧用十六进制码点写（第四闸的「整文件扫字面量」纪律）→
//   Dart 侧直接写字符串（**语言不同，纪律目的相同**：关键词集中一处、可审）。
// ============================================================================

import 'dart:convert';

import '../todo/todo.dart';

// ============================================================================
// 0. 中文关键词表（照搬 `utils/todo-ai.js` 的 `K`）
// ============================================================================

/// 今天。
const String kToday = '今天';

/// 今日。
const String kTodayAlt = '今日';

/// 明天。
const String kTomorrow = '明天';

/// 明日。
const String kTomorrowAlt = '明日';

/// 后天。
const String kDayAfter = '后天';

/// 大后天。
const String kBigDayAfter = '大后天';

/// 昨天。
const String kYesterday = '昨天';

/// 昨日。
const String kYesterdayAlt = '昨日';

/// 前天。
const String kDayBefore = '前天';

/// 周末。
const String kWeekend = '周末';

/// 下周。
const String kNextWeek = '下周';

/// 下个星期。
const String kNextWeekAlt = '下个星期';

/// 这周。
const String kThisWeek = '这周';

/// 本周。
const String kThisWeekAlt = '本周';

/// 周。
const String kZhou = '周';

/// 天。
const String kTian = '天';

/// 日。
const String kRi = '日';

/// 星期。
const String kXingqi = '星期';

/// 礼拜。
const String kLibai = '礼拜';

/// 每。
const String kMei = '每';

/// 每天。
const String kEveryDay = '每天';

/// 每日。
const String kEveryDayAlt = '每日';

/// 天天。
const String kEveryDayAlt2 = '天天';

/// 每周。
const String kEveryWeek = '每周';

/// 每星期。
const String kEveryWeekAlt = '每星期';

/// 每个星期。
const String kEveryWeekAlt2 = '每个星期';

/// 每月。
const String kEveryMonth = '每月';

/// 每个月。
const String kEveryMonthAlt = '每个月';

/// 每年。
const String kEveryYear = '每年';

/// 每年一次。
const String kEveryYearAlt = '每年一次';

/// 上午。
const String kAm = '上午';

/// 下午。
const String kPm = '下午';

/// 晚上。
const String kNight = '晚上';

/// 早上。
const String kMorning = '早上';

/// 中午。
const String kNoon = '中午';

/// 凌晨。
const String kDawn = '凌晨';

/// 点。
const String kDian = '点';

/// 半。
const String kBan = '半';

/// 分。
const String kFen = '分';

/// 秒。
const String kMiao = '秒';

/// 前。
const String kBefore = '前';

/// 之前。
const String kBeforeLong = '之前';

/// 以前。
const String kBeforeLong2 = '以前';

/// 以内。
const String kWithin = '以内';

/// 月。
const String kYue = '月';

/// 下。
const String kXia = '下';

/// 这。
const String kZhe = '这';

/// 本。
const String kBen = '本';

/// 个。
const String kGe = '个';

/// 中文逗号。
const String kComma1 = '，';

/// 句号。
const String kPeriod = '。';

/// 顿号。
const String kDun = '、';

/// 冒号（全角）。
const String kColon = '：';

/// 口播里的**填充词**（**只收多字的** —— 单字可能本来就是标题的一部分）。
const List<String> kFillers = <String>[
  '记得', // remember
  '帮我', // helpMe
  '提醒我', // remindMe
  '别忘了', // dontForget
  '麻烦', // trouble
];

/// 重复规则词表（**长的排前面** → 「每个星期」先于「每星期」）。
const List<Map<String, String>> kRepeatWords = <Map<String, String>>[
  <String, String>{'phrase': kEveryWeekAlt2, 'repeat': 'weekly'},
  <String, String>{'phrase': kEveryWeekAlt, 'repeat': 'weekly'},
  <String, String>{'phrase': kEveryWeek, 'repeat': 'weekly'},
  <String, String>{'phrase': kEveryDay, 'repeat': 'daily'},
  <String, String>{'phrase': kEveryDayAlt, 'repeat': 'daily'},
  <String, String>{'phrase': kEveryDayAlt2, 'repeat': 'daily'},
  <String, String>{'phrase': kEveryMonthAlt, 'repeat': 'monthly'},
  <String, String>{'phrase': kEveryMonth, 'repeat': 'monthly'},
  <String, String>{'phrase': kEveryYearAlt, 'repeat': 'yearly'},
  <String, String>{'phrase': kEveryYear, 'repeat': 'yearly'},
];

/// 星期几 → 中文数字（**一…日**）。
const List<String> kWdChars = <String>['一', '二', '三', '四', '五', '六', '日'];

/// 时间词（**剥掉时刻，标题里不留「下午三点」**）。
const List<String> kTimeWords = <String>[
  kAm,
  kPm,
  kNight,
  kMorning,
  kNoon,
  kDawn,
];

/// 中文数字（**只用于时刻**）：一…十。
const List<String> kCnNumChars = <String>[
  '一',
  '二',
  '三',
  '四',
  '五',
  '六',
  '七',
  '八',
  '九',
  '十',
];

/// 相对日期的固定偏移（**今天为基准**）。
const List<Map<String, Object>> kDayOffsets = <Map<String, Object>>[
  <String, Object>{'phrase': kBigDayAfter, 'days': 3},
  <String, Object>{'phrase': kToday, 'days': 0},
  <String, Object>{'phrase': kTodayAlt, 'days': 0},
  <String, Object>{'phrase': kTomorrow, 'days': 1},
  <String, Object>{'phrase': kTomorrowAlt, 'days': 1},
  <String, Object>{'phrase': kDayAfter, 'days': 2},
  <String, Object>{'phrase': kYesterday, 'days': -1},
  <String, Object>{'phrase': kYesterdayAlt, 'days': -1},
  <String, Object>{'phrase': kDayBefore, 'days': -2},
];

// ============================================================================
// 1. 抽取提示词（本文件里唯一允许出现中文的一段）
// ============================================================================

/// 两个换行。
const String kNl2 = '\n\n';

/// 提示词里的「当前日期」标签。
const String kCurrentDateLabel = '当前日期：';

/// 待办的抽取提示词（模块 PRD §5.3 / §6.2 / F-06）。
///
/// ⚠️ **只输出 JSON**；**相对日期原样返回**；**抽不到就留空**。
const String todoAiExtractPrompt =
    '你从一段中文口语里抽取待办信息。只输出一个 JSON 对象，'
    '不要解释、不要 Markdown 代码块。'
    '字段：title(要做的事，只保留事情本身，去掉日期、时刻和重复的说法)、'
    'dueDate(到期日：明确说出的日期写成 YYYY-MM-DD；相对日期原样写出听到的词，'
    '比如「明天」「周五」「下周一」；没有就留空字符串)、'
    'repeat(重复规则，只能是 daily / weekly / monthly / yearly 之一；没有就留空字符串)、'
    'note(备注字符串，没有就留空字符串)。'
    '规则：只输出听到的内容，抽不到的字段一律留空，绝对不要推测或补全；'
    '相对日期不要换算成具体日期，原样写进 dueDate；'
    '重复规则只能是 daily / weekly / monthly / yearly，不要换成别的说法；'
    '标题里不要保留日期、时刻和重复的说法。';

/// 抽取提示词（**可带今天的日期作为上下文**）。
///
/// ⚠️ **给了日期 ≠ 允许它换算相对日期**：提示词里明令相对日期只转述。
String todoAiBuildExtractPrompt([Object? todayIso]) {
  final ctx = todayIso == null ? '' : todayIso.toString();
  if (ctx.isEmpty) return todoAiExtractPrompt;
  return '$todoAiExtractPrompt$kNl2$kCurrentDateLabel$ctx';
}

// ============================================================================
// 2. 日期工具（**纯函数**；与 `utils/todo.js` 同一套算法）
// ============================================================================

/// 某日期是星期几（ISO：周一 = 1 … 周日 = 7）。
int todoAiIsoWeekday(Object? iso) {
  final p = todoParseIsoParts(iso);
  if (p == null) return 0;
  // ⚠️ Dart 的 `DateTime` 是 **1 基月**（JS 是 0 基）→ 原样传 `p['m']`。
  final dt = DateTime.utc(p['y']!, p['m']!, p['d']!);
  final dow = dt.weekday; // 周一 = 1 … 周日 = 7
  return dow;
}

/// 本周周一（ISO 周）。
String todoAiMondayOf(Object? iso) =>
    todoAddDaysIso(iso, -(todoAiIsoWeekday(iso) - 1));

// ============================================================================
// 3. 相对日期的**客户端**换算（**模型不算日期** · R-03）
// ============================================================================

/// 词 → 星期几（1 = 周一 … 7 = 周日）；认不出 → 0。
int todoAiWeekdayOf(Object? word) {
  if (word == null) return 0;
  var s = word.toString();
  if (s.contains(kXingqi)) s = s.replaceAll(kXingqi, kZhou);
  if (s.contains(kLibai)) s = s.replaceAll(kLibai, kZhou);
  s = s.replaceAll('$kZhou$kTian', '$kZhou$kRi');
  for (var i = 0; i < kWdChars.length; i++) {
    if (s.contains('$kZhou${kWdChars[i]}')) return i + 1;
  }
  return 0;
}

/// 相对日期词 → **设备本地日期**（**客户端换算**，模型只转述）。
///
/// - 「今天 / 明天 / 后天 / 大后天 / 昨天 / 前天」→ 固定偏移；
/// - 「周五」「星期五」→ **本周**的那个周五（已过 → 下周）；「今天算今天」；
/// - 「下周五」→ **下周**的那个周五；
/// - 「周末」→ 最近的周六（今天算今天）；
/// - 「下周」→ 下周一。
String todoAiResolveRelativeDate(Object? word, Object? todayIso) {
  final w = (word == null ? '' : word.toString()).trim();
  if (w.isEmpty || !todoIsRealDate(todayIso)) return '';
  for (final item in kDayOffsets) {
    if (w == item['phrase']) {
      return todoAddDaysIso(todayIso, (item['days']! as int));
    }
  }
  if (w == kWeekend) {
    final mon = todoAiMondayOf(todayIso);
    final sat = todoAddDaysIso(mon, 5);
    return sat.compareTo(todayIso.toString()) >= 0
        ? sat
        : todoAddDaysIso(sat, 7);
  }
  if (w == kNextWeek || w == kNextWeekAlt) {
    return todoAddDaysIso(todoAiMondayOf(todayIso), 7);
  }
  final wd = todoAiWeekdayOf(w);
  if (wd != 0) {
    final mon = todoAiMondayOf(todayIso);
    // ⚠️ 「下周五 / 下个星期五」= **下周的**那个周五；「这周五 / 本周五」= 本周。
    final isNext = w.startsWith(kXia);
    var target = todoAddDaysIso(mon, (isNext ? 7 : 0) + (wd - 1));
    if (!isNext && target.compareTo(todayIso.toString()) < 0) {
      target = todoAddDaysIso(target, 7);
    }
    return target;
  }
  return '';
}

/// 找出「星期几」类表达（**含前缀**：「下周五」「这周五」「每周一」…）。
Map<String, dynamic>? _todoAiMatchWeekday(String s) {
  Map<String, dynamic>? best;
  for (var i = 0; i < kWdChars.length; i++) {
    final spellings = <String>[
      '$kZhou${kWdChars[i]}',
      '$kXingqi${kWdChars[i]}',
      '$kLibai${kWdChars[i]}',
    ];
    if (i == 6) spellings.add('$kZhou$kTian'); // 周天
    for (final sp in spellings) {
      final idx = s.indexOf(sp);
      if (idx < 0) continue;
      final pre = s.substring(0, idx);
      var prefix = '';
      var every = false;
      if (pre.endsWith(kNextWeekAlt)) {
        prefix = kNextWeekAlt;
      } else if (pre.endsWith('$kXia$kXingqi')) {
        prefix = '$kXia$kXingqi';
      } else if (pre.endsWith('$kXia$kLibai')) {
        prefix = '$kXia$kLibai';
      } else if (pre.endsWith(kXia)) {
        prefix = kXia;
      } else if (pre.endsWith(kZhe)) {
        prefix = kZhe;
      } else if (pre.endsWith(kBen)) {
        prefix = kBen;
      } else if (pre.endsWith(kMei)) {
        prefix = kMei;
        every = true;
      }
      final start = idx - prefix.length;
      final cand = <String, dynamic>{
        'phrase': s.substring(start, idx + sp.length),
        'index': start,
        'kind': 'weekday',
        'every': every,
        'weekday': i + 1,
      };
      if (best == null ||
          (cand['index']! as int) < (best['index']! as int) ||
          ((cand['index']! as int) == (best['index']! as int) &&
              (cand['phrase']! as String).length >
                  (best['phrase']! as String).length)) {
        best = cand;
      }
    }
  }
  return best;
}

/// 找出相对日期表达（**最靠前的那个**）。
Map<String, dynamic>? _todoAiMatchRelative(Object? text) {
  final s = text == null ? '' : text.toString();
  if (s.isEmpty) return null;
  final cands = <Map<String, dynamic>>[];
  for (final item in kDayOffsets) {
    final i = s.indexOf(item['phrase']! as String);
    if (i >= 0) {
      cands.add(<String, dynamic>{
        'phrase': item['phrase'],
        'index': i,
        'kind': 'day',
        'every': false,
        'weekday': 0,
      });
    }
  }
  final wi = s.indexOf(kWeekend);
  if (wi >= 0) {
    cands.add(<String, dynamic>{
      'phrase': kWeekend,
      'index': wi,
      'kind': 'weekend',
      'every': false,
      'weekday': 0,
    });
  }
  final wd = _todoAiMatchWeekday(s);
  if (wd != null) cands.add(wd);
  for (final p in <String>[kNextWeekAlt, kNextWeek, kThisWeekAlt, kThisWeek]) {
    final i = s.indexOf(p);
    if (i >= 0) {
      cands.add(<String, dynamic>{
        'phrase': p,
        'index': i,
        'kind': 'week',
        'every': false,
        'weekday': 0,
      });
    }
  }
  if (cands.isEmpty) return null;
  // ⚠️ **稳定排序**（JS 的 `Array.prototype.sort` 自 2019 起稳定；Dart 的
  //   `List.sort` **不稳定** → 必须自带原序做兜底比较键）。
  final decorated = <Map<String, dynamic>>[
    for (var i = 0; i < cands.length; i++)
      <String, dynamic>{...cands[i], '_seq': i},
  ];
  decorated.sort((Map<String, dynamic> a, Map<String, dynamic> b) {
    final ai = a['index']! as int;
    final bi = b['index']! as int;
    if (ai != bi) return ai.compareTo(bi);
    // 同位置 → 取更长的（"下周五" 胜过 "下周"）。
    final al = (a['phrase']! as String).length;
    final bl = (b['phrase']! as String).length;
    if (al != bl) return bl.compareTo(al);
    return (a['_seq']! as int).compareTo(b['_seq']! as int);
  });
  final hit = decorated.first;
  // 「周五**前**」「明天之前」→ 尾巴上的时间修饰词**跟着日期一起走**（标题里不留）。
  final after = s.substring(
    (hit['index']! as int) + (hit['phrase']! as String).length,
  );
  if (after.startsWith(kBeforeLong)) {
    hit['trail'] = kBeforeLong;
  } else if (after.startsWith(kBeforeLong2)) {
    hit['trail'] = kBeforeLong2;
  } else if (after.startsWith(kWithin)) {
    hit['trail'] = kWithin;
  } else if (after.startsWith(kBefore)) {
    hit['trail'] = kBefore;
  } else {
    hit['trail'] = '';
  }
  return hit;
}

/// 在一段中文里找相对日期词（**客户端扫描**）。
///
/// ⚠️ **优先级高于模型给的 ISO 日期**（相对日期不许交给模型算）。
String todoAiScanRelativeDate(Object? text) {
  final m = _todoAiMatchRelative(text);
  return m == null ? '' : m['phrase']! as String;
}

/// 在一段中文里找重复规则词。
Map<String, dynamic> todoAiScanRepeat(Object? text) {
  final s = text == null ? '' : text.toString();
  for (final item in kRepeatWords) {
    final i = s.indexOf(item['phrase']!);
    if (i >= 0) {
      return <String, dynamic>{
        'repeat': item['repeat'],
        'phrase': item['phrase'],
      };
    }
  }
  return <String, dynamic>{'repeat': '', 'phrase': ''};
}

// ============================================================================
// 4. 归一化：模型返回 → 字段
// ============================================================================

/// 去掉首尾空白 + 折叠内部空白。
String _todoAiTidy(Object? s) {
  if (s == null) return '';
  return s.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// 裁剪到上限。
String _todoAiClip(Object? s, int max) {
  final v = s == null ? '' : s.toString();
  return v.length > max ? v.substring(0, max) : v;
}

/// 模型返回 → 对象（**对象 / JSON 串都收**；解析不了 → null）。
Map<String, dynamic>? _todoAiToObject(Object? raw) {
  if (raw is Map) return raw.cast<String, dynamic>();
  if (raw is String && raw.isNotEmpty) {
    var s = raw.trim();
    final i = s.indexOf('{');
    final j = s.lastIndexOf('}');
    if (i >= 0 && j > i) s = s.substring(i, j + 1);
    try {
      final o = jsonDecode(s);
      if (o is Map<String, dynamic>) return o;
      if (o is Map) return o.cast<String, dynamic>();
      return null;
    } catch (_) {
      return null;
    }
  }
  return null;
}

/// 模型给的到期日：可能相对、可能 ISO、可能「M月D日」。
String _todoAiReadDueField(Map<String, dynamic> obj) {
  final cand = <Object?>[
    obj['dueDate'],
    obj['due'],
    obj['dueISO'],
    obj['date'],
    obj['when'],
  ];
  for (final c in cand) {
    if (c is String && c.trim().isNotEmpty) return c.trim();
  }
  return '';
}

/// 归一化模型返回的抽取结果。
///
/// ⚠️ `reasons` 的 code 与 `utils/todo.js` 的 `TODO_REASON` **同一套取值**。
Map<String, dynamic> todoAiParseExtract(
  Object? raw,
  Object? todayIso, [
  Object? transcript,
]) {
  final reasons = <Map<String, String>>[];
  final obj = _todoAiToObject(raw);
  if (obj == null) {
    reasons.add(<String, String>{'field': 'raw', 'code': 'parse_failed'});
    return <String, dynamic>{
      'ok': false,
      'title': '',
      'dueISO': '',
      'relDate': '',
      'repeat': '',
      'note': '',
      'reasons': reasons,
    };
  }
  // —— 标题 ——
  var title = '';
  for (final c in <Object?>[obj['title'], obj['content'], obj['task']]) {
    if (c is String && c.trim().isNotEmpty) {
      title = _todoAiTidy(c);
      break;
    }
  }
  if (title.isEmpty) {
    reasons.add(<String, String>{'field': 'title', 'code': 'title_empty'});
  } else if (title.length > 50) {
    reasons.add(<String, String>{'field': 'title', 'code': 'title_too_long'});
    title = _todoAiClip(title, 50);
  }
  // —— 到期日（**相对日期原样返回，客户端换算**）——
  final rawDue = _todoAiReadDueField(obj);
  var dueISO = '';
  var relDate = '';
  // ⚠️ **客户端扫到的相对日期优先于模型给的日期**（模型可能自己换算错了）。
  final scanned = transcript == null ? '' : todoAiScanRelativeDate(transcript);
  if (scanned.isNotEmpty) {
    relDate = scanned;
    dueISO = todoAiResolveRelativeDate(scanned, todayIso);
    if (dueISO.isEmpty) {
      reasons.add(<String, String>{
        'field': 'dueISO',
        'code': 'date_unresolved',
      });
    }
  } else if (rawDue.isNotEmpty) {
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rawDue)) {
      if (todoIsRealDate(rawDue)) {
        dueISO = rawDue;
      } else {
        reasons.add(<String, String>{
          'field': 'dueISO',
          'code': 'date_invalid',
        });
      }
    } else if (todoAiResolveRelativeDate(rawDue, todayIso).isNotEmpty ||
        todoAiScanRelativeDate(rawDue).isNotEmpty) {
      relDate = rawDue;
      dueISO = todoAiResolveRelativeDate(rawDue, todayIso);
      if (dueISO.isEmpty) {
        reasons.add(<String, String>{
          'field': 'dueISO',
          'code': 'date_unresolved',
        });
      }
    } else {
      // 「10月26日」这种（**缺年份** → 用今天的年份补**，认不出就留空**）
      final md = RegExp('^([0-9]{1,2})$kYue([0-9]{1,2})$kRi\$')
          .firstMatch(rawDue);
      if (md != null && todoIsRealDate(todayIso)) {
        final y = todoParseIsoParts(todayIso)!['y']!;
        final cand = todoFmtIso(
          y,
          int.parse(md.group(1)!),
          int.parse(md.group(2)!),
        );
        if (todoIsRealDate(cand)) {
          dueISO = cand;
        } else {
          reasons.add(<String, String>{
            'field': 'dueISO',
            'code': 'date_invalid',
          });
        }
      } else {
        reasons.add(<String, String>{
          'field': 'dueISO',
          'code': 'date_invalid',
        });
      }
    }
  }
  // —— 重复（四档；集外 → 留空）——
  var repeat = '';
  final repeatRaw = obj['repeat'];
  final rawRepeat = repeatRaw == null ? '' : repeatRaw.toString().trim();
  if (rawRepeat.isNotEmpty) {
    final low = rawRepeat.toLowerCase();
    if (low.isEmpty || low == 'none') {
      repeat = ''; // 「none」= 不重复（**不是**非法值）
    } else if (low == 'daily' ||
        low == 'weekly' ||
        low == 'monthly' ||
        low == 'yearly') {
      repeat = low;
    } else {
      reasons.add(<String, String>{
        'field': 'repeat',
        'code': 'repeat_invalid',
      });
    }
  }
  // —— 备注 ——
  var note = '';
  final noteRaw = obj['note'];
  if (noteRaw is String && noteRaw.trim().isNotEmpty) {
    note = _todoAiTidy(noteRaw);
    if (note.length > 200) {
      reasons.add(<String, String>{'field': 'note', 'code': 'note_too_long'});
      note = _todoAiClip(note, 200);
    }
  }
  return <String, dynamic>{
    'ok': title.isNotEmpty,
    'title': title,
    'dueISO': dueISO,
    'relDate': relDate,
    'repeat': repeat,
    'note': note,
    'reasons': reasons,
  };
}

// ============================================================================
// 5. 规则兜底（**大模型不可用时** · F-06 §兜底）
// ============================================================================

/// 剥掉时刻短语（「下午三点」「八点」「3:30」「10点半」…）。
String _todoAiStripTime(Object? text) {
  var s = text == null ? '' : text.toString();
  for (final w in kTimeWords) {
    s = s.replaceAll(w, ' ');
  }
  // 阿拉伯数字 / 中文数字 + 点 (+ 半 / 分 / 秒)
  final numRe = '(?:[0-9]{1,2}|[${kCnNumChars.join()}]{1,3})';
  final tailRe = '(?:[ ]*(?:$numRe|$kBan)[ ]*(?:$kFen|$kMiao)?)?';
  final re = RegExp('$numRe[ ]*$kDian$tailRe');
  s = s.replaceAllMapped(re, (Match _) => ' ');
  // 「3:30」/「3：30」
  s = s.replaceAll(RegExp('[0-9]{1,2}[ ]*[:$kColon][ ]*[0-9]{2}'), ' ');
  return s;
}

/// 剥掉填充词（「记得」「帮我」「提醒我」…）。
String _todoAiStripFillers(Object? text) {
  var s = text == null ? '' : text.toString();
  for (final f in kFillers) {
    s = s.replaceAll(f, ' ');
  }
  return s;
}

/// 规则兜底：从中文口语文本里抽**标题 / 相对日期 / 重复规则**。
///
/// ⚠️ **抽不准就留空**（绝不填一个看起来合理的错值）。
Map<String, dynamic> todoAiRuleFallback(Object? text, Object? todayIso) {
  final reasons = <Map<String, String>>[];
  final raw = _todoAiTidy(text);
  if (raw.isEmpty) {
    reasons.add(<String, String>{'field': 'raw', 'code': 'parse_failed'});
    return <String, dynamic>{
      'ok': false,
      'title': '',
      'dueISO': '',
      'relDate': '',
      'repeat': '',
      'note': '',
      'reasons': reasons,
    };
  }
  final rel = _todoAiMatchRelative(raw);
  // 「每周一」= **重复每周 + 到期日周一** → 整段一起从标题里剥掉。
  final rep = (rel != null && rel['every'] == true)
      ? <String, dynamic>{'repeat': 'weekly', 'phrase': rel['phrase']}
      : todoAiScanRepeat(raw);
  // 标题候选：去掉重复词、相对日期词、时刻词
  var s = raw;
  final repPhrase = rep['phrase']! as String;
  if (repPhrase.isNotEmpty) s = s.replaceAll(repPhrase, ' ');
  if (rel != null) {
    final relPhrase = rel['phrase']! as String;
    final trail = (rel['trail'] ?? '') as String;
    s = s.replaceAll('$relPhrase$trail', ' ');
  }
  // 「周五前」里的「前」也去掉
  s = s
      .replaceAll(kBeforeLong, ' ')
      .replaceAll(kBeforeLong2, ' ')
      .replaceAll(kWithin, ' ');
  s = _todoAiStripTime(s);
  s = _todoAiStripFillers(s);
  // 截到第一个逗号 / 顿号（口播里后半句多半是补充说明）
  final cut = s.split(kDun).first;
  final title = _todoAiTidy(
    cut.split(kComma1).first.split(',').first.split(kPeriod).first,
  );
  var dueISO = '';
  if (rel != null) {
    dueISO = todoAiResolveRelativeDate(rel['phrase'], todayIso);
    if (dueISO.isEmpty) {
      reasons.add(<String, String>{
        'field': 'dueISO',
        'code': 'date_unresolved',
      });
    }
  }
  if (title.isEmpty) {
    reasons.add(<String, String>{'field': 'title', 'code': 'title_empty'});
  }
  return <String, dynamic>{
    'ok': title.isNotEmpty,
    'title': _todoAiClip(title, 50),
    'dueISO': dueISO,
    'relDate': rel == null ? '' : rel['phrase']! as String,
    'repeat': rep['repeat'],
    'note': '',
    'reasons': reasons,
  };
}
