/// Locally recognized first-person milestones. Store only facts the user stated.
final class ExperienceFact {
  /// 仅由已核对的本人经历构造。
  const ExperienceFact(this.key, this.title, this.content);

  /// 用于同一事件核对的标识。
  final String key;

  /// 我的记忆列表标题。
  final String title;

  /// 对应原话可支持的事实和细节。
  final String content;

  /// 不包含当时感受或庆祝细节的事实。
  String get eventOnly =>
      key.startsWith('first-use:') ? content : content.split('，').first;

  /// Keep only details supported by both the saved fact and this source.
  String? supportedContent(String saved) {
    final original = saved.split('；后来').first;
    if (original == content) return original;
    if (key.startsWith('first-use:') ||
        original.split('，').first != eventOnly) {
      return null;
    }
    final details = content.split('，').skip(1).toSet();
    return [
      eventOnly,
      ...original.split('，').skip(1).where(details.contains),
    ].join('，');
  }

  /// Unnamed offers and generic releases can refer to different occasions.
  bool get hasStableIdentity =>
      key.startsWith('first-use:') ||
      key.startsWith('offer:') && key != 'offer:' ||
      key.startsWith('launch:') && !key.endsWith(':') ||
      key.startsWith('milestone:第一次:') ||
      key.startsWith('personal:第一次:');

  /// 只接受本次明确说出的纪念意愿。
  static final celebration = RegExp(
    r'[，,。！!](?:我)?(?:特别|很)?想(?:要)?纪念(?:这一天|今天|这一刻)[。！!]?$',
  );

  static final _celebrationDetail = RegExp(
    r'^(?:我)?(?:(吃了(?:一)?(?:碗|份|顿|块)[一-龥]{1,10})|((?:给自己)?买了(?:一)?束花)|((?:去)?看了(?:一)?场电影))(?:来)?庆祝$',
  );

  /// 保留明确的纪念意愿，不把它拼到事件主体中。
  static ExperienceFact? fromChat(String text) {
    final input = text.trim();
    final statement = input.replaceFirst(celebration, '');
    final fact = from(statement);
    if (fact != null || input == statement) return fact;
    return from('$statement，这对我很重要');
  }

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
    if (absolute != null) {
      return absolute.compareTo(today) <= 0 ? absolute : null;
    }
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

  /// 区分未指定日期和指定了无效日期。
  static bool hasAbsoluteDay(String text) => _absoluteDay.hasMatch(text.trim());

  /// 用户给独立手工笔记添加的标签。
  static const independentNoteTag = '经历依据';

  /// Never parse a secret, refusal or temporary instruction as a fact.
  static final excluded = RegExp(
    r'别记|不要记|不用记|别保存|不要保存|不许记|别留|别存|不保存|别记录|别写进|只聊聊|只在这里|只(?:能|许|想|供)?(?:这次|当时|临时)|就这次|仅供|保密|密码|口令|验证码|动态码|密钥|秘钥|令牌|银行卡|身份证|账号|账户|私钥|安全码|助记词|api[ _-]?key|secret|password|token|sk-[a-z0-9]|[a-z0-9]{24,}|[0-9]{9,}',
    caseSensitive: false,
  );

  static final _privateSignificance = RegExp(
    r'^(?:这件事|这段经历|这段私事)对我(?:很重要|意义重大)[。！!]?$|^(?:我)?想(?:要)?纪念这一天[。！!]?$',
  );

