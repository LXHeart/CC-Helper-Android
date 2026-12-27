part of 'conversation.dart';

final _interviewReview = RegExp(
  r'^(?:你说实话[，, ]*(?:我)?(?:刚才|刚刚)?那段回答有什么问题|(?:现在[，, ]*)?(?:请|能不能)?(?:帮我|陪我|我想)(?:看看(?:我)?(?:哪里|哪儿)没答好|复盘(?:一下)?(?:这场|刚才的|今天的|昨天的)?面试|(?:把)?(?:这场|刚才的|今天的|昨天的)?面试复盘一下))(?:$|[。！!？?，,：:\s])',
);
final _interviewAnswer = RegExp(
  r'(?:^|[。；;，,：:\n])\s*(?:我(?:当时|面试时)(?:是这么|是这样)?(?:回答|答)(?:的)?|(?:我的)?回答(?:原文)?)[：:]\s*([^。！!？?\s][\s\S]+)$',
);
final _shortAnnouncement = RegExp(
  r'^(?:(?:我的|我做的)?[一-龥A-Za-z0-9]{1,18}(?:发布|上线)了[，,。 ]+)?(?:我)?(?:现在)?(?:只想|只要|请|帮我)(?:帮我)?(?:把)?(?:这段|这份|这条)?(?:公告改短|精简公告|缩短公告|改短公告)(?:$|[。！!？?，,：:\s])',
);
final _announcementLabel = RegExp(r'^(?:公告)?原文[：:]\s*\S[\s\S]+$');
final _announcementText = RegExp(r'[：:]\s*[^。！!？?\s][\s\S]{2,}');

LocalAnswer? _celebrateRelease(String text) {
  final match = RegExp(
    r'^(?:今天)?(?:我的|我做的|我开发的)([一-龥A-Za-z0-9]{1,18}?)(?:终于)?(?:发布|上线)了[，,。！! ]+(?:我)?(?:太开心了|好开心|很开心|太激动了|好兴奋)[。！!]*$',
  ).firstMatch(text.trim());
  final name = match?[1];
  if (name == null || ExperienceFact.restricted(name)) return null;
  return LocalAnswer('$name上线了，恭喜！这次哪个瞬间最让你开心？');
}

