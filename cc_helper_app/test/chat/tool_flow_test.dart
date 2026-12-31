// ============================================================================
// test/chat/tool_flow_test.dart —— 对话控制器层的**双写消解状态机**（批 1 遗留消解）
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-22-batch1/README.md「遗留 2 = 双写风险」
//       + requirements/agent-tools.md §2.4（幂等与重试）+ §9（TOOL-AC-21）
//       + requirements/agent-chat.md §5（CHAT-F06）
//
// 【场景（批 1 原文）】
//   「规则接管已解析+重试 LLM 成功可能双落库」——
//   同一条用户输入，LLM 失败 → 本地规则兜底接管（落库）→ 用户点重试 →
//   LLM 成功 → tool_calls 再执行一次 → 同一笔账落两次。
//
// 【批 2 消解后的断言】
//   ① 两条路径**共用同一个执行器**（结构上只有一条落库通道）；
//   ② 共用**同一个消息 id 作为幂等作用域**；
//   ③ 命中「消息级已执行标记」→ **不重复落库**，复述既有结果卡片。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/date_utils.dart' show todayIso;
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// 让事件循环把挂起的微任务跑完（控制器内部有 `unawaited` 的异步路径）。
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _DelayedLedger extends InMemoryLedgerRepository {
  final started = Completer<void>();
  final release = Completer<void>();
  final completed = Completer<void>();
  int attempts = 0;

  @override
  Future<LedgerRecord> add(LedgerRecord record) async {
    attempts += 1;
    if (attempts == 1) {
      started.complete();
      await release.future;
      final saved = await super.add(record);
      completed.complete();
      return saved;
    }
    return super.add(record);
  }
}

