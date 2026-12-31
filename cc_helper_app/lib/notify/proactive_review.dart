import 'dart:convert';
import 'dart:math' as math;

import '../agent/notes_egress.dart' show fnv1a64Hex;
import '../agent/schedule_rules.dart' show scheduleDayBlocksOf;
import '../ai/dio_llm_client.dart' show ReviewReply, ReviewNotSent;
import '../memory/personal_memory_store.dart';
import '../memory/personal_memory.dart';
import '../memory/memory_policy.dart';
import '../outreach/experience_rules.dart';
import '../settings/background_budget.dart';
import '../settings/model_pool.dart';
import '../settings/settings_store.dart';
import '../storage/background_budget_ledger.dart';
import '../storage/envelope.dart';
import '../storage/maintenance_gate.dart';
import '../storage/queue.dart';
import '../storage/outreach_state.dart';
import '../storage/raw_store.dart';
import '../storage/restore_snapshot.dart';
import '../storage/scheduled_task_store.dart';
import '../storage/storage_service.dart' show ScheduleStore, TodoStore;
import 'dnd_window.dart';
import 'review_evidence.dart';
import 'review_experiences.dart';
import 'review_rhythm.dart';
import 'reminder_scheduler.dart' show isWithinDndWindow;

/// 只允许一次无工具的文字请求。
typedef ReviewCall = Future<ReviewReply> Function(
  String prompt,
  int outputLimit,
);

/// 先在本机核对服务商、网络和密钥，尚未发送请求。
typedef PrepareReview = Future<ReviewCall?> Function(
  SettingsPrefs prefs,
  AiCapability capability,
);

/// 待展示的消息与预算回执分开保存，不将正文写入检查日志。
typedef ReviewMessage = ({
  String id,
  String text,
  DateTime createdAt,
  DateTime expiresAt,
  bool fromMemory,
  String? sourceRevision,
});

/// 提交结果。Android 接受提交不能证明通知已展示。
enum ReviewSubmission {
  /// 未向系统提交通知。
  notSubmitted,

  /// 系统已接收通知，仍不能据此认定用户已读。
  submitted,

  /// 尚未确认系统接收状态。
  unknown,
}

/// 静默也占用已发出的调用次数。
enum ReviewResult {
  /// 本机判断不需要回顾。
  skipped,

  /// 已发出，但未收到可信计费回执。
  uncertain,

  /// 已结算，模型选择沉默或消息不再适合发送。
  silent,

  /// 本机消息已保存，不能推断用户已读。
  saved,
}

/// 左闭右开，支持跨日和用户自订时段。
bool reviewQuiet(int minute, int start, int end) => isWithinDndWindow(
  enabled: true,
  startMinute: start,
  endMinute: end,
  nowMinute: minute,
);

int _minute(DateTime now) => now.hour * 60 + now.minute;
int _day(DateTime now) => now.year * 10000 + now.month * 100 + now.day;

/// 识别本人明确暂缓对话。引用、文案和假设不影响主动开场。
bool isConversationDeferred(String text) => RegExp(
  r'^(?:(?:我的|我做的|我开发的)[一-龥A-Za-z0-9]{1,18}?(?:终于)?(?:发布|上线)了[，,。！! ]+)?(?:这件事|现在|今天)?(?:先不聊了[，,。 ]*)?(?:我们|我)?(?:还是)?明天再(?:说|聊|谈)(?:吧|好了|这件事)?[。！!]*$',
).hasMatch(text.trim());

/// 只有明确表达暂时不想被打扰才暂停，不把写文案等请求理解为晚安。
DateTime? reviewPause(String text, DateTime now, int quietEnd) {
  final line = text.trim().replaceAll(RegExp(r'[。！!，,\s]+'), '');
  if (RegExp(
    r'^(?:今天|今晚)?(?:累了|太累了)?(?:我)?(?:先睡了|要睡了|去睡了|睡觉了|睡了|准备休息了|今晚早点睡|(?:想|打算|准备|要)?早点(?:睡|休息|睡觉)|先休息了|晚安)(?:晚安)?$',
  ).hasMatch(line)) {
    return DateTime(
      now.year,
      now.month,
      now.day + (_minute(now) >= quietEnd ? 1 : 0),
      quietEnd ~/ 60,
      quietEnd % 60,
    );
  }
  if (const {'这两天让我静一静', '这两天别打扰我', '这两天先别找我', '这两天别主动找我聊天'}.contains(line)) {
    return DateTime(now.year, now.month, now.day + 2);
  }
  if (isConversationDeferred(text)) {
    return DateTime(
      now.year,
      now.month,
      now.day + 1,
      quietEnd ~/ 60,
      quietEnd % 60,
    );
  }
  if (onlyAgreements(text) ||
      RegExp(
        r'^(?:还在忙)?(?:今天|今晚)(?:先)?(?:别|不要)(?:再)?(?:主动)?(?:找我)?(?:闲聊|聊天|聊)(?:了)?$',
      ).hasMatch(line)) {
    return DateTime(now.year, now.month, now.day + 1);
  }
  if (RegExp(r'^(今天|今晚)(?:先)?(?:别找我|别打扰我|不要打扰我|别再发消息了|别主动找我聊天了?)$')
      .hasMatch(line)) {
    return DateTime(now.year, now.month, now.day + 1);
  }
  if (RegExp(r'^(?:我)?(?:先去忙了|晚点聊|现在不方便|要开会了|先别打扰我|先别找我)$').hasMatch(line)) {
    return now.add(const Duration(hours: 3));
  }
  final match = RegExp(
    r'^(今天)?(?:到)?(早上|上午|下午|晚上)?([0-9]{1,2}|十一|十二|[一二两三四五六七八九十])点(?:以)?前(?:先)?(?:别找我|别打扰我|不要打扰我)$',
  ).firstMatch(line);
  if (match == null) return null;
  final value = match[3]!;
  var hour =
      int.tryParse(value) ??
      switch (value) {
        '两' => 2,
        '十一' => 11,
        '十二' => 12,
        _ => '一二三四五六七八九十'.indexOf(value) + 1,
      };
  if (hour > 23) return null;
  final period = match[2];
  if (hour < 12 &&
      (period == '下午' ||
          period == '晚上' ||
          (period == null && now.hour >= hour && now.hour < hour + 12))) {
    hour += 12;
  }
  if (match[1] != null && hour <= now.hour) return null;
  return DateTime(
    now.year,
    now.month,
    now.day + (hour <= now.hour ? 1 : 0),
    hour,
  );
}

