// ============================================================================
// test/chat/chat_availability_source_test.dart —— 可用性**唯一真相源**回归
// ----------------------------------------------------------------------------
// 缺陷：D-B5-03（P1 · 批 5 走查 TC-B5-103 设备实锤 · release 15aabc84）
//   根因：`send()` 判 `state.availability`（ChatState 内**副本**）；会话内配 key
//   只更新 `connectivityProvider` → 副本滞留 noKey → 首条发送**静默**走规则路径
//   （零 LLM 尝试 → offline 永不触发；规则兜底**不带降级前缀**；消息**不标失败**）。
//   对称面：会话内清 key 后首条发送仍会尝试 LLM。
// 修复：可用性的**唯一真相源** = `connectivityProvider`；
//   `ChatState.availability` 副本**已删除**（消除第二真相源）。
//
// 【三件回归】
//   ① 会话内配 key 后首条发送**走 LLM 路径**（mock LlmClient 断言被调用）；
//   ② noKey 冷启动规则路径**不回归**（DoD 98：零请求仍在）；
//   ③ 会话内清 key 后首条发送**不再尝试 LLM**（对称路径）；
//   ＋ TC-B5-103 症状三联（失败标记 / 降级前缀 / offline）在控制器级复现。
// ============================================================================

import 'package:cc_helper_app/ai/key_store.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';

/// 让事件循环把挂起的微任务跑完（控制器内部有 `unawaited` 的异步路径）。
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 可变的密钥源（模拟设置页**写入**密钥 → 再回报状态机）。
class _MutableKeyStore extends KeyStore {
  _MutableKeyStore(this._key);

  String? _key;

  /// 设置当前密钥（设置页保存成功时调用）。
  set key(String? value) => _key = value;

  @override
  String? get currentKey => _key;
}

void main() {
  group('D-B5-03 · 会话内配 key', () {
    test('会话内配 key 后**首条发送走 LLM 路径**（不再静默走规则）', () async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final store = _MutableKeyStore(null);
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      // 冷启动：无 key → 规则模式（横幅如实显示）。
      // ⚠️ **必须先建立控制器**（真实路径：对话页在 app 启动时就挂载 →
      //   任何「启动时快照」都会在配 key **之前**取到）——否则本用例复现不出
      //   D-B5-03 根因（快照会取到配 key 之后的值）。
      final controller = container.read(chatControllerProvider.notifier);
      await settle();
      expect(container.read(connectivityProvider), AgentAvailability.noKey);

      // 会话内配 key（设置页路径：写密钥 + 只更新 provider）。
      store.key = 'sk-test';
      container.read(connectivityProvider.notifier).reportKeyConfigured();
      expect(container.read(connectivityProvider), AgentAvailability.normal);

      // 首条发送 → **必须**尝试 LLM（D-B5-03 根因修复点）。
      controller.send('记一笔午餐 35');
      await settle();

      expect(
        llm.callCount,
        1,
        reason: 'D-B5-03：会话内配 key 后首条发送必须走 LLM 路径',
      );
    });

    test('TC-B5-103 症状三联：配 key + 断网 → 失败标记 + 降级前缀 + offline',
        () async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const Fail(LlmError.network)],
        ],
      );
      final store = _MutableKeyStore(null);
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      // ⚠️ 先建立控制器（见上：真实路径下对话页先于配 key 挂载）。
      final controller = container.read(chatControllerProvider.notifier);
      await settle();
      store.key = 'sk-test';
      container.read(connectivityProvider.notifier).reportKeyConfigured();

      controller.send('记一笔宵夜 15');
      await settle();

      final entries = container.read(chatControllerProvider).entries;
      // ① 消息**标失败**（可重试）。
      final user = entries.firstWhere((ChatEntry e) => e.role == ChatRole.user);
      expect(user.status, ChatStatus.failed, reason: 'LLM 失败必须就地标失败');
      // ② 规则兜底**带降级前缀**接管（不是静默规则路径）。
      final replies = entries
          .where((ChatEntry e) => e.role == ChatRole.agent)
          .map((ChatEntry e) => e.text)
          .join(' | ');
      expect(
        replies,
        contains('连接不上服务'),
        reason: '降级兜底必须带前缀（否则用户以为走了正常路径）',
      );
      // ③ offline 触发 → 语音钮置灰（CHAT-AC-26）。
      expect(
        container.read(connectivityProvider),
        AgentAvailability.offline,
        reason: 'LLM 网络失败必须把状态机推到 offline',
      );
    });
  });

  group('D-B5-03 · noKey 冷启动不回归', () {
    test('未配 key → 规则路径，**零 LLM 请求**（DoD 98）', () async {
      final llm = ScriptedLlmClient();
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(chatControllerProvider.notifier);
      await settle();
      expect(container.read(connectivityProvider), AgentAvailability.noKey);

      controller.send('记一笔午餐 35');
      await settle();

      expect(
        llm.callCount,
        0,
        reason: 'DoD 98：未配 key 不发任何请求（修复不得破坏这条）',
      );
      // 规则路径照旧接管（本地规则模式出结果卡片）。
      final entries = container.read(chatControllerProvider).entries;
      expect(
        entries.any((ChatEntry e) => e.card != null),
        isTrue,
        reason: '未配 key → 本地规则模式照旧出卡片',
      );
    });
  });

  group('D-B5-03 · 会话内清 key（对称路径）', () {
    test('清 key 后首条发送**不再尝试 LLM**', () async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('记好了'), const Done()],
        ],
      );
      final store = _MutableKeyStore('sk-test');
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      // ⚠️ 先建立控制器（真实路径：对话页在 app 启动时就挂载）。
      final controller = container.read(chatControllerProvider.notifier);
      await settle();
      expect(container.read(connectivityProvider), AgentAvailability.normal);

      // 会话内清 key（设置页路径）。
      store.key = null;
      container.read(connectivityProvider.notifier).reportKeyCleared();
      expect(container.read(connectivityProvider), AgentAvailability.noKey);

      controller.send('记一笔午餐 35');
      await settle();

      expect(
        llm.callCount,
        0,
        reason: '清 key 后不得再尝试 LLM（对称缺陷一并闭合）',
      );
    });
  });
}