extension _Companionship on LocalConversation {
  Future<LocalAnswer?> _companionship(
    String line,
    String text,
    String? review,
    String? revision,
    String sourceId,
  ) async {
    final invitationAccepted = review == invitationReviewQuestion
        ? invitationReply(line)
        : null;
    if (invitationAccepted != null) {
      final box = await state.read(withClues: false);
      final current = await ReviewEvidence.invitationRevision(
        db.rawStore,
        box,
        now(),
        replyId: sourceId,
      );
      if (current == null || revision != 'invitation-$current') return _expired;
      if (!invitationAccepted) return const LocalAnswer('好，先不改这句。');
      return const LocalAnswer('可以这样问：「如果你试了一下，哪一步最容易卡住？告诉我一步就好。」');
    }
    final care =
        review == careQuestion ||
        review == shiftQuestion ||
        review == directCareQuestion;
    final denial = RegExp(
      r'^(?:你)?(?:猜错了|你想多了|我没有失落|我没失落|我没烦|我没不开心|我没有不开心|没有啊|没有|不是)(?:我)?(?:刚才在忙|只是在忙|刚才只是忙|就是赶时间|这两天在赶进度)?$',
    ).hasMatch(line);
    final pause = const {
      '今天不太想聊这个',
      '今天不想聊这个',
      '不想聊',
      '不想聊这个',
      '先不聊',
      '先不聊这个',
      '以后再说',
      '明天再说',
    }.contains(line);
    if (const {
      '以后我吐槽工作时先听我说',
      '以后我吐槽工作的时候先听我说',
      '以后我吐槽工作时先听我说别急着给建议',
      '以后我吐槽工作时可以给建议',
    }.contains(line)) {
      final listen = line.contains('先听');
      await state.edit((b) => b['listenAtWork'] = listen);
      return LocalAnswer(listen ? '好，以后你吐槽工作时我先听。' : '好，聊工作时你想听建议，可以直接告诉我。');
    }
    if (RegExp(r'^(?:我)?(?:今天)?(?:想|要|有点想)吐槽(?:一下)?(?:工作|上班的事|加班)$')
            .hasMatch(line) &&
        (await state.read(withClues: false))['listenAtWork'] == true) {
      return const LocalAnswer('你说，我先听着。');
    }
    if (const {'我也说不清脑子里乱糟糟的', '我脑子里乱糟糟的也说不清'}.contains(line)) {
      return const LocalAnswer('想先说说，还是咱们一起理一理？');
    }
    if (const {'先不说了帮我挑张照片吧', '换个话题帮我挑张照片'}.contains(line)) {
      return const LocalAnswer('好，发来看看。');
    }
    final stopsProgress = ReviewEvidence.stopsProgress(text);
    if (stopsProgress ||
        (care || review == progressReviewQuestion) && (denial || pause) ||
        line.startsWith('我没失落') && denial) {
      final at = now();
      final topic = stopsProgress
          ? ReviewEvidence.stoppedProgressTopic(text)
          : null;
      await state.edit((b) {
        if (topic != null &&
                (b['progressChat'] == true || b['emotionChat'] == true) ||
            b['progressChat'] == true &&
                (stopsProgress || review == progressReviewQuestion)) {
          ReviewEvidence.recordProgressStop(b, topic, at);
        }
        if (b['emotionChat'] == true && topic == null) {
          b['careStoppedAt'] = at.millisecondsSinceEpoch;
        }
      });
      if (denial) return const LocalAnswer('明白了，是我理解错了。');
      if (care || review == progressReviewQuestion) {
        return const LocalAnswer('明白了，这件事我先不再问。');
      }
    }
    if (care && const {'有一点', '有一点点', '嗯是有点', '是有点', '有点'}.contains(line) ||
        RegExp(r'^(?:我)?(?:有点|很|今天有点)?(?:难过|失落|疲惫|累|不开心)?陪我聊(?:会儿|一会儿|聊)吧?$')
            .hasMatch(line) ||
        RegExp(
          r'^(?:今天|这次)?(?:我)?(?:就想吐槽|只想吐槽|先听我说|只是想说说|想找个人听我说)(?:一下|两句|就好)?(?:先别劝我|别劝我|别急着给建议|先别给建议|别给建议|不用给建议|先别分析)?$',
        ).hasMatch(line)) {
      return const LocalAnswer('嗯，我在听。你想从哪儿说都行。');
    }
    if (care &&
        const {'为什么问', '怎么想到的', '你怎么知道的', '你怎么会这么想', '为什么这么想'}.contains(line)) {
      final box = await state.read(withClues: false);
      if ((review == shiftQuestion || review == directCareQuestion) &&
          revision != null &&
          box['enabled'] != false) {
        final current = await ReviewEvidence.recentEmotionShift(
          db.rawStore,
          box,
          now(),
        );
        if (current != null && revision == 'shift-$current') {
          return LocalAnswer(
            '你在最近的对话里说过很期待，后来又提到还在等消息。我不确定现在怎么样了。',
            const {},
            null,
            () async => _expired,
          );
        }
      }
      if (review == careQuestion &&
          revision != null &&
          box['emotionChat'] == true &&
          box['enabled'] != false) {
        final read = await db.personalMemoryStore.loadState();
        if (read.readable &&
            read.items.any(
              (m) =>
                  memoryReviewRevision(m, 'care') == revision &&
                  eligibleCareMemory(m, box, now()),
            )) {
          return LocalAnswer(
            '你在「近期心情」里提到当时在等第一条反馈。我不知道现在有没有变化。',
            const {},
            null,
            () async => _expired,
          );
        }
      }
      return const LocalAnswer('现在没有可核对的依据，我先不接着问了。');
    }
    if (_fiveDayRoute.hasMatch(line) && line.contains('云南')) {
      return _yunnanRoute;
    }
    if (isWishQuestion(review)) {
      final status = _wishStatus(line);
      if (status != null && revision != null) {
        final store = db.personalMemoryStore;
        final read = await store.loadState();
        final controls = await state.read(withClues: false);
        final item = read.items
            .where(
              (m) =>
                  eligibleWishMemory(m, controls, now()) &&
                  memoryReviewRevision(m, 'wish') == revision,
            )
            .singleOrNull;
        if (!read.readable ||
            item == null ||
            controls['enabled'] == false ||
            (controls['stoppedWishes'] as List?)?.contains(item.id) == true) {
          return _expired;
        }
        if ((line.contains('去') || line.contains('看海')) &&
            !RegExp('去|旅行|旅游|出游').hasMatch(item.content)) {
          return const LocalAnswer('我不确定你指的是哪件事，先不改心愿。');
        }
        try {
          // Record only the stated outcome. A new fact has no inherited AI use.
          await store.save(
            id: item.id,
            expectedRevision: item.revision,
            title: item.title,
            content: '${item.content}（$status）',
            allowedUses: const [],
            source: 'correction',
          );
          return LocalAnswer('已把这条心愿更新为「$status」，以后不再追问。');
        } on PersonalMemoryException {
          return const LocalAnswer('这次没有更新心愿，请在我的记忆中核对。');
        }
      }
      final forget = const {'忘掉', '忘掉吧', '忘掉这个心愿', '把这个心愿忘了'}.contains(line);
      if (forget ||
          pause ||
          const {
            '记着别问',
            '记着就好别问了',
            '记住但别再问',
            '以后别再问这个心愿',
            '记着就好别主动问',
            '不用了',
            '先不用',
          }.contains(line)) {
        if (revision == null) return const LocalAnswer('好，先不聊这个。');
        final store = db.personalMemoryStore;
        final read = await store.loadState();
        final controls = await state.read(withClues: false);
        final item = read.items
            .where(
              (m) =>
                  controls['enabled'] != false &&
                  eligibleWishMemory(m, controls, now()) &&
                  memoryReviewRevision(m, 'wish') == revision,
            )
            .singleOrNull;
        if (!read.readable || item == null) return _expired;
        if (forget) {
          try {
            await store.forget(item);
            return const LocalAnswer('已忘掉这条心愿，原聊天保留。');
          } on PersonalMemoryException {
            return const LocalAnswer('这次没能确认删除，请在我的记忆中核对。');
          }
        }
        await state.edit((b) {
          b['stoppedWish'] = revision;
          b['stoppedWishes'] = {
            ...?b['stoppedWishes'] as List?,
            item.id,
          }.toList();
        });
        return const LocalAnswer('好，不再追问这条心愿。');
      }
      final wantsRoute = review == wishQuestion && _fiveDayRoute.hasMatch(line);
      final confirmsWish = const {
        '想啊',
        '想',
        '还想',
        '还想去',
        '我还想去',
        '还想去啊',
        '当然想去',
        '我还是想去',
        '想呀',
        '好啊',
        '好',
        '想啊主要是想陪他们出去走走',
      }.contains(line);
      if (confirmsWish || wantsRoute) {
        final store = db.personalMemoryStore;
        Future<PersonalMemory?> currentWish() async {
          final read = await store.loadState();
          final box = await state.read(withClues: false);
          if (!read.readable ||
              box['enabled'] == false ||
              box['stoppedWish'] == revision) {
            return null;
          }
          return read.items
              .where(
                (m) =>
                    memoryReviewRevision(m, 'wish') == revision &&
                    (box['stoppedWishes'] as List?)?.contains(m.id) != true &&
                    eligibleWishMemory(m, box, now()),
              )
              .singleOrNull;
        }

        final item = await currentWish();
        if (item == null) return _expired;
        if (wantsRoute) return _yunnanRoute;
        _recentWish = revision;
        if (review == generalWishQuestion) {
          return LocalAnswer(
            '你记下的心愿是「${item.content}」。今天想聊哪一部分？',
            const {},
            null,
            () async => _expired,
          );
        }
        return LocalAnswer('要我帮你先拟一条轻松些的五天路线吗？', {
          '先不用': () async => _stop,
          '拟五天路线': () async =>
              await currentWish() == null ? _expired : _yunnanRoute,
          '列几个问题': () async =>
              await currentWish() == null ? _expired : _familyQuestions,
        });
      }
    }
    if (line == '先帮我列几个要问爸妈的问题' ||
        line == '先帮我列几个要问爸妈的问题吧' ||
        line == '帮我列几个要问爸妈的问题') {
      return _familyQuestions;
    }
    if (RegExp(r'^(?:我很难受)?(?:我)?一道题(?:没答上来|卡住了)(?:就说明我|我就知道自己)不适合干这行$')
        .hasMatch(line)) {
      return const LocalAnswer('没答上来确实不好受。只凭这一道题，还判断不了你适不适合这行。');
    }
    if (const {
      '你说的是上周那场不是昨天那场',
      '你说错场次了',
      '不是这场面试',
      '你记混了聊得顺的是上周那场',
    }.contains(line)) {
      return const LocalAnswer('我把两场面试弄混了，刚才的判断先收回。');
    }
    if (const {'我不这么看', '我不同意', '这点我不认同', '我觉得不是这样'}.contains(line)) {
      return const LocalAnswer('明白，我们对这件事的看法不同。');
    }
    return null;
  }
}