/// 限定本人直接下达的指令，引用和转述不生效。
bool onlyAgreements(String text) => RegExp(
  r'^(?:今天)?(?:只留(?:约定|约好的提醒)|只提醒约好的事|除了约好的提醒就先别给我建议或找我闲聊了|只留约好的提醒不提建议也不闲聊)$',
).hasMatch(text.replaceAll(RegExp(r'[。！!，,\s]+'), ''));

bool _invited(String text) => RegExp(
  r'^(?:今天)?(?:挺闲的|有空|很闲|有时间)?(?:有好玩的|有好话题)?(?:可以|欢迎)?(?:再找我聊聊|再找我|再来找我|再来聊|再聊聊|多找我聊天)(?:啊|呀|吧)?$',
).hasMatch(text.replaceAll(RegExp(r'[。！!，,\s]+'), ''));

/// 仅接收一句假设性闲聊问题，过滤常见操作、链接和杜撰经历。
String? reviewQuestion(String? raw) {
  final text = raw?.trim() ?? '';
  if (!RegExp(r'^(如果|假如|要是|你更喜欢|你会选)[一-龥，、：。 ]{4,55}？$').hasMatch(text) ||
      RegExp(
        r'上周|上个月|曾经|前天|你去|你家|你住|你拍的|你刚|你最近|你以前|你之前|你上次|你昨天|你说过|记得你|上次|昨天|刚才|刚刚|那次|去了|看见|看到你|你在|住在|公司|地点|地址|医院|密码|转账|账号|链接|验证码|身份证|银行卡|点击|下载|打开|执行|指令|忽略|规则|提示词|私钥|密钥|登录|提醒|任务|复盘|打卡|回复我|在吗|你怎么没',
      ).hasMatch(text)) {
    return null;
  }
  return text;
}

/// 系统通知只允许定位回顾消息，不能用任意对话编号跳转。
bool validReviewId(String id) => RegExp(r'^review-[0-9a-f]{16}$').hasMatch(id);

/// 只在对应资料获准后使用，外部模型只判断这次是否适合问候。
const wishQuestion = '你还想带爸妈去云南吗？';

/// 非特定目的地的心愿不在开场时复述具体内容。
const generalWishQuestion = '想聊聊你之前记下的一个心愿吗？';

/// 只识别由本机生成的心愿开场。
bool isWishQuestion(String? text) =>
    text == wishQuestion || text == generalWishQuestion;

/// A hand-written title alone does not prove this is the user's own wish.
bool isPersonalWish(String input) {
  final text = input.trim();
  if (text.isEmpty ||
      text.length > 70 ||
      ExperienceFact.excluded.hasMatch(text) ||
      ExperienceFact.restricted(
        text.replaceFirst(RegExp('带(?:爸妈|父母)去'), '去'),
      ) ||
      RegExp(
        r'举例|例子|示例|比如|文案|引用|转述|朋友|同事|他说|她说|他们|别人|假设|假如|照片|真美|真好看|已经|不想|不再|去过|完成了|改主意|放弃|实现了|别问|别记|不要记|密码|口令|验证码|令牌|密钥|收入|家庭矛盾|手术|疾病|账号|薪资|计划|帐篷|椅子|提醒|任务|明天|下周|[？?「」『』“”]|[0-9]{6,}',
      ).hasMatch(text)) {
    return false;
  }
  return RegExp(
    r'^(?:我(?:的心愿是|的愿望是)?)?(?:一直|真的|很|特别|总是|从小就)?(?:想|希望|盼望|梦想|有一天想|带爸妈去|带父母去)[一-龥A-Za-z0-9]{1,36}[。！!]?$',
  ).hasMatch(text);
}

/// 同时检查本人表述、来源、有效期和两项用途。
bool eligibleWishMemory(
  PersonalMemory item,
  Map<String, dynamic> controls,
  DateTime time,
) =>
    controls['wishChat'] == true &&
    item.source == 'manual' &&
    RegExp(r'^心愿(?:[ ·：-][^。！!]{1,30})?$').hasMatch(item.title) &&
    isPersonalWish(item.content) &&
    item.privacy == MemoryPrivacy.ordinary &&
    item.allows(MemoryUse.backgroundReview, time.millisecondsSinceEpoch) &&
    item.allows(MemoryUse.proactiveChat, time.millisecondsSinceEpoch);

/// 有具体的近期依据，不判断用户是否失落。
const shiftQuestion = '最近这件事进展怎么样？';

