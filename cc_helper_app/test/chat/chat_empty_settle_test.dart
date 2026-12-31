// ============================================================================
// test/chat/chat_empty_settle_test.dart —— 带工具的**空串结算**路径
// （批 11 S11-3 · AD-038③④ / 6A + 8A）
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-28-batch11/DISPATCH.md §S11-3
//       + docs/android/history/decisions.md AD-038③④（用户 2026-11-28 裁决）
//       + 批 10 真机补充验证（DEVICE-SUPPLEMENT §三/§四，chat_controller
//         `QueueTextDone` 空串分支的由来）
//
// 【8A 缺口与桩设计】
//   真机实测形态 = 模型只发 tool_calls 帧、`content` 为空（0 文本片段）→
//   队列整轮缓冲结算出**空串**。既有用例的结算串都带文本 —— 「流式累积 →
//   空串结算」这条内容路径没有覆盖。
//   → 本文件用 `_FrameStreamLlm` 按「轮」编排**帧内容**（零文本帧 + 仅 Done
//     → 整轮 buffer 结算出空串），真实走 `SerialSendQueue`（fake 通道驱动
//     真队列，不另造第二套队列语义）。用例承重在帧内容编排，不在逐帧微任务
//     的泵粒度（旧桩的单订阅流本就逐事件异步投递）。
//
// 【四用例】（AD-038④）
//   ① 空串结算 + 本轮有工具执行 → 气泡落占位文案（不再空白）；
//   ② 空串结算 + 无工具执行 → 气泡维持空（没有卡片可指，不谎称有操作）；
//   ③ 流式累积后结算带文本 → 结算文本原样落一次（不丢 / 不重 / 不占位）；
//   ④ 占位文案只改气泡显示，**不入历史持久层**。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// 【8A 可注入桩】逐帧异步下发的 fake LLM 通道（流式累积 → 空串结算）。
///
/// 与 `ScriptedLlmClient` 的差别：事件帧**一帧一个微任务**——上一帧先被
/// 控制器消费（气泡累积），下一帧才到；这才复现得出「流式累积后结算空串」
/// 的真实时序。按调用次序取「轮」，用尽后重复最后一轮（与旧桩同口径）。
class _FrameStreamLlm implements LlmClient {
  /// 构造桩（[turns] = 按调用次序编排的每轮 LLM 事件帧）。
  _FrameStreamLlm(this.turns);

  /// 按调用次序编排的「轮」；每轮 = 一段 LLM 事件帧。
  final List<List<LlmEvent>> turns;

  /// 已调用次数。
  int callCount = 0;

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    final index = callCount < turns.length ? callCount : turns.length - 1;
    callCount += 1;
    final controller = StreamController<LlmEvent>();
    final frames = turns[index];
    var next = 0;
    void pump() {
      if (next >= frames.length) {
        unawaited(controller.close());
        return;
      }
      controller.add(frames[next]);
      next += 1;
      scheduleMicrotask(pump);
    }

    scheduleMicrotask(pump);
    return controller.stream;
  }
}

/// 记账工具的调用帧（记账入参照 `tool_flow_test` 金样本）。
List<LlmEvent> _ledgerAddCall(String callId) {
  return toolCallEvents(callId, 'ledger.add', <String, Object>{
    'amount': 35.0,
    'category': '餐饮',
    'direction': 'out',
    'date': todayIso(),
  });
}

/// 组装容器（内存仓储 + 内存历史源；**不触盘、不触插件通道**）。
ProviderContainer _harness(LlmClient llm, InMemoryChatHistorySource history) {
  return ProviderContainer(
    overrides: [
      llmClientProvider.overrideWithValue(llm),
      scriptedChatModels,
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      toolServicesProvider.overrideWithValue(
        ToolServices(
          ledger: InMemoryLedgerRepository(),
          expiry: InMemoryExpiryRepository(),
          todo: InMemoryTodoRepository(),
          weight: InMemoryWeightRepository(),
          kit: const TransitionalKitService(),
        ),
      ),
      chatHistoryProvider.overrideWithValue(history),
    ],
  );
}

/// 流式气泡（本轮 agent 的文本条目；卡片条目带 `card` 不在此列）。
ChatEntry _agentBubble(ProviderContainer container) {
  return container
      .read(chatControllerProvider)
      .entries
      .where((entry) => entry.role == ChatRole.agent && entry.card == null)
      .single;
}

