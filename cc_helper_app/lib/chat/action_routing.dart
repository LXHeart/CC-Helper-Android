import '../agent/data_repositories.dart';
import '../settings/model_pool.dart';

final _scheduled = RegExp(
  '定时任务|定时提醒|(?:每周|每星期|每个星期|每月|每年).*(?:自动建|创建待办|创建日程)|(?:每天|每日).*自动(?:建|创建)',
);
final _recurringReminder = RegExp('(?:每周|每星期|每个星期|每月|每年).*提醒');
final _taskAnswer = RegExp(
  r'^(?:暂停|恢复|立即执行|执行一次|试运行|发提醒|建待办|建日程|每天|每日|每周[一二三四五六日天]?|每月[0-9]+号|只执行一次)(?:它|这条|这个)?[。！!]?$',
);
final _kit = RegExp(
  r'工具箱|换算|计算|算一下|算一算|帮我算|相隔几天|相差几天|多少公里|等于多少|房贷|定投|个税|农历|亲戚称呼|抛硬币|掷骰子|随机选|随机数|转大写|转中文数字|进制转换|时间戳|全角|半角|摩斯电码|文本差异|字符统计|文本去重|颜色转换|哈希|中英文空格|\b(?:bmi|uuid|cron|base64|json|url)\b|^[0-9 ().]+[+*/×÷-][0-9 ().+*/×÷-]+[=?？]?$',
  caseSensitive: false,
);
final _financeAnswer = RegExp(
  r'^(?:总额|总预算|[零一二两三四五六七八九十百千万0-9.点元块钱角毛分 ]+|本月|上个?月|下个?月|这个月|每月|每周|每季度|每年|暂停|恢复|[0-9]{4}-[0-9]{2}(?:-[0-9]{2})?|[零一二两三四五六七八九十0-9]+号)[。！!]?$',
);
final _otherTask = RegExp(
  '查询|查看|列出|有哪些|几条|完成了|清空|删除|删掉|早报|晚报|预算|订阅|统计|定时任务|打卡|笔记|多少|几笔|几场|查一下|转为待办',
);
final _habit = RegExp('习惯|打卡|饮水|喝了?水|喝了?.{0,8}(毫升|杯)水|运动');
final _weight = RegExp('体重|称重|称了');
final _sleep = RegExp('睡眠|入睡|睡着|睡了|睡觉|哪天睡|点睡|分睡|醒来');
final _healthAnswer = RegExp(
  r'^(?:每天|每日|昨天|前天|那天|那晚|第[一二三四五六七八九十0-9]+(?:条|个|晚)|[零一二两三四五六七八九十百千0-9.点半]+(?:杯|毫升|分钟|公斤|千克|斤|磅)|公斤|千克|斤|磅)[。！!]?$',
);
final _notes = RegExp('笔记|备忘录|^(?:帮我)?找(?:一下)?(?:充电器|钥匙|耳机|钱包|眼镜|证件)');
final _expiry = RegExp('临期|到期|过期|保质期|开封|生产日期');
final _recordExcluded = RegExp(
  '删除|清空|删掉|恢复|处理掉|已处理|暂停提醒|新增分类|删除分类|添加分类|转为?待办|重命名分类|统计|预算|订阅|定时任务|附件|摘要|总结|基于笔记|根据笔记',
);
final _recordEdit = RegExp('补一句|追加|补写|标签|正文|改名|关键词|分类|第[一二三四五六七八九十0-9]+[条盒件个]');
final _life = RegExp(
  r'^(?:[一二两三四五六七八九十百零0-9]*(?:个?月|天|年)|[0-9]{4}-[0-9]{2}-[0-9]{2})[。！!]?$',
);
final _schedule = RegExp('日程|行程|周会|例会|会议|开会|安排一场');
final _ledger = RegExp(
  '记账|记个账|记一下账|记一笔|支出|收入|花了|付了|消费了|到账|元钱|块钱|[0-9零一二两三四五六七八九十百千万]元|(?:午饭|午餐|早饭|早餐|晚饭|晚餐|外卖).{1,10}块.{0,5}(?:微信|支付宝|现金|银行卡)',
);
final _reminder = RegExp('待办|代办|闹钟|叫醒|叫我起床|提醒|喊我|响铃|叫我起来');
final _edit = RegExp('改成|改为|改到|推迟|延后|提前|往后|往前|换成|标题|到点|通知|挪到|地点|备注|时长|延长');
final _time = RegExp(
  r'^(?:今天|明天|后天|周[一二三四五六日天]|上午|下午|早上|晚上|中午|凌晨|全天|[零一二两三四五六七八九十0-9:：点分半钟时 ])+[。！!]?$',
);
final _bill = RegExp(
  r'^(?:昨天|前天|今天|微信|支付宝|现金|[零一二两三四五六七八九十百千万0-9.点元块钱角毛分 ]+)[。！!]?$',
);