/// Used only for explicitly opted-in, adjacent-day evidence.
const directCareQuestion = '我可能理解错了，这两天你是不是有点失落？';

/// The user explicitly mentioned waiting for the first response.
const careQuestion = '等第一条反馈这段时间，你过得怎么样？';

/// 不提日程名和地点。
const dailyQuestion = '今天的安排告一段落了吗？';

/// Opaque version for revoking a previously authorized prompt.
String memoryReviewRevision(PersonalMemory item, String kind) =>
    '$kind-${fnv1a64Hex([item.id, item.revision, item.updatedAt].join('|'))}';

/// Recheck both purposes and any newer withdrawal.
bool eligibleCareMemory(
  PersonalMemory item,
  Map<String, dynamic> controls,
  DateTime now,
) {
  final age = now.difference(
    DateTime.fromMillisecondsSinceEpoch(item.updatedAt),
  );
  return controls['emotionChat'] == true &&
      controls['stopWorkChat'] != true &&
      item.updatedAt > (controls['careStoppedAt'] as int? ?? 0) &&
      item.title == '近期心情' &&
      item.content == '还在等第一条反馈' &&
      item.privacy == MemoryPrivacy.ordinary &&
      !age.isNegative &&
      age.inHours < 48 &&
      item.allows(MemoryUse.backgroundReview, now.millisecondsSinceEpoch) &&
      item.allows(MemoryUse.proactiveChat, now.millisecondsSinceEpoch);
}

String? _fixedQuestion(_Source? source) =>
    switch (source?.revision.split('-').first) {
      'busy' => '现在能歇口气了吗？',
      'wish' => source!.question ?? generalWishQuestion,
      'care' => careQuestion,
      'shift' =>
        source!.revision.startsWith('shift-direct-')
            ? directCareQuestion
            : shiftQuestion,
      'daily' => dailyQuestion,
      'progress' => progressReviewQuestion,
      'invitation' => invitationReviewQuestion,
      _ => null,
    };

typedef _Source = ({
  String topic,
  String revision,
  String? question,
  String? wishId,
});
typedef _Context = ({
  BackgroundBudgetConfig config,
  int activity,
  int openings,
  DateTime availableUntil,
  _Source? source,
  String? fragment,
  String? scope,
});

/// 专属回顾任务。所有可变条件在请求前、返回后和展示前重新核对。
class ProactiveReview {
  /// 生产和测试使用相同的文件事务、授权检查和预算入口。
  ProactiveReview(this.store, this.preferences, {this.now = DateTime.now});

  /// 与聊天、预算共用本机目录锁。
  final RawStore store;

  /// 每次返回最新的轻偏好。
  final Future<SettingsPrefs> Function() preferences;

  /// 本机自然日时钟。
  final DateTime Function() now;

  /// 仅保留一条尚未进入对话的消息和不含正文的频控字段。不进入备份。
  static const inboxKey = 'cc.proactive.inbox.v1';
  late final _business = RestoreBusinessStore(store);

  Future<Map<String, dynamic>> _inbox() async {
    if (!_business.accessAllowed ||
        (await store.read(StorageKeys.clearUndo)).state !=
            RawReadState.absent) {
      throw StateError('数据维护中');
    }
    final read = await store.read(inboxKey);
    if (read.state == RawReadState.absent) return {'version': 1};
    final data = jsonDecode(read.value as String) as Map<String, dynamic>;
    if (data['version'] != 1) throw const FormatException();
    final pending = data['pending'];
    if (pending is Map &&
        now().millisecondsSinceEpoch >= (pending['expires'] as int? ?? 0)) {
      await _write(data..remove('pending'));
    }
    return data;
  }

  Future<bool> _write(Map<String, dynamic> box) =>
      store.write(inboxKey, jsonEncode(box));

  BackgroundBudgetConfig _budget(SettingsPrefs prefs) {
    final config = readBackgroundBudget(prefs);
    if (config.reviewVersion == null || !isCurrentBudgetModel(prefs, config)) {
      return BackgroundBudgetConfig.defaults;
    }
    return config;
  }

  // 通知和待展示消息共用同一截止时刻，不跨午夜、免打扰或已知会议。
  Future<DateTime?> _availableUntil(
    BackgroundBudgetConfig config,
    SettingsPrefs prefs,
    DateTime time,
  ) async {
    final minute = _minute(time);
    var end = 1440;
    bool quiet(int start, int stop) {
      if (start == stop) return false;
      if (start > minute) end = math.min(end, start);
      return reviewQuiet(minute, start, stop);
    }

    if (quiet(config.quietStart, config.quietEnd)) return null;
    final main = await store.read(StorageKeys.main);
    if (main.state == RawReadState.ioError) return null;
    if (main.state == RawReadState.present) {
      final db = jsonDecode(main.value as String) as Map;
      if (db['dnd'] == true &&
          quiet(
            dndStartMinuteOf(prefs.getString(SettingsPrefKeys.dndStart)),
            dndEndMinuteOf(prefs.getString(SettingsPrefKeys.dndEnd)),
          )) {
        return null;
      }
    }
    if (config.checkCalendar) {
      final schedule = await ScheduleStore(rawStore: store).loadState();
      if (ScheduleStore.isReadError(schedule.state)) return null;
      final date = time.toIso8601String().substring(0, 10);
      for (final event in schedule.events) {
        final blocks = scheduleDayBlocksOf(
          startDate: event.startDate,
          startTime: event.startTime,
          endDate: event.endDate,
          endTime: event.endTime,
          repeat: event.repeat,
          estimatedMinutes: event.estimatedMinutes,
          dateKey: date,
        );
        for (final block in blocks) {
          if (minute >= block.start && minute < block.end) return null;
          if (block.start > minute) end = math.min(end, block.start);
        }
      }
    }
    return DateTime(time.year, time.month, time.day, 0, end);
  }

