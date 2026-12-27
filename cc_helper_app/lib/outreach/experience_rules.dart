/// Locally recognized first-person milestones. Store only facts the user stated.
final class ExperienceFact {
  const ExperienceFact(this.key, this.title, this.content);

  final String key;
  final String title;
  final String content;

  String get eventOnly =>
      key.startsWith('first-use:') ? content : content.split('，').first;

  /// Unnamed offers and generic releases can refer to different occasions.
  bool get hasStableIdentity =>
      key.startsWith('first-use:') ||
      key.startsWith('offer:') && key != 'offer:' ||
      key.startsWith('launch:') && !key.endsWith(':') ||
      key.startsWith('milestone:第一次:');

  static final celebration = RegExp(
    r'[，,。！!](?:我)?(?:特别|很)?想(?:要)?纪念(?:这一天|今天|这一刻)[。！!]?$',
  );

  static final _celebrationDetail = RegExp(
    r'^(?:我)?(?:(吃了(?:一)?(?:碗|份|顿|块)[一-龥]{1,10})|((?:给自己)?买了(?:一)?束花)|((?:去)?看了(?:一)?场电影))(?:来)?庆祝$',
  );

  static ExperienceFact? fromChat(String text) =>
      from(text.trim().replaceFirst(celebration, ''));

  static final _absoluteDay = RegExp(
    r'^([0-9]{4})[-年]([0-9]{1,2})[-月]([0-9]{1,2})(?:日|号|(?=[，, ]))[，, ]*',
  );
  static final _relativeDay = RegExp(r'^(?:我)?(今天|昨天)');
  static final _eventRelativeDay = RegExp(
    r'(?:[，, ]+(今天|昨天)第一次(?:有个|有一位|有名)?陌生(?:用户|人)|^(?:我的|我做的|我开发的|我写的)[一-龥A-Za-z0-9]{1,18}?(?:第[一二三四五六七八九十0-9]+版)?(今天|昨天)(?:第一次|终于)?(?:正式)?(?:上线|发布))',
  );

  /// Returns only a calendar date explicitly present in the source text.
  static String? absoluteOccurrence(String text) {
    final match = _absoluteDay.firstMatch(text.trim());
    if (match == null) return null;
    final year = int.parse(match[1]!);
    final month = int.parse(match[2]!);
    final day = int.parse(match[3]!);
    final date = DateTime.utc(year, month, day);
    if (year == 0 ||
        date.year != year ||
        date.month != month ||
        date.day != day) {
      return null;
    }
    return date.toIso8601String().substring(0, 10);
  }

  /// A relative day is bound to the time of the original message.
  static String? occurrence(String text, DateTime saidAt) {
    final absolute = absoluteOccurrence(text);
    final today = saidAt.toIso8601String().substring(0, 10);
    if (absolute != null)
      return absolute.compareTo(today) <= 0 ? absolute : null;
    final embedded = _eventRelativeDay.firstMatch(text.trim());
    final relative =
        _relativeDay.firstMatch(text.trim())?[1] ??
        embedded?[1] ??
        embedded?[2];
    if (relative == null) return null;
    if (relative == '今天') return today;
    return DateTime.utc(
      saidAt.year,
      saidAt.month,
      saidAt.day - 1,
    ).toIso8601String().substring(0, 10);
  }

  static bool hasAbsoluteDay(String text) => _absoluteDay.hasMatch(text.trim());

  static const independentNoteTag = '经历依据';

  static final _privateSignificance = RegExp(
    r'^(?:这件事|这段经历|这段私事)对我(?:很重要|意义重大)[。！!]?$|^(?:我)?想(?:要)?纪念这一天[。！!]?$',
  );

