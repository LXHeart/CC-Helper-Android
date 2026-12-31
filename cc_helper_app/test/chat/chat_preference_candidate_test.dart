// ============================================================================
// test/chat/chat_preference_candidate_test.dart —— 对话候选偏好（PA-1B）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/personal-agent-design-2026-12-10.md 1.3.6
//       （候选偏好的检测口径与去重规则：两路检测、只生成待确认提议、
//         每轮至多 1 条、不自动写库、不声称已记住）
//       + docs/development/personal-agent-2026-12-10/workorders/PA-1B.md
//         §2 裁决 2（请求级内部 schema + 控制器拦截）、裁决 3（source 固定
//         correction）、裁决 5（规则路先跑 / 静默丢弃）、裁决 6（过期时长档位）、
//         裁决 9（候选卡两动作）、裁决 10（可信度固定 0.5）
//         §4 步骤 11、§5 步骤 11（测试计划 ①②③）；
//         §4 步骤 12、§5 步骤 12（测试计划 ①–⑨；本文件按 15 步计划记作步骤 13）
//
// 【本文件覆盖】
//   步骤 11（LLM 提议路）：
//   ① 首条请求 `tools` 尾部含 id `preference.candidate`（注册表投影 +1），
//      字段口径 = category 五档枚举 / title ≤40 / content ≤500 /
//      sourceDetail ≤200（可选）；system 带用途说明。
//   ② fake LLM 同轮返回「内部调用 + ledger.add」：内部调用在 `_onToolCalls`
//      交给 agent loop **之前**被摘出 → 落一条 pending 提议
//      （source='correction'、confidence=0.5、expiresAt≈now+90 天），
//      业务调用照常执行（台账有记录 / 有结果卡）；无「不在当前可用的工具
//      清单里」失败卡；续跑请求仍带内部 schema（tools 自动继承）；
//   ③ 参数非法（title 超 40 / 分类枚举外 / 缺 content）→ 静默丢弃、不崩、
//      无失败卡、无 pending，且不产生续跑请求；
//   附加：每轮多条内部调用只取第一条（第一条非法即丢弃，不再处理后续）；
//
//   步骤 13（规则路接线 + 候选卡 + 档位读取）：
//   ① 规则路命中 → 一条 pending 提议（source='correction'、0.5、来源说明
//      「对话中检测到纠错句式」）+ 「要不要记下……」agent 消息带候选卡
//      （模块 / 三字段 / 两个动作文案恰为「确认生效 / 不用记」；不出现
//      「已记住」「我记下了」）；LLM 路提议成功同样出卡；
//   ② 规则路先跑：同轮模型再发 `preference.candidate` → 只保留规则路一条；
//   ③ 已有 pending / 去重 merged / 7 天冷却 / duplicateTitle / limit →
//      一律静默丢弃（无卡、不打断本轮、不崩）；
//   ④ 候选卡动作：确认 → pending→active（0.7 / expiresAt=null）、卡原地收口；
//      不用记 → 条目删除 + 冷却表写入、卡收口；
//   ⑤ 未确认提议不进发送上下文（快照 / 偏好段不含该条）；
//   ⑥ `CardModule.preferenceCandidate` 渲染：名称、图标和松绿手帐配色
//      各出正确值；⑦ 过期时长按 `settingsPrefsProvider` 档位换算
//      （30 / 90 / 180，脏值回退 90）。
//
// ⚠️ 本批不运行测试（流程串行执行）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/domain_models.dart' show ExpiryRecord;
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_payload.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/result_card.dart';
import 'package:cc_helper_app/memory/preference_store.dart';
import 'package:cc_helper_app/memory/user_preference.dart';
// PA-1B 步骤 13：过期时长档位的**单一口径**已并回 settings 层
// （`resolvePreferenceCandidateTtlDays` 与两键常量在 settings_models /
// settings_store；chat_controller 不再复制档位常量）。
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// 真实存储会话（FakeRawStore 承载）——候选提议要断言「落没落盘 / 落了几条」，
/// 必须走 `PreferenceStore` 的真实写通道。
Future<StorageSession> _storageSession(FakeRawStore raw) async {
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  return session;
}

/// 控制器级容器（存储会话 + 假 LLM + 已配 key）。
ProviderContainer _container(StorageSession session, LlmClient llm) {
  return ProviderContainer(
    overrides: <Override>[
      storageSessionProvider.overrideWithValue(session),
      llmClientProvider.overrideWithValue(llm),
      scriptedChatModels,
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
    ],
  );
}

/// 让控制器内部 `unawaited` 的异步链（发送队列 / 历史写 / 工具轮）跑完。
Future<void> _settle() => pumpEventQueue(times: 60);