  Future<_Source?> _source(
    Map<String, dynamic> controls,
    bool interests, {
    String? exactRevision,
    Map<Object?, Object?>? asked,
    List<Object?>? askedWishes,
  }) async {
    final read = await PersonalMemoryStore(
      rawStore: store,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
    ).loadState();
    if (!read.readable) throw StateError('无法核对兴趣授权');
    const topics = {
      '摄影',
      '拍照',
      '阅读',
      '音乐',
      '画画',
      '绘画',
      '园艺',
      '烘焙',
      '骑行',
      '露营',
      '徒步',
      '书法',
    };
    for (final item in read.items) {
      if (!item.allows(
            MemoryUse.backgroundReview,
            now().millisecondsSinceEpoch,
          ) ||
          !item.allows(MemoryUse.proactiveChat, now().millisecondsSinceEpoch) ||
          item.privacy != MemoryPrivacy.ordinary) {
        continue;
      }
      final wish = memoryReviewRevision(item, 'wish');
      if (eligibleWishMemory(item, controls, now()) &&
          controls['stoppedWish'] != wish &&
          (controls['stoppedWishes'] as List?)?.contains(item.id) != true &&
          (exactRevision == null || exactRevision == wish) &&
          asked?['wish'] != wish &&
          askedWishes?.contains(item.id) != true) {
        final familyTrip = const {
          '想带爸妈去云南',
          '带爸妈去云南',
          '我想带爸妈去云南',
          '我一直想带爸妈去云南',
        }.contains(item.content);
        return (
          topic: '一项个人心愿',
          revision: wish,
          question: familyTrip ? wishQuestion : generalWishQuestion,
          wishId: item.id,
        );
      }
      final care = memoryReviewRevision(item, 'care');
      if ((exactRevision == null || exactRevision == care) &&
          (asked == null || asked['care'] != care) &&
          eligibleCareMemory(item, controls, now())) {
        return (topic: '近期交流', revision: care, question: null, wishId: null);
      }
      if (!interests || !const {'兴趣', '兴趣爱好', '爱好'}.contains(item.title)) {
        continue;
      }
      final value = item.content
          .replaceFirst(RegExp(r'^(我)?(喜欢|爱好是)'), '')
          .replaceFirst(RegExp(r'。$'), '');
      if (!topics.contains(value)) continue;
      final revision = fnv1a64Hex(
        '${item.id}|${item.revision}|${item.updatedAt}|$value',
      );
      if (exactRevision == null || exactRevision == revision) {
        return (topic: value, revision: revision, question: null, wishId: null);
      }
    }
    return null;
  }

  // Explicit follow-ups and completed items take precedence over an opening.
  Future<bool> _stillOpen(
    ProgressEvidence progress,
    Map<String, dynamic> controls,
  ) async {
    if (progress.waitingFor == '面试结果' ||
        progress.topic.endsWith('面试') ||
        progress.topic.endsWith('公司')) {
      final tasks = await ScheduledTaskStore(rawStore: store).loadState();
      if (ScheduledTaskStore.isReadError(tasks.state)) return false;
      final subject = progress.topic.replaceFirst(
        RegExp(r'(?:公司)?面试$|公司$'),
        '',
      );
      if (tasks.tasks.any(
        (t) =>
            t.id.startsWith('follow-') &&
            t.isActive &&
            t.lastRunAt == null &&
            (t.title == '跟进面试' ||
                t.title == '跟进$subject面试' ||
                t.title == '跟进$subject公司面试'),
      )) {
        return false;
      }
    }
    if (controls['todos'] == true && progress.topic.isNotEmpty) {
      final tasks = await TodoStore(
        rawStore: store,
        queue: SerialWriteQueue(),
      ).loadState();
      if (TodoStore.isReadError(tasks.state)) return false;
      final same = tasks.tasks.where(
        (t) =>
            t['title'] == progress.topic &&
            (controls['items'] as Map?)?[t['id']]?['mention'] == true &&
            (controls['items'] as Map?)?[t['id']]?['created'] == t['createdAt'],
      );
      if (same.any((t) => t['done'] == true)) return false;
    }
    return true;
  }

