// ============================================================================
// test/chat/composer_rules_test.dart —— 输入区校验单测 + **语音互斥状态机**
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §2.2
//       · CHAT-AC-03：纯空白不可发送；
//       · CHAT-AC-04：单条 ≤ 2000 字，超限就地提示且**保留已输入内容**；
//       + docs/design/design-spec.md §2.6（>1800 起显示「N/2000」）
//       + §2.5 / AD-012 ⑬（打字与语音互斥四规则）
//       + CHAT-AC-25/26（noKey / offline → 语音置灰）
//       + CHAT-AC-27（权限被拒 → 置灰 + 就地引导）
// ============================================================================

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:flutter/gestures.dart' show kLongPressTimeout;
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
      expect(
        evaluateComposer(text: '   ', voiceAvailable: false).canSend,
        isFalse,
      );
      expect(
        evaluateComposer(text: '\n\t ', voiceAvailable: false).canSend,
        isFalse,
      );
      expect(
        evaluateComposer(text: '　', voiceAvailable: false).canSend,
        isFalse,
      );
    });

    test('有内容可发送', () {
      final state = evaluateComposer(text: '记一笔午餐 35', voiceAvailable: false);
      expect(state.canSend, isTrue);
      expect(state.length, 8);
    });

    test('计数阈值：>1800 才显示计数', () {
      expect(
        evaluateComposer(text: 'a' * 1800, voiceAvailable: false).showCounter,
        isFalse,
      );
      expect(
        evaluateComposer(text: 'a' * 1801, voiceAvailable: false).showCounter,
        isTrue,
      );
      expect(
        evaluateComposer(text: 'a' * 1801, voiceAvailable: false).counterText,
        '1801/2000',
      );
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

    test('语音入口：可用性由调用方给出（批 5 起接互斥状态机）', () {
      expect(
        evaluateComposer(text: 'x', voiceAvailable: false).voiceEnabled,
        isFalse,
      );
      expect(
        evaluateComposer(text: 'x', voiceAvailable: true).voiceEnabled,
        isTrue,
      );
    });
  });

  // ======================================================================
  // 语音互斥状态机（AD-012 ⑬）——**转移表全枚举**
  // ======================================================================
  group('草稿来源状态机（AD-012 ⑬ 四规则 · 全枚举）', () {
    test('规则①：手打文本 → handTyped（语音入口锁死的前提）', () {
      expect(
        resolveDraftOrigin(text: '记一笔午餐', current: DraftOrigin.none),
        DraftOrigin.handTyped,
      );
      expect(
        resolveDraftOrigin(text: 'a', current: DraftOrigin.handTyped),
        DraftOrigin.handTyped,
      );
    });

    test('规则③：整段清空 → none（此后按新发起通道重判）', () {
      for (final current in DraftOrigin.values) {
        expect(
          resolveDraftOrigin(text: '', current: current),
          DraftOrigin.none,
          reason: '来源=$current 清空后必须回到 none',
        );
        expect(
          resolveDraftOrigin(text: '   \n ', current: current),
          DraftOrigin.none,
          reason: '来源=$current 纯空白清空后必须回到 none',
        );
      }
    });

    test('规则④：语音稿部分编辑 → 仍 voice（不改标）', () {
      expect(
        resolveDraftOrigin(text: '记一笔午餐 36', current: DraftOrigin.voice),
        DraftOrigin.voice,
      );
      expect(
        resolveDraftOrigin(text: '记一笔', current: DraftOrigin.voice),
        DraftOrigin.voice,
      );
      expect(
        resolveDraftOrigin(text: '记一笔午餐 35 加个鸡腿', current: DraftOrigin.voice),
        DraftOrigin.voice,
      );
    });

    test('规则②：语音稿在框时再打字 → 仍是 voice（编辑不改标）', () {
      expect(
        resolveDraftOrigin(text: 'x', current: DraftOrigin.voice),
        DraftOrigin.voice,
      );
    });

    test('全枚举：来源 × 文本 → 目标来源（3 × 4 = 12 组）', () {
      const texts = <String?>[null, '', '   ', '记一笔午餐 35'];
      final expected = <String, DraftOrigin>{
        'none|空': DraftOrigin.none,
        'none|空白': DraftOrigin.none,
        'none|有字': DraftOrigin.handTyped,
        'handTyped|空': DraftOrigin.none,
        'handTyped|空白': DraftOrigin.none,
        'handTyped|有字': DraftOrigin.handTyped,
        'voice|空': DraftOrigin.none,
        'voice|空白': DraftOrigin.none,
        'voice|有字': DraftOrigin.voice,
      };
      for (final current in DraftOrigin.values) {
        for (final text in texts) {
          final value = text ?? '';
          final key =
              '${current.name}|${value.isEmpty ? '空' : (value.trim().isEmpty ? '空白' : '有字')}';
          expect(
            resolveDraftOrigin(text: value, current: current),
            expected[key],
            reason: '来源=$current 文本=$key',
          );
        }
      }
    });

    test('语音回填的来源恒为 voice（覆盖重录仍 voice）', () {
      expect(voiceFilledOrigin, DraftOrigin.voice);
    });
  });

  // ======================================================================
  // 语音入口置灰（四因合一 · 全枚举）
  // ======================================================================
  group('语音入口置灰判定（**需求推导的期望表** · 24 组）', () {
    /// 一组判定输入与**从需求规则推导**的期望结果。
    ///
    /// ⚠️ **不写「镜像决策树」**：期望值逐条**手写**并标注依据的需求条款
    ///   （review-testing-b5 · F2：镜像断言与实现同错时抓不住）。
    ///   优先级依据 = DELIVERY-voice §二.3 的席位口径（需求只约束
    ///   「无 key / 断网 → 置灰」「手打 → 置灰」，未规定彼此次序）：
    ///     ① 无 key → noKey（AD-011 ③：未配 key 语音入口不可用）
    ///     ② 断网   → offline（AD-011 ③）
    ///     ③ 权限被拒 → permissionDenied（CHAT-AC-27）
    ///     ④ 手打文本 → handTyped（AD-012 ⑬ 规则①）
    ///     ⑤ 其余（语音稿 / 空）→ none（AD-012 ⑬ 规则②：语音稿可重说）
    final expectations =
        <(AgentAvailability, DraftOrigin, bool, VoiceBlockReason)>[
          // ── normal（有 key + 网络可用）──
          (
            AgentAvailability.normal,
            DraftOrigin.none,
            false,
            VoiceBlockReason.none,
          ),
          (
            AgentAvailability.normal,
            DraftOrigin.none,
            true,
            VoiceBlockReason.permissionDenied,
          ),
          (
            AgentAvailability.normal,
            DraftOrigin.handTyped,
            false,
            VoiceBlockReason.handTyped,
          ),
          (
            AgentAvailability.normal,
            DraftOrigin.handTyped,
            true,
            VoiceBlockReason.permissionDenied,
          ),
          (
            AgentAvailability.normal,
            DraftOrigin.voice,
            false,
            VoiceBlockReason.none,
          ),
          (
            AgentAvailability.normal,
            DraftOrigin.voice,
            true,
            VoiceBlockReason.permissionDenied,
          ),
          // ── noKey（① 最优先：手打/权限/语音稿一律 noKey）──
          (
            AgentAvailability.noKey,
            DraftOrigin.none,
            false,
            VoiceBlockReason.noKey,
          ),
          (
            AgentAvailability.noKey,
            DraftOrigin.none,
            true,
            VoiceBlockReason.noKey,
          ),
          (
            AgentAvailability.noKey,
            DraftOrigin.handTyped,
            false,
            VoiceBlockReason.noKey,
          ),
          (
            AgentAvailability.noKey,
            DraftOrigin.handTyped,
            true,
            VoiceBlockReason.noKey,
          ),
          (
            AgentAvailability.noKey,
            DraftOrigin.voice,
            false,
            VoiceBlockReason.noKey,
          ),
          (
            AgentAvailability.noKey,
            DraftOrigin.voice,
            true,
            VoiceBlockReason.noKey,
          ),
          // ── offline（② 次之）──
          (
            AgentAvailability.offline,
            DraftOrigin.none,
            false,
            VoiceBlockReason.offline,
          ),
          (
            AgentAvailability.offline,
            DraftOrigin.none,
            true,
            VoiceBlockReason.offline,
          ),
          (
            AgentAvailability.offline,
            DraftOrigin.handTyped,
            false,
            VoiceBlockReason.offline,
          ),
          (
            AgentAvailability.offline,
            DraftOrigin.handTyped,
            true,
            VoiceBlockReason.offline,
          ),
          (
            AgentAvailability.offline,
            DraftOrigin.voice,
            false,
            VoiceBlockReason.offline,
          ),
          (
            AgentAvailability.offline,
            DraftOrigin.voice,
            true,
            VoiceBlockReason.offline,
          ),
          // ── llmDegraded（有 key + 网络可达 → 依赖口径满足 → 与 normal 同档）──
          (
            AgentAvailability.llmDegraded,
            DraftOrigin.none,
            false,
            VoiceBlockReason.none,
          ),
          (
            AgentAvailability.llmDegraded,
            DraftOrigin.none,
            true,
            VoiceBlockReason.permissionDenied,
          ),
          (
            AgentAvailability.llmDegraded,
            DraftOrigin.handTyped,
            false,
            VoiceBlockReason.handTyped,
          ),
          (
            AgentAvailability.llmDegraded,
            DraftOrigin.handTyped,
            true,
            VoiceBlockReason.permissionDenied,
          ),
          (
            AgentAvailability.llmDegraded,
            DraftOrigin.voice,
            false,
            VoiceBlockReason.none,
          ),
          (
            AgentAvailability.llmDegraded,
            DraftOrigin.voice,
            true,
            VoiceBlockReason.permissionDenied,
          ),
        ];

    test('24 组期望表逐条断言（期望值**手写**，非实现回显）', () {
      expect(expectations.length, 24, reason: '4 可用性 × 3 来源 × 2 权限');
      for (final row in expectations) {
        expect(
          resolveVoiceBlock(
            availability: row.$1,
            origin: row.$2,
            permissionDenied: row.$3,
          ),
          row.$4,
          reason: '可用性=${row.$1.name} 来源=${row.$2.name} 权限被拒=${row.$3}',
        );
      }
    });

    test('两两优先级（6 对，显式断言）', () {
      // ① 无 key > 手打互斥
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.noKey,
          origin: DraftOrigin.handTyped,
          permissionDenied: false,
        ),
        VoiceBlockReason.noKey,
        reason: '无 key 优先于手打互斥',
      );
      // ② 无 key > 权限被拒
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.noKey,
          origin: DraftOrigin.none,
          permissionDenied: true,
        ),
        VoiceBlockReason.noKey,
        reason: '无 key 优先于权限被拒',
      );
      // ③ 断网 > 手打互斥
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.offline,
          origin: DraftOrigin.handTyped,
          permissionDenied: false,
        ),
        VoiceBlockReason.offline,
        reason: '断网优先于手打互斥',
      );
      // ④ 断网 > 权限被拒
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.offline,
          origin: DraftOrigin.none,
          permissionDenied: true,
        ),
        VoiceBlockReason.offline,
        reason: '断网优先于权限被拒',
      );
      // ⑤ 权限被拒 > 手打互斥
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.normal,
          origin: DraftOrigin.handTyped,
          permissionDenied: true,
        ),
        VoiceBlockReason.permissionDenied,
        reason: '权限被拒优先于手打互斥（可行动项在前）',
      );
      // ⑥ llmDegraded **不**置灰（依赖口径 = 有 key + 网络可用）
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.llmDegraded,
          origin: DraftOrigin.none,
          permissionDenied: false,
        ),
        VoiceBlockReason.none,
        reason: 'llmDegraded 语音保持可用（AD-011 ③）',
      );
    });

    test('CHAT-AC-25：未配置 key → 语音置灰（**压过**手打互斥与权限被拒）', () {
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.noKey,
          origin: DraftOrigin.handTyped,
          permissionDenied: false,
        ),
        VoiceBlockReason.noKey,
        reason: '手打互斥不得盖过「无 key」',
      );
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.noKey,
          origin: DraftOrigin.handTyped,
          permissionDenied: true,
        ),
        VoiceBlockReason.noKey,
        reason: '权限被拒不得盖过「无 key」',
      );
    });

    test('CHAT-AC-26：断网 → 语音置灰（**压过**手打互斥与权限被拒）', () {
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.offline,
          origin: DraftOrigin.handTyped,
          permissionDenied: false,
        ),
        VoiceBlockReason.offline,
      );
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.offline,
          origin: DraftOrigin.handTyped,
          permissionDenied: true,
        ),
        VoiceBlockReason.offline,
      );
    });

    test('llmDegraded：语音**保持可用**（依赖口径 = 有 key + 网络可用）', () {
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.llmDegraded,
          origin: DraftOrigin.none,
          permissionDenied: false,
        ),
        VoiceBlockReason.none,
      );
    });

    test('CHAT-AC-31：手打文本存在 → 语音置灰；清空后恢复可用', () {
      final blocked = resolveVoiceBlock(
        availability: AgentAvailability.normal,
        origin: DraftOrigin.handTyped,
        permissionDenied: false,
      );
      expect(blocked, VoiceBlockReason.handTyped);
      final cleared = resolveDraftOrigin(
        text: '',
        current: DraftOrigin.handTyped,
      );
      expect(cleared, DraftOrigin.none);
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.normal,
          origin: cleared,
          permissionDenied: false,
        ),
        VoiceBlockReason.none,
      );
    });

    test('CHAT-AC-32：语音稿在框 → 语音仍可用（可重说覆盖）', () {
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.normal,
          origin: DraftOrigin.voice,
          permissionDenied: false,
        ),
        VoiceBlockReason.none,
      );
    });

    test('CHAT-AC-27：权限被拒 → 置灰（且优先于手打互斥，可行动）', () {
      expect(
        resolveVoiceBlock(
          availability: AgentAvailability.normal,
          origin: DraftOrigin.handTyped,
          permissionDenied: true,
        ),
        VoiceBlockReason.permissionDenied,
      );
    });
  });

  group('语音长按规则常量', () {
    test('空稿长按 500ms；语音稿长按在原生选词后保留完整 150ms 缓冲', () {
      expect(kEmptyVoiceHoldDelay, const Duration(milliseconds: 500));
      expect(kVoiceHoldDelay, const Duration(milliseconds: 500));
      expect(kVoiceDraftHoldDelay, const Duration(milliseconds: 650));
      expect(
        kVoiceDraftHoldDelay - kLongPressTimeout,
        const Duration(milliseconds: 150),
      );
      expect(kVoiceCancelArmDistance, 56);
      expect(kVoiceCancelDisarmDistance, 32);
    });
  });
}