  /// Only an explicitly important, separable first-person statement can be
  /// offered for confirmation. No candidate is written before consent.
  static ({String category, String statement})? privateMilestone(String text) {
    if (excluded.hasMatch(text)) return null;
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
      r'^(?:今天|昨天|那天)?我(?:今天|昨天|那天)?(?:第一次|终于|正式|已经)?(?:(确诊了(?:高血压|糖尿病|哮喘|甲状腺疾病|抑郁症)|康复出院了|结束了化疗|完成了(?:膝关节|肩关节|术后|这次|一个疗程的)?(?:康复治疗|康复训练|治疗)|接受了(?:膝关节|肩关节|这次)?手术)|((?:结束了|开始了)(?:一段|我的)(?:长期|多年的)?(?:恋情|感情|婚姻)|结婚了|离婚了|分手了|订婚了)|(解决了(?:一场|一件|我的|持续已久的)?家庭矛盾|和(?:爸妈|父母|家人|妈妈|爸爸)和好了)|(还清了(?:我的)?(?:房屋|住房|个人|一笔)?(?:贷款|债务|房贷|车贷)|买了(?:人生)?第一套房(?:子)?|攒够了首付))[！!]?$',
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

  /// A fixed field label, never an arbitrary user-supplied key.
  static const payFields = '底薪|月薪|年薪|薪资|奖金|年终奖|签字费|补贴|餐补|交通补贴|住房补贴|股票|期权|带薪年假';
  static final _pay = RegExp(
    '^($payFields)(?:是|为)?([0-9零〇一二两三四五六七八九十百千万]{1,8})(元|块|天|股|份)(?:人民币)?\$',
  );

  /// Parse one field, preserving its original unit.
  static MapEntry<String, String>? payField(String text) {
    final match = _pay.firstMatch(text.trim());
    if (match == null || excluded.hasMatch(text)) return null;
    final name = match[1]!;
    final unit = match[3]!;
    if (!(switch (name) {
      '带薪年假' => unit == '天',
      '股票' || '期权' => unit == '股' || unit == '份',
      _ => unit == '元' || unit == '块',
    })) {
      return null;
    }
    return MapEntry(name, match[2]! + unit);
  }

  /// Values stay in the current card until the user picks a field to save.
  static Map<String, String> compensation(String text, ExperienceFact fact) {
    if (!fact.key.startsWith('offer:')) return const {};
    final clauses = text.split(RegExp(r'[，,。！!]'));
    if (!clauses.any((c) => comparesOffers(c.trim()))) return const {};
    final fields = <String, String>{};
    final duplicate = <String>{};
    for (final clause in clauses.skip(1)) {
      final field = payField(clause);
      if (field == null) continue;
      if (fields.containsKey(field.key)) duplicate.add(field.key);
      fields[field.key] = field.value;
    }
    for (final name in duplicate) {
      fields.remove(name);
    }
    return fields;
  }

  /// 明确要求今后对比待遇，不能由单独提起数字推断。
  static bool comparesOffers(String text) => RegExp(
    r'^(?:我)?(?:以后|之后|今后)(?:想|要|希望)(?:用它)?(?:对比|比较)(?:(?:工作|岗位|录用)(?:机会|待遇)|待遇|工作机会)$',
  ).hasMatch(text);

  static final _restricted = RegExp(
    r'遗产|遗嘱|房本|不动产|产权证|存折|病历|化验|检查单|确诊|复查|医嘱|配偶|相亲|订婚|复合|前男友|前女友|房贷|车贷|买房|首付|房子|住房|买了房|结婚|离婚|婚礼|分手|怀孕|流产|怀上|生育|生孩子|父母|爸妈|家人|老公|老婆|男友|女友|伴侣|亲密|抑郁|焦虑症|药|康复|化疗|住院|出院|癌|就医|身体|健康|症状|血压|债|股票|期权|补贴|签字费|年终奖|年假|餐补|薪|奖金|工资|待遇|收入|存款|资产|房产|负债|贷款|财产|财务|家庭|恋爱|感情|恋情|对象|前任|婚姻|疾病|手术|病|检查报告|体检|诊断|治疗|抑郁|隐私|私密|身份证|账号|账户|住址|口令|密码|验证码|密钥|令牌|api[-_ ]?key|secret|token|password|[0-9]{6,}',
    caseSensitive: false,
  );

  /// 无法拆开的私密信息不进入普通经历。
  static bool restricted(String value) => _restricted.hasMatch(value);

  // A completed act with an open object still needs independent evidence
  // of importance. A lone intensifier is insufficient.
  static ExperienceFact? _personalAchievement(String text) {
    if (restricted(text)) return null;
    final match = RegExp(
      r'^(?:今天|昨天|那天)?我(?:今天|昨天|那天)?(第一次|首次|终于|人生第一次)?(独立|自己|亲手|一个人)?(完成|做成|做出|实现|达成|学会|通过|拿到|获得|赢得|登上|登顶|爬上|走完|跑完|骑完|游完|穿越|走出|跑出|写完|写出|出版|发表|交付|建成|修好|做|种出|开出|拍到|拍出|看见|看到|见到|收获|送出|收到|举办|参加|办完|演完|演奏|弹完|站上|克服|学成|考上|毕业|搬进|入职|转行|开办|开设)(了)?([一-龥A-Za-z0-9]{0,23}?)(了|啦)?(?:[，,。](这对我很重要|这对我意义重大|这件事对我很重要|这一天对我意义非凡|对我来说意义重大|我很开心|我松了一口气))?[。！!]?$',
    ).firstMatch(text);
    if (match == null || match[4] == null && match[6] == null) return null;
    final action = match[3]!;
    final detail = match[5]!;
    final feeling = match[7] ?? '';
    if (detail.isEmpty && !const {'毕业', '转行', '入职', '登顶'}.contains(action) ||
        RegExp(
          r'通知|如果|工资|转账|高兴|我说|说我|想|打算|试试|听说|不|没|未|他|她|别人|朋友|同事|同学|吗|吧|的话|就好|失败|应该|可以|明天|以后|要是|时候|计划|可能|希望|别|帐篷|椅子|密码|示例|材料里|假装|才怪|提醒|指令|帮忙|取消|放弃',
        ).hasMatch(detail)) {
      return null;
    }
    final first = match[1]?.contains('第') == true || match[1] == '首次';
    final important = feeling.contains('重要') || feeling.contains('意义');
    if (!first &&
        !important &&
        (match[1] == null ||
            !RegExp(r'完成|达成|实现|学会|登顶|走完|跑完|骑完|游完|写完|考上|毕业|克服|建成|出版|做成|修好')
                .hasMatch(action))) {
      return null;
    }
    final qualifier = first ? '第一次' : match[1] ?? '';
    final title = '$qualifier${match[2] ?? ''}$action$detail';
    final meaning = feeling == '我很开心'
        ? '，当时很开心'
        : feeling == '我松了一口气'
        ? '，当时松了一口气'
        : important
        ? '，对我很重要'
        : '';
    return ExperienceFact(
      'personal:$qualifier:${match[2] ?? ''}:$action:$detail',
      title,
      '$title了$meaning',
    );
  }

  /// Returns only a fact suitable for local, unconfirmed storage.
  static ExperienceFact? from(String text) {
    if (text.length > 300 ||
        excluded.hasMatch(text) ||
        RegExp(
          r'例子|举例|台词|小说|转发|替我|假如|也许|本来|差点|说错|搞错|不是我|快了|明年|将来|还要|想象|但愿|[「」『』“”"？?]|并没|暂未|没能|梦见|玩笑|比方|转述|帮我|别人|他说|她说|声称|据说|告诉你|[他她]们的',
        ).hasMatch(text)) {
      return null;
    }
    if (_absoluteDay.hasMatch(text)) {
      if (absoluteOccurrence(text) == null) return null;
      text = text.replaceFirst(_absoluteDay, '');
    }
    if (RegExp(
      r'别记|不要记|不用记|别保存|不要保存|就这次|只聊聊|仅供|假设|引用|举例|比如|听说|他说|她说|他们|她的|他的|同学|同伴|计划|明天|下周|打算|准备|预计|即将|快要|就要|将要|还没|没有|没能|未能|没通过|失败|要不要|能不能|会不会|口令|令牌|api[-_ ]?key|secret|password|只(?:能|许|想|供)(?:这次|当时|临时)|朋友|同事|转述|文章|如果|希望|要是|想要|可能|不确定|密码|验证码|密钥|token|帐篷|换椅子|怀孕|流产|癌|病历|债务|分手|离婚|家庭矛盾|银行卡',
      caseSensitive: false,
    ).hasMatch(text)) {
      return null;
    }

    if (restricted(text) && !text.contains('录用通知')) return null;
    final launch = RegExp(
      r'^(?:今天|昨天|那天)?(?:我的|我做的|我开发的|我写的)([一-龥A-Za-z0-9]{1,18}?)(?:第([一二三四五六七八九十0-9]+)版)?(?:今天|昨天)?(?:第一次|终于)?(?:正式)?(?:上线|发布)了?(?:[，,。！!]([^，,。！!]+))?[。！!]?$',
    ).firstMatch(text);
    if (launch != null) {
      final name = launch[1]!;
      if (restricted(name) || RegExp(r'(要|会|能|想|快|等|没|不|将)$').hasMatch(name)) {
        return null;
      }
      final detail = launch[3];
      final celebration = detail == null
          ? null
          : _celebrationDetail.firstMatch(detail.trim());
      final excited =
          detail != null &&
          RegExp(r'^(?:我)?(?:太开心了|好开心|很开心|太激动了|好兴奋)$').hasMatch(detail);
      if (detail != null &&
          !excited &&
          (celebration == null || detail.contains('药'))) {
        return null;
      }
      final action = excited
          ? '，当时很开心'
          : celebration == null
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
          '$title了$feeling',
        );
      }
    }
    final personal = _personalAchievement(text);
    if (personal != null) return personal;
    final clauses = text.split(RegExp(r'[，,。！!]'));
    final statement = clauses.where((c) => !comparesOffers(c.trim())).join('，');
    final offer = RegExp(
      r'^(?:我)?(?:今天|昨天|刚刚)?(?:终于|第一次)?(?:收到|拿到)(?:了)?(?:(?:离职后)?第一份)?(?:让我满意的|我很满意的|满意的)?(?:(?<company>[一-龥A-Za-z0-9]{2,18})的)?录用通知了?(?:[，,。！!](?:我)?(?:(?:终于)?松了(?:一)?口气|(?:底薪|月薪|年薪|薪资|奖金|年终奖|签字费|补贴|餐补|交通补贴|住房补贴|股票|期权|带薪年假)[^，,。！？!?]*))*[。！!]?$',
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
        '$company录用通知',
        '收到$subject录用通知$satisfaction$relief',
      );
    }
    return null;
  }
}