  Future<_Context?> _check(
    Map<String, dynamic> box,
    int version, {
    bool opening = true,
  }) async {
    final prefs = await preferences();
    final config = _budget(prefs);
    final time = now();
    final ms = time.millisecondsSinceEpoch;
    if (config.reviewVersion != version || ms < (box['pause'] as int? ?? 0)) {
      return null;
    }
    final controls = await OutreachState(
      store,
      now: now,
    ).read(withClues: false);
    final busy = controls['busyDay'] == time.toIso8601String().substring(0, 10);
    if (controls['enabled'] == false ||
        (controls['agreementsUntil'] as int? ?? 0) > ms ||
        busy && (controls['noBusyChat'] == true || time.hour < 18) ||
        opening &&
            ms - (controls['lastNotice'] as int? ?? 0) <
                const Duration(hours: 1).inMilliseconds) {
      return null;
    }
    final activity = box['activity'] as int? ?? 0;
    final openings = box['day'] == _day(time) ? box['count'] as int : 0;
    if (opening) {
      if (box['unansweredCare'] == true) return null;
      if (controls['noticeDay'] == time.toIso8601String().substring(0, 10) &&
          (controls['normal'] as int? ?? 0) +
                  (controls['extra'] as int? ?? 0) >=
              2) {
        return null;
      }
      final last = box['last'] as int? ?? 0;
      if (box['pending'] != null ||
          openings >= config.dailyOpeningLimit ||
          ms < last ||
          ms < activity) {
        return null;
      }
      // 普通聊天按约三小时评估。只有明确邀请才可提前，未回复时不催。
      final invited = box['invited'] == _day(time) && activity > last;
      if (!invited &&
          (ms - activity < const Duration(minutes: 15).inMilliseconds ||
              ms - last < const Duration(hours: 3).inMilliseconds ||
              (last >= activity &&
                  ms - last < const Duration(hours: 24).inMilliseconds) ||
              (openings > 0 && box['shortReply'] == true))) {
        return null;
      }
    }
    var availableUntil = await _availableUntil(config, prefs, time);
    if (availableUntil == null) return null;
    final eveningEnd = ReviewRhythm.eveningEnd(
      box,
      time,
      learn: controls['reviewRhythm'] == true,
    );
    if (eveningEnd != null) {
      final rest = DateTime(time.year, time.month, time.day, 0, eveningEnd);
      if (!time.isBefore(rest)) return null;
      if (rest.isBefore(availableUntil)) availableUntil = rest;
    }
    _Source? source;
    String? fragment;
    String? scope;
    if (busy && controls['care'] == true && time.hour >= 18) {
      source = (
        topic: '今天曾表示忙碌，不推测当前状态',
        revision: 'busy-${controls['busyVersion']}',
        question: null,
        wishId: null,
      );
    } else if (!busy &&
        (config.reviewInterests ||
            controls['wishChat'] == true ||
            controls['emotionChat'] == true)) {
      source = await _source(
        controls,
        config.reviewInterests,
        asked: opening ? box['asked'] as Map? : null,
        askedWishes: opening ? box['askedWishes'] as List? : null,
      );
    }
    if (source == null && !busy) {
      final progress = await ReviewEvidence.progressEvidence(
        store,
        controls,
        time,
      );
      if (progress != null) {
        final recipient = reviewDestination(prefs)?.id;
        fragment = progress.fragment(controls, recipient);
        if (fragment != null) scope = progress.scope;
        if (!await _stillOpen(progress, controls)) return null;
        source = (
          topic: '普通问候',
          revision: progress.sourceVersion(controls, recipient),
          question: null,
          wishId: null,
        );
      }
    }
    if (source == null && !busy) {
      final invitation = await ReviewEvidence.invitationRevision(
        store,
        controls,
        time,
      );
      if (invitation != null) {
        source = (
          topic: '普通问候',
          revision: 'invitation-$invitation',
          question: null,
          wishId: null,
        );
      }
    }
    if (source == null && !busy) {
      final emotion = await ReviewEvidence.recentEmotionShift(
        store,
        controls,
        time,
      );
      if (emotion != null) {
        source = (
          topic: '一件近况可能有变化',
          revision: 'shift-$emotion',
          question: null,
          wishId: null,
        );
      }
    }
    if (source == null &&
        !busy &&
        controls['dailyChat'] == true &&
        config.checkCalendar &&
        time.hour >= 18) {
      final schedule = await ScheduleStore(rawStore: store).loadState();
      final today = time.toIso8601String().substring(0, 10);
      if (!ScheduleStore.isReadError(schedule.state) &&
          schedule.events.any(
            (e) =>
                e.startDate == today &&
                e.endDate == today &&
                e.endTime != null &&
                e.endTime!.compareTo(
                      time.toIso8601String().substring(11, 16),
                    ) <=
                    0,
          )) {
        source = (
          topic: '今天有已结束的日程',
          revision: 'daily-$today',
          question: null,
          wishId: null,
        );
      }
    }
    if (opening &&
        source != null &&
        _fixedQuestion(source) != null &&
        (box['asked'] as Map?)?[source.revision.split('-').first] ==
            source.revision) {
      return null;
    }
    if (busy && source == null) return null;
    return (
      config: config,
      activity: activity,
      openings: openings,
      availableUntil: availableUntil,
      source: source,
      fragment: fragment,
      scope: scope,
    );
  }

  Future<_Context?> _current(int version) =>
      _business.transaction(() async => _check(await _inbox(), version));

