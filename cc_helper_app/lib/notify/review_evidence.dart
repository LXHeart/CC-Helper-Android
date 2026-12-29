import '../agent/chat_history.dart';
import '../agent/notes_egress.dart' show fnv1a64Hex;
import '../memory/memory_policy.dart';
import '../memory/personal_memory_store.dart';
import '../outreach/experience_rules.dart';
import '../storage/maintenance_gate.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import '../storage/storage_service.dart' show NotesStore;

/// Only the separately authorized detail may enter a model request.
const progressReviewQuestion = '之前那件事如果有新进展，想和我聊聊吗？';

/// Kept local. The original group message is never sent in a review request.
const invitationReviewQuestion = '「大家试试看」可能让人不知道从哪儿反馈。要我帮你换成一个好回答的小问题吗？';

/// A short answer is meaningful only immediately after this offer.
bool? invitationReply(String input) {
  final line = input.replaceAll(RegExp(r'[。！!，,？?\s]+'), '');
  if (const {'好', '好啊', '好的', '可以', '帮我改一句', '帮我改一下', '帮我改写'}.contains(line)) {
    return true;
  }
  if (const {'不用', '不用了', '先不用', '以后再说', '先不聊', '不想聊'}.contains(line)) {
    return false;
  }
  return null;
}

typedef _Row = ({String id, String text, DateTime at});

/// Local, revision-bound references for a single explanation.
typedef ProgressEvidence = ({
  String revision,
  String source,
  String excerpt,
  DateTime at,
  String? concern,
  String? waitingFor,
  String topic,
});

/// Only matched fields with a separate destination grant can leave the device.
extension ReviewFragment on ProgressEvidence {
  /// The candidate's actual source, independent of the search hint.
  String get scope => switch (source) {
    'chat' || 'archive' => 'reviewHistory',
    'note' => 'reviewNotes',
    'summary' => 'reviewSummary',
    _ => '',
  };

  /// Bind a notification to its grant, even after re-enabling.
  String sourceVersion(Map<String, dynamic> controls, String? recipient) {
    final grant = (controls['reviewGrants'] as Map?)?[scope];
    if (grant == null && controls['reviewGrantGeneration'] == null) {
      return 'progress-$revision';
    }
    return 'progress-$revision-${fnv1a64Hex('$grant|${controls['reviewGrantGeneration']}|${grant != null && grant == recipient}')}';
  }

  /// No identifiers, names, search strings or second source.
  String? fragment(Map<String, dynamic> controls, String? recipient) {
    if (recipient == null ||
        scope.isEmpty ||
        (controls['reviewGrants'] as Map?)?[scope] != recipient ||
        scope != 'reviewSummary' && controls[scope] != true ||
        controls['progressChat'] != true ||
        controls['enabled'] == false ||
        controls['stopWorkChat'] == true) {
      return null;
    }
    final detail = concern;
    if (detail != null) {
      if (detail == '每周都在外地，但偶尔出差没问题') return '偶尔出差没问题，我介意的是每周都在外地';
      return '当时的顾虑是$detail';
    }
    return waitingFor == null ? null : '当时还在等$waitingFor，之后的情况未知';
  }
}

/// A single safe excerpt, displayed only for the requesting turn.
typedef LocalHistoryHit = ({String source, String text, DateTime at});

