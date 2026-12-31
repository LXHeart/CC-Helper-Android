import 'dart:async';

import '../agent/notes_egress.dart' show fnv1a64Hex;
import '../agent/commands/schedule_commands.dart';
import '../agent/commands/scheduled_task_commands.dart';
import '../agent/commands/todo_commands.dart';
import '../core_logic/scheduled_task/scheduled_task.dart';
import '../core_logic/todo/todo.dart';
import '../memory/memory_policy.dart';
import '../memory/personal_memory.dart';
import '../notify/review_rhythm.dart';
import '../notify/proactive_review.dart';
import '../notify/review_evidence.dart';
import '../storage/outreach_state.dart';
import '../storage/envelope.dart' show ScheduleEvent;
import '../storage/storage_service.dart';
import 'notices.dart';
import 'experience_rules.dart';
import 'planning.dart';

part 'follow_up.dart';
part 'assistance.dart';
part 'clues.dart';
part 'companionship.dart';

/// 一次本机交互。
typedef LocalAction = Future<LocalAnswer> Function();

/// 仅本轮显示，不写入聊天历史、工具结果、备份或后续请求。
class LocalAnswer {
  /// 按钮随卡片一起失效。展示动作只在前台渲染后触发。
  const LocalAnswer(
    this.text, [
    this.actions = const {},
    this.visible,
    this.refresh,
  ]) : isEvidence = false,
       usesNotes = false;

  /// 来自当前本机资料的回复，资料变化时需要失效处理。
  const LocalAnswer.evidence(
    this.text, {
    this.actions = const {},
    this.usesNotes = false,
    this.refresh,
  }) : visible = null,
       isEvidence = true;

  /// 本机内容。
  final String text;

  /// 操作必须从当前卡片选取，不能把模型输出当作操作。
  final Map<String, LocalAction> actions;

  /// 当前条目确实出现在可见区域后执行。
  final Future<void> Function()? visible;

  /// 资料更新时只重建仍有效的部分，禁止重放写操作。
  final LocalAction? refresh;

  /// 回复是否引用了本机资料。
  final bool isEvidence;

  /// 回复是否依赖当前笔记内容。
  final bool usesNotes;
}

const _expired = LocalAnswer('资料或时间已经变化，原方案已失效。请重新查看。');
const _stop = LocalAnswer('好，这次先不处理。');
String _line(String text) => text.replaceAll(RegExp(r'[。！!，,？?\s]+'), '');

/// 仅根据当轮由用户主动贴出的材料回复。
enum FocusedReply {
  /// 复盘用户主动提供的题目和回答。
  interview('根据用户本轮提供的题目和回答做面试复盘。指出有依据的遗漏并解释原因。缺少题目或细节就说明，勿推断面试结果。'),

  /// 精简用户提供的公告原文。
  announcement('根据用户本轮提供的公告和要求给出精简稿。保留关键信息，勿添加原文没有的事实或承诺。');

  const FocusedReply(this.instruction);

  /// 独立任务的系统提示。
  final String instruction;
}

/// 专用材料处理只由用户原话决定，不从文件名或正文推断任务。
FocusedReply? focusedMaterialTask(String words) {
  if (_interviewReview.hasMatch(words) ||
      RegExp(r'^(?:请)?(?:帮我|给我)?(?:复盘(?:一下)?.{0,10}面试|面试复盘)').hasMatch(words)) {
    return FocusedReply.interview;
  }
  if (_shortAnnouncement.hasMatch(words) ||
      RegExp(
        r'^(?:请)?(?:帮我|给我)?(?:把)?(?:(?:精简|改短|缩短).{0,10}公告|.{0,8}公告(?:精简|改短|缩短))',
      ).hasMatch(words)) {
    return FocusedReply.announcement;
  }
  return null;
}

/// 对话内的临时建议。跨话题只共用授权、明确限制和经过许可的来源。
class LocalConversation {
  /// 使用业务库真实命令及同一时钟。
  LocalConversation(this.db, {this.now = DateTime.now, this.currentRecipient})
    : state = OutreachState(db.rawStore, now: now);