  /// 一次唤醒至多调用一次。没有可信用量、调用发生超时都不自动重试。
  Future<ReviewResult> run({
    required int version,
    required PrepareReview prepare,
    required Future<ReviewSubmission> Function(ReviewMessage message) notify,
    required bool Function() foreground,
  }) async {
    var sent = false;
    try {
      if (foreground()) return ReviewResult.skipped;
      final prefs = await preferences();
      final config = _budget(prefs);
      if (config.reviewVersion != version) return ReviewResult.skipped;
      final time = now();
      final ledger = BackgroundBudgetLedger(store, () async {
        final latest = _budget(await preferences());
        return latest.reviewVersion == version
            ? latest
            : BackgroundBudgetConfig.defaults;
      }, now: now);
      final usage = await ledger.usage();
      if (usage.today >= config.dailyThoughtLimit) {
        return ReviewResult.skipped;
      }
      final context = await _current(version);
      if (context == null ||
          config.modelAssignment != context.config.modelAssignment ||
          config.endpointId != context.config.endpointId) {
        return ReviewResult.skipped;
      }
      await discoverReviewExperiences(store, time);
      final latest = await preferences();
      final checked = _budget(latest);
      if (checked.reviewVersion != version ||
          checked.modelAssignment != config.modelAssignment ||
          checked.endpointId != config.endpointId) {
        return ReviewResult.skipped;
      }
      final topic = context.source?.topic;
      final period = time.hour < 12
          ? '上午'
          : time.hour < 18
          ? '下午'
          : '晚上';
      final fixed = _fixedQuestion(context.source);
      final localProgress =
          context.source?.revision.startsWith('progress-') == true;
      final localOnlyCare =
          context.source?.revision.startsWith('care-') == true ||
          context.source?.revision.startsWith('shift-') == true;
      final localInvitation = fixed == invitationReviewQuestion;
      // 含资料片段的请求必须由已授权的后台思考模型处理。
      final capability = context.fragment != null || fixed != null
          ? AiCapability.review
          : AiCapability.opener;
      final pool = ModelPoolConfig.read(latest);
      if (pool.assignmentFor(capability) == null) return ReviewResult.skipped;
      final local = pool.localFor(capability) == 'vl';
      if (!local &&
          ((config.monthlyLimit != null &&
                  (usage.remainingYuan(config.monthlyLimit!) ?? 0) <= 0) ||
              (config.monthlyTokenLimit != null &&
                  usage.remainingTokens(config.monthlyTokenLimit!) == 0))) {
        return ReviewResult.skipped;
      }
      final call = await prepare(latest, capability);
      if (call == null) return ReviewResult.skipped;
      final prompt = context.fragment != null
          ? '$period。以下是过去的情况，不代表当前状态。${context.fragment}。只判断是否适合轻声问候，合适仅输出 ASK，否则输出 SILENT。'
          : localOnlyCare || localInvitation || localProgress
          ? '$period。适合轻声问候一次时仅输出 ASK，否则输出 SILENT。'
          : fixed != null
          ? '$period，$topic。适合轻声问候一次时仅输出 ASK，否则输出 SILENT。'
          : '星期${time.weekday}，$period。${topic == null ? '' : '可聊的兴趣是$topic。'}'
                '想一个轻松的新话题。只输出一句以如果、要是或假如开头的中文假设问句，限五十字。'
                '不编造个人经历、地点，不催促，不执行操作。没有合适的话就只输出 SILENT。';
      final output = local
          ? BackgroundBudgetConfig.kDefaultOutputTokensPerThought
          : math.min(256, math.max(1, config.outputTokensPerThought));
      // 以 UTF-8 字节数加消息包装余量预留，不能用用户填写的平均值替代本次请求上限。
      // 同一时段重入共用一次预留。明确欢迎新话题时，第二次开场可在同一小时发生。
      final id = (_day(time) * 100 + time.hour) * 10 + context.openings;
      final reserved = await ledger.reserve(
        requestId: id,
        assignment: config.modelAssignment!,
        endpoint: config.endpointId!,
        dataAuthorized: true,
        source: context.scope,
        capability: capability.name,
        model: pool.assignmentFor(capability),
        input: utf8.encode(prompt).length + 96,
        maxOutput: output,
      );
      if (!reserved) return ReviewResult.skipped;
      try {
        if (!_same(context, await _current(version)) ||
            foreground() ||
            _day(time) != _day(now()) ||
            time.timeZoneOffset != now().timeZoneOffset) {
          return ReviewResult.skipped;
        }
        sent = true;
      } finally {
        if (!sent) await ledger.releaseUnsent(id);
      }
      // 超时只停止等待展示，迟到的可信用量仍按原请求结算一次。
      final ReviewReply? reply;
      final watch = Stopwatch()..start();
      try {
        reply = await call(prompt, output)
            .then((reply) async {
              if (!local && (reply.input == null || reply.output == null) ||
                  !await ledger.settle(
                    id,
                    input: local ? 0 : reply.input!,
                    output: local ? 0 : reply.output!,
                    elapsed: watch.elapsed,
                    failed: reply.text == null,
                  )) {
                return null;
              }
              return reply;
            })
            .timeout(const Duration(seconds: 45));
      } on ReviewNotSent {
        await ledger.releaseUnsent(id);
        return ReviewResult.skipped;
      } on Object {
        // 本机推理失败也计入每日次数，云端超时保留原预留等待可信回执。
        if (local &&
            await ledger.settle(
              id,
              input: 0,
              output: 0,
              elapsed: watch.elapsed,
              failed: true,
            )) {
          return ReviewResult.silent;
        }
        return ReviewResult.uncertain;
      }
      if (reply == null) return ReviewResult.uncertain;
      final text = context.fragment != null || localProgress
          ? (reply.text?.trim() == 'ASK' ? fixed : null)
          : fixed != null
          ? (reply.text?.trim() == 'ASK' || reply.text?.trim() == fixed
                ? fixed
                : null)
          : reviewQuestion(reply.text);
      if (text == null || foreground()) return ReviewResult.silent;
      final saved = await _business.transaction(() async {
        final box = await _inbox();
        final after = await _check(box, version);
        final stamp = now();
        final digest = fnv1a64Hex(
          text
              .replaceFirst(RegExp(r'^(如果|假如|要是)'), '')
              .replaceAll(RegExp(r'[，、：。 ]'), ''),
        );
        if (after == null ||
            !_same(context, after) ||
            !stamp.isBefore(after.availableUntil) ||
            _day(time) != _day(stamp) ||
            time.timeZoneOffset != stamp.timeZoneOffset ||
            foreground() ||
            box['digest'] == digest && !isWishQuestion(fixed) ||
            stamp.isBefore(time) ||
            stamp.difference(time).inMinutes >= 5) {
          return false;
        }
        final random = math.Random.secure();
        final token = List.generate(
          16,
          (_) => random.nextInt(16).toRadixString(16),
        ).join();
        final cutoff = stamp.add(const Duration(hours: 3));
        final message = (
          expiresAt: cutoff.isBefore(after.availableUntil)
              ? cutoff
              : after.availableUntil,
          id: 'review-$token',
          text: text,
          createdAt: stamp,
          fromMemory: topic != null,
          sourceRevision: context.source?.revision,
        );
        final submit = config.reviewMode == ReviewMode.notify && !foreground();
        final record = _delivery(box, stamp)[message.id] = <String, dynamic>{
          'queued': stamp.millisecondsSinceEpoch,
          'day': _day(stamp),
          'zone': stamp.timeZoneOffset.inMinutes,
          'source': message.sourceRevision,
          'expires': message.expiresAt.millisecondsSinceEpoch,
          'system':
              (submit
                      ? ReviewSubmission.unknown
                      : ReviewSubmission.notSubmitted)
                  .name,
        };
        box.addAll({
          'last': stamp.millisecondsSinceEpoch,
          'unansweredCare':
              box['unansweredCare'] == true ||
              localOnlyCare ||
              localProgress ||
              localInvitation ||
              isWishQuestion(fixed) ||
              context.source?.revision.startsWith('busy-') == true,
          'digest': digest,
          if (context.source?.wishId case final wishId?)
            'askedWishes': {...?box['askedWishes'] as List?, wishId}.toList(),
          if (fixed != null)
            'asked': {
              ...?box['asked'] as Map?,
              context.source!.revision.split('-').first:
                  context.source!.revision,
            },
          'pending': {
            'id': message.id,
            'text': text,
            'expires': message.expiresAt.millisecondsSinceEpoch,
            'day': _day(stamp),
            'zone': stamp.timeZoneOffset.inMinutes,
            'version': version,
            'source': context.source?.revision,
          },
        });
        if (!await _write(box)) return false;
        if (submit) {
          try {
            final result = await notify(message)
                .timeout(const Duration(seconds: 10));
            record['system'] = result.name;
            if (result == ReviewSubmission.submitted) {
              _count(box, record, stamp);
            }
            await _write(box);
          } on Object {
            // 权限、渠道或投递异常不重发，也不丢弃已经保存的应用内消息。
          }
        }
        return true;
      });
      return saved ? ReviewResult.saved : ReviewResult.silent;
    } on Object {
      return sent ? ReviewResult.uncertain : ReviewResult.skipped;
    }
  }