  /// Only an explicitly important, separable first-person statement can be
  /// offered for confirmation. No candidate is written before consent.
  static ({String category, String statement})? privateMilestone(String text) {
    final parts = text.trim().split(RegExp(r'[，,。；;\n]+'));
    while (parts.isNotEmpty && parts.last.trim().isEmpty) {
      parts.removeLast();
    }
    if (parts.length != 2 ||
        !_privateSignificance.hasMatch(parts.last.trim())) {
      return null;
    }
    final statement = parts.first.trim();
    final match = RegExp(
      r'^(?:今天|昨天|那天)?我(?:今天|昨天|那天)?(?:第一次|终于|正式|已经)?(?:(完成了(?:膝关节|肩关节|术后|这次|一个疗程的)?(?:康复治疗|康复训练|治疗)|接受了(?:膝关节|肩关节|这次)?手术)|(结束了(?:一段|我的)(?:长期|多年的)?(?:恋情|感情|婚姻))|(解决了(?:一场|一件|我的|持续已久的)?家庭矛盾)|(还清了(?:我的)?(?:房屋|住房|个人|一笔)?(?:贷款|债务)))[！!]?$',
    ).firstMatch(statement);
    if (match == null) return null;
    final category = match[1] != null
        ? '健康经历'
        : match[2] != null
        ? '感情经历'
        : match[3] != null
        ? '家庭经历'
        : '财务经历';
    return (
      category: category,
      statement: statement.replaceFirst(RegExp(r'[！!]$'), ''),
    );
  }

  /// Values stay in the current card until the user picks a field to save.
  static Map<String, String> compensation(String text, ExperienceFact fact) {
    if (!fact.key.startsWith('offer:')) return const {};
    final clauses = text.split(RegExp(r'[，,。！!]'));
    if (!clauses.any((c) => comparesOffers(c.trim()))) return const {};
    final fields = <String, String>{};
    final duplicate = <String>{};
    for (final clause in clauses.skip(1)) {
      final match = RegExp(
        r'^(底薪|月薪|薪资|奖金)(?:是|为)?([0-9零〇一二两三四五六七八九十百千万]{1,12})(元|块)(?:人民币)?$',
      ).firstMatch(clause.trim());
      if (match == null) continue;
      final name = match[1]!;
      if (fields.containsKey(name)) duplicate.add(name);
      fields[name] = match[2]! + match[3]!;
    }
    for (final name in duplicate) {
      fields.remove(name);
    }
    return fields;
  }

  static bool comparesOffers(String text) => RegExp(
    r'^(?:我)?(?:以后|之后|今后)(?:想|要|希望)(?:用它)?(?:对比|比较)(?:(?:工作|岗位|录用)(?:机会|待遇)|待遇|工作机会)$',
  ).hasMatch(text);

  static final _restricted = RegExp(
    r'薪|奖金|工资|待遇|收入|存款|资产|房产|负债|贷款|财产|财务|家庭|恋爱|感情|恋情|对象|前任|婚姻|疾病|手术|病|检查报告|体检|诊断|治疗|抑郁|隐私|私密|身份证|账号|账户|住址|口令|密码|验证码|密钥|令牌|api[-_ ]?key|secret|token|password|[0-9]{6,}',
    caseSensitive: false,
  );

  static bool restricted(String value) => _restricted.hasMatch(value);