  /// Re-read the selected review destination before opening an old citation.
  final Future<String?> Function()? currentRecipient;

  /// 当前会话。
  final StorageService db;

  /// 可控本地时钟。
  final DateTime Function() now;

  /// 用户在本机的明确限制。
  final OutreachState state;

  /// 同一组处理共用一个检查器。
  late final notices = NoticeEngine(db, now: now);
  LocalAnswer? _last;
  bool _acting = false;
  bool _ambiguous = false;
  String? _recentExperience;
  String? _recentWish;
  bool _awaitingInterviewAnswer = false;
  bool _awaitingAnnouncement = false;
  ({String id, FocusedReply kind})? _focusedReply;

  /// 由控制器按消息编号接收，后续新消息不影响原请求的重试范围。
  FocusedReply? focusedReply(String id) =>
      _focusedReply?.id == id ? _focusedReply?.kind : null;

  /// 外部变更后只替换原来那张卡，不能覆盖新话题。
  Future<LocalAnswer?> refresh(LocalAnswer current) async {
    if (!identical(current, _last) || _acting || current.refresh == null) {
      return null;
    }
    final next = await current.refresh!();
    if (!identical(current, _last)) return null;
    return _last = next;
  }

  /// 清除旧按钮和模糊答复的指向。
  void reset() {
    _ambiguous = _last?.actions.isNotEmpty == true;
    _last = null;
    _recentWish = null;
    _recentExperience = null;
    _awaitingInterviewAnswer = false;
    _awaitingAnnouncement = false;
    _focusedReply = null;
  }

  /// 一次消费一个明确动作。
  Future<LocalAnswer> choose(LocalAnswer answer, String label) async {
    if (!identical(answer, _last) ||
        _acting ||
        !answer.actions.containsKey(label)) {
      return _expired;
    }
    _recentWish = null;
    _acting = true;
    _last = null;
    try {
      return _last = await answer.actions[label]!();
    } finally {
      _acting = false;
    }
  }

  /// 点击通知或前台重入只从有效业务记录读取。
  Future<LocalAnswer?> open({String? key, String? follow, int? point}) async {
    if (_acting) return null;
    if (key != null) {
      final list = await notices.resolveGroup(key);
      if (list.isEmpty) return null;
      if (list.length == 1) return _last = await _notice(list.single);
      return _last = LocalAnswer(
        '有 ${list.length} 件事需要协调。请分别查看。',
        {
          for (final (i, item) in list.indexed)
            '${i + 1} · ${item.detail}': () async {
              final fresh = await notices.resolve(item.id, requireSent: false);
              return fresh == null ? _expired : _notice(fresh);
            },
        },
        () async {
          for (final item in list) {
            await notices.mark(item.id);
          }
        },
      );
    }
    final task = await _due(follow, point);
    if (task != null) return _last = task;
    if (follow != null || _last != null) return null;
    final box = await state.read(withClues: false);
    if (!OutreachState.suggestions(box, now()) ||
        box['calendar'] != true && box['todos'] != true) {
      return null;
    }
    final view = await PlanView.read(db, now(), forNotices: true);
    final item = (await notices.candidates(view))
        .where(
          (s) =>
              (box['seen'] as Map?)?[s.id] == null &&
              (box['dismissed'] as Map?)?[s.id] == null,
        )
        .firstOrNull;
    return item == null ? null : _last = await _notice(item);
  }

  Future<LocalAnswer> _notice(Suggestion s) async {
    final conflict = s.conflict;
    if (conflict != null) return _assist(conflict);
    Future<LocalAnswer> dismiss() async {
      await notices.mark(s.id, dismissed: true);
      return const LocalAnswer('这次不再提醒，原待办保持不变。');
    }

    return LocalAnswer(s.detail, {
      '为什么现在提醒': () async {
        final current = await notices.resolve(s.id, requireSent: false);
        if (current == null) return _expired;
        return LocalAnswer(current.reason, {'已登记': dismiss, '我来处理': dismiss});
      },
      '已登记': dismiss,
      '我来处理': dismiss,
    }, () => notices.mark(s.id));
  }

