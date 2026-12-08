import 'package:cc_helper_app/chat/nav_intent.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('日常安排及今天别名进入同一路由且否定命令不跳转', () {
    expect(parseNavIntent('打开日常安排')?.target, ChatNavTarget.today);
    expect(parseNavIntent('打开今天')?.target, ChatNavTarget.today);
    expect(parseNavIntent('不要打开日常安排'), isNull);
  });
  group('本地聊天导航识别 · plan.chatCommandSpec', () {
    final positiveCases = <({String phrase, ChatNavTarget target, bool bare})>[
      (phrase: '打开设置', target: ChatNavTarget.settings, bare: false),
      (phrase: '打开设置页', target: ChatNavTarget.settings, bare: false),
      (phrase: '打开设置页面', target: ChatNavTarget.settings, bare: false),
      (phrase: '打开设置界面', target: ChatNavTarget.settings, bare: false),
      (phrase: '帮我打开设置', target: ChatNavTarget.settings, bare: false),
      (phrase: '请帮我打开设置', target: ChatNavTarget.settings, bare: false),
      (phrase: '能不能打开设置', target: ChatNavTarget.settings, bare: false),
      (phrase: '能否打开数据中心', target: ChatNavTarget.dataCenter, bare: false),
      (phrase: '可以打开设置吗', target: ChatNavTarget.settings, bare: false),
      (phrase: '打开设置！', target: ChatNavTarget.settings, bare: false),
      (phrase: '打开，设置', target: ChatNavTarget.settings, bare: false),
      (phrase: '打开 设置', target: ChatNavTarget.settings, bare: false),
      (phrase: '进设置', target: ChatNavTarget.settings, bare: false),
      (phrase: '去数据中心看看', target: ChatNavTarget.dataCenter, bare: false),
      (phrase: '到数据中心看一下', target: ChatNavTarget.dataCenter, bare: false),
      (phrase: '带我去设置', target: ChatNavTarget.settings, bare: false),
      (phrase: '设置', target: ChatNavTarget.settings, bare: true),
      (phrase: '数据中心', target: ChatNavTarget.dataCenter, bare: true),
      (phrase: '我想打开数据中心，谢谢。', target: ChatNavTarget.dataCenter, bare: false),
    ];

    final negativeCases = <String>[
      '怎么打开设置',
      '设置怎么打开',
      '如何打开设置',
      '打开设置里的通知',
      '打开设置把提醒关了',
      '不要打开设置',
      '先别打开设置',
      '设置提醒我明天九点起床',
      '数据中心在哪',
      '打开数据中心看看这个月的记录',
      '设置一下提醒',
      '我想设置一个提醒',
      '把设置页的字体调大',
      '打开设置和数据中心',
      'OK',
    ];

    test('应当跳转的 19 句全部命中正确目标与 bare 标记', () {
      expect(positiveCases, hasLength(19));
      for (final testCase in positiveCases) {
        final intent = parseNavIntent(testCase.phrase);
        expect(intent, isNotNull, reason: testCase.phrase);
        expect(intent!.target, testCase.target, reason: testCase.phrase);
        expect(intent.bare, testCase.bare, reason: testCase.phrase);
      }
    });

    test('不得跳转的 15 句全部返回 null', () {
      expect(negativeCases, hasLength(15));
      for (final phrase in negativeCases) {
        expect(parseNavIntent(phrase), isNull, reason: phrase);
      }
    });

    test('首尾空白与全角标点规范化，动词和目标间允许逗号', () {
      final intent = parseNavIntent('  请打开，数据中心！  ');
      expect(intent, isA<NavigateTo>());
      expect(intent!.target, ChatNavTarget.dataCenter);
    });

    test('匹配目标后出现非句尾文字时不跳转', () {
      expect(parseNavIntent('打开数据中心看看这个月的记录'), isNull);
      expect(parseNavIntent('打开设置把提醒关了'), isNull);
    });

    test('裸目标标记为 bare=true', () {
      expect(parseNavIntent('设置')!.bare, isTrue);
      expect(parseNavIntent('数据中心')!.bare, isTrue);
    });
  });
}