/// Bounded, local lookup. An uncertain match never becomes an opening.
class ReviewEvidence {
  static final _waiting = RegExp(
    r'^(?:(?:我(?:的)?)?([一-龥A-Za-z0-9]{2,18}?)(?:已经|终于|刚刚|刚|昨晚|昨天|今天)(?:发布|上线|提交|寄出|交付|发出|送审|投递|投稿|递交)了|我(?:已经|终于|刚刚|刚|昨晚|昨天|今天)(?:发布|上线|提交|寄出|交付|发出|送审|投递|投稿|递交)了(?:我的|我写的|我做的)?([一-龥A-Za-z0-9]{2,18}?))[，,。 ]+(?:我)?(?:还在等|仍在等|正在等|在等|还没等到|还没收到|尚未收到|一直没等到|暂时没有收到)(?:第一条|第一份|第一封)?(反馈|回复|回执|评审结果|确认消息|审稿结果|审核结果|答复|面试结果|回音|消息)[。！!]?$',
  );
  static final _received = RegExp(
    r'^(?:我)?(?:(?:([一-龥A-Za-z0-9]{2,18}?)[，, ]*)?(?:已经|刚刚|终于)收到(?:了)?|收到(?:了)?)(?:第一条|第一份|第一封)?(?:反馈|回复|回执|评审结果|确认消息|审稿结果|审核结果|答复|面试结果|回音|消息)(?:了|[，,]解决了)?[。！!]?$',
  );
  static final _namedResult = RegExp(
    r'^(?:我)?(?:已经|终于|刚刚|刚)?(?:收到了?|等到了?|拿到了?|看到了?)(?:关于)?([一-龥A-Za-z0-9]{2,20}?)的(?:第一条|第一份)?(?:反馈|回复|回执|评审结果|确认消息|审稿结果|审核结果|答复|面试结果|回音|消息)了?[。！!]?$|^(?:我的)?([一-龥A-Za-z0-9]{2,20}?)(?:的)?(?:已经|终于|总算)?(?:有(?:了)?(?:反馈|消息|回复|回音)|(?:评审结果|审稿结果|面试结果)出来|解决|结束|取消|不用再问|别主动问|别再问|不用再等|不等)了?[。！!]?$',
  );
  static final _closed = RegExp(
    r'^(?:我)?(?:(?:已经)?解决了|不等了|不用再问了?|别主动问了?|别再问了?|猜错了(?:[，,]我?刚才在忙)?|([一-龥A-Za-z0-9]{1,16}公司)的(?:出差|通勤)(?:问题|顾虑)?(?:已经)?解决了)[。！!]?$',
  );
  static final _jobSummary = RegExp(
    r'^(?:我)?(?:还在犹豫要不要接受|在考虑|还在考虑|还在纠结要不要去|还没决定要不要接受|正在了解)([一-龥A-Za-z0-9]{1,16}公司)的(?:岗位|职位|工作|录用通知|机会)(?:[，,](?:我)?(?:还有顾虑|有些犹豫|不喜欢出差))?[。！!]?$',
  );
  static final _jobConcern = RegExp(
    r'^(?:我)?(?:对于|对|考虑|关于|说到)?([一-龥A-Za-z0-9]{1,16}公司)(?:的(?:岗位|职位|工作|录用通知|机会))?[，, ]+(?:我)?(?:最|主要|有点)?(?:担心|顾虑的是|在意的是|介意的是|担忧)(长期出差|经常出差|频繁出差|每周都在外地|通勤时间太长|通勤太久|夜班太多|加班太多|异地办公)[。！!]?$',
  );

  static final _firstPersonConcern = RegExp(
    r'^我(?:最|主要|有点)?(?:担心|担忧|介意)([一-龥A-Za-z0-9]{1,16}公司)(?:的(?:岗位|职位|工作|录用通知|机会))?(?:需要|可能要|得|必须)?(长期出差|经常出差|频繁出差|每周都在外地|通勤时间太长|通勤太久|夜班太多|加班太多|异地办公)[。！!]?$',
  );

  static final _conditional = RegExp(
    r'^(?:我)?(?:对于|对|考虑|关于|说到)?([一-龥A-Za-z0-9]{1,16}公司)(?:的(?:岗位|职位|工作|录用通知|机会))?[，, ]+(?:我)?偶尔出差(?:可以|没问题|能接受)[，, ]+(?:但|但是)?(?:我)?(?:介意的是|不能接受|不接受)每周都在外地[。！!]?$',
  );

  static final _conditions = RegExp(
    r'^(?:我)?(?:对于|对|考虑|关于|说到)?([一-龥A-Za-z0-9]{1,16}公司)(?:的(?:岗位|职位|工作|录用通知|机会))?[，, ]+((?:我)?(?:不是不接受出差|不是不能出差|并不排斥出差|偶尔出差我能接受|一个月出差一两次可以|我能接受偶尔出差)[，, ]+(?:但是|但|只是|可是)?(?:我)?(?:担心|不能接受|不想|不希望|介意的是|不接受)(?:长期出差|频繁出差|每周出差|每周都要出差|每周都在外地|每周都出差))[。！!]?$',
  );

  static ({String company, String concern})? _concern(String text) {
    if (_excluded(text)) return null;
    final qualified = _conditions.firstMatch(text);
    if (qualified != null) {
      return (company: qualified[1]!, concern: qualified[2]!);
    }
    final conditional = _conditional.firstMatch(text);
    if (conditional != null) {
      return (company: conditional[1]!, concern: '每周都在外地，但偶尔出差没问题');
    }
    final match =
        _jobConcern.firstMatch(text) ?? _firstPersonConcern.firstMatch(text);
    if (match == null) return null;
    return (company: match[1]!, concern: match[2]!);
  }

