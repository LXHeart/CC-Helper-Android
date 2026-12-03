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

    test('否定字符数变化时拒绝', () {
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

    test('拒绝空稿与长度比例越界', () {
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
  });
}
