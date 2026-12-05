import 'package:cc_helper_app/chat/voice_clean.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cleanVoiceText', () {
    test('清理独立语气词并合并空白，保留数字和动作', () {
      expect(cleanVoiceText('嗯…那个 记一笔 午餐 35'), '记一笔 午餐 35');
    });

    test('保留否定和动作语义', () {
      expect(cleanVoiceText('不要删除物品'), '不要删除物品');
    });

    test('只删除独立语气词，不修改词语内部字符', () {
      expect(cleanVoiceText('嗯哼，记账 35'), '嗯哼 记账 35');
    });

    test('空白和标点间隔统一为空格', () {
      expect(cleanVoiceText('  记一笔，\n午餐。 35  '), '记一笔 午餐 35');
    });

    test('保留小数、时刻与千分位分隔符', () {
      expect(cleanVoiceText('记一笔午饭 52.5 元'), '记一笔午饭 52.5 元');
      expect(cleanVoiceText('提醒我 18:30 开会'), '提醒我 18:30 开会');
      expect(cleanVoiceText('一共 1,000 元'), '一共 1,000 元');
      expect(cleanVoiceText('编号 1,000,000'), '编号 1,000,000');
    });

    test('保留“然后”等可能承载顺序语义的连接词', () {
      expect(cleanVoiceText('然后记一笔午餐 35'), '然后记一笔午餐 35');
    });
  });

  group('validatePolishedText', () {
    test('合理清理与已知同音动作纠音可以通过', () {
      expect(
        validatePolishedText(original: '嗯，寄一笔午餐 35', polished: '记一笔午餐 35'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '寄一笔午餐 35', polished: '记一笔午餐 35'),
        isTrue,
      );
    });

    test('否定动作绑定关系变化时拒绝，保留同义纠音', () {
      expect(
        validatePolishedText(original: '不要删除物品', polished: '删除物品'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '删除物品', polished: '不要删除物品'),
        isFalse,
      );
    });

    test('遗漏原文动作词或数字时拒绝', () {
      expect(
        validatePolishedText(original: '记一笔午餐 35', polished: '午餐 35'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '记一笔午餐 35', polished: '记一笔午餐 36'),
        isFalse,
      );
    });

    test('拒绝整理稿新增动作指令', () {
      expect(
        validatePolishedText(original: '记一笔午餐 35', polished: '记一笔并提醒我午餐 35'),
        isFalse,
        reason: '原文没有提醒意图时必须拒绝模型增加的新动作',
      );
    });

    test('小数、时间和千分位数字必须原样保留', () {
      expect(
        validatePolishedText(original: '记一笔午饭 52.5 元', polished: '记一笔午饭 52 元'),
        isFalse,
      );
      expect(
        validatePolishedText(
          original: '提醒我 18:30 开会',
          polished: '提醒我 18:00 开会',
        ),
        isFalse,
      );
      expect(
        validatePolishedText(
          original: '记一笔午饭 1,000 元',
          polished: '记一笔午饭 1,500 元',
        ),
        isFalse,
      );
    });

    test('否定不能移到无关动作，表外否定词和中文数字受保护', () {
      expect(
        validatePolishedText(original: '不要删除，只修改名字', polished: '只删除，不要修改名字'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '不必删除待办', polished: '删除待办'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '禁止删除待办', polished: '删除待办'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '明天八点提醒我还五百块', polished: '明天三点提醒我还五百块'),
        isFalse,
      );
    });

    test('表外写动作新增时拒绝整理稿', () {
      expect(
        validatePolishedText(
          original: '记一笔午饭三十五块今天在公司食堂吃的',
          polished: '记一笔午饭三十五块今天在公司食堂吃的并打卡',
        ),
        isFalse,
      );
    });

    test('拒绝空稿、长度比例越界和无关中文数字', () {
      expect(
        validatePolishedText(original: '我来食堂吃饭', polished: '我来三点食堂吃饭'),
        isFalse,
      );
      expect(validatePolishedText(original: '记一笔午餐 35', polished: ''), isFalse);
      expect(
        validatePolishedText(original: '记一笔午餐 35', polished: '记'),
        isFalse,
      );
      expect(
        validatePolishedText(
          original: '记一笔午餐 35',
          polished: '记一笔午餐三十五，分类餐饮，记在今天并且请帮我保存',
        ),
        isFalse,
      );
    });

    test('全文否定计数：没有任何词表动作与数字时否定词丢失仍拒绝', () {
      expect(
        validatePolishedText(original: '别删了那箱牛奶', polished: '删了那箱牛奶'),
        isFalse,
      );
    });

    test('全文否定计数：不带单位的中文数字旁否定词丢失仍拒绝', () {
      expect(
        validatePolishedText(original: '不超过一百', polished: '超过一百'),
        isFalse,
      );
    });

    test('量词「号」前的中文数字受保护', () {
      expect(
        validatePolishedText(original: '提醒我十二号还花呗', polished: '提醒我十五号还花呗'),
        isFalse,
      );
    });

    test('全文否定计数：表外动词上的否定丢失时拒绝整理稿', () {
      expect(
        validatePolishedText(
          original: '不要买牛奶，记一笔午餐35',
          polished: '买牛奶，记一笔午餐35',
        ),
        isFalse,
      );
      // 识别稿先被 cleanVoiceText 归一为空格分隔；表外动词所在子句没有表内动作时同样拦住。
      expect(
        validatePolishedText(
          original: '记一笔午餐35 不要买牛奶',
          polished: '记一笔午餐35，买牛奶',
        ),
        isFalse,
      );
    });

    test('同一动作的否定不能搬到另一个宾语上', () {
      // 全文否定计数不变（1 == 1），只能靠逐动作比对 negated 标记拦住。
      expect(
        validatePolishedText(original: '不要删除牛奶，删除鸡蛋', polished: '删除牛奶，不要删除鸡蛋'),
        isFalse,
      );
      // 识别稿归一为空格分隔后的生产形态：「删牛奶、别删鸡蛋」被整理成相反的意思。
      expect(
        validatePolishedText(original: '删除牛奶 不要删除鸡蛋', polished: '不要删除牛奶，删除鸡蛋'),
        isFalse,
      );
    });

    test('否定只作用于所在子句：否定不能从表外动词搬到表内动作', () {
      // 识别稿按生产形态空格分隔（cleanVoiceText 已把标点归一成空格）。
      // 全文否定计数不变（1 == 1），数字、中文数字与表内动作两侧相同，
      // 只能靠「否定只管所在子句里位于它之后的动作」拦住。
      expect(
        validatePolishedText(
          original: '不要买牛奶 记一笔鸡蛋 5',
          polished: '买牛奶 不要记一笔鸡蛋 5',
        ),
        isFalse,
      );
      expect(
        validatePolishedText(
          original: '不要买牛奶 记一笔鸡蛋 5',
          polished: '买牛奶，不要记一笔鸡蛋 5',
        ),
        isFalse,
      );
      expect(
        validatePolishedText(original: '牛奶不新鲜了 删除牛奶', polished: '牛奶新鲜了 不要删除牛奶'),
        isFalse,
      );
      // 反向：否定在表内动作之后的子句里，不能搬到该动作上。
      expect(
        validatePolishedText(
          original: '记一笔鸡蛋5 不要买牛奶',
          polished: '不要记一笔鸡蛋5 买牛奶',
        ),
        isFalse,
      );
      // 顺延只到下一个含实义词的子句：「买牛奶」接住否定后，「删除」不受否定。
      expect(
        validatePolishedText(original: '不要 买牛奶 删除鸡蛋', polished: '买牛奶 不要删除鸡蛋'),
        isFalse,
      );
    });

    test('否定词单独成子句时顺延到下一个子句的动作', () {
      // 否定与动作的绑定不变，只是识别稿按词加了空格：必须通过。
      expect(
        validatePolishedText(original: '不要删除牛奶', polished: '不要删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不要 删除牛奶', polished: '不要删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不要 删除 牛奶', polished: '不要删除牛奶'),
        isTrue,
      );
      // 识别稿带标点或语气词、整理稿连写：同一套判定，同样通过。
      expect(
        validatePolishedText(original: '不要，删除牛奶', polished: '不要删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不要了 删除牛奶', polished: '不要了，删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不要啊 删除牛奶', polished: '不要，删除牛奶'),
        isTrue,
      );
      // 否定所在子句之后的另一个动作不受否定：空格分隔的原稿不应被误拒。
      expect(
        validatePolishedText(
          original: '不要删除牛奶 记一笔鸡蛋',
          polished: '不要删除牛奶，记一笔鸡蛋',
        ),
        isTrue,
      );
    });

    test('数字内部的分隔符不是子句边界', () {
      // 「18:30」里的「:」若被当成子句边界，「别」就管不到后面的「删除」，
      // 忠实的语序整理会被误拒。
      expect(
        validatePolishedText(original: '别在18:30删除牛奶', polished: '18:30别删除牛奶'),
        isTrue,
      );
    });

    test('否定从表外动词挪到表内动作上要拒绝', () {
      // 样本矩阵①；空格分隔的形态已由「否定只作用于所在子句」用例覆盖。
      // 识别稿完全没有分隔（生产形态），全文否定计数不变（1 == 1），数字、
      // 中文数字与表内动作两侧相同，只能靠逐动作的否定归属拦住：「不要」与
      // 「记一笔」之间隔着「买牛奶」，不是透明内容，否定管不到「记一笔」。
      expect(
        validatePolishedText(original: '不要买牛奶记一笔鸡蛋5', polished: '买牛奶，不要记一笔鸡蛋5'),
        isFalse,
      );
      expect(
        validatePolishedText(
          original: '不要买牛奶记一笔鸡蛋5',
          polished: '买牛奶不要 记一笔鸡蛋 5',
        ),
        isFalse,
      );
    });

    test('句末否定换了归属要拒绝', () {
      // 样本矩阵②。原稿「不」之后是「新鲜（了）」，不是透明内容，「删除」不被
      // 否定；整理稿把否定挪到「删除」前面。
      expect(
        validatePolishedText(original: '牛奶不新鲜了删除牛奶', polished: '牛奶新鲜了不要删除牛奶'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '牛奶不新鲜了删除牛奶', polished: '牛奶新鲜了不要 删除牛奶'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '牛奶不新鲜了删除牛奶', polished: '牛奶新鲜了，不删除牛奶'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '牛奶不新鲜 删除牛奶', polished: '牛奶新鲜了不要～删除牛奶'),
        isFalse,
      );
    });

    test('否定换了宾语归属、或句末否定只带宾语与「了」时要拒绝', () {
      // 样本矩阵③：全文否定计数不变，两个「删除」的否定标记正好对调。
      expect(
        validatePolishedText(original: '不要删除牛奶删除鸡蛋', polished: '删除牛奶不要删除鸡蛋'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '删除鸡蛋不要删除牛奶', polished: '不要删除鸡蛋删除牛奶'),
        isFalse,
      );
      // 样本矩阵④：句末否定之前有宾语、或其后跟着「了」，否定不顺延到下一个
      // 子句的动作。
      expect(
        validatePolishedText(original: '牛奶不要 删除鸡蛋', polished: '不要删除鸡蛋'),
        isFalse,
      );
      // 两侧分段相同也不行：原稿的归属有歧义（严格读法不顺延、宽松读法顺延），
      // 按裁定回退原文。
      expect(
        validatePolishedText(original: '牛奶不要 删除鸡蛋', polished: '牛奶不要，删除鸡蛋'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '牛奶 不要了 删除', polished: '不要删除牛奶'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '不要了 删除牛奶', polished: '不要删除牛奶了'),
        isFalse,
      );
    });

    test('否定挪到动作之后的子句等其他搬家一律拒绝', () {
      // 样本矩阵⑤；前两条已由「否定只作用于所在子句」用例覆盖。
      expect(
        validatePolishedText(original: '不要删除牛奶了', polished: '删除牛奶不要了'),
        isFalse,
      );
      // 样本矩阵⑥。
      expect(
        validatePolishedText(original: '不要删除牛奶记一笔鸡蛋', polished: '记一笔鸡蛋，不要删除牛奶'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '牛奶不好喝删除牛奶', polished: '牛奶好喝不要删除牛奶'),
        isFalse,
      );
      expect(
        validatePolishedText(
          original: '不想删除牛奶 记一笔鸡蛋',
          polished: '删除牛奶 不想记一笔鸡蛋',
        ),
        isFalse,
      );
      expect(
        validatePolishedText(original: '牛奶不再新鲜删除牛奶', polished: '牛奶新鲜了不要删除牛奶'),
        isFalse,
      );
      expect(
        validatePolishedText(
          original: '不要删除牛奶了记一笔鸡蛋',
          polished: '记一笔鸡蛋，不要删除牛奶了',
        ),
        isFalse,
      );
      expect(
        validatePolishedText(
          original: '不要帮我删除牛奶记一笔鸡蛋',
          polished: '帮我删除牛奶，不要记一笔鸡蛋',
        ),
        isFalse,
      );
      expect(
        validatePolishedText(original: '不到5元 记一笔午餐', polished: '不要记一笔午餐'),
        isFalse,
      );
    });

    test('原稿完全没有分隔时，只补出标点的整理稿通过', () {
      // 样本矩阵⑦。原稿没有边界，「不要」与「记一笔」之间隔着动作「删除」，
      // 否定被它接走；整理稿补的逗号只是把同样的归属写明。
      expect(
        validatePolishedText(
          original: '不要删除牛奶了记一笔鸡蛋',
          polished: '不要删除牛奶了，记一笔鸡蛋',
        ),
        isTrue,
      );
      expect(
        validatePolishedText(
          original: '不要帮我删除牛奶记一笔鸡蛋',
          polished: '不要帮我删除牛奶，记一笔鸡蛋',
        ),
        isTrue,
      );
      // 「不到5元」的否定之后不是透明内容，两侧的否定都管不到「记一笔」。
      expect(
        validatePolishedText(original: '不到5元记一笔午餐', polished: '不到5元，记一笔午餐'),
        isTrue,
      );
    });

    test('否定词之前只有人称、副词等透传词时，否定顺延到下一个子句的动作', () {
      // 样本矩阵⑧。识别稿按词加了空格，主语、助动词或副词与否定词落在同一段：
      // 「我没」「不用」「不要再」「也不要」去掉透传词后为空，否定顺延到下一个
      // 子句的「删除」；整理稿连写后同一子句里的否定同样管到它，必须通过。
      expect(
        validatePolishedText(original: '我没 删除牛奶', polished: '我没删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不用 删除牛奶', polished: '不用删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不要再 删除牛奶', polished: '不要再删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '也不要 删除鸡蛋', polished: '也不要删除鸡蛋'),
        isTrue,
      );
    });

    test('原稿没有分隔、整理稿补出标点：否定被前面的动作接走时通过', () {
      // 样本矩阵⑧。原稿没有边界时，「不要」与后面的「记一笔」之间隔着动作
      // 「删除」，否定被它接走；整理稿补的逗号只是把同样的归属写明。
      expect(
        validatePolishedText(original: '不要删除牛奶记一笔鸡蛋', polished: '不要删除牛奶，记一笔鸡蛋'),
        isTrue,
      );
      // 同一家族的数字形态：「不超过52.5元」的否定之后不是透明内容，两侧的
      // 否定都管不到后面的「记一笔」。
      expect(
        validatePolishedText(
          original: '不超过52.5元记一笔午餐',
          polished: '不超过52.5元，记一笔午餐',
        ),
        isTrue,
      );
    });

    test('其他忠实的语序整理与补标点通过', () {
      // 样本矩阵⑨。
      // 否定之前只有人称等透传内容：顺延到下一个子句，与整理稿连写后一致。
      expect(
        validatePolishedText(original: '我不要 删除牛奶', polished: '我不要删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '我不要 删除牛奶', polished: '不要删除牛奶'),
        isTrue,
      );
      // 「了」不算透明内容：两侧都不顺延，同样一致。
      expect(
        validatePolishedText(original: '牛奶 不要了 删除', polished: '牛奶不要了，删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '删除牛奶好不好', polished: '删除牛奶，好不好'),
        isTrue,
      );
      expect(
        validatePolishedText(
          original: '不要删除牛奶 记一笔鸡蛋',
          polished: '不要删除牛奶…记一笔鸡蛋',
        ),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不想删除牛奶', polished: '不要删除牛奶'),
        isTrue,
      );
      // 「把」是透传词，「牛奶」不是：两侧的「删除」都不被否定，归属一致。
      expect(
        validatePolishedText(original: '不要把牛奶 删除', polished: '不要把牛奶删除'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '今天别 删除牛奶', polished: '今天别删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '请不要 删除牛奶', polished: '请不要删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不要明天 删除牛奶', polished: '明天不要删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(
          original: '不要明天删除牛奶 记一笔鸡蛋',
          polished: '明天不要删除牛奶，记一笔鸡蛋',
        ),
        isTrue,
      );
      // 否定之后另有实义词：两侧的「删除」都不被否定，归属一致。
      expect(
        validatePolishedText(original: '牛奶不好喝删除牛奶', polished: '牛奶不好喝，删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '牛奶不新鲜了 删除牛奶', polished: '牛奶不新鲜了，删除牛奶'),
        isTrue,
      );
      // 「在18:30」是透明内容：否定顺延到下一个子句的「删除」。
      expect(
        validatePolishedText(original: '别在18:30 删除牛奶', polished: '18:30别删除牛奶'),
        isTrue,
      );
      expect(
        validatePolishedText(original: '不要删除牛奶', polished: '牛奶不要删除'),
        isTrue,
      );
    });

    test('已知局限：否定词之前有人名等实义词时归属有歧义，回退原文', () {
      // 样本矩阵⑩。原稿「张三不要」里的「张三」不是透传词：严格读法否定不
      // 顺延，宽松读法顺延，归属有歧义；整理稿连写后「删除」被否定。按裁定
      // 回退原文，整理稿被拒。
      expect(
        validatePolishedText(original: '张三不要 删除牛奶', polished: '张三不要删除牛奶'),
        isFalse,
      );
      expect(
        validatePolishedText(original: '张三不要删除牛奶', polished: '张三不要删除牛奶'),
        isTrue,
      );
    });

    test('标点「…」算子句边界，否定词之前的「麻烦」不挡顺延', () {
      // 规则 2 与规则 5(c) 的这两处在矩阵样本里区分不出来，这里各钉一条。
      // 「…」是标点，算子句边界：其后的「删除」由顺延的否定管到；若不算边界，
      // 它夹在否定与动作之间，忠实的整理稿会被误拒。
      expect(
        validatePolishedText(original: '我不要 …删除牛奶', polished: '我不要删除牛奶'),
        isTrue,
      );
      // 严格读法下否定词之前的「麻烦」与「请」一样视作透明内容。
      expect(
        validatePolishedText(original: '麻烦不要 删除牛奶', polished: '麻烦不要删除牛奶'),
        isTrue,
      );
    });
    test('交接反例：否定位置、宾语与并列边界必须保留', () {
      const cases = <(String, String, bool)>[
        ('牛奶不新鲜了删除牛奶', '牛奶新鲜了删除牛奶不要', false),
        ('牛奶不新鲜了删除牛奶', '删除牛奶不要', false),
        ('不要买牛奶记一笔鸡蛋5', '买牛奶记一笔鸡蛋5不要', false),
        ('不要把牛奶删除', '把牛奶删除，不要', false),
        ('不要用力删除牛奶', '用力删除牛奶，不要', false),
        ('不要用力删除牛奶', '不要用力。删除牛奶。', false),
        ('不要 用力 删除牛奶', '用力 删除牛奶 不要', false),
        ('不要把牛奶 删除', '把牛奶删除 不要', false),
        ('不要用力删除牛奶', '不用力，删除牛奶', false),
        ('不要删除牛奶删除鸡蛋', '不要删除鸡蛋，删除牛奶', false),
        ('删除鸡蛋不要删除牛奶', '删除牛奶，不要删除鸡蛋', false),
        ('不要删除牛奶和修改鸡蛋', '不要删除牛奶，修改鸡蛋', false),
        ('不要修改或删除记录', '不要修改，或删除记录', false),
        ('不许删除牛奶', '删除牛奶，不许', false),
        ('不可删除牛奶', '删除牛奶，不可', false),
        ('不准删除牛奶', '删除牛奶，不准', false),
        ('没有删除牛奶', '删除牛奶，没有', false),
        ('没有删除牛奶', '没删除牛奶', true),
        ('不要把牛奶删除', '不要删除牛奶', false),
        ('不要全部删除牛奶', '不要删除全部牛奶', false),
        ('别五点删除牛奶', '五点别删除牛奶', true),
        ('不要 再 删除牛奶', '再 删除牛奶 不要', false),
        ('不要 明天 删除牛奶', '明天 删除牛奶 不要', false),
        ('不要 帮我 删除牛奶', '帮我 删除牛奶 不要', false),
        ('不要 再 删除牛奶', '不要再删除牛奶', true),
        ('不要 明天 删除牛奶', '明天不要删除牛奶', true),
        ('不要 张三删除牛奶', '张三不要删除牛奶', false),
        ('张三不要 删除牛奶', '张三不要删除牛奶', false),
        ('张三不要删除牛奶', '张三不要删除牛奶', true),
        ('勿删牛奶', '删牛奶', false),
        ('不要删除牛奶记一笔鸡蛋', '不要，删除牛奶，记一笔鸡蛋', true),
        ('不要用力。删除牛奶', '不要用力删除牛奶', false),
        ('张三不轻易删除牛奶', '张三不轻易，删除牛奶', false),
        ('不要用力删除牛奶', '不要用力删除牛奶。', true),
        ('不要删除牛奶', '不要删除鸡蛋', false),
        ('不要删除牛奶和修改鸡蛋', '不要删除牛奶和修改鸡蛋。', true),
        ('不要修改，或删除记录', '不要修改或删除记录', false),
        ('不要买牛奶记一笔鸡蛋5', '不要买鸡蛋记一笔牛奶5', false),
        ('不喜欢牛奶', '喜欢牛奶不', false),
        ('不超过52.5元记一笔午餐', '不，超过52.5元记一笔午餐', false),
      ];
      for (final (original, polished, expected) in cases) {
        expect(
          validatePolishedText(original: original, polished: polished),
          expected,
          reason: '$original → $polished',
        );
      }
    });

    test('宾语与动作前缀中的日期和人称不得作为透传词抹掉', () {
      const cases = <(String, String)>[
        ('不要删除今天的待办删除明天的待办', '不要删除明天的待办，删除今天的待办'),
        ('不要删除我的记录删除他的记录', '不要删除他的记录，删除我的记录'),
        ('不要删除今天的待办', '不要删除明天的待办'),
        ('不要删除我的记录', '不要删除他的记录'),
        ('不要明天删除牛奶', '今天不要删除牛奶'),
        ('不要买今天的牛奶', '不要买明天的牛奶'),
        ('他不要删除牛奶', '我不要删除牛奶'),
      ];
      for (final (original, polished) in cases) {
        expect(
          validatePolishedText(original: original, polished: polished),
          isFalse,
          reason: '$original → $polished',
        );
      }
    });

    test('宾语名称中的符号、负号和内部空白不得当作标点丢弃', () {
      const cases = <(String, String)>[
        ('不要删除C++教程删除C教程', '不要删除C教程删除C++教程'),
        ('不要删除a_b文件删除ab文件', '不要删除ab文件删除a_b文件'),
        ('不要删除金额-35元的账单删除金额35元的账单', '不要删除金额35元的账单删除金额-35元的账单'),
        ('不要删除“牛奶”记录删除牛奶记录', '不要删除牛奶记录删除“牛奶”记录'),
        ('不要删除a b文件删除ab文件', '不要删除ab文件删除a b文件'),
      ];
      for (final (original, polished) in cases) {
        expect(
          validatePolishedText(
            original: cleanVoiceText(original),
            polished: polished,
          ),
          isFalse,
          reason: '$original → $polished',
        );
      }
    });

    test('透传词与跨多个空子句的顺延：忠实合并通过，否定挪位拒绝', () {
      // 各种修饰词均不得让否定在被分词后消失。完整列举回归词，避免只测少数词。
      const words = <String>[
        '一会儿',
        '需要',
        '应该',
        '应当',
        '可以',
        '能够',
        '可能',
        '愿意',
        '打算',
        '准备',
        '继续',
        '顺便',
        '一起',
        '马上',
        '立刻',
        '我们',
        '你们',
        '他们',
        '她们',
        '它们',
        '咱们',
        '大家',
        '今天',
        '明天',
        '昨天',
        '现在',
        '等会',
        '等下',
        '待会',
        '稍后',
        '回头',
        '早上',
        '上午',
        '中午',
        '下午',
        '晚上',
        '凌晨',
        '周末',
        '这会',
        '那会',
        '一会',
        '我',
        '你',
        '您',
        '他',
        '她',
        '它',
        '也',
        '再',
        '都',
        '就',
        '还',
        '先',
        '想',
        '要',
        '用',
        '能',
        '会',
        '需',
        '须',
        '得',
        '愿',
        '肯',
        '该',
        '敢',
        '把',
        '被',
        '给',
        '让',
        '使',
        '请',
        '帮',
        '替',
        '跟',
        '与',
        '及',
        '或',
        '而',
        '并',
        '去',
        '来',
        '在',
        '到',
        '向',
        '对',
        '为',
        '是',
        '和',
      ];
      for (final word in words) {
        final original = '不要 $word 删除牛奶';
        expect(
          validatePolishedText(original: original, polished: '不要$word删除牛奶'),
          isTrue,
          reason: '$word 必须保留顺延过来的否定',
        );
        expect(
          validatePolishedText(original: original, polished: '$word 删除牛奶 不要'),
          isFalse,
          reason: '$word 不能掩盖否定被搬到动作之后',
        );
      }
    });
  });
}