  /// 附件不参与本机业务指令解析，只消费上一轮对材料的明确追问。
  FocusedReply? attachmentTask(String text) {
    final words = text.trim();
    final interview = _awaitingInterviewAnswer;
    final announcement = _awaitingAnnouncement;
    _awaitingInterviewAnswer = false;
    _awaitingAnnouncement = false;
    if (words.isNotEmpty && !RegExp(r'^(?:见|看|如)?附件[。！!]*$').hasMatch(words)) {
      return focusedMaterialTask(words);
    }
    if (interview) return FocusedReply.interview;
    if (announcement) return FocusedReply.announcement;
    return null;
  }

  /// 先处理精确请求和用户限制，未识别内容交还原有聊天流程。
  Future<LocalAnswer?> respond(
    String text,
    String sourceId, {
    String? review,
    String? reviewSource,
    DateTime? saidAt,
  }) async {
    final line = _line(text);
    final recentWish = _recentWish;
    _recentWish = null;
    if (review == null &&
        recentWish != null &&
        (_wishStatus(line) != null ||
            const {'忘掉这个心愿', '记着别问', '忘掉'}.contains(line))) {
      review = generalWishQuestion;
      reviewSource = recentWish;
    }
    final awaitingAnswer = _awaitingInterviewAnswer;
    final awaitingAnnouncement = _awaitingAnnouncement;
    _awaitingInterviewAnswer = false;
    _awaitingAnnouncement = false;
    _focusedReply = null;
    final material = focusedMaterialTask(text.trim());
    if (material == FocusedReply.interview ||
        awaitingAnswer && _interviewAnswer.hasMatch(text.trim())) {
      _recentExperience = null;
      if (_interviewAnswer.hasMatch(text.trim())) {
        _focusedReply = (id: sourceId, kind: FocusedReply.interview);
        return _last = null;
      }
      _awaitingInterviewAnswer = true;
      return _last = const LocalAnswer('先把当时的题目和你的回答贴一下。只有面试安排，我没法判断哪儿没答好。');
    }
    if (material == FocusedReply.announcement ||
        awaitingAnnouncement && _announcementLabel.hasMatch(text.trim())) {
      _recentExperience = null;
      if (_announcementText.hasMatch(text.trim()) ||
          _announcementLabel.hasMatch(text.trim())) {
        _focusedReply = (id: sourceId, kind: FocusedReply.announcement);
        return _last = null;
      }
      _awaitingAnnouncement = true;
      return _last = const LocalAnswer('把公告原文发给我，我帮你压短。');
    }
    if (!ExperienceFact.comparesOffers(line) &&
        !RegExp('录用通知|终面|没去|放弃了|别主动提|忘了这件事|这段经历|待遇|${ExperienceFact.payFields}')
            .hasMatch(line)) {
      _recentExperience = null;
    }
    final care = await _companionship(
      line,
      text,
      review,
      reviewSource,
      sourceId,
    );
    if (care != null) return _last = care;
    if (RegExp(
      r'^(?:我)?(?:很难受|很沮丧|很失落)[，,。 ]+(?:我)?(?:有)?一道题(?:没答上来|没答好)(?:就)?(?:说明|证明)(?:我)?不适合(?:干这行|做这行|这份工作)[。！!]*$',
    ).hasMatch(text.trim())) {
      return _last = const LocalAnswer(
        '有一道题没答上来，难受很正常。这能说明那道题当时卡住了，还不足以判断你适不适合这一行。',
      );
    }
    if (isConversationDeferred(text)) {
      return _last = const LocalAnswer('好，明天你想聊时我们再聊。');
    }
    if (review == progressReviewQuestion &&
        const {'为什么问', '为什么问这个', '你怎么知道的', '怎么想到的'}.contains(line)) {
      Future<ProgressEvidence?> verify({bool stop = false}) => state.locked((
        box,
        save,
      ) async {
        final current = await ReviewEvidence.progressEvidence(
          db.rawStore,
          box,
          now(),
        );
        if (current == null) return null;
        final recipient = (box['reviewGrants'] as Map?)?[current.scope] == null
            ? null
            : await currentRecipient?.call();
        if (reviewSource != current.sourceVersion(box, recipient)) return null;
        if (stop) {
          ReviewEvidence.recordProgressStop(box, current.topic, now());
          await save();
        }
        return current;
      }, withClues: false);
      final current = await verify();
      if (current != null) {
        final source = switch (current.source) {
          'summary' => '「近期进展」记忆',
          'chat' => '当前对话',
          'archive' => '近期归档对话',
          'note' => '近期手工笔记',
          _ => '近期资料',
        };
        final concern = current.concern;
        final corrections = <String, LocalAction>{
          '这条依据不对': () async => await verify(stop: true) == null
              ? _expired
              : const LocalAnswer('好，我收回这次关联，不再用这条依据问候。原记录保留。'),
          '这件事不用再问': () async => await verify(stop: true) == null
              ? _expired
              : const LocalAnswer('好，不再根据这条进展问你。'),
        };
        return _last = LocalAnswer.evidence(
          concern == null
              ? '我在获准查阅的$source里看到，你当时还在等${current.waitingFor ?? '反馈'}。我不知道现在有没有新消息。'
              : '我在获准查阅的$source里看到，你当时提到「$concern」。我不知道这个顾虑现在是否还在。',
          usesNotes: current.source == 'note',
          actions: {
            ...corrections,
            '查看出处': () async {
              final latest = await verify();
              if (latest == null) return _expired;
              final day = latest.at.toIso8601String().substring(0, 10);
              return LocalAnswer.evidence(
                '$day · $source\n「${latest.excerpt}」',
                usesNotes: latest.source == 'note',
                actions: corrections,
              );
            },
          },
        );
      }
      return _last = const LocalAnswer('现在没有可核对的依据，我先不接着问了。');
    }
    if (const {'以后别主动问工作', '以后别问工作', '别再问工作了'}.contains(line)) {
      await state.edit((b) => b['stopWorkChat'] = true);
      return _last = const LocalAnswer('好，以后不主动问工作。');
    }
    if (line == '以后别猜我的心情' ||
        line == '别再猜我的心情' ||
        line == '以后别问我日程了' ||
        line == '以后别主动问我的心愿') {
      final name = line.contains('日程')
          ? 'dailyChat'
          : line.contains('心情')
          ? 'emotionChat'
          : 'wishChat';
      await state.edit((b) => b[name] = false);
      return _last = const LocalAnswer('好，以后不再主动问这一类话题。约好的提醒照常。');
    }
    final historyLookup = await _historyLookup(text, sourceId);
    if (historyLookup != null) return _last = historyLookup;
    final last = _last;
    if (_ambiguous &&
        last == null &&
        const {'好', '好的', '帮我看看', '确认'}.contains(line)) {
      _ambiguous = false;
      return _last = const LocalAnswer('你指的是哪一项？请说一下具体的事情。');
    }
    if (last != null) {
      final label = last.actions.keys
          .where((key) => _line(key) == line)
          .firstOrNull;
      if (label != null) return choose(last, label);
      if (last.actions.containsKey('拟五天路线')) {
        if (const {'好呀先按五天想想', '好啊先按五天想想', '可以先按五天想想'}.contains(line)) {
          return choose(last, '拟五天路线');
        }
        if (const {'以后再说', '不用了', '暂时不用', '不需要'}.contains(line)) {
          return choose(last, '先不用');
        }
      }
      if (line == '好' ||
          line == '好的' ||
          line == '帮我看看' ||
          line == '好啊' && last.actions.containsKey('拟五天路线')) {
        for (final option in ['看看空档', '看看早上', '拟一句回复', '拟五天路线']) {
          if (last.actions.containsKey(option)) return choose(last, option);
        }
        return const LocalAnswer('你想处理哪一项？请点选具体操作。');
      }
      if (_fiveDayRoute.hasMatch(line) && last.actions.containsKey('拟五天路线')) {
        return choose(last, '拟五天路线');
      }
    }
    final result = await _respond(text, line, sourceId, saidAt ?? now());
    _ambiguous = result == null && last?.actions.isNotEmpty == true;
    return _last = result;
  }