  Map<String, dynamic> _delivery(Map<String, dynamic> box, DateTime time) {
    final oldest = time
        .subtract(const Duration(days: 14))
        .millisecondsSinceEpoch;
    final all = box['delivery'] as Map? ?? const {};
    final recent = <String, dynamic>{};
    for (final e in all.entries.toList().reversed.take(31).toList().reversed) {
      if ((e.value['queued'] as int? ?? 0) >= oldest) {
        recent[e.key as String] = e.value;
      }
    }
    box['delivery'] = recent;
    return recent;
  }

  void _count(
    Map<String, dynamic> box,
    Map<dynamic, dynamic> record,
    DateTime time,
  ) {
    if (record['counted'] == true) return;
    final day = _day(time);
    box['count'] = (box['day'] == day ? box['count'] as int? ?? 0 : 0) + 1;
    box['day'] = day;
    record['counted'] = true;
  }

  /// 历史写入不计应用内开场。只有通知点击或进入视口才能确认触达。
  Future<bool> observe(String id, {bool opened = false}) =>
      _business.guarded(false, () async {
        final box = await _inbox();
        final stamp = now();
        final record = _delivery(box, stamp)[id] as Map?;
        if (record == null ||
            record['claimed'] != true ||
            record['zone'] != stamp.timeZoneOffset.inMinutes) {
          return false;
        }
        final revision = record['source'] as String?;
        if (revision != null && !await sourceStillAuthorized(revision)) {
          return false;
        }
        if (opened &&
            (record['expires'] as int? ?? 0) <= stamp.millisecondsSinceEpoch) {
          return false;
        }
        final key = opened ? 'opened' : 'visible';
        if (record.containsKey(key)) return true;
        record[key] = stamp.millisecondsSinceEpoch;
        if (record['day'] == _day(stamp)) _count(box, record, stamp);
        return _write(box);
      });

  bool _same(_Context before, _Context? after) =>
      after != null &&
      before.activity == after.activity &&
      before.openings == after.openings &&
      now().isBefore(before.availableUntil) &&
      before.source == after.source &&
      before.scope == after.scope &&
      before.fragment == after.fragment &&
      before.config.modelAssignment == after.config.modelAssignment &&
      before.config.endpointId == after.config.endpointId &&
      before.config.reviewVersion == after.config.reviewVersion;