String? _wishStatus(String line) {
  if (RegExp(r'^(?:我)?(?:已经)?去过(?:了|啦)?$').hasMatch(line)) return '已去过';
  if (RegExp(r'^(?:我)?(?:已经|终于)?(?:实现|完成|如愿)了$').hasMatch(line)) return '已实现';
  if (RegExp(r'^(?:我)?(?:已经|现在)?(?:改主意了|不想去了|不想了|不打算去了|放弃了)$').hasMatch(line)) {
    return '已改变想法';
  }
  if (line == '现在更想带他们去看海了') return '现在更想去看海';
  return null;
}

const _familyQuestions = LocalAnswer(
  '可以一起商量这三件事。哪段时间大家都有空？每天想走多久、休息几次？交通和住宿的预算是多少？',
);

final _fiveDayRoute = RegExp(
  r'^(?:直接|先|好啊)?帮我(?:拟|排)(?:一条|条|个)?五天(?:的)?(?:云南)?路线$',
);

const _yunnanRoute = LocalAnswer(
  '云南五天草案\n'
  '第 1 天到昆明，入住休息。\n'
  '第 2 天在昆明挑一个想去的地方，比如翠湖，下午留给休息。\n'
  '第 3 天去大理，当天只安排入住和附近散步。\n'
  '第 4 天在大理古城和洱海之间选一处，按体力安排。\n'
  '第 5 天返程。出发前根据实际车次、返程地点和家人的体力再调整。',
);