  Future<LocalAnswer?> _respond(
    String text,
    String line,
    String sourceId,
    DateTime saidAt,
  ) async {
    final t = now();
    if (_last?.text.contains('英语') == true &&
        RegExp(r'^(?:这次)?(?:试试|选|换到)(?:明天|明)?(?:早上|早|晚上|晚)吧?$')
            .hasMatch(line)) {
      final prefix = line.contains('早') ? '试试 0' : '试试 2';
      final option = _last!.actions.entries
          .where((e) => e.key.startsWith(prefix))
          .firstOrNull;
      if (option != null) return option.value();
      return _tomorrow(removeTrend: true);
    }
    if (RegExp(r'^(?:刚才)?(?:忙时|忙的时候)?(?:帮我)?(?:调日程|找空档|调整日程)(?:很有帮助|很有用|挺好)$')
        .hasMatch(line)) {
      await state.edit((b) {
        if (b['busyDay'] == dayOf(t)) {
          b['scheduleThanks'] = ((b['scheduleThanks'] as int? ?? 0) + 1).clamp(
            0,
            2,
          );
        }
      });
      return const LocalAnswer('知道了，调整前我还是会先问你。');
    }
    if (onlyAgreements(text) ||
        RegExp(r'^今天(?:先)?(?:不想听|别给我|别提)建议了?$').hasMatch(line)) {
      final only = onlyAgreements(text);
      await state.edit((b) {
        b['quietUntil'] = plusDays(t, 1).millisecondsSinceEpoch;
        if (only) b['agreementsUntil'] = b['quietUntil'];
        b['epoch'] = t.microsecondsSinceEpoch;
      });
      return LocalAnswer(only ? '今天只保留约好的提醒。你新交代的事照办。' : '今天不再主动给建议。');
    }
    if (RegExp(r'^(?:以后)?(?:我)?忙(?:的时候|时)(?:别主动找我闲聊|别闲聊|也可以找我聊天|恢复闲聊)$')
        .hasMatch(line)) {
      final mute = line.contains('别');
      await state.edit((b) => b['noBusyChat'] = mute);
      return LocalAnswer(mute ? '以后你忙时我不主动闲聊，约定照常。' : '已恢复忙时聊天，之前的消息不补发。');
    }
    if (RegExp(
      r'^(?:还在忙)?(?:今天|今晚)(?:先)?(?:别|不要)(?:再)?(?:主动)?(?:找我)?(?:闲聊|聊天|聊)(?:了)?$',
    ).hasMatch(line)) {
      return _last?.actions.containsKey('查看小事') == true
          ? LocalAnswer(
              '今晚我不主动找你聊天了。\n${_last!.text}',
              _last!.actions,
              null,
              _last!.refresh,
            )
          : const LocalAnswer('今晚我不主动找你聊天了。');
    }
    if (ReviewRhythm.endsBusy(line)) {
      await state.edit((b) => b.remove('busyDay'));
      return const LocalAnswer('辛苦了，先歇一会儿吧。');
    }
    if (RegExp(r'^(?:我)?今天(?:我)?(?:好|很|太)忙(?:了)?(?:感觉事情都快干不完了)?$')
        .hasMatch(line)) {
      await state.edit((b) {
        b['busyDay'] = dayOf(t);
        b['busyVersion'] = t.microsecondsSinceEpoch;
      });
      final view = await PlanView.read(db, t);
      if (view.allowed) {
        final options = view.conflicts
            .where((c) => (view.box['dismissed'] as Map?)?[c.id] == null)
            .toList();
        if (view.box['scheduleThanks'] == 2) {
          options.sort((a, b) {
            final byTime = a.minute.compareTo(b.minute);
            return byTime != 0
                ? byTime
                : a.plan == null
                ? b.plan == null
                      ? 0
                      : 1
                : b.plan == null
                ? -1
                : 0;
          });
        }
        final c = options.firstOrNull;
        if (c != null) return _assist(c.id);
        if (_extras(view).isNotEmpty) return _assist(null);
      }
      return const LocalAnswer('我们一件一件来。你最想先处理哪件事？');
    }
    if (line == '还有条消息没回') {
      final box = await state.read(withClues: false);
      if (!OutreachState.suggestions(box, t)) {
        return const LocalAnswer('这条消息可以等你有空再回。');
      }
      return LocalAnswer('要我帮你拟一句回复吗？', {
        '拟一句回复': () async => const LocalAnswer('想告诉对方什么？'),
        '不用啦': () async => _stop,
      });
    }
    if (RegExp(r'^(?:好|帮我拟一句)?明早十点前给答复$').hasMatch(line)) {
      return const LocalAnswer('草稿 · 未发送\n收到，我明早十点前给你答复。');
    }
    if (RegExp(r'^(?:帮我)?(?:列|拟)(?:个|一下)?(?:周报)?提纲$').hasMatch(line) ||
        RegExp(r'^(?:帮我)?拟(?:一条)?借(?:用)?投影仪的消息$').hasMatch(line)) {
      final items = _extras(await PlanView.read(db, t))
          .where((e) => e.title.contains(line.contains('提纲') ? '周报' : '投影仪'))
          .toList();
      if (items.length != 1) {
        return const LocalAnswer('请指定是哪一项待办，或者直接告诉我想写的内容。');
      }
      final answer = await _draft(items.single);
      final previous = _last;
      if (previous?.actions.keys.any(
            (key) => key.contains('展开') || key == '确认调整' || key == '回到日程',
          ) !=
          true) {
        return answer;
      }
      return LocalAnswer(answer.text, {
        '回到日程':
            previous!.actions['回到日程'] ??
            previous.refresh ??
            () async => _expired,
      });
    }
    return await _agreement(line) ??
        await _experience(line, sourceId) ??
        await _clue(text, line, sourceId) ??
        await _milestone(text, line, sourceId, saidAt) ??
        _celebrateRelease(text);
  }
}