void main() {
  test('快速重复重试保留当前回复，不重复发请求', () async {
    final llm = ScriptedLlmClient(autoClose: false);
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(chatControllerProvider.notifier);
    controller.send('你好');
    await settle();
    final id = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((entry) => entry.role == ChatRole.user)
        .id;
    llm.controllers.single.add(const Fail(LlmError.network));
    await settle();
    controller.retry(id);
    controller.retry(id);
    await settle();
    expect(llm.callCount, 2);
    llm.controllers.last.add(const TextDelta('这次正在回复'));
    await settle();
    final agentId = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((entry) => entry.text == '这次正在回复')
        .id;
    controller.retry(id);
    await settle();
    expect(
      container
          .read(chatControllerProvider)
          .entries
          .firstWhere((entry) => entry.id == agentId)
          .text,
      '这次正在回复',
    );
    llm.controllers.last.add(const Done());
    await settle();
    expect(llm.callCount, 2);
    expect(
      container
          .read(chatControllerProvider)
          .entries
          .firstWhere((entry) => entry.id == id)
          .status,
      ChatStatus.done,
    );
  });

  test('HTTP 429 显示固定限流提示；HTTP 500 仍用通用失败提示', () async {
    for (final scenario in <({int statusCode, String expectedReason})>[
      (statusCode: 429, expectedReason: '请求过于频繁，请稍后再试。'),
      (statusCode: 500, expectedReason: '这次没能完成，可以重试或先按固定句式记录。'),
    ]) {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[Fail(HttpOther(scenario.statusCode))],
        ],
      );
      final container = ProviderContainer(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
        ],
      );
      try {
        final controller = container.read(chatControllerProvider.notifier);
        controller.send('这次请求应失败');
        await settle();
        final failed = container
            .read(chatControllerProvider)
            .entries
            .singleWhere((entry) => entry.role == ChatRole.user);
        expect(failed.status, ChatStatus.failed);
        expect(failed.reason, scenario.expectedReason);
        if (scenario.statusCode == 429) {
          expect(failed.reason, isNot('这次没能完成，可以重试或先按固定句式记录。'));
          final ledger = container.read(toolServicesProvider).ledger;
          expect(await ledger.list(), isEmpty, reason: '429 限流不得运行本地规则或执行写操作');
          controller.retry(failed.id);
          await settle();
          expect(llm.callCount, 2, reason: '429 失败条目仍可重试');
          final retried = container
              .read(chatControllerProvider)
              .entries
              .singleWhere((entry) => entry.id == failed.id);
          expect(retried.status, ChatStatus.failed);
          expect(retried.reason, scenario.expectedReason);
        }
      } finally {
        container.dispose();
      }
    }
  });

  test('放弃失败消息不清掉另一条的处理中状态', () async {
    final llm = ScriptedLlmClient(autoClose: false);
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(chatControllerProvider.notifier);
    controller.send('稍后放弃这条失败消息');
    await settle();
    llm.controllers.single.add(const Fail(LlmError.network));
    await settle();
    controller.send('当前正在处理这一条');
    await settle();
    final users = container
        .read(chatControllerProvider)
        .entries
        .where((entry) => entry.role == ChatRole.user)
        .toList();
    expect(users.first.status, ChatStatus.failed);
    expect(users.last.status, ChatStatus.streaming);
    controller.abandon(users.first.id);
    await settle();

    expect(llm.callCount, 2);
    expect(container.read(chatControllerProvider).processing, isTrue);
    llm.controllers.last.add(const Done());
    await settle();
    expect(llm.callCount, 2);
    expect(container.read(chatControllerProvider).processing, isFalse);
  });

  test('第二笔缺金额时第一笔也不执行', () async {
    final llm = ScriptedLlmClient(
      responses: [
        [
          ...toolCallEvents('first', 'ledger.add', {
            'amount': 35,
            'category': '餐饮',
            'direction': 'out',
          }).where((e) => e is! Done),
          ...toolCallEvents('second', 'ledger.add', {
            'category': '交通',
            'direction': 'out',
          }),
        ],
      ],
    );
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
      ],
    );
    addTearDown(container.dispose);
    container.read(chatControllerProvider.notifier).send('记一笔午餐 35，再记一笔打车 6');
    await settle();
    expect(llm.callCount, 1);
    expect(
      container.read(chatControllerProvider).entries.last.text,
      contains('没有记账'),
    );
    expect(await container.read(toolServicesProvider).ledger.list(), isEmpty);
  });
  test('文本工具轮处理中放弃：已开始的一笔保留，后续工具与模型续轮停止', () async {
    final llm = ScriptedLlmClient(
      responses: [
        [
          ...toolCallEvents('first', 'ledger.add', <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
          }).where((event) => event is! Done),
          ...toolCallEvents('second', 'ledger.add', <String, Object>{
            'amount': 6.0,
            'category': '交通',
            'direction': 'out',
          }),
        ],
        const [TextDelta('两笔都记好了'), Done()],
      ],
    );
    final ledger = _DelayedLedger();
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('test-only')),
        toolServicesProvider.overrideWithValue(
          ToolServices(
            ledger: ledger,
            expiry: InMemoryExpiryRepository(),
            todo: InMemoryTodoRepository(),
            weight: InMemoryWeightRepository(),
            kit: const TransitionalKitService(),
          ),
        ),
      ],
    );
    addTearDown(() {
      if (!ledger.release.isCompleted) ledger.release.complete();
      container.dispose();
    });
    final controller = container.read(chatControllerProvider.notifier);
    controller.send('记一笔午餐 35，再记一笔打车 6');
    await ledger.started.future.timeout(const Duration(seconds: 4));
    final id = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((entry) => entry.role == ChatRole.user)
        .id;
    controller.abandon(id);
    await settle();
    ledger.release.complete();
    await ledger.completed.future;
    await settle();

    expect(ledger.attempts, 1, reason: '放弃后第二项工具不得开始');
    expect((await ledger.list()).map((record) => record.amountCents), [3500]);
    expect(llm.callCount, 1, reason: '取消后不继续发起模型请求');
    final state = container.read(chatControllerProvider);
    expect(
      state.entries.firstWhere((entry) => entry.id == id).status,
      ChatStatus.abandoned,
    );
    expect(state.processing, isFalse);
    expect(
      state.entries.where((entry) => entry.role == ChatRole.agent),
      isEmpty,
      reason: '迟到结果不复活被放弃的回复',
    );
  });

  test('规则接管已落库 → 重试 LLM 成功再调同一工具 → **只落一条**（TOOL-AC-21）', () async {
    // ⚠️ **裁定 B（批 4 主理人）· 日期与规则兜底同源**：幂等业务身份键含
    //   记账日期；规则兜底按 agent 层当天（`date_utils.todayIso()`→
    //   `DateTime.now()`）记账——脚本 LLM 那笔**写死日历日期**会在真实
    //   日历滚过后与规则笔不同日 → 双写消解不命中（TOOL-AC-21 假红）。
    //   注意 agent 层时钟不走 `coreNow`（core 与 agent 两条时钟链），
    //   钉 coreNow 无效 → 脚本侧改取同源当天，任何日历日恒同日。
    final today = todayIso();
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        // 第 1 次：网络失败 → 规则兜底接管。
        <LlmEvent>[const Fail(LlmError.network)],
        // 第 2 次（重试）：LLM 成功并发出 tool_calls（同一笔账）。
        toolCallEvents('c1', 'ledger.add', <String, Object>{
          'amount': 35.0,
          'category': '餐饮',
          'direction': 'out',
          'date': today,
        }),
        // 第 3 次：工具结果回填后的续轮 → 给出文本答复。
        <LlmEvent>[const TextDelta('记好了'), const Done()],
      ],
    );

    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(chatControllerProvider.notifier);

    // ① 发送 → LLM 失败 → 规则兜底接管（落库）。
    controller.send('记一笔午餐 35');
    await settle();
    expect(llm.callCount, 1);

    final ledger = container.read(toolServicesProvider).ledger;
    final afterRule = await ledger.list();
    expect(afterRule.length, 1, reason: '规则兜底接管 → 落库一条');

    // 流里应出现结果卡片（记录类直接落库 + 卡片，AD-007）。
    final cardsAfterRule = container
        .read(chatControllerProvider)
        .entries
        .where((ChatEntry entry) => entry.card != null)
        .toList();
    expect(cardsAfterRule.length, 1, reason: '规则路径也出结果卡片');
    expect(cardsAfterRule.first.card!.summary, contains('¥35.00'));

    // ② 用户点「重试」→ LLM 成功 → tool_calls 执行**同一笔**。
    final userEntryId = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((ChatEntry entry) => entry.role == ChatRole.user)
        .id;
    controller.retry(userEntryId);
    await settle();

    // ③ 断言：**只有一条**记录。
    final afterRetry = await ledger.list();
    expect(afterRetry.length, 1, reason: '双写消解：同一消息重试不得产生第二条业务记录（TOOL-AC-21）');

    // ④ 第二次出的是**复述**卡片（带「没有重复落库」披露）。
    final cards = container
        .read(chatControllerProvider)
        .entries
        .where((ChatEntry entry) => entry.card != null)
        .toList();
    final disclosures = cards
        .expand((entry) => entry.card!.disclosures)
        .map((d) => d.text)
        .join(' | ');
    expect(disclosures, contains('没有重复落库'));
  });

  test('同一消息重试 LLM 成功但**没有**工具调用 → 不产生任何记录', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        <LlmEvent>[const Fail(LlmError.network)],
        <LlmEvent>[const TextDelta('这次补上了'), const Done()],
      ],
    );
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(chatControllerProvider.notifier);
    controller.send('记一笔午餐 35');
    await settle();
    final ledger = container.read(toolServicesProvider).ledger;
    expect((await ledger.list()).length, 1, reason: '规则兜底已落库');

    final userEntryId = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((ChatEntry entry) => entry.role == ChatRole.user)
        .id;
    controller.retry(userEntryId);
    await settle();
    expect((await ledger.list()).length, 1, reason: '重试没有工具调用 → 不新增记录');
  });

  test('删除类工具走确认门：未同意前不删（CHAT-AC-11）', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('c1', 'expiry.delete', <String, Object>{
          'keyword': '牛奶',
        }),
        <LlmEvent>[const TextDelta('请选一件'), const Done()],
      ],
    );
    final services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: InMemoryExpiryRepository(
        items: <ExpiryRecord>[
          const ExpiryRecord(
            id: 'E1',
            name: '牛奶',
            categoryId: 'c_food',
            categoryName: '食品',
          ),
          const ExpiryRecord(
            id: 'E2',
            name: '牛奶',
            categoryId: 'c_daily',
            categoryName: '日用',
          ),
          const ExpiryRecord(
            id: 'E3',
            name: '牛奶',
            categoryId: 'c_other',
            categoryName: '其他',
          ),
        ],
      ),
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        scriptedChatModels,
        keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
        toolServicesProvider.overrideWithValue(services),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(chatControllerProvider.notifier);
    controller.send('把牛奶删了');
    await settle();

    final expiry = container.read(toolServicesProvider).expiry;
    expect((await expiry.list()).length, 3, reason: '未同意前不删');
    final cards = container
        .read(chatControllerProvider)
        .entries
        .where((ChatEntry entry) => entry.card != null)
        .toList();
    expect(cards.length, 1);
    expect(cards.first.card!.kind, CardKind.candidates, reason: '3 件牛奶 → 多候选卡');
    expect(cards.first.card!.rows.length, 3);
  });
}
