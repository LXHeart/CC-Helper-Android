// ============================================================================
// test/chat/briefing_render_test.dart —— 简报引导句的**渲染级**可见性
// ----------------------------------------------------------------------------
// 依据：docs/testing/defects/D-B6-05-briefing-guidance-invisible.md
//       （走查缺陷：TC-B6-101 设备上简报卡**看不到**引导句）
//       + docs/android/requirements/proactive.md §2.2（方案 A：四块摘要 + 可追问引导）
//       + PRO-AC-08 / PRO-AC-15
//
// 【为什么要有这条（测试盲区）】
//   上一轮只断言了 `entry.text`（**模型层**）→ 逻辑绿但**设备上零呈现**：
//   卡片条目在流里**只画卡片、不画气泡文本**（chat_page：`entry.card != null`
//   → 不渲染 entry.text）→ 引导句必须走 **pageHint 通道**才可见。
//   → 本文件改为**渲染级**断言：泵起真实视图，找**渲染出来的**引导句文本，
//     并验证它在 **ResultCard 之内**（即来自 `card.pageHint`）。
//
// 【覆盖】
//   ① 引导句在**渲染树**里可见（不是模型字段）；
//   ② 它**在结果卡内**（证明呈现通道是 pageHint，而非 entry.text 气泡）；
//   ③ `entry.text` 仍保留引导句（历史口径：卡片不落历史、文本入历史 —— 不动）；
//   ④ 引导句**入历史**（持久化口径不变）。
// ============================================================================

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/date_utils.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/agent/tools/ledger_tools.dart'
    show formatMoney;
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/notify/notify_prefs.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size;

import '../notify/notify_fakes.dart';
import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 引导句（期望值**照需求手写**：不从实现导出 → 口径改写必红）。
const String kGuidance = '今天的情况我整理在这儿了，想看哪一块直接说。';

/// 造一份**独立的**内存存储会话（每用例一份）。
Future<StorageSession> _buildSession() async {
  final store = FakeRawStore();
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return session;
}

/// **记账型**历史源（既读得动，也记下写入 → 验证「文本入历史」口径）。
class _RecordingHistorySource implements ChatHistorySource, ChatHistoryWriter {
  /// 追加进来的历史条目。
  final List<ChatHistoryEntry> appended = <ChatHistoryEntry>[];

  @override
  Future<void> append(ChatHistoryEntry entry) async {
    appended.add(entry);
  }

  @override
  Future<ChatHistoryPage> loadOlder({String? beforeId, int limit = 50}) async {
    return ChatHistoryPage.empty;
  }
}

void main() {
  testWidgets('简报引导句**渲染可见**（pageHint 通道 · D-B6-05）', (tester) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final session = await _buildSession();
    final history = _RecordingHistorySource();
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
        llmClientProvider.overrideWithValue(ScriptedLlmClient()),
        chatHistoryProvider.overrideWithValue(history),
        notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
        notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
        settingsPrefsProvider.overrideWith(
          (ref) async => MemorySettingsPrefs(),
        ),
      ],
    );
    addTearDown(container.dispose);

    // ⚠️ **生产链**：走真实控制器入口（无 key 也照常 · PRO-AC-15）→
    //   简报条目由控制器合成 → 视图只负责呈现。
    //   （不用 `Future.delayed` 等待：widget 测试的假时钟里定时器**不会被
    //     自动推进** → 只能用 `tester.pump` 推进。）
    await container
        .read(chatControllerProvider.notifier)
        .deliverBriefingIfNeeded();

    // ⚠️ **渲染级断言**：泵起真实页面 → 简报卡进消息流。
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const CcHelperApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // ① **渲染级**：引导句在渲染树里**可见**（不是模型字段）。
    final guidance = find.text(kGuidance);
    expect(
      guidance,
      findsOneWidget,
      reason: '简报引导句**渲染可见**（D-B6-05：设备上曾完全看不到）',
    );

    // ② 它**在结果卡之内** → 呈现通道 = `card.pageHint`（不是 entry.text 气泡：
    //    卡片条目在流里**不画气泡**，模型字段不会自己变成界面文本）。
    expect(
      find.ancestor(of: guidance, matching: find.byType(ResultCard)),
      findsOneWidget,
      reason: '引导句由**结果卡的 pageHint**呈现（与提醒卡 / 落点卡同通道）',
    );

    // ③ **模型口径不变**：`entry.text` 仍保留引导句（历史持久化口径不动）。
    final entry = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((ChatEntry e) => e.card?.module == CardModule.briefing);
    expect(
      entry.text,
      kGuidance,
      reason: '`entry.text` 保留引导句（卡片不落历史、文本入历史 —— 这条链不动）',
    );

    // ④ **历史口径不变**：引导句入历史。
    await tester.pump();
    expect(
      history.appended.any((ChatHistoryEntry e) => e.text == kGuidance),
      isTrue,
      reason: '引导句**入历史**（卡片不落历史、文本入历史）',
    );
  });

  test('生产链简报：当月扣款日已到的订阅 → 恰一块「待确认账单」（Q3 接线钉子）', () async {
    final session = await _buildSession();
    final history = _RecordingHistorySource();
    final container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
        llmClientProvider.overrideWithValue(ScriptedLlmClient()),
        chatHistoryProvider.overrideWithValue(history),
        notifyGatewayProvider.overrideWithValue(FakeNotifyGateway()),
        notifyPrefsProvider.overrideWith((ref) async => MemoryNotifyPrefs()),
        settingsPrefsProvider.overrideWith(
          (ref) async => MemorySettingsPrefs(),
        ),
      ],
    );
    addTearDown(container.dispose);

    // 前置：经命令层在**生产存储**里登记一条当月 1 号扣款的订阅
    // （扣款日 1 号 ≤ 今天 → 读侧幂等生成当月待确认账单）。
    final services = container.read(toolServicesProvider);
    final monthKey = todayIso().substring(0, 7);
    final added = await services.ledgerBudgetCommands!.addSubscription(
      name: '视频会员',
      amountCents: 2500,
      dayOfMonth: 1,
      startMonthKey: monthKey,
    );
    expect(added.ok, isTrue, reason: '前置：订阅经命令层登记成功');

    // ⚠️ **生产链**：真实控制器入口（与上一条渲染用例同一 harness）——
    //   简报由控制器合成，Q3 附加块来自 chat_controller 构造点传入的
    //   `ledgerBudgetExtrasProvider` → `ledgerBudgetBriefingExtras`。
    //   漏传 provider / 读链路断掉，本断言即红（评审 T2）。
    await container
        .read(chatControllerProvider.notifier)
        .deliverBriefingIfNeeded();

    final entry = container
        .read(chatControllerProvider)
        .entries
        .firstWhere((ChatEntry e) => e.card?.module == CardModule.briefing);
    final billFields = entry.card!.fields
        .where((CardField f) => f.label == '待确认账单')
        .toList();
    expect(
      billFields,
      hasLength(1),
      reason: '有当月待确认账单时，生产链简报恰含一块「待确认账单」附加块',
    );
    expect(billFields.single.value, contains('1 笔'), reason: '条数');
    expect(
      billFields.single.value,
      contains(formatMoney(2500)),
      reason: '金额',
    );
    expect(
      billFields.single.value,
      contains('确认入账'),
      reason: '确认入账引导（到数据中心确认）',
    );

    // 只提醒、不自动入账：生产链读完简报，账目仓储仍零账目。
    expect(
      await services.ledger.list(),
      isEmpty,
      reason: '附加块绝不调 ledger.add、不改账单状态',
    );
  });
}