/// 等到条件成立再继续（有上界；条件永不成立时交给后续断言如实报错）。
Future<void> _settleUntil(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 异步条件的版本（要读存储 / 走真实写事务时用）。
Future<void> _settleUntilAsync(Future<bool> Function() condition) async {
  for (var i = 0; i < 200; i++) {
    if (await condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
}

/// 一条完整工具调用的事件组（不带 `Done`，便于同一轮拼多个调用）。
List<LlmEvent> _callEvents(
  String callId,
  String toolId,
  Map<String, Object> args,
) => <LlmEvent>[
  ToolCallStart(callId: callId, toolId: toolId),
  ToolCallArgsDelta(callId: callId, argsDelta: jsonEncode(args)),
  ToolCallEnd(callId: callId),
];

/// 一条**结果卡失败**为「不在当前可用的工具清单里」的条目（内部调用漏进
/// 执行器时的证据）。
bool _hasUnknownToolFailure(ChatState state) => state.entries.any(
  (entry) => (entry.card?.failureReason ?? '').contains('不在当前可用的工具清单里'),
);

/// 流里最新一条挂候选偏好卡的 agent 条目（PA-1B 步骤 13）。
ChatEntry? _candidateCardEntry(ProviderContainer container) {
  for (final entry in container.read(chatControllerProvider).entries.reversed) {
    if (entry.card?.module == CardModule.preferenceCandidate) return entry;
  }
  return null;
}

/// 流里所有挂候选偏好卡的条目（断言「只有一张卡 / 无卡」）。
List<ChatEntry> _candidateCardEntries(ProviderContainer container) {
  return container
      .read(chatControllerProvider)
      .entries
      .where((entry) => entry.card?.module == CardModule.preferenceCandidate)
      .toList();
}

/// 卡片字段值（按字段名）。
String? _cardField(CardPayload card, String label) {
  final matched = card.fields.where((field) => field.label == label).toList();
  return matched.isEmpty ? null : matched.first.value;
}

/// 直接落一份偏好信封（预置 pending / active / 冷却表）。
Future<void> _seedPreferences(
  FakeRawStore raw, {
  List<UserPreference> items = const <UserPreference>[],
  List<RejectedCandidate> rejected = const <RejectedCandidate>[],
}) async {
  await raw.write(
    StorageKeys.preferences,
    jsonEncode(
      PreferenceRead(
        'ok',
        items: items,
        rejectedCandidates: rejected,
        updatedAt: 1,
      ).toJson(),
    ),
  );
}

/// 构造一条测试偏好（createdAt / updatedAt / confirmedAt 自洽）。
UserPreference _preference({
  required String id,
  required String title,
  required String content,
  PreferenceCategory category = PreferenceCategory.other,
  PreferenceStatus status = PreferenceStatus.active,
  String source = 'manual',
  String sourceDetail = '',
  double confidence = 1.0,
}) {
  return UserPreference(
    id: id,
    category: category,
    title: title,
    content: content,
    status: status,
    source: source,
    sourceDetail: sourceDetail,
    createdAt: 1000,
    updatedAt: 1000,
    confirmedAt: status == PreferenceStatus.pending ? null : 1000,
    confidence: confidence,
  );
}

/// 附件读取器的测试替身：只回一段正文，不走文件 IO（评审 C4 用例用）。
class _TextPayloadLoader extends AttachmentPayloadLoader {
  const _TextPayloadLoader();

  @override
  Future<AttachmentLoadResult> loadAll(
    List<ChatAttachment> attachments, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async {
    if (attachments.isEmpty) {
      return const AttachmentLoadResult.loaded(
        AttachmentPayload(text: '', images: <String>[], notes: <String>[]),
      );
    }
    final texts = <String>[];
    final images = <String>[];
    final notes = <String>[];
    for (final attachment in attachments) {
      final result = await load(
        attachment,
        textLimit: textLimit,
        imageBudgetBytes: imageBudgetBytes,
      );
      final failure = result.failure;
      if (failure != null) return AttachmentLoadResult.failed(failure);
      final payload = result.payload!;
      if (payload.text.isNotEmpty) texts.add(payload.text);
      images.addAll(payload.images);
      notes.addAll(payload.notes);
    }
    return AttachmentLoadResult.loaded(
      AttachmentPayload(text: texts.join('\n\n'), images: images, notes: notes),
    );
  }

  @override
  Future<AttachmentLoadResult> load(
    ChatAttachment attachment, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async => const AttachmentLoadResult.loaded(
    AttachmentPayload(text: '附件正文', images: <String>[], notes: <String>[]),
  );
}

/// 断言候选提议默认按档位 N 天过期（±60s 容差）。
void _expectExpiresInDays(int? expiresAt, int days) {
  expect(expiresAt, isNotNull);
  final expected = DateTime.now()
      .add(Duration(days: days))
      .millisecondsSinceEpoch;
  expect(
    (expiresAt! - expected).abs(),
    lessThan(60000),
    reason: '候选提议过期时刻 = now + $days 天（PA-1B 裁决 6/10①）',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 轻偏好通道在测试里用空 mock（等价「未设置」）：`settingsPrefsProvider`
  // 走 SharedPreferences 而不是异常降级；需要档位的用例在容器创建前自设键值。
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  for (final changeTopic in [false, true]) {
    test('物品续页保留类别、关键词和位置，换话题或查完后停止续页 changeTopic=$changeTopic', () async {
      final session = await _storageSession(FakeRawStore());
      final llm = ScriptedLlmClient(
        responses: [
          [
            ..._callEvents('first', 'expiry.query', {
              'category': '食品',
              'keyword': '牛奶',
            }),
            const Done(),
          ],
          [const TextDelta('已列出'), const Done()],
          [const TextDelta('新话题'), const Done()],
          [const TextDelta('继续新话题'), const Done()],
        ],
      );
      final app = _container(session, llm);
      addTearDown(app.dispose);
      final repo = app.read(toolServicesProvider).expiry;
      final food =
          (await repo.categories()).where((c) => c.name == '食品').firstOrNull ??
          await repo.addCategory('食品');
      final other = await repo.addCategory('其他测试分类');
      for (var i = -1; i <= 101; i++) {
        final category = i < 0 ? other : food;
        await repo.add(
          ExpiryRecord(
            id: 'e${i.toString().padLeft(3, '0')}',
            name: i == 0 ? '面包' : '牛奶$i',
            categoryId: category.id,
            categoryName: category.name,
            directExpiryDate: '2027-01-01',
          ),
        );
      }
      final chat = app.read(chatControllerProvider.notifier);
      List<CardPayload> cards() => app
          .read(chatControllerProvider)
          .entries
          .map((e) => e.card)
          .whereType<CardPayload>()
          .where((c) => c.module == CardModule.expiry)
          .toList();
      chat.send('查询食品分类的牛奶');
      await _settleUntil(() => llm.requests.length >= 2);
      await _settle();
      expect(cards().single.rows, hasLength(50));
      expect(cards().single.pageHint, isNotNull);
      expect(cards().single.historySnapshot().pageHint, isNull);
      if (changeTopic) {
        chat.send('继续说说跑步');
        await _settle();
      } else {
        chat.send('继续');
        await _settle();
        chat.send('下一页');
        await _settle();
        expect(cards().map((c) => c.rows.length), [50, 50, 1]);
        expect(cards().last.pageHint, isNull);
        expect(cards().expand((c) => c.rows.map((r) => r.payload['id'])), [
          for (var i = 1; i <= 101; i++) 'e${i.toString().padLeft(3, '0')}',
        ]);
        expect(llm.requests, hasLength(2));
      }
      chat.send('继续');
      await _settle();
      expect(cards(), hasLength(changeTopic ? 1 : 3));
      expect(llm.requests, hasLength(changeTopic ? 4 : 3));
    });
  }

  test('耗尽工具轮后提示未完成，保留首笔账目，未执行的待办不会补写', () async {
    final session = await _storageSession(FakeRawStore());
    final llm = ScriptedLlmClient(
      responses: [
        [
          ..._callEvents('c0', 'ledger.add', {
            'amount': 35.0,
            'category': '餐饮',
            'direction': 'out',
          }),
          const Done(),
        ],
        for (var i = 1; i <= 3; i++)
          [..._callEvents('c$i', 'ledger.query', {}), const Done()],
        [
          ..._callEvents('c4', 'todo.add', {'title': '未执行的待办'}),
          const Done(),
        ],
        [const TextDelta('下一条已处理'), const Done()],
      ],
    );
    final app = _container(session, llm);
    addTearDown(app.dispose);
    final chat = app.read(chatControllerProvider.notifier);
    chat.send('午餐花了 35，顺便安排明天的事项');
    await _settleUntil(() => llm.requests.length >= 5);
    await _settle();
    final entries = app.read(chatControllerProvider).entries;
    expect(entries.any((e) => e.status == ChatStatus.incomplete), isTrue);
    expect(
      entries.any(
        (e) =>
            e.text.contains('未完成') &&
            e.text.contains('未执行') &&
            e.text.contains('待办'),
      ),
      isTrue,
    );
    chat.send('请继续聊天');
    await _settle();
    expect(app.read(chatControllerProvider).entries.last.text, '下一条已处理');
    expect(await app.read(toolServicesProvider).ledger.list(), hasLength(1));
    expect(await app.read(toolServicesProvider).todo.list(), isEmpty);
    expect(llm.requests, hasLength(6));
  });

  group('LLM 提议路 · 内部 schema 附加', () {
    test('首请求 tools 尾部含 preference.candidate（注册表投影 +1）；system 带用途说明', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('你好');
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settle();

      final request = llm.requests.first;
      final registryCount = container.read(toolRegistryProvider).tools.length;
      // 工单 §5 步骤 11①：注册表投影 + 请求级内部 schema 恰 1 条，且排在尾部；
      // 内部 schema 不在注册表（注册表口径不增）。
      expect(
        container.read(toolRegistryProvider).byId('preference.candidate'),
        isNull,
        reason: '请求级内部 schema 不是注册表工具',
      );
      expect(
        request.tools.length,
        registryCount + 1,
        reason: '内部 schema 只追加 1 条，不改注册表投影本身',
      );
      expect(request.tools.last.id, 'preference.candidate');
      expect(
        request.tools.where((schema) => schema.id == 'preference.candidate'),
        hasLength(1),
        reason: '只附加一次（续跑请求的继承另测）',
      );
      final schema = request.tools.last.jsonSchema;
      expect(schema['type'], 'object');
      final properties = schema['properties']! as Map<String, Object>;
      expect(
        properties.keys,
        containsAll(<String>['category', 'title', 'content', 'sourceDetail']),
      );
      final category = properties['category']! as Map<String, Object>;
      expect(category['type'], 'string');
      expect(category['enum'], <String>[
        'schedule',
        'diet',
        'spending',
        'places',
        'other',
      ], reason: '分类只能是五档存储值（不猜）');
      expect((properties['title']! as Map<String, Object>)['maxLength'], 40);
      expect((properties['content']! as Map<String, Object>)['maxLength'], 500);
      expect(
        (properties['sourceDetail']! as Map<String, Object>)['maxLength'],
        200,
      );
      expect(schema['required'], <String>['category', 'title', 'content']);
      expect(
        (schema['required']! as List<Object?>).contains('sourceDetail'),
        isFalse,
        reason: 'sourceDetail 可选（裁决 2）',
      );

      // 用途说明与 schema 同进（只提议 / 不执行 / 每轮至多一条 / 与正文分离）。
      final system = request.messages.first.content;
      expect(system, contains('preference.candidate'));
      expect(system, contains('只提议'));
      expect(system, contains('不执行'));
      expect(system, contains('每轮至多一条'));
      expect(system, contains('正文'));
    });
  });

  group('LLM 提议路 · 拦截点（摘出后走提议流程）', () {
    test('内部调用被摘出（不进执行器）：合法参数落一条 pending 提议；同轮业务调用照常执行', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[
            ..._callEvents('c-pref', 'preference.candidate', <String, Object>{
              'category': 'schedule',
              'title': '十一点前睡觉',
              'content': '晚上十一点前睡觉',
            }),
            ..._callEvents('c-ledger', 'ledger.add', <String, Object>{
              'amount': 35.0,
              'category': '餐饮',
              'direction': 'out',
            }),
            const Done(),
          ],
          <LlmEvent>[const TextDelta('记好了。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      // ⚠️ 用户文本刻意避开规则路句式（「以后别 / 我不吃 / 记住我 /
      //   下次提醒我」）：本用例只钉 LLM 路的摘出与提议流程；步骤 13 接入
      //   规则路（规则路先跑）后本用例不因路径优先序改变语义。
      chat.send('我平时晚上十一点前就睡了，午餐花了 35');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settleUntil(() => llm.requests.length >= 2);
      await _settle();

      // 提议落库：pending / correction / 0.5 / 默认档 90 天（裁决 3 / 10）。
      final read = await session.service.preferenceStore.loadState();
      expect(read.readable, isTrue);
      expect(read.items, hasLength(1));
      final item = read.items.single;
      expect(item.status, PreferenceStatus.pending, reason: '不自动生效');
      expect(item.source, 'correction');
      expect(item.category, PreferenceCategory.schedule);
      expect(item.title, '十一点前睡觉');
      expect(item.content, '晚上十一点前睡觉');
      expect(
        item.sourceDetail,
        '模型在对话中提议',
        reason: '模型没给 sourceDetail 时的固定来源说明',
      );
      expect(item.confidence, 0.5);
      expect(item.confirmedAt, isNull);
      final expectedExpiry = DateTime.now()
          .add(const Duration(days: 90))
          .millisecondsSinceEpoch;
      expect(item.expiresAt, isNotNull);
      expect(
        (item.expiresAt! - expectedExpiry).abs(),
        lessThan(60000),
        reason: '候选提议默认 90 天后过期（裁决 10①，默认档）',
      );

      // 业务调用照常执行（摘出只针对内部候选调用）。
      final records = await container.read(toolServicesProvider).ledger.list();
      expect(records.map((record) => record.amountCents), <int>[3500]);

      // 不进执行器：无「不在当前可用的工具清单里」失败卡，业务键台账也无该工具。
      final state = container.read(chatControllerProvider);
      expect(
        _hasUnknownToolFailure(state),
        isFalse,
        reason: '摘出发生在交给 runToolRound 之前，不能落执行器的 byId == null 失败卡',
      );
      final userEntry = state.entries.firstWhere(
        (entry) => entry.role == ChatRole.user,
      );
      final ledger = container.read(executionLedgerProvider);
      expect(
        ledger.recordsOf(
          ExecutionScope.message(userEntry.id),
          'preference.candidate',
        ),
        isEmpty,
        reason: '内部候选不是注册表工具，不进工具台账',
      );
      expect(
        ledger.recordsOf(ExecutionScope.message(userEntry.id), 'ledger.add'),
        hasLength(1),
      );

      // 续跑请求：内部 schema 自动继承；协议里只回填业务调用（被摘出的调用不出现在
      // assistant 的 tool_calls 里，模型仍能继续说话）。
      final resume = llm.requests[1];
      expect(resume.tools.last.id, 'preference.candidate');
      final assistantCalls = resume.messages
          .where((message) => message.role == 'assistant')
          .last
          .toolCalls
          .map((call) => call.name)
          .toList();
      expect(assistantCalls, <String>['ledger.add']);

      // LLM 路提议成功同样出候选卡（评审 T5：文件头声明的覆盖不能落空）。
      final cards = _candidateCardEntries(container);
      expect(cards, hasLength(1), reason: 'LLM 路 created 也追加一条带卡的 agent 消息');
      final cardEntry = cards.single;
      expect(cardEntry.role, ChatRole.agent);
      expect(cardEntry.text, contains('要不要记下'));
      expect(
        cardEntry.card!.summary,
        '要不要记下「十一点前睡觉」？',
        reason: '问句进卡片摘要（卡片条目只渲染卡片）',
      );
      expect(
        cardEntry.card!.actions.map((action) => action.label).toList(),
        <String>['确认生效', '不用记'],
        reason: '对话内候选卡两动作（裁决 9）',
      );

      // 提议不混进正文、不声称已记住（设计 1.4）。
      final agentTexts = state.entries
          .where((entry) => entry.role == ChatRole.agent)
          .map((entry) => entry.text);
      for (final text in agentTexts) {
        expect(text.contains('已记住'), isFalse);
        expect(text.contains('我记下了'), isFalse);
      }
    });

    test('参数非法（title 超 40 / 分类枚举外 / 缺 content）→ 静默丢弃、不崩、无失败卡、不续跑', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          // ① title 超 40 字。
          <LlmEvent>[
            ..._callEvents('c1', 'preference.candidate', <String, Object>{
              'category': 'diet',
              'title': '很长的标题' * 10,
              'content': '我不吃香菜',
            }),
            const Done(),
          ],
          // ② 分类枚举外。
          <LlmEvent>[
            const TextDelta('好的。'),
            ..._callEvents('c2', 'preference.candidate', <String, Object>{
              'category': 'food',
              'title': '不吃香菜',
              'content': '我不吃香菜',
            }),
            const Done(),
          ],
          // ③ 缺 content。
          <LlmEvent>[
            ..._callEvents('c3', 'preference.candidate', <String, Object>{
              'category': 'other',
              'title': '只给了标题',
            }),
            const Done(),
          ],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      for (final text in <String>['第一句', '第二句', '第三句']) {
        final before = llm.requests.length;
        chat.send(text);
        await _settleUntil(() => llm.requests.length > before);
        await _settleUntil(
          () => container
              .read(chatControllerProvider)
              .entries
              .where((entry) => entry.role == ChatRole.user)
              .every((entry) => entry.status == ChatStatus.done),
        );
        await _settle();
      }

      expect(llm.callCount, 3, reason: '内部调用被摘出后本轮无其它调用 → 不再出网续跑');
      final read = await session.service.preferenceStore.loadState();
      expect(read.readable, isTrue);
      expect(read.items, isEmpty, reason: '非法参数一律静默丢弃，不产生 pending');
      final state = container.read(chatControllerProvider);
      expect(_hasUnknownToolFailure(state), isFalse);
      expect(
        state.entries.where((entry) => entry.status == ChatStatus.failed),
        isEmpty,
        reason: '检测路不打断本轮对话（不出现失败态）',
      );
      final userEntries = state.entries
          .where((entry) => entry.role == ChatRole.user)
          .toList();
      expect(userEntries, hasLength(3));
      for (final entry in userEntries) {
        expect(entry.status, ChatStatus.done);
      }
    });

    test('每轮多条内部调用只取第一条（第一条非法即丢弃，不继续处理第二条）', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[
            // 第一条：title 超 40（非法）→ 应被丢弃。
            ..._callEvents('c1', 'preference.candidate', <String, Object>{
              'category': 'diet',
              'title': '很长的标题' * 10,
              'content': '我习惯喝无糖豆浆',
            }),
            // 第二条：合法——若实现错误地继续处理，就会落库（本用例能区分）。
            ..._callEvents('c2', 'preference.candidate', <String, Object>{
              'category': 'places',
              'title': '常去楼下超市',
              'content': '我常去楼下超市',
            }),
            const Done(),
          ],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我习惯喝无糖豆浆，也常去楼下超市');
      // 本轮只有内部调用：摘出后不续跑，收口为 done。
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user)
            .every((entry) => entry.status == ChatStatus.done),
      );
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(read.readable, isTrue);
      expect(read.items, isEmpty, reason: '每轮至多 1 条：只取第一条，第一条非法即丢弃、不继续处理后续候选');
      expect(llm.callCount, 1, reason: '摘出后不再续跑');
    });
  });

  // ── 步骤 13：规则路接线 + 候选卡（工单 §5 步骤 12 ①②）──────────────────
  group('规则路 · 候选卡（步骤 13）', () {
    test('规则路命中 → 一条 pending 提议 + 「要不要记下……」agent 消息带候选卡', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的，我注意。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('以后别在我睡觉时打电话');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settle();

      // 提议落库：pending / correction / 0.5 / 默认档 90 天（裁决 3 / 10）。
      final read = await session.service.preferenceStore.loadState();
      expect(read.readable, isTrue);
      expect(read.items, hasLength(1));
      final item = read.items.single;
      expect(item.status, PreferenceStatus.pending, reason: '不自动生效');
      expect(item.source, 'correction', reason: '对话检测路一律 correction（裁决 3）');
      expect(item.category, PreferenceCategory.schedule);
      expect(item.title, '以后别在我睡觉时打电话');
      expect(item.content, '以后别在我睡觉时打电话');
      expect(item.sourceDetail, '对话中检测到纠错句式', reason: '规则路固定来源说明');
      expect(item.confidence, 0.5, reason: '可信度初值固定 0.5（裁决 10②）');
      expect(item.confirmedAt, isNull);
      _expectExpiresInDays(item.expiresAt, 90);

      // 对话内候选卡：一条 agent 消息 + 卡片（模块 / 三字段 / 两动作）。
      final cards = _candidateCardEntries(container);
      expect(cards, hasLength(1), reason: '提议成功追加一条带卡的 agent 消息');
      final cardEntry = cards.single;
      expect(cardEntry.role, ChatRole.agent);
      expect(cardEntry.text, contains('要不要记下'));
      final card = cardEntry.card!;
      expect(card.kind, CardKind.confirm);
      expect(card.module, CardModule.preferenceCandidate);
      expect(card.status, ToolStatus.confirmPending);
      expect(card.statusLabel, '待确认', reason: '状态不只靠颜色表意');
      expect(
        card.summary,
        '要不要记下「以后别在我睡觉时打电话」？',
        reason: '问句进卡片摘要行（卡片条目只渲染卡片、不渲染气泡文本）',
      );
      expect(_cardField(card, '分类'), '作息');
      expect(_cardField(card, '内容'), '以后别在我睡觉时打电话');
      expect(
        card.disclosures.map((entry) => entry.text),
        contains('来源：对话中检测到纠错句式'),
      );
      expect(card.actions.map((action) => action.label).toList(), <String>[
        '确认生效',
        '不用记',
      ], reason: '对话内新卡文案（裁决 9；记忆页现有卡「确认生效 / 不用此条」不动）');
      expect(card.actions.first.id, preferenceCandidateConfirmActionId);
      expect(card.actions.last.id, preferenceCandidateRejectActionId);
      expect(
        card.actions.first.payload[preferenceCandidateIdPayloadKey],
        item.id,
        reason: '动作只带稳定 id（确认时按 id 现读条目）',
      );

      // 不声称已记住（设计 1.4）；本轮对话照常完成、无失败态。
      final state = container.read(chatControllerProvider);
      final agentTexts = state.entries
          .where((entry) => entry.role == ChatRole.agent)
          .map((entry) => entry.text);
      for (final text in agentTexts) {
        expect(text.contains('已记住'), isFalse);
        expect(text.contains('我记下了'), isFalse);
      }
      expect(
        state.entries.where((entry) => entry.status == ChatStatus.failed),
        isEmpty,
        reason: '检测路不打断本轮对话',
      );
    });

    test('规则路先跑：同轮模型再发 preference.candidate → 只保留规则路一条', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          // 模型同轮提议一条**不同内容**的候选（若被接受会变成第 2 条）。
          <LlmEvent>[
            ..._callEvents('c-pref', 'preference.candidate', <String, Object>{
              'category': 'diet',
              'title': '不吃香菜',
              'content': '我不吃香菜',
            }),
            const Done(),
          ],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('以后别在我睡觉时打电话');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settleUntil(() => llm.requests.isNotEmpty);
      // 等本轮结算（证明模型的候选调用确实被处理过：否则「只有一条」可能只是
      //   还没跑到 LLM 路，本用例会失去区分力）。
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user)
            .every((entry) => entry.status == ChatStatus.done),
      );
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(read.items, hasLength(1), reason: '每轮至多 1 条（设计 1.3.6）');
      expect(
        read.items.single.content,
        '以后别在我睡觉时打电话',
        reason: '规则路先跑、规则路胜出（裁决 5）',
      );
      expect(read.items.single.category, PreferenceCategory.schedule);
      expect(_candidateCardEntries(container), hasLength(1), reason: '只出一张卡');
      expect(llm.callCount, 1, reason: '内部调用被摘出后无其它调用 → 不续跑');
    });

    test('规则路命中但只 merged：同轮模型的不同内容候选同样被抑制（裁决 5）', () async {
      // 评审 T3：上一条用例里规则路已创建 pending，LLM 路的 propose 本来就会
      //   被 store 的 pendingExists 丢弃——删掉「命中即结束本轮检测」的抑制也
      //   无法区分。本用例让规则路**只走 merged**（同内容已 active），同轮模型
      //   再提一条不同内容的候选：没有抑制时它会新建 pending 并出卡。
      final raw = FakeRawStore();
      await _seedPreferences(
        raw,
        items: <UserPreference>[
          _preference(
            id: 'preference_active',
            title: '以后别在我睡觉时打电话',
            content: '以后别在我睡觉时打电话',
            category: PreferenceCategory.schedule,
            source: 'correction',
            sourceDetail: '对话中检测到纠错句式',
            confidence: 0.7,
          ),
        ],
      );
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[
            ..._callEvents('c-pref', 'preference.candidate', <String, Object>{
              'category': 'diet',
              'title': '不吃香菜',
              'content': '我不吃香菜',
            }),
            const Done(),
          ],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('以后别在我睡觉时打电话');
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user)
            .every((entry) => entry.status == ChatStatus.done),
      );
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(
        read.items,
        hasLength(1),
        reason: '规则路命中（含 merged）即结束本轮检测；否则会多出一条 pending',
      );
      expect(read.items.single.id, 'preference_active');
      expect(read.items.single.status, PreferenceStatus.active);
      expect(
        read.items.single.sourceDetail,
        contains(PreferenceStore.duplicateDetailNote),
        reason: '前提：规则路确实命中并走了 merged 路径',
      );
      expect(_candidateCardEntries(container), isEmpty, reason: 'merged 不出卡');
      expect(llm.callCount, 1, reason: '内部调用被摘出后无其它调用 → 不续跑');
    });
  });

  // ── 步骤 13：静默丢弃 / 去重 / 冷却（工单 §5 步骤 12 ③④⑤⑨）──────────
  group('候选检测 · 静默丢弃（裁决 4/5 · 评审 P4）', () {
    test('CC-0263 同一偏好到期后再提出，显示新有效期并绑定新卡', () async {
      const content = '以后别在我睡觉时打电话';
      final session = await _storageSession(FakeRawStore());
      final prefs = session.service.preferenceStore;
      await prefs.propose(
        category: PreferenceCategory.schedule,
        title: content,
        content: content,
        source: 'correction',
        expiresAt: DateTime.now().millisecondsSinceEpoch - 1000,
      );
      final old = (await prefs.loadState()).items.single;
      final llm = ScriptedLlmClient(
        responses: [
          [const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      container.read(chatControllerProvider.notifier).send(content);
      await _settleUntil(() => _candidateCardEntries(container).isNotEmpty);
      await _settle();
      final item = (await prefs.loadState()).items.single;
      expect(item.id, isNot(old.id));
      expect(item.status, PreferenceStatus.pending);
      _expectExpiresInDays(item.expiresAt, 90);
      final card = _candidateCardEntries(container).single.card!;
      final expiry = DateTime.fromMillisecondsSinceEpoch(item.expiresAt!);
      expect(
        card.disclosures.map((d) => d.text),
        contains('候选有效至 ${expiry.toString().substring(0, 16)}'),
      );
      expect(
        card.actions.first.payload[preferenceCandidateIdPayloadKey],
        item.id,
      );
    });

    test('已有 pending 时不同内容候选 → 静默丢弃（条目数不变、无卡、本轮照常完成）', () async {
      final raw = FakeRawStore();
      await _seedPreferences(
        raw,
        items: <UserPreference>[
          _preference(
            id: 'preference_seed',
            title: '常去那家超市',
            content: '我常去那家超市',
            category: PreferenceCategory.places,
            status: PreferenceStatus.pending,
            source: 'correction',
            sourceDetail: '模型在对话中提议',
            confidence: 0.5,
          ),
        ],
      );
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我不吃香菜');
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user)
            .every((entry) => entry.status == ChatStatus.done),
      );
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(read.items, hasLength(1), reason: 'pendingExists 静默丢弃，不覆盖已有提议');
      expect(read.items.single.id, 'preference_seed');
      expect(_candidateCardEntries(container), isEmpty, reason: '被丢弃的候选不出卡');
      final state = container.read(chatControllerProvider);
      expect(_hasUnknownToolFailure(state), isFalse);
      expect(
        state.entries.where((entry) => entry.status == ChatStatus.failed),
        isEmpty,
        reason: '检测路静默丢弃、不打断本轮',
      );
    });

    test('与 active 同内容 → merged、无卡、sourceDetail 追加固定句', () async {
      final raw = FakeRawStore();
      await _seedPreferences(
        raw,
        items: <UserPreference>[
          _preference(
            id: 'preference_active',
            title: '以后别在我睡觉时打电话',
            content: '以后别在我睡觉时打电话',
            category: PreferenceCategory.schedule,
            source: 'correction',
            sourceDetail: '模型在对话中提议',
          ),
        ],
      );
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('以后别在我睡觉时打电话');
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user)
            .every((entry) => entry.status == ChatStatus.done),
      );
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(read.items, hasLength(1), reason: '命中去重不新增条目');
      final item = read.items.single;
      expect(item.id, 'preference_active');
      expect(item.status, PreferenceStatus.active);
      expect(
        item.sourceDetail,
        contains(PreferenceStore.duplicateDetailNote),
        reason: '在原 sourceDetail 后追加固定句（裁决 4）',
      );
      expect(
        _candidateCardEntries(container),
        isEmpty,
        reason: 'merged 不出卡、不提示（裁决 4/5）',
      );
    });

    test('7 天冷却内同内容不再提议（不发卡、不新增条目）', () async {
      final raw = FakeRawStore();
      await _seedPreferences(
        raw,
        rejected: <RejectedCandidate>[
          RejectedCandidate(
            category: 'schedule',
            content: '以后别在我睡觉时打电话',
            rejectedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        ],
      );
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('以后别在我睡觉时打电话');
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user)
            .every((entry) => entry.status == ChatStatus.done),
      );
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(read.items, isEmpty, reason: '7 天冷却内同指纹不再提议');
      expect(_candidateCardEntries(container), isEmpty);
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.status == ChatStatus.failed),
        isEmpty,
      );
    });

    test('同标题不同内容（duplicateTitle）→ 静默丢弃、无卡、本轮照常完成', () async {
      final raw = FakeRawStore();
      await _seedPreferences(
        raw,
        items: <UserPreference>[
          _preference(
            id: 'preference_active',
            title: '十一点前睡觉',
            content: '我平时十一点前就睡了',
            category: PreferenceCategory.schedule,
          ),
        ],
      );
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[
            ..._callEvents('c-pref', 'preference.candidate', <String, Object>{
              'category': 'schedule',
              'title': '十一点前睡觉',
              'content': '晚上十一点前上床',
            }),
            const Done(),
          ],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我今天有点累');
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user)
            .every((entry) => entry.status == ChatStatus.done),
      );
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(read.items, hasLength(1), reason: 'duplicateTitle 静默丢弃、条目数不变');
      expect(read.items.single.id, 'preference_active');
      expect(_candidateCardEntries(container), isEmpty);
      final state = container.read(chatControllerProvider);
      expect(_hasUnknownToolFailure(state), isFalse);
      expect(
        state.entries.where((entry) => entry.status == ChatStatus.failed),
        isEmpty,
      );
    });

    test('50 条上限（limit）→ 静默丢弃、无卡、本轮照常完成', () async {
      final raw = FakeRawStore();
      await _seedPreferences(
        raw,
        items: <UserPreference>[
          for (var i = 0; i < PreferenceStore.maxItems; i++)
            _preference(id: 'preference_$i', title: '偏好$i', content: '内容$i'),
        ],
      );
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[
            ..._callEvents('c-pref', 'preference.candidate', <String, Object>{
              'category': 'other',
              'title': '新偏好',
              'content': '一条新的偏好内容',
            }),
            const Done(),
          ],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我今天有点累');
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settleUntil(
        () => container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.role == ChatRole.user)
            .every((entry) => entry.status == ChatStatus.done),
      );
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(
        read.items,
        hasLength(PreferenceStore.maxItems),
        reason: 'limit 静默丢弃',
      );
      expect(_candidateCardEntries(container), isEmpty);
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((entry) => entry.status == ChatStatus.failed),
        isEmpty,
      );
    });
  });

  // ── 步骤 13：候选卡动作（工单 §5 步骤 12 ⑥）────────────────────────────
  group('候选卡动作（裁决 9）', () {
    test('点「确认生效」→ pending→active（0.7 / 不过期）、卡原地收口', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我不吃香菜');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settle();
      final cardEntry = _candidateCardEntry(container)!;
      final confirmAction = cardEntry.card!.actions.firstWhere(
        (action) => action.id == preferenceCandidateConfirmActionId,
      );
      chat.onCardAction(confirmAction);
      await _settleUntilAsync(() async {
        final read = await session.service.preferenceStore.loadState();
        return read.items.isNotEmpty &&
            read.items.single.status == PreferenceStatus.active;
      });
      await _settle();

      final item =
          (await session.service.preferenceStore.loadState()).items.single;
      expect(item.status, PreferenceStatus.active);
      expect(
        item.confidence,
        0.7,
        reason: '确认按来源重算可信度（correction → 0.7，设计 1.3.2 表）',
      );
      expect(item.expiresAt, isNull, reason: '确认后过期时间清空');
      expect(item.confirmedAt, isNotNull);
      expect(item.source, 'correction', reason: 'source 在提议时定死');

      final updated = _candidateCardEntry(container)!;
      expect(updated.id, cardEntry.id, reason: '卡片原地收口，不另发一条');
      expect(updated.card!.module, CardModule.preferenceCandidate);
      expect(updated.card!.status, ToolStatus.ok);
      expect(updated.card!.statusLabel, '已生效');
      expect(updated.card!.summary, '「我不吃香菜」已生效。');
      expect(updated.card!.actions, isEmpty, reason: '动作已消费，不可重复点');
      expect(updated.text, contains('已生效'));
    });

    test('条目已在记忆页确认（active）→ 卡片收口「已生效」，不误报停用（评审 T7）', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我不吃香菜');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settle();
      final cardEntry = _candidateCardEntry(container)!;
      // 记忆页先确认（card 仍挂在对话里，动作还没被消费）→ 再点卡片「确认生效」。
      await session.service.preferenceStore.confirm(
        (await session.service.preferenceStore.loadState()).items.single,
      );

      chat.onCardAction(
        cardEntry.card!.actions.firstWhere(
          (action) => action.id == preferenceCandidateConfirmActionId,
        ),
      );
      await _settleUntil(
        () => _candidateCardEntry(container)!.card!.actions.isEmpty,
      );
      await _settle();

      final updated = _candidateCardEntry(container)!;
      expect(updated.id, cardEntry.id);
      expect(updated.card!.status, ToolStatus.ok);
      expect(updated.card!.statusLabel, '已生效');
      expect(updated.card!.statusLabel, isNot('已停用'));
      expect(updated.card!.summary, '「我不吃香菜」已生效。');
      expect(updated.card!.actions, isEmpty);
      final disclosures = updated.card!.disclosures
          .map((entry) => entry.text)
          .join('\n');
      expect(disclosures, isNot(contains('已在记忆页停用')));
      // 没有新建任何东西：仍只有原来那一条 active。
      final after = await session.service.preferenceStore.loadState();
      expect(after.items.single.status, PreferenceStatus.active);
    });

    test('点「不用记」→ 条目删除、7 天冷却写入、卡收口为已放弃', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('下次提醒我周四交房租');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settle();
      final cardEntry = _candidateCardEntry(container)!;
      final rejectAction = cardEntry.card!.actions.firstWhere(
        (action) => action.id == preferenceCandidateRejectActionId,
      );
      chat.onCardAction(rejectAction);
      await _settleUntilAsync(() async {
        final read = await session.service.preferenceStore.loadState();
        return read.items.isEmpty && read.rejectedCandidates.isNotEmpty;
      });
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(read.items, isEmpty, reason: '提议删除');
      final rejected = read.rejectedCandidates.single;
      expect(rejected.category, 'schedule');
      expect(rejected.content, '下次提醒我周四交房租', reason: '归一化内容 + 分类指纹');
      expect(rejected.rejectedAt, greaterThan(0));

      final updated = _candidateCardEntry(container)!;
      expect(updated.id, cardEntry.id);
      expect(updated.card!.status, ToolStatus.cancelled);
      expect(updated.card!.statusLabel, '已放弃');
      expect(updated.card!.summary, '已放弃「下次提醒我周四交房租」。');
      expect(updated.card!.actions, isEmpty);
      expect(updated.text, contains('已放弃'));
    });

    test('条目已在记忆页删除 → 卡片收口「已不存在」，不承诺 7 天冷却（评审 C6）', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我不吃香菜');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settle();
      final cardEntry = _candidateCardEntry(container)!;
      final item =
          (await session.service.preferenceStore.loadState()).items.single;
      // 记忆页的删除（不是「不用记」）：直接删条目，不写拒绝冷却。
      await session.service.preferenceStore.forget(item);

      chat.onCardAction(
        cardEntry.card!.actions.firstWhere(
          (action) => action.id == preferenceCandidateConfirmActionId,
        ),
      );
      await _settleUntil(
        () => _candidateCardEntry(container)!.card!.actions.isEmpty,
      );
      await _settle();

      final updated = _candidateCardEntry(container)!;
      expect(updated.id, cardEntry.id, reason: '原地收口，不另发一条');
      expect(updated.card!.summary, '这条提议已不存在。');
      expect(updated.card!.statusLabel, '已失效');
      expect(updated.card!.actions, isEmpty);
      final disclosures = updated.card!.disclosures
          .map((entry) => entry.text)
          .join('\n');
      expect(
        disclosures,
        isNot(contains('7 天内不会再提议')),
        reason: '删除没有写冷却记录（只有「不用记」写），不得承诺冷却',
      );
      final after = await session.service.preferenceStore.loadState();
      expect(after.items, isEmpty);
      expect(after.rejectedCandidates, isEmpty, reason: '删除不写冷却表');
    });

    test('条目已在记忆页停用 → 卡片收口「已在记忆页停用」，不说没记下、不承诺冷却（评审 C6）', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我不吃香菜');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settle();
      final cardEntry = _candidateCardEntry(container)!;
      // 记忆页先确认、再停用（pending 不能直接停用）→ 条目仍在本机。
      final store = session.service.preferenceStore;
      await store.confirm((await store.loadState()).items.single);
      await store.setEnabled((await store.loadState()).items.single, false);

      chat.onCardAction(
        cardEntry.card!.actions.firstWhere(
          (action) => action.id == preferenceCandidateConfirmActionId,
        ),
      );
      await _settleUntil(
        () => _candidateCardEntry(container)!.card!.actions.isEmpty,
      );
      await _settle();

      final updated = _candidateCardEntry(container)!;
      expect(updated.id, cardEntry.id);
      expect(updated.card!.summary, '「我不吃香菜」已在记忆页停用。');
      expect(updated.card!.statusLabel, '已停用');
      final disclosures = updated.card!.disclosures
          .map((entry) => entry.text)
          .join('\n');
      expect(disclosures, contains('仍保存在本机'), reason: '停用不等于删除，如实说明条目还在');
      expect(
        disclosures,
        isNot(contains('没有记下')),
        reason: '条目已保存（只是停用），不能说成「没记下」',
      );
      expect(
        disclosures,
        isNot(contains('7 天内不会再提议')),
        reason: '没有写冷却记录，不得承诺冷却',
      );
      final after = await session.service.preferenceStore.loadState();
      expect(after.items.single.status, PreferenceStatus.disabled);
      expect(after.rejectedCandidates, isEmpty);
    });
  });

  // ── 步骤 13：未确认提议不进上下文（工单 §5 步骤 12 ⑦）──────────────────
  group('候选提议不进上下文', () {
    test('未确认提议不出现在发送上下文（快照 / 偏好段不含该条）', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
          <LlmEvent>[const TextDelta('记得。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('以后别在我睡觉时打电话');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settle();

      // 第二轮主题命中该偏好分类（「睡觉」），若 pending 被误当上下文就会注入。
      chat.send('我睡觉的事你记得吗');
      await _settleUntil(() => llm.requests.length >= 2);
      await _settle();

      final second = llm.requests[1];
      expect(
        second.personalMemorySnapshot,
        isNull,
        reason: '待确认偏好不进快照（快照只认 active）',
      );
      expect(
        second.messages.where((message) => message.personalMemoryContext),
        isEmpty,
        reason: '没有可发送的偏好 → 不注入偏好段',
      );
      for (final message in second.messages) {
        expect(
          message.content.contains('"偏好"'),
          isFalse,
          reason: '偏好段（JSON「偏好」键）不得出现未确认条目',
        );
      }

      // 对照：确认生效后再问同一主题 → 偏好段出现该条（证明上面的断言不是空跑）。
      chat.onCardAction(
        _candidateCardEntry(container)!.card!.actions.firstWhere(
          (action) => action.id == preferenceCandidateConfirmActionId,
        ),
      );
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .single
            .isActive,
      );
      await _settle();
      chat.send('我睡觉的事你记得吗');
      await _settleUntil(() => llm.requests.length >= 3);
      await _settle();
      final third = llm.requests[2];
      expect(
        third.personalMemorySnapshot,
        isNotNull,
        reason: '确认生效的偏好进入快照（对照：待确认时不进）',
      );
      final thirdMemorySections = third.messages
          .where((message) => message.personalMemoryContext)
          .toList();
      expect(thirdMemorySections, isNotEmpty, reason: '命中主题的已生效偏好进偏好段');
      expect(
        thirdMemorySections.any(
          (message) => message.content.contains('以后别在我睡觉时打电话'),
        ),
        isTrue,
      );
    });
  });

  // ── 步骤 13：CardModule.preferenceCandidate 渲染（工单 §5 步骤 12 ⑧）────
  group('候选卡渲染（CardModule.preferenceCandidate）', () {
    testWidgets('模块名「偏好」/ 图标 brain / 松绿手帐配色；状态与两动作文案', (tester) async {
      const tokens = AppTokens.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(tokens),
          home: Scaffold(
            body: ResultCard(
              card: preferenceCandidateCard(
                preferenceId: 'preference_1',
                categoryLabel: '作息',
                title: '十一点前睡觉',
                content: '晚上十一点前睡觉',
                sourceDetail: '模型在对话中提议',
              ),
              onAction: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('偏好'), findsOneWidget, reason: '_moduleName 分支');
      expect(
        find.byWidgetPredicate(
          (widget) => widget is LineIcon && widget.name == 'brain',
        ),
        findsOneWidget,
        reason: '_moduleIcon 分支',
      );
      expect(find.text('待确认'), findsOneWidget);
      expect(find.text('确认生效'), findsOneWidget);
      expect(find.text('不用记'), findsOneWidget);
      expect(find.text('来源：模型在对话中提议'), findsOneWidget);

      final badge = tester.widget<LineIcon>(
        find.byWidgetPredicate(
          (widget) => widget is LineIcon && widget.name == 'brain',
        ),
      );
      expect(badge.color, PineTokens.light.color('green'));
    });
  });

  // ── 步骤 13：过期时长按设置档位换算（settingsPrefsProvider 读取）──────
  group('候选过期时长档位（settingsPrefsProvider 读取）', () {
    test('三档原样返回，未设置 / 脏值回退默认 90 天', () {
      expect(resolvePreferenceCandidateTtlDays(30), 30);
      expect(resolvePreferenceCandidateTtlDays(90), 90);
      expect(resolvePreferenceCandidateTtlDays(180), 180);
      expect(resolvePreferenceCandidateTtlDays(null), 90);
      expect(resolvePreferenceCandidateTtlDays(0), 90);
      expect(resolvePreferenceCandidateTtlDays(45), 90);
      expect(resolvePreferenceCandidateTtlDays(-30), 90);
    });

    test('30 天档 → 规则路提议 expiresAt ≈ now + 30 天', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cc_helper.pref_candidate_ttl_days': 30,
      });
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我不吃香菜');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settle();

      final item =
          (await session.service.preferenceStore.loadState()).items.single;
      _expectExpiresInDays(item.expiresAt, 30);
    });

    test('180 天档 → LLM 路提议 expiresAt ≈ now + 180 天', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cc_helper.pref_candidate_ttl_days': 180,
      });
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[
            ..._callEvents('c-pref', 'preference.candidate', <String, Object>{
              'category': 'schedule',
              'title': '早点睡',
              'content': '我打算以后十点睡',
            }),
            const Done(),
          ],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      // 用户文本避开规则路句式 → 只走 LLM 路。
      chat.send('我今天想早点睡');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settle();

      final item =
          (await session.service.preferenceStore.loadState()).items.single;
      expect(item.source, 'correction');
      _expectExpiresInDays(item.expiresAt, 180);
    });

    test('脏值（45）→ 回退 90 天', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'cc_helper.pref_candidate_ttl_days': 45,
      });
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      chat.send('我不吃香菜');
      await _settleUntilAsync(
        () async => (await session.service.preferenceStore.loadState())
            .items
            .isNotEmpty,
      );
      await _settle();

      final item =
          (await session.service.preferenceStore.loadState()).items.single;
      _expectExpiresInDays(item.expiresAt, 90);
    });
  });

  // ── 评审 C4：附件占位不参与候选检测 ────────────────────────────────────
  group('附件占位不参与候选检测（评审 C4）', () {
    test('原话为空、只发附件：文件名里的「记住，我不吃…」不生成候选', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = ProviderContainer(
        overrides: <Override>[
          storageSessionProvider.overrideWithValue(session),
          llmClientProvider.overrideWithValue(llm),
          scriptedChatModels,
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          attachmentPayloadProvider.overrideWithValue(
            const _TextPayloadLoader(),
          ),
        ],
      );
      addTearDown(container.dispose);
      final chat = container.read(chatControllerProvider.notifier);

      // 只发附件、原话为空 → entry.text 是「[附件：文件名]」占位；文件名里
      //   带「记住，我…」「我不吃…」句式也不能被当成用户说过的偏好。
      chat.send(
        '',
        attachments: const <ChatAttachment>[
          ChatAttachment(
            kind: AttachmentKind.text,
            name: '记住，我不吃香菜.txt',
            bytes: 12,
            path: '/tmp/记住，我不吃香菜.txt',
          ),
        ],
      );
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settle();

      final read = await session.service.preferenceStore.loadState();
      expect(read.readable, isTrue);
      expect(read.items, isEmpty, reason: '附件占位/文件名不是用户原话');
      expect(_candidateCardEntries(container), isEmpty, reason: '不出候选卡');
      final state = container.read(chatControllerProvider);
      final userEntry = state.entries.firstWhere(
        (entry) => entry.role == ChatRole.user,
      );
      expect(
        userEntry.text,
        contains('记住，我不吃香菜'),
        reason: '本地展示仍用「[附件：文件名]」占位（文件名照常显示）',
      );
    });
  });
}