/// 让事件循环把挂起的微任务跑完（逐帧桩 + 队列结算 + 历史落盘都是异步链）。
Future<void> settle() async {
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('日常安排流式回复不显示空分类，结算后保留已有安排', () async {
    final llm = _FrameStreamLlm([
      const [
        TextDelta('今天的事目前是空的：\n\n- 日程：今天没有'),
        TextDelta('\n- 到期待办：今天没有\n- 习惯：共 1 个'),
        Done(),
      ],
    ]);
    final history = InMemoryChatHistorySource();
    final container = _harness(llm, history);
    addTearDown(container.dispose);
    final observed = <String>[];
    container.listen(chatControllerProvider, (_, state) {
      observed.addAll(
        state.entries
            .where((entry) => entry.role == ChatRole.agent)
            .map((entry) => entry.text),
      );
    });
    container.read(chatControllerProvider.notifier).send('打开日常安排，看看今天有什么');
    await settle();

    expect(_agentBubble(container).text, '- 习惯：共 1 个');
    expect(observed, contains(''));
    expect(observed, everyElement(isNot(contains('今天没有'))));
    expect(_agentBubble(container).status, ChatStatus.done);
    expect((await history.loadOlder()).entries.last.text, '- 习惯：共 1 个');
  });

  test('① 空串结算 + 本轮有工具执行 → 气泡落占位文案（AD-038③/6A）', () async {
    final llm = _FrameStreamLlm(<List<LlmEvent>>[
      // 第 1 轮：只发 tool_calls、零文本帧 —— 批 10 真机实测形态。
      _ledgerAddCall('c1'),
      // 第 2 轮（工具回填后的续跑）：模型不再给文本 → 空串结算。
      <LlmEvent>[const Done()],
    ]);
    final history = InMemoryChatHistorySource();
    final container = _harness(llm, history);
    addTearDown(container.dispose);

    container.read(chatControllerProvider.notifier).send('记一笔午餐 35');
    await settle();

    // 气泡落占位文案（钉 AD-038③ 原文）、状态收口为 done（不再空白）。
    final bubble = _agentBubble(container);
    expect(
      bubble.text,
      '（已执行操作，见下方卡片）',
      reason: '钉文案（decisions.md AD-038③ 原文）',
    );
    expect(bubble.status, ChatStatus.done);
    // 结果卡确实出了，且在气泡**下方**（文案方向的事实依据：气泡 Started 先建，
    // 卡片工具轮后追加，列表序渲染）。
    final entries = container.read(chatControllerProvider).entries;
    final bubbleIndex = entries.indexWhere(
      (entry) => entry.role == ChatRole.agent && entry.card == null,
    );
    final cardIndex = entries.indexWhere((entry) => entry.card != null);
    expect(cardIndex, isNot(-1), reason: '本轮出过结果卡（占位的现实依据）');
    expect(cardIndex, greaterThan(bubbleIndex), reason: '卡片在气泡下方，文案才指向成立');
    // 用户消息与结果卡落历史；只显示用的占位文案不另存。
    expect(history.length, 2);
    expect(
      (await history.loadOlder()).entries.map((entry) => entry.role),
      <String>['user', 'agent'],
    );
  });

  test('② 空串结算 + 无工具执行 → 气泡维持空（不落占位）', () async {
    final llm = _FrameStreamLlm(<List<LlmEvent>>[
      // 唯一一轮：无文本帧、无工具帧 → 空串结算且没有卡片可指。
      <LlmEvent>[const Done()],
    ]);
    final container = _harness(llm, InMemoryChatHistorySource());
    addTearDown(container.dispose);

    container.read(chatControllerProvider.notifier).send('在吗');
    await settle();

    final bubble = _agentBubble(container);
    expect(bubble.status, ChatStatus.done);
    expect(bubble.text, '', reason: '没有结果卡可指 → 不落「已执行」占位（维持批 10 口径）');
  });

  test('③ 流式累积后结算带文本 → 结算文本原样落一次（不丢 / 不重 / 不占位）', () async {
    final llm = _FrameStreamLlm(<List<LlmEvent>>[
      // 同一轮混合帧：先流式吐文本（逐帧累积进气泡），再发工具调用。
      <LlmEvent>[
        const TextDelta('在记了'),
        const TextDelta('，稍等'),
        ..._ledgerAddCall('c1'),
      ],
      // 续跑轮无文本 → 队列按整轮缓冲结算，结算串 = 已累积正文。
      <LlmEvent>[const Done()],
    ]);
    final container = _harness(llm, InMemoryChatHistorySource());
    addTearDown(container.dispose);

    container.read(chatControllerProvider.notifier).send('记一笔午餐 35');
    await settle();

    final bubble = _agentBubble(container);
    expect(bubble.text, '在记了，稍等', reason: '结算串与流式累积一致：原样落一次，不丢不重、不落占位');
    expect(bubble.status, ChatStatus.done);
  });

  test('④ 占位文案只改气泡显示，不入历史持久层（AD-038③）', () async {
    final llm = _FrameStreamLlm(<List<LlmEvent>>[
      _ledgerAddCall('c1'),
      <LlmEvent>[const Done()],
    ]);
    final history = InMemoryChatHistorySource();
    final container = _harness(llm, history);
    addTearDown(container.dispose);

    container.read(chatControllerProvider.notifier).send('记一笔午餐 35');
    await settle();

    // 前置：气泡确实落了占位（与 ① 同路径）。
    expect(_agentBubble(container).text, kToolOnlyTurnPlaceholder);
    // 历史里保存用户消息和独立结果卡；空串结算不产生占位气泡历史。
    final page = await history.loadOlder();
    expect(page.entries.length, 2, reason: '结果卡独立入历史，占位气泡不入历史');
    expect(page.entries.first.role, 'user');
    expect(page.entries.last.role, 'agent');
    expect(page.entries.last.card, isNotNull);
    expect(page.entries.last.text, isEmpty);
    expect(page.entries.first.text, '记一笔午餐 35');
    expect(
      page.entries.where(
        (entry) => entry.text.contains(kToolOnlyTurnPlaceholder),
      ),
      isEmpty,
      reason: '占位文案不得出现在历史持久层',
    );
  });
}