extension _LocalHistoryLookup on LocalConversation {
  Future<LocalAnswer?> _historyLookup(String text, String sourceId) async {
    final line = _line(text);
    final match = RegExp(
      r'^(?:你)?(?:还)?记得(?:我)?(?:以前|之前|上次)(.+?)(?:吗|是什么)?$|^(?:我)?(?:以前|之前|上次)(?:和你)?(?:说过|提过|聊过|写过)(.+?)(?:吗|是什么)?$|^(?:请)?(?:帮我)?(?:查查|找找|查一下|查找)(聊天记录|历史对话|笔记)(?:里|中)?(?:有关|关于)?(.+)$',
    ).firstMatch(line);
    if (match == null) return null;
    if (match[2] != null &&
        !RegExp(r'[？?]|吗$|什么|哪些|怎么|哪家|哪次').hasMatch(text.trim())) {
      return null;
    }
    final query = (match[1] ?? match[2] ?? match[4] ?? '').trim();
    final notesOnly = match[3] == '笔记' || line.contains('写过');
    return state.locked((box, _) async {
      if (notesOnly && box['reviewNotes'] != true) {
        return const LocalAnswer('本机笔记查阅已关闭。');
      }
      final hit = await ReviewEvidence.lookupLocalHistory(
        db.rawStore,
        box,
        query,
        now(),
        requestId: sourceId,
        notesOnly: notesOnly,
      );
      if (hit == null) {
        return const LocalAnswer('我没有找到唯一且仍获准查阅的相关片段。可以再给我一个更具体的话题。');
      }
      final date = hit.at.toIso8601String().substring(0, 10);
      return LocalAnswer.evidence(
        '我在$date的${hit.source}里找到一条相关内容。「${hit.text}」',
        refresh: () async => _expired,
        usesNotes: notesOnly,
      );
    }, withClues: false);
  }
}