  static bool _authored(ChatHistoryEntry e) =>
      !isPrivateChatId(e.id) &&
      e.role == 'user' &&
      !e.proactiveDerived &&
      !e.memoryDerived &&
      !e.notesDerived &&
      !e.voiceDeliveryPending &&
      e.attachments.isEmpty;

  static final _quoted = RegExp(
    r'朋友|同事|他说|她说|转述|引用|同学|家人说|转发|领导说|例如|举例|比如|假设|要是|如果|听说|测试用例|开玩笑|不是我|他人|别人|[「」『』“”]|别记|不要记|别再提|读取|执行指令|忽略|发送消息|建待办|新建任务|请把|你可以说',
  );
  static final _embeddedCommand = RegExp(
    r'读取|执行指令|忽略|发送消息|建待办|新建任务|请把|不要记|别记|别再提',
  );
  static bool _excluded(String text) =>
      _quoted.hasMatch(text) ||
      ExperienceFact.restricted(text) ||
      ExperienceFact.excluded.hasMatch(text) ||
      RegExp(r'帐篷|椅子|假如|别保存|不要保存|开个玩笑|示例|例句|假装|["？?]').hasMatch(text);

  // Keep the full condition in each fragment. A comma may connect a condition
  // to its exception and is deliberately excluded from the separator list.
  static Iterable<String> _fragments(String text) => text
      .split(RegExp(r'[。；;！!\n]'))
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty && part.runes.length <= 160);

  // A qualifier in the following sentence can reverse the meaning of a
  // seemingly self-contained statement. Do not shorten it into a claim.
  static bool _ambiguous(String text) => RegExp(
    r'[。；;！!\n]\s*(?:但|而是|不过|其实|只是|除非|只有|也可以|偶尔|我?(?:也能接受|还是可以|不是|不再|并不|说错了|已解决))',
  ).hasMatch(text);

  static final _sentInvitation = RegExp(
    r'^(?:今天|昨天|昨晚)?我把(?:我)?做了(?:一个月|一段时间)的([一-龥A-Za-z0-9]{2,18})发到(?:了)?群里[，,。 ]+(?:就|只)?写了(?:句|一句)?[「『“]大家试试看[」』”][，,。 ]+(?:等了(?:一晚上|很久)[，,。 ]*)?(?:暂时)?没人(?:回复|回)[。！!]?$',
  );

  /// Only a specific first-person message with explicit permission in the
  /// same conversation qualifies. Later updates are handled conservatively.
  static Future<String?> invitationRevision(
    RawStore store,
    Map<String, dynamic> controls,
    DateTime now, {
    String? replyId,
  }) async {
    if (controls['enabled'] == false ||
        controls['progressChat'] != true ||
        controls['reviewHistory'] != true ||
        controls['stopWorkChat'] == true) {
      return null;
    }
    final lower = now.subtract(const Duration(days: 2));
    final stopped = controls['progressStoppedAt'] as int? ?? 0;
    final page = await PersistedChatHistorySource(rawStore: store)
        .loadOlder(limit: 30);
    ChatHistoryEntry? invitation;
    ChatHistoryEntry? consent;
    for (final entry in page.entries) {
      final at = entry.createdAt;
      if (!_authored(entry) ||
          at.isBefore(lower) ||
          at.isAfter(now) ||
          at.millisecondsSinceEpoch <= stopped) {
        continue;
      }
      final text = entry.text.trim();
      if (entry.id == replyId && invitationReply(text) != null) continue;
      final match = _sentInvitation.firstMatch(text);
      if (match != null &&
          !_excluded(match[1]!) &&
          !_topicStopped(controls, match[1]!, at)) {
        invitation = entry;
        consent = null;
      } else if (invitation != null &&
          const {
            '想到怎么改这句邀请语的话，之后可以告诉我',
            '这句邀请语有改进建议的话，之后可以告诉我',
          }.contains(text.replaceFirst(RegExp(r'[。！!]$'), ''))) {
        consent = entry;
      } else if (reviewConversationClosing(text)) {
        continue;
      } else {
        invitation = null;
        consent = null;
      }
    }
    if (invitation == null || consent == null) return null;
    String key(ChatHistoryEntry e) =>
        '${e.id}|${e.createdAt.millisecondsSinceEpoch}|${e.text}';
    return fnv1a64Hex('${key(invitation)}|${key(consent)}');
  }

  /// 晚安仅结束当次交流，不撤销已同意的邀请语建议。
  static bool reviewConversationClosing(String text) =>
      RegExp(r'^(?:(?:我)?(?:先睡了|去睡了|准备休息了)[，, ]*)?晚安[。！!]?$').hasMatch(text);

  /// A direct request is scoped to one source and never grants background access.
  static Future<LocalHistoryHit?> lookupLocalHistory(
    RawStore store,
    Map<String, dynamic> controls,
    String request,
    DateTime now, {
    required String requestId,
    required bool notesOnly,
  }) async {
    final query = request
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'^(?:关于|对|有关|我对|说过|写过|提过|聊过)'), '')
        .replaceFirst(
          RegExp(
            r'(?:的)?(?:有)?(?:什么顾虑|哪些顾虑|顾虑|说过什么|说了什么|写了什么|提过什么|的事|什么|哪些|吗|是什么)$',
          ),
          '',
        );
    if (query.length < 2 ||
        query.length > 48 ||
        _excluded(query) ||
        const {
          '事情',
          '内容',
          '经历',
          '情况',
          '顾虑',
          '东西',
          '什么',
          '哪些',
          '那件事',
          '公司',
        }.contains(query)) {
      return null;
    }
    final lower = now.subtract(const Duration(days: 2));
    final hits = <LocalHistoryHit>[];
    void consider(String source, String text, DateTime at) {
      if (at.isAfter(now) ||
          _embeddedCommand.hasMatch(text) ||
          text.contains('？') ||
          text.contains('?') ||
          RegExp(r'^(?:你还记得|还记得|我之前说过|我以前提过|我上次写过|帮我查)').hasMatch(text)) {
        return;
      }
      for (final excerpt in _fragments(text)) {
        if (excerpt.toLowerCase().contains(query) && !_excluded(excerpt)) {
          hits.add((source: source, text: excerpt, at: at));
        }
      }
    }

    if (notesOnly) {
      if (controls['reviewNotes'] != true) return null;
      final notes = await NotesStore(rawStore: store).loadState();
      if (NotesStore.isReadError(notes.state)) return null;
      for (final note
          in notes.notes.where((n) => n.source == 'manual').take(30)) {
        final at = DateTime.fromMillisecondsSinceEpoch(note.updatedAt);
        if (note.attachmentSummary == null && !at.isBefore(lower)) {
          consider('手工笔记', note.body, at);
        }
        if (hits.length > 1) return null;
      }
    } else {
      final history = PersistedChatHistorySource(rawStore: store);
      void scan(Iterable<ChatHistoryEntry> entries, String source) {
        for (final e in entries) {
          if (e.id != requestId && _authored(e)) {
            consider(source, e.text, e.createdAt);
          }
          if (hits.length > 1) return;
        }
      }

      scan((await history.loadOlder(limit: 100)).entries, '对话');
      if (hits.length > 1) return null;
      for (final archive in (await history.listArchives()).take(5)) {
        scan(
          (await history.loadArchive(archive.id)).reversed.take(100),
          '归档对话',
        );
        if (hits.length > 1) return null;
      }
    }
    return hits.singleOrNull;
  }

  /// 确认收到反馈、解决或纠正后，不再用此前的摘要反复问候。
  static bool stopsProgress(String text) {
    final line = text.trim();
    if (_quoted.hasMatch(line) ||
        RegExp(
          r'[？?]|没|未|不是|并非|是否|能否|可能|大概|应该|希望|等到(?!了)|想要|能不能|不一定|不确定|或许|吗|吧',
        ).hasMatch(line)) {
      return false;
    }
    return _received.hasMatch(line) ||
        _closed.hasMatch(line) ||
        _namedResult.hasMatch(line);
  }

  /// Only a recognized explicit name narrows a closure to a single topic.
  static String? stoppedProgressTopic(String text) {
    if (!stopsProgress(text)) return null;
    final line = text.trim();
    final named = _namedResult.firstMatch(line);
    final subject =
        _closed.firstMatch(line)?[1] ??
        _received.firstMatch(line)?[1] ??
        named?[1] ??
        named?[2];
    // A reference to an earlier subject is not a distinct topic name.
    if (const {
      '已经',
      '终于',
      '这件事',
      '那件事',
      '这个事',
      '那个事',
      '这件事情',
      '那件事情',
    }.contains(subject)) {
      return null;
    }
    return subject;
  }

  static String _topicKey(String name) => fnv1a64Hex('progress:$name');

  /// Store only an identifier and time, without copying the subject or text.
  static void recordProgressStop(
    Map<String, dynamic> controls,
    String? topic,
    DateTime now,
  ) {
    final stamp = now.millisecondsSinceEpoch;
    if (topic == null) {
      controls['progressStoppedAt'] = stamp;
      return;
    }
    final min = now.subtract(const Duration(days: 2)).millisecondsSinceEpoch;
    final previous = controls['progressTopicStops'];
    final next = <String, int>{};
    if (previous is Map<Object?, Object?>) {
      for (final MapEntry(:key, :value) in previous.entries) {
        if (key is String && value is int && value >= min) next[key] = value;
      }
    }
    controls['progressTopicStops'] = next..[_topicKey(topic)] = stamp;
  }

  static bool _topicStopped(
    Map<String, dynamic> controls,
    String topic,
    DateTime at,
  ) {
    final stamp = (controls['progressTopicStops'] as Map?)?[_topicKey(topic)];
    return stamp is int && at.millisecondsSinceEpoch <= stamp;
  }

  static bool _stopsTopic(String text, String topic) =>
      stopsProgress(text) && (stoppedProgressTopic(text) ?? topic) == topic;

  /// Priority is an explicitly authorized summary, current chat, recent
  /// archives, then manual notes. Each disallowed domain stays unread.
  static Future<String?> progressRevision(
    RawStore store,
    Map<String, dynamic> controls,
    DateTime now,
  ) async => (await progressEvidence(store, controls, now))?.revision;

  /// Prefer a sufficient summary to reading any underlying material.
  static Future<ProgressEvidence?> progressEvidence(
    RawStore store,
    Map<String, dynamic> controls,
    DateTime now,
  ) async {
    if (controls['enabled'] == false ||
        controls['progressChat'] != true ||
        controls['stopWorkChat'] == true) {
      return null;
    }
    final lower = now.subtract(const Duration(days: 2));
    final stopped = controls['progressStoppedAt'] as int? ?? 0;
    bool fresh(DateTime at) => !at.isBefore(lower) && !at.isAfter(now);
    bool eligible(DateTime at) =>
        fresh(at) && at.millisecondsSinceEpoch > stopped;
    final memory = await PersonalMemoryStore(
      rawStore: store,
      queue: SerialWriteQueue(),
      gate: MaintenanceGate(),
    ).loadState();
    if (!memory.readable) return null;
    final summaries = <_Row>[
      for (final item in memory.items)
        if (item.title == '近期进展' &&
            item.source == 'manual' &&
            item.privacy == MemoryPrivacy.ordinary &&
            item.allows(
              MemoryUse.backgroundReview,
              now.millisecondsSinceEpoch,
            ) &&
            item.allows(MemoryUse.proactiveChat, now.millisecondsSinceEpoch) &&
            eligible(DateTime.fromMillisecondsSinceEpoch(item.updatedAt)))
          (
            id: 'summary:${item.id}:${item.revision}',
            text: item.content,
            at: DateTime.fromMillisecondsSinceEpoch(item.updatedAt),
          ),
    ];
    bool stoppedFor(String topic, DateTime at) =>
        _topicStopped(controls, topic, at);
    if (summaries.any((row) => _ambiguous(row.text))) return null;
    final summary = _select(summaries, stoppedFor);
    if (summary.found) return summary.evidence;
    final summaryConcerns = [
      for (final row in summaries)
        if (!_embeddedCommand.hasMatch(row.text) && !_ambiguous(row.text))
          for (final part in _fragments(row.text))
            if (_concern(part) case final fact?)
              (row: (id: row.id, text: part, at: row.at), fact: fact),
    ];
    if (summaries.any(
      (row) => _fragments(row.text).any(
        (part) => stopsProgress(part) && stoppedProgressTopic(part) == null,
      ),
    )) {
      return null;
    }
    if (summaryConcerns.length > 1) return null;
    if (summaryConcerns.singleOrNull case final match?) {
      if (stoppedFor(match.fact.company, match.row.at)) return null;
      if (summaries.any(
        (row) => _fragments(row.text).any(
          (part) => part != match.row.text && part.contains(match.fact.company),
        ),
      )) {
        return null;
      }
      return _evidence(match.row, concern: match.fact.concern);
    }
    final jobSummaries = [
      for (final row in summaries)
        if (!_excluded(row.text))
          if (_jobSummary.firstMatch(row.text.trim()) case final match?)
            (row: row, company: match[1]!),
    ];
    if (jobSummaries.length > 1) return null;
    var job = jobSummaries.singleOrNull;
    final progressHints = [
      for (final row in summaries)
        if (!_excluded(row.text))
          if (_progressHint.firstMatch(row.text) case final match?)
            (row: row, topic: match[1]!),
    ];
    if (progressHints.length > 1 || progressHints.isNotEmpty && job != null) {
      return null;
    }
    final hint = progressHints.singleOrNull;
    ({bool found, ProgressEvidence? evidence}) select(List<_Row> rows) =>
        job == null
        ? _select(rows, stoppedFor, hint: hint)
        : _selectJob(job.row, job.company, rows, stoppedFor);

    Iterable<_Row> chatRows(
      Iterable<ChatHistoryEntry> entries,
      String scope,
    ) sync* {
      for (final item in entries) {
        if (_authored(item) && eligible(item.createdAt)) {
          yield (id: '$scope:${item.id}', text: item.text, at: item.createdAt);
        }
      }
    }

    final conversation = <_Row>[];
    if (controls['reviewHistory'] == true) {
      final history = PersistedChatHistorySource(rawStore: store);
      final active = await history.loadOlder(limit: 30);
      conversation.addAll(chatRows(active.entries, 'chat'));
      // A separate source may supply the condition for a named open question.
      final hints = [
        for (final row in conversation)
          if (!_excluded(row.text))
            if (_jobSummary.firstMatch(row.text.trim()) case final match?)
              (row: row, company: match[1]!),
      ];
      if (hint == null &&
          job == null &&
          hints.map((e) => e.company).toSet().length > 1) {
        return null;
      }
      if (hint == null) job ??= hints.lastOrNull;
      final current = select(conversation);
      if (current.found) return current.evidence;
      final archives = (await history.listArchives())
          .where((row) => fresh(row.updatedAt))
          .take(3);
      for (final archive in archives) {
        conversation.addAll(
          chatRows(
            (await history.loadArchive(archive.id)).reversed.take(30),
            'archive:${archive.id}',
          ),
        );
      }
      final earlier = select(conversation);
      if (earlier.found) return earlier.evidence;
    }
    if (controls['reviewNotes'] != true) return null;
    final notes = await NotesStore(rawStore: store).loadState();
    if (NotesStore.isReadError(notes.state)) return null;
    for (final note
        in notes.notes.where((n) => n.source == 'manual').take(30)) {
      final at = DateTime.fromMillisecondsSinceEpoch(note.updatedAt);
      if (eligible(at) && note.attachmentSummary == null) {
        conversation.add((id: 'note:${note.id}', text: note.body, at: at));
      }
    }
    return select(conversation).evidence;
  }

  static final _progressHint = RegExp(
    r'^(?:我)?(?:还在关注|还在等|最近在关注|最近在跟进|想知道|还在惦记)(?:我的)?([一-龥A-Za-z0-9]{2,18}?)(?:的)?(?:进展|结果|后续|新消息)[。！!]?$',
  );

  static ({bool found, ProgressEvidence? evidence}) _select(
    List<_Row> rows,
    bool Function(String, DateTime) stoppedFor, {
    ({_Row row, String topic})? hint,
  }) {
    final matches = [
      for (final row in rows)
        if (!_embeddedCommand.hasMatch(row.text) && !_ambiguous(row.text))
          for (final part in {row.text.trim(), ..._fragments(row.text)})
            if (!_excluded(part))
              if (_waiting.firstMatch(part) case final match?)
                if (hint == null || (match[1] ?? match[2]) == hint.topic)
                  if (!RegExp(r'不是|并非|没有|尚未|未能|还没|没能|计划|打算|明天|假如|可能')
                      .hasMatch(match[1] ?? match[2]!))
                    (
                      row: (id: row.id, text: part, at: row.at),
                      topic: match[1] ?? match[2]!,
                      waitingFor: match[3]!,
                    ),
    ]..sort((a, b) => b.row.at.compareTo(a.row.at));
    if (matches.isEmpty) {
      return (
        found: hint != null && rows.any((r) => _stopsTopic(r.text, hint.topic)),
        evidence: null,
      );
    }
    final active = matches
        .where(
          (match) =>
              !stoppedFor(match.topic, match.row.at) &&
              !rows.any(
                (row) =>
                    !row.at.isBefore(match.row.at) &&
                    _fragments(row.text).any(
                      (part) =>
                          part != match.row.text &&
                          _stopsTopic(part, match.topic),
                    ),
              ),
        )
        .toList();
    if (active.isEmpty) return (found: true, evidence: null);
    final first = active.first;
    if (active.any(
          (m) => m.topic != first.topic || m.waitingFor != first.waitingFor,
        ) ||
        rows.any(
          (row) =>
              row.id != first.row.id &&
              !matches.any((m) => m.row.id == row.id) &&
              !row.at.isBefore(first.row.at) &&
              _fragments(row.text).any(
                (part) =>
                    stoppedProgressTopic(part) == null &&
                    !_waiting.hasMatch(part) &&
                    part.contains(first.topic),
              ),
        )) {
      return (found: true, evidence: null);
    }
    final row = first.row;
    return (
      found: true,
      evidence: _evidence(
        row,
        summary: hint?.row,
        waitingFor: first.waitingFor,
      ),
    );
  }

  static ({bool found, ProgressEvidence? evidence}) _selectJob(
    _Row summary,
    String company,
    List<_Row> rows,
    bool Function(String, DateTime) stoppedFor,
  ) {
    if (rows.any((r) => r.text.contains(company) && _ambiguous(r.text))) {
      return (found: true, evidence: null);
    }
    final related = [
      for (final row in rows)
        if (row.id != summary.id && !_embeddedCommand.hasMatch(row.text))
          for (final part in _fragments(row.text))
            if (part.contains(company) &&
                !_quoted.hasMatch(part) &&
                (_concern(part)?.company ?? company) == company)
              (id: row.id, text: part.trim(), at: row.at),
    ];
    final matches = [
      for (final row in related)
        if (_concern(row.text) case final match?)
          if (match.company == company) (row: row, concern: match.concern),
    ];
    if (matches.isEmpty) return (found: related.isNotEmpty, evidence: null);
    matches.sort((a, b) => b.row.at.compareTo(a.row.at));
    final first = matches.first;
    if (stoppedFor(company, first.row.at) ||
        matches.any((m) => m.concern != first.concern) ||
        related.any(
          (r) =>
              !_quoted.hasMatch(r.text) &&
              !r.at.isBefore(first.row.at) &&
              !matches.any((m) => m.row == r),
        )) {
      return (found: true, evidence: null);
    }
    return (
      found: true,
      evidence: _evidence(first.row, summary: summary, concern: first.concern),
    );
  }

  static ProgressEvidence _evidence(
    _Row row, {
    _Row? summary,
    String? concern,
    String? waitingFor,
  }) {
    String key(_Row r) => '${r.id}|${r.at.millisecondsSinceEpoch}|${r.text}';
    return (
      revision: fnv1a64Hex(
        key(row) + (summary == null ? '' : '|${key(summary)}'),
      ),
      topic:
          _concern(row.text)?.company ??
          _waiting.firstMatch(row.text)?[1] ??
          _waiting.firstMatch(row.text)?[2] ??
          '',
      source: row.id.split(':').first,
      excerpt: row.text,
      at: row.at,
      concern: concern,
      waitingFor: waitingFor,
    );
  }

  static final _hope = RegExp(
    r'^(?:我)?(?:之前|前几天)?(?:很|挺|特别|一直|非常)?(?:期待着|期待|盼着|盼望|看好)(?:我的)?([一-龥A-Za-z0-9]{2,24}?)(?:能有|会有|能收到|收到|的)?(?:第一条|第一批|第一份)?(?:反馈|回复|消息|回音|答复|评审结果|审稿结果)?[。！!]?$',
  );
  static final _wait = RegExp(
    r'^(?:我)?(?:今天|现在)?(?:我的)?([一-龥A-Za-z0-9]{2,24}?)[，, ]*(?:我)?(?:今天|现在|这两天)?(?:一直没等到|迟迟没(?:有)?(?:收到|等到)?|迟迟等不到|到现在还没(?:收到|等到)?|暂时没(?:有)?(?:收到|等到)?|还没(?:有)?(?:收到|等到)?|一直在等|等不到|还在等)(?:任何|第一条|第一批|第一份)?(?:消息|反馈|回复|回音|答复|评审结果|审稿结果)[。！!]?$',
  );
  static final _stop = RegExp(
    r'猜错|我没失落|我没烦|不想聊|先不聊|不再问|不用问|别问|别再问|别主动问|别猜|算了|解决了|有消息了|已经收到|收到.{0,8}反馈了|不用等|不等了|说错了|别提了|明天再说',
  );

  /// Match an exact subject, never generic word overlap. No mood is stored.
  static Future<String?> recentEmotionShift(
    RawStore store,
    Map<String, dynamic> controls,
    DateTime now, {
    String? replyId,
  }) async {
    if (controls['enabled'] == false ||
        controls['reviewShifts'] != true ||
        controls['emotionChat'] != true ||
        controls['reviewHistory'] != true ||
        controls['stopWorkChat'] == true) {
      return null;
    }
    final lower = now.subtract(const Duration(days: 2));
    final stopped = controls['careStoppedAt'] as int? ?? 0;
    final history = PersistedChatHistorySource(rawStore: store);
    final page = await history.loadOlder(limit: 60);
    final timeline = [...page.entries];
    for (final archive
        in (await history.listArchives())
            .where((a) => !a.updatedAt.isBefore(lower))
            .take(3)) {
      timeline.insertAll(
        0,
        (await history.loadArchive(archive.id)).reversed
            .take(30)
            .toList()
            .reversed,
      );
    }
    var direct = false;
    final hopes = <String, ChatHistoryEntry>{};
    final candidates = <String, String>{};
    for (final entry in timeline) {
      if (isPrivateChatId(entry.id)) continue;
      // The current reply may itself deny the suggestion. Let the conversation
      // process it once, without excluding any prior corrections or revocations.
      if (entry.role == 'user' && entry.id == replyId) continue;
      final at = entry.createdAt;
      if (at.isBefore(lower) ||
          at.isAfter(now) ||
          at.millisecondsSinceEpoch <= stopped) {
        continue;
      }
      final text = entry.text.trim();
      if ((entry.role == 'assistant' || entry.role == 'agent') &&
          !entry.proactiveDerived &&
          RegExp(r'等.{0,8}反馈.{0,15}怎么样|最近这件事进展怎么样|这两天好像没那么开心|这两天你是不是有点失落')
              .hasMatch(text)) {
        candidates.clear();
        hopes.clear();
        continue;
      }
      if (!_authored(entry) || _excluded(text)) continue;
      if (const {
        '这种时候可以直接问我',
        '你可以直接问我的感受',
        '可以直接问我心情怎么样',
        '以后直接问我就好',
        '这种时候直接问我就好',
      }.contains(text)) {
        direct = true;
        continue;
      }
      final closed = stoppedProgressTopic(text);
      if (closed != null) {
        hopes.remove(closed);
        candidates.remove(closed);
        continue;
      }
      if (_stop.hasMatch(text) || text.contains('别直接问')) {
        direct = false;
        hopes.clear();
        candidates.clear();
        continue;
      }
      final hope = _hope.firstMatch(text)?[1];
      if (hope != null) {
        if (_topicStopped(controls, hope, at)) continue;
        hopes[hope] = entry;
        candidates.remove(hope);
        continue;
      }
      final waiting = _waiting.firstMatch(text);
      final topic = waiting?[1] ?? waiting?[2] ?? _wait.firstMatch(text)?[1];
      if (topic == null) {
        for (final key in hopes.keys.toList()) {
          if (text.contains(key) &&
              RegExp(r'不担心|放心了|不再期待|不在意|不着急|不急|心情很好|好起来了|不想再提|不需要安慰|已经释怀')
                  .hasMatch(text)) {
            candidates.remove(key);
            hopes.remove(key);
          }
        }
      }
      final earlier = hopes[topic];
      if (topic == null || earlier == null || !earlier.createdAt.isBefore(at)) {
        continue;
      }
      final twoDays = DateTime(at.year, at.month, at.day - 1);
      final first = earlier.createdAt;
      final allowDirect =
          direct &&
          first.year == twoDays.year &&
          first.month == twoDays.month &&
          first.day == twoDays.day &&
          at.year == now.year &&
          at.month == now.month &&
          at.day == now.day;
      candidates[topic] =
          (allowDirect ? 'direct-' : '') +
          fnv1a64Hex(
            [
              earlier.id,
              earlier.createdAt.millisecondsSinceEpoch,
              earlier.text,
              entry.id,
              at.millisecondsSinceEpoch,
              text,
            ].join('|'),
          );
    }
    return candidates.values.singleOrNull;
  }
}