  static ExperienceFact? from(String text) {
    if (_absoluteDay.hasMatch(text)) {
      if (absoluteOccurrence(text) == null) return null;
      text = text.replaceFirst(_absoluteDay, '');
    }
    if (RegExp(
      r'别记|不要记|不用记|别保存|不要保存|就这次|只聊聊|仅供|假设|引用|举例|比如|听说|他说|她说|他们|她的|他的|同学|同伴|计划|明天|下周|打算|准备|预计|即将|快要|就要|将要|还没|没有|没能|未能|没通过|失败|要不要|能不能|会不会|口令|令牌|api[-_ ]?key|secret|password|只(?:能|许|想|供)(?:这次|当时|临时)|朋友|同事|转述|文章|如果|希望|要是|想要|可能|不确定|密码|验证码|密钥|token|帐篷|换椅子|怀孕|流产|癌|病历|债务|分手|离婚|家庭矛盾|银行卡',
      caseSensitive: false,
    ).hasMatch(text))
      return null;

    if (restricted(text) && !text.contains('录用通知')) return null;
    final launch = RegExp(
      r'^(?:今天|昨天|那天)?(?:我的|我做的|我开发的|我写的)([一-龥A-Za-z0-9]{1,18}?)(?:第([一二三四五六七八九十0-9]+)版)?(?:今天|昨天)?(?:第一次|终于)?(?:正式)?(?:上线|发布)了?(?:[，,。！!]([^，,。！!]+))?[。！!]?$',
    ).firstMatch(text);
    if (launch != null) {
      final name = launch[1]!;
      if (restricted(name) || RegExp(r'(要|会|能|想|快|等|没|不|将)$').hasMatch(name))
        return null;
      final detail = launch[3];
      final celebration = detail == null
          ? null
          : _celebrationDetail.firstMatch(detail.trim());
      if (detail != null && (celebration == null || detail.contains('药'))) {
        return null;
      }
      final action = celebration == null
          ? ''
          : '，${celebration[1] ?? celebration[2] ?? celebration[3]}庆祝';
      final version = launch[2] == null ? '' : '第${launch[2]}版';
      return ExperienceFact(
        'launch:$name:$version',
        '$name$version上线',
        '$name$version上线了$action',
      );
    }
    final firstUse = RegExp(
      r'^(?:(?:我)?(?:做了|开发了)([一-龥A-Za-z0-9]{1,18})|(?:我做的|我的)?([一-龥A-Za-z0-9]{1,18})(?:做了|开发了))(?:半年|几个月|一段时间)[，, ]+(?:今天|昨天|那天)?第一次(?:有个|有一位|有名)?陌生(?:用户|人)(?:告诉我|跟我说)[，, ]*(?:他|她|对方)?(?:每天|天天)都在用(?:它|这个|我的)?[。！!]?$',
    ).firstMatch(text);
    if (firstUse != null) {
      final name = firstUse[1] ?? firstUse[2]!;
      if (restricted(name) || name.contains('的')) return null;
      return ExperienceFact(
        'first-use:$name',
        '$name收到首次使用反馈',
        '做了$name一段时间后，第一次收到陌生用户每天都在使用的反馈',
      );
    }
    final milestone = RegExp(
      r'^(?:今天|昨天|那天)?我(?:今天|昨天|那天)?(第一次|首次|终于)(独立)?(完成|实现|拿到|通过|做成|跑完|获得|达成|赢得)了?([一-龥A-Za-z0-9]{2,28}?)(?:了|啦)?(?:[，,](?:这对我很重要|这对我意义重大|我很开心|我松了一口气))?[！!。]?$',
    ).firstMatch(text);
    if (milestone != null) {
      final action = milestone[3]!;
      final detail = milestone[4]!;
      if (!restricted(detail) &&
          !RegExp(r'录用通知|别人|他人|应该|的话|就好了|将来|也许|没|未|不|吗|吧|想去')
              .hasMatch(detail) &&
          RegExp(
            r'(考试|认证|证书|项目|版本|作品|比赛|答辩|演出|展览|交付|目标|订单|论文|报告|功能|产品|面试|签约|上线|发布|马拉松|半马|全马|奖项|奖牌|冠军|学位|毕业设计|演讲|著作|专利|驾照|合同|演唱会|演奏会|个人画展|首秀)$',
          ).hasMatch(detail)) {
        final significance = milestone[1] == '终于' ? '终于' : '第一次';
        final independent = milestone[2] ?? '';
        final title = '$significance$independent$action$detail';
        final feeling = text.contains('我很开心')
            ? '，当时很开心'
            : text.contains('松了一口气')
            ? '，当时松了一口气'
            : '';
        return ExperienceFact(
          'milestone:$significance:$action:$detail',
          title,
          title + '了$feeling',
        );
      }
    }
    final clauses = text.split(RegExp(r'[，,。！!]'));
    final statement = clauses.where((c) => !comparesOffers(c.trim())).join('，');
    final offer = RegExp(
      r'^(?:我)?(?:今天|昨天|刚刚)?(?:终于|第一次)?(?:收到|拿到)(?:了)?(?:(?:离职后)?第一份)?(?:让我满意的|我很满意的|满意的)?(?:(?<company>[一-龥A-Za-z0-9]{2,18})的)?录用通知了?(?:[，,。！!](?:我)?(?:(?:终于)?松了(?:一)?口气|(?:底薪|月薪|薪资|奖金)[^。！？!?]*))*[。！!]?$',
    ).firstMatch(statement);
    if (offer != null) {
      final company = offer.namedGroup('company') ?? '';
      if (restricted(company)) return null;
      final subject = company.isEmpty ? '' : '$company的';
      final satisfaction = clauses.first.contains('满意') ? '，当时觉得满意' : '';
      final relief =
          clauses
              .skip(1)
              .any(
                (part) =>
                    RegExp(r'^(?:我)?(?:终于)?松了(?:一)?口气$').hasMatch(part.trim()),
              )
          ? '，当时松了口气'
          : '';
      return ExperienceFact(
        'offer:$company',
        '${company}录用通知',
        '收到${subject}录用通知$satisfaction$relief',
      );
    }
    return null;
  }
}
