// ============================================================================
// test/ai/connectivity_test.dart —— 降级状态机单测（转移表）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-3（降级状态机）
//       + requirements/agent-chat.md §4（CHAT-F05）
//
// 【转移表】
//   noKey ──配置 key──▶ normal
//   normal ──网络失败──▶ offline ──恢复──▶ normal
//   normal ──LLM 坏结构──▶ llmDegraded ──恢复──▶ normal
//   noKey / offline → 语音入口置灰（AD-011 ③）
// ============================================================================

import 'package:cc_helper_app/ai/connectivity.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('降级状态机', () {
    test('初始：无 key → noKey；语音入口置灰', () {
      final machine = AppConnectivityStateMachine();
      expect(machine.availability, AgentAvailability.noKey);
      expect(machine.voiceInputEnabled, isFalse);
    });

    test('初始：已配 key → normal；语音入口可用', () {
      final machine = AppConnectivityStateMachine(hasKey: true);
      expect(machine.availability, AgentAvailability.normal);
      expect(machine.voiceInputEnabled, isTrue);
    });

    test('noKey --配置 key--> normal', () {
      final machine = AppConnectivityStateMachine();
      machine.reportKeyConfigured();
      expect(machine.availability, AgentAvailability.normal);
      expect(machine.voiceInputEnabled, isTrue);
    });

    test('normal --网络失败--> offline；语音入口置灰', () {
      final machine = AppConnectivityStateMachine(hasKey: true);
      machine.reportNetworkFailure();
      expect(machine.availability, AgentAvailability.offline);
      expect(machine.voiceInputEnabled, isFalse);
    });

    test('offline --恢复--> normal（横幅自动消失）', () {
      final machine = AppConnectivityStateMachine(hasKey: true);
      machine.reportNetworkFailure();
      machine.reportRecovered();
      expect(machine.availability, AgentAvailability.normal);
      expect(machine.voiceInputEnabled, isTrue);
    });

    test('normal --LLM 坏结构--> llmDegraded（语音入口仍可用）', () {
      final machine = AppConnectivityStateMachine(hasKey: true);
      machine.reportLlmDegraded();
      expect(machine.availability, AgentAvailability.llmDegraded);
      expect(machine.voiceInputEnabled, isTrue);
    });

    test('noKey 不因一次「恢复」变成 normal（没配 key 就没有正常路径）', () {
      final machine = AppConnectivityStateMachine();
      machine.reportRecovered();
      expect(machine.availability, AgentAvailability.noKey);
    });

    test('快照：无 key 优先于网络状态', () {
      final machine = AppConnectivityStateMachine(hasKey: true);
      machine.update(
        const ConnectivitySnapshot(hasKey: false, networkReachable: true),
      );
      expect(machine.availability, AgentAvailability.noKey);
    });

    test('快照：断网 → offline', () {
      final machine = AppConnectivityStateMachine(hasKey: true);
      machine.update(
        const ConnectivitySnapshot(hasKey: true, networkReachable: false),
      );
      expect(machine.availability, AgentAvailability.offline);
    });

    test('快照：有 key 且网络可达 → normal', () {
      final machine = AppConnectivityStateMachine();
      machine.update(
        const ConnectivitySnapshot(hasKey: true, networkReachable: true),
      );
      expect(machine.availability, AgentAvailability.normal);
    });
  });
}