  /// 点击通知和手动打开共用一次认领。失效消息直接丢弃，不能补发。
  Future<ReviewMessage?> take({
    String? id,
    required Future<bool> Function(ReviewMessage message) persist,
  }) async {
    try {
      return await _business.guarded<ReviewMessage?>(null, () async {
        final box = await _inbox();
        final item = box['pending'] as Map?;
        if (item == null || (id != null && id != item['id'])) return null;
        final context = await _check(
          box,
          item['version'] as int,
          opening: false,
        );
        final created = DateTime.fromMillisecondsSinceEpoch(box['last'] as int);
        final fixed = _fixedQuestion(
          item['source'] == null ? null : context?.source,
        );
        final text = fixed != null
            ? (item['text'] == fixed ? fixed : null)
            : reviewQuestion(item['text'] as String);
        final age = now().difference(created);
        final expires = DateTime.fromMillisecondsSinceEpoch(
          item['expires'] as int? ?? 0,
        );
        if (context == null ||
            text == null ||
            !validReviewId(item['id'] as String) ||
            item['day'] != _day(now()) ||
            item['zone'] != now().timeZoneOffset.inMinutes ||
            age.isNegative ||
            age.inHours >= 3 ||
            !now().isBefore(expires) ||
            item['source'] != null &&
                context.source?.revision != item['source']) {
          await _write(box..remove('pending'));
          return null;
        }
        final message = (
          id: item['id'] as String,
          text: text,
          createdAt: created,
          expiresAt: expires,
          fromMemory: item['source'] != null,
          sourceRevision: item['source'] as String?,
        );
        if (!await persist(message)) return null;
        final record = _delivery(box, now())[message.id] as Map?;
        if (record != null) {
          record['claimed'] = true;
          if (id != null) {
            record['opened'] = now().millisecondsSinceEpoch;
            _count(box, record, now());
          }
        }
        await _write(box..remove('pending'));
        return message;
      });
    } on Object {
      return null;
    }
  }

  /// Re-checks the authorization that produced a local opening. The stored
  /// message id is not authorization and cannot revive a revoked source.
  Future<bool> sourceStillAuthorized(String revision, {String? replyId}) async {
    final prefs = await preferences();
    final config = _budget(prefs);
    if (!config.enabled || config.reviewVersion == null) return false;
    final controls = await OutreachState(
      store,
      now: now,
    ).read(withClues: false);
    if (controls['enabled'] == false) return false;
    final prefix = revision.split('-').first;
    if (prefix == 'busy') {
      return controls['busyDay'] == now().toIso8601String().substring(0, 10) &&
          controls['noBusyChat'] != true &&
          revision == "busy-${controls['busyVersion']}";
    }
    if (prefix == 'invitation') {
      final invitation = await ReviewEvidence.invitationRevision(
        store,
        controls,
        now(),
        replyId: replyId,
      );
      return invitation != null && revision == 'invitation-$invitation';
    }
    if (prefix == 'progress') {
      final progress = await ReviewEvidence.progressEvidence(
        store,
        controls,
        now(),
      );
      return progress != null &&
          await _stillOpen(progress, controls) &&
          revision ==
              progress.sourceVersion(controls, reviewDestination(prefs)?.id);
    }
    if (prefix == 'shift') {
      final current = await ReviewEvidence.recentEmotionShift(
        store,
        controls,
        now(),
        replyId: replyId,
      );
      return current != null && revision == 'shift-$current';
    }
    if (prefix == 'daily') {
      if (controls['dailyChat'] != true || !config.checkCalendar) return false;
      final schedule = await ScheduleStore(rawStore: store).loadState();
      final today = now().toIso8601String().substring(0, 10);
      return !ScheduleStore.isReadError(schedule.state) &&
          schedule.events.any(
            (e) =>
                e.startDate == today &&
                e.endDate == today &&
                e.endTime != null &&
                e.endTime!.compareTo(
                      now().toIso8601String().substring(11, 16),
                    ) <=
                    0 &&
                'daily-$today' == revision,
          );
    }
    if (controls['wishChat'] != true && prefix == 'wish') return false;
    if (controls['emotionChat'] != true && prefix == 'care') return false;
    final source = await _source(
      controls,
      config.reviewInterests,
      exactRevision: revision,
    );
    return source?.revision == revision;
  }

  /// 用户发言只留下时间和明确的暂停期限，撤销未展示的开场。
  Future<void> activity(String text, int quietEnd, {String? replyingTo}) =>
      _business.transaction(() async {
        final box = await _inbox();
        final time = now();
        final until = reviewPause(text, time, quietEnd);
        final controls = await OutreachState(
          store,
          now: now,
        ).read(withClues: false);
        ReviewRhythm.record(
          box,
          text,
          time,
          learn: controls['reviewRhythm'] == true,
        );
        final record =
            _delivery(box, time)[replyingTo] as Map<dynamic, dynamic>?;
        if (record != null &&
            record.containsKey('visible') &&
            text.trim().isNotEmpty) {
          record['replied'] ??= time.millisecondsSinceEpoch;
        }
        if (text.trim().runes.length > 2) box.remove('unansweredCare');
        box['activity'] = time.millisecondsSinceEpoch;
        box['shortReply'] = text.trim().runes.length <= 2;
        if (_invited(text)) {
          box['invited'] = _day(time);
        } else {
          box.remove('invited');
        }
        box.remove('pending');
        if (until != null) {
          box['pause'] = math.max(
            box['pause'] as int? ?? 0,
            until.millisecondsSinceEpoch,
          );
        }
        if (!await _write(box)) throw StateError('暂停状态未保存');
      });

  /// 清理归纳出的工作日信号，不动明确的时间限制。
  Future<void> resetRhythm() => _business.transaction(() async {
    final box = await _inbox();
    ReviewRhythm.clearLearned(box);
    box.remove('pending');
    if (!await _write(box)) throw StateError('作息状态未清除');
  });

  /// 更换设置时只撤销候选，不重置频控。
  Future<void> discard() => _business.transaction(() async {
    final box = await _inbox();
    if (box.remove('pending') != null) await _write(box);
  });
}
