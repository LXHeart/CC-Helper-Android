// ============================================================================
// test/chat/composer_rules_test.dart —— 输入区校验单测
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.2
//       · CHAT-AC-03：纯空白不可发送；
//       · CHAT-AC-04：单条 ≤ 2000 字，超限就地提示且**保留已输入内容**；
//       + docs/design/design-spec.md §2.6（>1800 起显示「N/2000」）
// ============================================================================

import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('输入区校验', () {
    test('空内容不可发送', () {
      final state = evaluateComposer(text: '', voiceAvailable: false);
      expect(state.canSend, isFalse);
      expect(state.length, 0);
      expect(state.showCounter, isFalse);
    });

    test('纯空白不可发送（CHAT-AC-03）', () {
      expect(evaluateComposer(text: '   ', voiceAvailable: false).canSend, isFalse);
      expect(evaluateComposer(text: '\n\t ', voiceAvailable: false).canSend, isFalse);
      expect(evaluateComposer(text: '　', voiceAvailable: false).canSend, isFalse);
    });

    test('有内容可发送', () {
      final state = evaluateComposer(text: '记一笔午餐 35', voiceAvailable: false);
      expect(state.canSend, isTrue);
      expect(state.length, 8);
    });

    test('计数阈值：>1800 才显示计数', () {
      expect(evaluateComposer(text: 'a' * 1800, voiceAvailable: false).showCounter, isFalse);
      expect(evaluateComposer(text: 'a' * 1801, voiceAvailable: false).showCounter, isTrue);
      expect(evaluateComposer(text: 'a' * 1801, voiceAvailable: false).counterText, '1801/2000');
    });

    test('恰好 2000 字可发送', () {
      final state = evaluateComposer(text: 'a' * 2000, voiceAvailable: false);
      expect(state.length, 2000);
      expect(state.overLimit, isFalse);
      expect(state.canSend, isTrue);
    });

    test('2001 字超限：禁发 + 提示（输入内容保留）（CHAT-AC-04）', () {
      final state = evaluateComposer(text: 'a' * 2001, voiceAvailable: false);
      expect(state.length, 2001);
      expect(state.overLimit, isTrue);
      expect(state.canSend, isFalse);
      expect(state.showCounter, isTrue);
      expect(state.text.length, 2001, reason: '已输入内容保留可编辑');
    });

    test('按码点计数（代理对算 1 个字）', () {
      final state = evaluateComposer(text: '🙂🙂🙂', voiceAvailable: false);
      expect(state.length, 3);
    });

    test('语音入口：批 1 恒不可用（语音属批 5）', () {
      expect(evaluateComposer(text: 'x', voiceAvailable: false).voiceEnabled, isFalse);
    });
  });
}