// 只用于保护原话。混合话题、缺项和未授权用途也不能交给润色模型改写。
final List<RegExp> _voiceHints = [
  _scheduled,
  _kit,
  _habit,
  _weight,
  _sleep,
  _notes,
  _expiry,
  _schedule,
  _ledger,
  _reminder,
  _edit,
  _recordEdit,
  RegExp(r'预算|订阅|物品|第[一二三四五六七八九十0-9]+个|删除|取消|清空|撤销|别|不要|不用|不必|禁止|改用|记录|记下'),
];

/// 仅决定是否保留转写，不授予模型使用权，也不决定执行哪个动作。
bool preserveVoiceWords(String words) =>
    _voiceHints.any((hint) => hint.hasMatch(words));

/// 只确定授权用途，不从原话提取参数。新话题不能借上一个用途外发。
ActionScope? actionTopic(
  ModelPoolConfig? pool,
  String words, {
  ActionScope? prior,
  bool missingTitle = false,
}) {
  if (pool == null || !pool.hasAiActions) return null;
  final notes = _notes.hasMatch(words);
  final expiry =
      _expiry.hasMatch(words) ||
      words.contains('物品') && !_reminder.hasMatch(words);
  final health = [
    if (_habit.hasMatch(words)) ActionScope.habit,
    if (_weight.hasMatch(words) ||
        (prior == null || prior == ActionScope.weight) &&
            RegExp(r'^删掉?上个?月最高的?那条[。！!]?$').hasMatch(words))
      ActionScope.weight,
    if (_sleep.hasMatch(words)) ActionScope.sleep,
  ];
  final budget = words.contains('预算');
  final subscription = words.contains('订阅');
  // 已经在描述一场会议或日程时，周期和提醒属于该日程。
  final task =
      _scheduled.hasMatch(words) ||
      _recurringReminder.hasMatch(words) &&
          !_schedule.hasMatch(words.substring(0, words.indexOf('提醒')));
  final kit =
      _kit.hasMatch(words) &&
      !RegExp(
        r'^(?:\d{4}[-/]\d{1,2}(?:[-/]\d{1,2})?|\d{3,4}[- ]\d{3,4}[- ]?\d{4})[。！!？?]?$',
      ).hasMatch(words);
  if (task || kit) {
    if (task && kit ||
        budget ||
        subscription ||
        notes ||
        expiry ||
        health.isNotEmpty &&
            !(task &&
                _reminder.hasMatch(words) &&
                !RegExp('记录|打卡|体重|睡眠').hasMatch(words)) ||
        RegExp('附件|清空|删除|删掉|记账|记一笔|支出|收入|花了|付了|到账|消费了').hasMatch(words) ||
        kit && (_schedule.hasMatch(words) || _reminder.hasMatch(words)) ||
        task && _ledger.hasMatch(words)) {
      return null;
    }
    final scope = task ? ActionScope.task : ActionScope.kit;
    return pool.allowsAction(scope) ? scope : null;
  }
  if (prior == ActionScope.task && _taskAnswer.hasMatch(words) ||
      prior == ActionScope.kit &&
          RegExp(r'^(?:改成|改为|换成)?[0-9.]+(?:元|年|%|分钟|米|公里|千米|厘米|公斤)?[。！!]?$')
              .hasMatch(words)) {
    return pool.allowsAction(prior!) ? prior : null;
  }
  final moneyDraft =
      prior == ActionScope.budget || prior == ActionScope.subscription;
  if (budget ||
      subscription ||
      moneyDraft &&
          (_financeAnswer.hasMatch(words) ||
              _edit.hasMatch(words) ||
              kLedgerCategories.any((c) => c.name == words))) {
    if (budget && subscription ||
        notes ||
        health.isNotEmpty ||
        _schedule.hasMatch(words) ||
        _reminder.hasMatch(words) ||
        expiry && !subscription ||
        RegExp(
          '定时任务|附件|清空|删除|删掉|忽略|入账|记账|记一笔|记个账|记一下账|花了|付了|消费了|收入|到账|物品|保质期|开封|生产日期',
        ).hasMatch(words)) {
      return null;
    }
    final scope = budget
        ? ActionScope.budget
        : subscription
        ? ActionScope.subscription
        : prior!;
    return pool.allowsAction(scope) ? scope : null;
  }
  if (health.isNotEmpty && (notes || expiry)) return null;
  if (health.isNotEmpty && !_reminder.hasMatch(words)) {
    if (health.length != 1 ||
        _ledger.hasMatch(words) ||
        _schedule.hasMatch(words) ||
        RegExp('预算|订阅|清空|定时任务|附件|撤销打卡|取消打卡|撤回打卡').hasMatch(words) ||
        health.single != ActionScope.weight &&
            RegExp('删掉|删除').hasMatch(words)) {
      return null;
    }
    final scope = health.single;
    return pool.allowsAction(scope) ? scope : null;
  }
  if (notes || expiry) {
    if (notes && expiry ||
        _recordExcluded.hasMatch(words) ||
        _reminder.hasMatch(words) ||
        _ledger.hasMatch(words) ||
        _schedule.hasMatch(words)) {
      return null;
    }
    final scope = notes ? ActionScope.notes : ActionScope.expiry;
    return pool.allowsAction(scope) ? scope : null;
  }
  if (_otherTask.hasMatch(words)) return null;
  final schedule = _schedule.hasMatch(words);
  final ledger = _ledger.hasMatch(words);
  final reminder = _reminder.hasMatch(words);
  if (ledger && (schedule || reminder)) return null;
  final todo = RegExp('待办|代办').hasMatch(words);
  ActionScope? scope;
  if (ledger) {
    scope = ActionScope.ledger;
  } else if (!todo &&
      (schedule ||
          prior == ActionScope.schedule && reminder && !words.contains('叫醒'))) {
    scope = ActionScope.schedule;
  } else if (reminder) {
    scope = ActionScope.reminder;
  } else if (prior != null) {
    if ((prior == ActionScope.notes || prior == ActionScope.expiry) &&
        _recordExcluded.hasMatch(words)) {
      return null;
    }
    final answer = prior == ActionScope.ledger
        ? _bill.hasMatch(words) || kLedgerCategories.any((c) => words == c.name)
        : _time.hasMatch(words);
    if (const {
              ActionScope.habit,
              ActionScope.weight,
              ActionScope.sleep,
            }.contains(prior) &&
            _healthAnswer.hasMatch(words) ||
        (prior == ActionScope.notes || prior == ActionScope.expiry) &&
            _recordEdit.hasMatch(words) ||
        prior == ActionScope.expiry && _life.hasMatch(words) ||
        answer ||
        _edit.hasMatch(words) ||
        missingTitle && pool.localFor(pool.actionCapability) != null) {
      scope = prior;
    }
  }
  return scope != null && pool.allowsAction(scope) ? scope : null;
}
