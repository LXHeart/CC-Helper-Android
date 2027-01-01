import '../agent/tools/date_arg.dart';
import 'reminder_request.dart' show ReminderRequest;

/// 小模型只提取字段，时刻与时长保留中文，不让它心算日期和分钟。
const localReminderInstruction = '''
从原话摘抄一件待办或独立闹钟，输出一行JSON。没提到的字段省略，不换算数字。把分散的时段和钟点合在一起，提醒时间也要带时段。例子：
加待办，上午十一点交表，提前一小时用闹钟提醒→{"待办":"交表","时间":"上午十一点","提前":"一小时","方式":"闹钟"}
四点开会记到待办，下午，提前五分钟响铃→{"待办":"开会","时间":"下午四点","提前":"五分钟","方式":"闹钟"}
提醒我半个小时后喝水→{"待办":"喝水","倒计时":"半个小时","提醒设置":"到点"}
九点买菜记到待办→{"待办":"买菜","时间":"九点"}
明晚八点跑步，七点半通知→{"待办":"跑步","日期":"明天","时间":"晚上八点","提醒时间":"晚上七点半","方式":"通知"}
后天早上六点设个闹钟→{"独立闹钟":"早上六点","日期":"后天"}
可选字段还有重复（每天）、倒计时、提醒日期、提醒设置（到点或关闭）。否定、转述和咨询用{"kind":"none"}，多项或不支持用{"kind":"unsupported"}。''';

/// 改口只返回变化，模型不读取上一轮内容。
const localReminderEditInstruction = '''
用户正在补充一条待办，请从本轮原话摘抄改动。只输出一行JSON。照旧的字段不要填，禁止补全信息。例子：
往后挪二十分钟→{"推迟":"二十分钟"}
换成闹钟→{"方式":"闹钟"}
下午，提前五分钟通知→{"时段":"下午","提前":"五分钟","方式":"通知"}
改成明天晚上八点→{"日期":"明天","时间":"晚上八点"}
从现在重新计时用倒计时。字段还支持待办、提醒时间、提醒日期、重复、提早、提醒设置（到点或关闭）。否定、咨询用{"kind":"none"}，多项或不支持用{"kind":"unsupported"}。''';

/// 只接收模型返回的对象。未识别字段、冲突值和时段不明的提醒均不能执行。
Map<String, dynamic> localReminderResult(
  Map<String, dynamic> result, {
  required bool editing,
}) {
  // 标准协议仍交由同一草稿校验器处理。
  if (result.containsKey('kind')) return result;
  const invalid = FormatException();
  const names = {'待办': 'title', '日期': 'dueDate', '提醒日期': 'reminderDate'};
  final fields = <String, Object>{};
  void put(String key, Object value) {
    if (fields.containsKey(key)) throw invalid;
    fields[key] = value;
  }

  final alarm = result.containsKey('独立闹钟');
  if (result.isEmpty || alarm && (editing || result.containsKey('待办'))) {
    throw invalid;
  }
  String? missing;
  for (final MapEntry(:key, :value) in result.entries) {
    if (value is! String ||
        value.trim().isEmpty ||
        value.length > 100 ||
        value.contains(RegExp(r'[\x00-\x1f]'))) {
      throw invalid;
    }
    if (names[key] case final name?) {
      put(name, value);
      continue;
    }
    switch (key) {
      case '独立闹钟' || '时间' || '提醒时间':
        final fixed = key == '提醒时间';
        final chinese = normalizeChineseTimeArg(value);
        if (chinese != null && chinese.dayOffset != 0) throw invalid;
        var clock = chinese?.hhmm ?? normalizeTimeArg(value);
        if (clock != null && !fixed && result.containsKey('时段')) throw invalid;
        if (clock == null) {
          clock = normalizeUnqualifiedClock(value);
          if (fixed || !result.containsKey('时段')) {
            if (editing || missing != null) throw invalid;
            missing = fixed ? 'reminderPeriod' : 'period';
          }
        }
        if (clock == null) throw invalid;
        put(fixed ? 'reminderTime' : 'dueTime', clock);
        if (fixed) put('reminderMode', 'custom');
      case '时段':
        put('period', switch (value) {
          '早上' || '上午' => 'am',
          '下午' || '晚上' => 'pm',
          _ => throw invalid,
        });
      case '倒计时' || '提前' || '推迟' || '提早':
        final minutes = ReminderRequest.durationMinutes(value);
        if (minutes == null) throw invalid;
        if (key == '提前') {
          put('reminderMode', 'offset');
          put('reminderOffset', '${minutes}m');
        } else if (key == '倒计时') {
          put('delayMinutes', minutes);
        } else {
          put('shiftDueMinutes', key == '推迟' ? minutes : -minutes);
        }
      case '方式':
        put('reminderChannel', switch (value) {
          '闹钟' || '响铃' => 'alarm',
          '通知' => 'notification',
          _ => throw invalid,
        });
      case '重复' when value == '每天':
        put('repeat', 'daily');
      case '提醒设置':
        put('reminderMode', switch (value) {
          '到点' => 'atDeadline',
          '关闭' => 'off',
          _ => throw invalid,
        });
      default:
        throw invalid;
    }
  }
  if (editing) return {'kind': 'patch', 'changes': fields};
  return {
    'kind': missing != null ? 'clarify' : 'propose',
    'action': alarm ? 'alarm.set' : 'todo.add',
    'fields': fields,
    'missing': ?missing,
  };
}
