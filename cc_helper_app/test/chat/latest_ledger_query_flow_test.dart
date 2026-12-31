import 'dart:async';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_registry.dart' show ToolStatus;
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_payload.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

const _record = LedgerRecord(
  id: 'recent',
  amountCents: 1500,
  direction: LedgerDirection.out,
  categoryId: 'transport',
  categoryName: '交通',
  dateKey: '2026-11-29',
);

List<LlmEvent> _queries(List<Map<String, Object>> args) => <LlmEvent>[
  for (var i = 0; i < args.length; i++)
    ...toolCallEvents('q$i', 'ledger.query', args[i]).where((e) => e is! Done),
  const Done(),
];

ProviderContainer _harness(
  ScriptedLlmClient llm,
  InMemoryLedgerRepository repo, {
  AttachmentPayloadLoader? attachmentLoader,
  String? key = 'test-only',
}) => ProviderContainer(
  overrides: [
    if (attachmentLoader != null)
      attachmentPayloadProvider.overrideWithValue(attachmentLoader),
    llmClientProvider.overrideWithValue(llm),
    scriptedChatModels,
    keyStoreProvider.overrideWithValue(FakeKeyStore(key)),
    chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
    toolServicesProvider.overrideWithValue(
      ToolServices(
        ledger: repo,
        expiry: InMemoryExpiryRepository(),
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      ),
    ),
  ],
);

Future<void> _sendAndWait(
  ProviderContainer container,
  String text, {
  bool allowFailure = false,
  List<ChatAttachment> attachments = const <ChatAttachment>[],
}) async {
  final done = Completer<void>();
  final sub = container.listen(chatControllerProvider, (_, next) {
    final users = next.entries.where((e) => e.role == ChatRole.user);
    if (users.isNotEmpty &&
        users.last.text == text &&
        (users.last.status == ChatStatus.done ||
            (allowFailure && users.last.status == ChatStatus.failed)) &&
        !done.isCompleted) {
      done.complete();
    }
  });
  try {
    container
        .read(chatControllerProvider.notifier)
        .send(text, attachments: attachments);
    await done.future.timeout(const Duration(seconds: 5));
    // 回复与状态是两个广播流，等同一事件批次的回调完成。
    await Future<void>.delayed(Duration.zero);
  } finally {
    sub.close();
  }
}

class _UnreadableLedger extends InMemoryLedgerRepository {
  @override
  Future<List<LedgerRecord>> list({
    String? monthKey,
    String? dateKey,
    LedgerDirection? direction,
    String? keyword,
  }) async => throw StateError('账本读取失败');
}

class _WriteCountingLedger extends InMemoryLedgerRepository {
  _WriteCountingLedger({super.seed});

  int addAttempts = 0;

  @override
  Future<LedgerRecord> add(LedgerRecord record) {
    addAttempts++;
    return super.add(record);
  }
}

Future<void> _sendAndWaitForCard(ProviderContainer container) async {
  final done = Completer<void>();
  final sub = container.listen(chatControllerProvider, (_, next) {
    if (next.entries.any((entry) => entry.card != null) && !done.isCompleted) {
      done.complete();
    }
  });
  try {
    container.read(chatControllerProvider.notifier).send('帮我看一下最近一笔消费花了多少钱。');
    await done.future.timeout(const Duration(seconds: 5));
    await Future<void>.delayed(Duration.zero);
  } finally {
    sub.close();
  }
}

class _AttachmentLoader extends AttachmentPayloadLoader {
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
    int textLimit = 12000,
    int imageBudgetBytes = 10 * 1024 * 1024,
  }) async => const AttachmentLoadResult.loaded(
    AttachmentPayload(text: '只查询11月的消费', images: <String>[], notes: <String>[]),
  );
}

void main() {
  for (final offline in [true, false]) {
    test('${offline ? "无密钥" : "网络失败"}时不把查询、歧义或转述当成记账', () async {
      final unexpected = <String>[];
      for (final text in [
        '帮我记一下',
        '搜一下关于露营的笔记',
        '这个月一共花了多少',
        '午饭本来要花18元，朋友请客了，别记账',
        '他说他花了35元吃饭',
        '明天十点开会，顺便记一笔午饭20元',
        '午饭花了18元晚饭花了22元',
        '假如买了20元的书',
        '今天花了30元吗',
        '记一笔',
        '买了3个苹果',
        '明天记一笔午饭20元',
        '记一笔午饭20 30',
        '忘记一笔午餐35',
        '记一笔花了3元5元',
        '记午饭 20 打车 15',
        '昨天今天记一笔晚餐35元',
        '记一笔2026-02-30午餐35',
        '记一笔今天体重65公斤',
        '记一笔保质期3天的牛奶20元',
      ]) {
        final repo = _WriteCountingLedger(seed: const [_record]);
        final llm = ScriptedLlmClient(
          responses: [
            [const Fail(Network())],
          ],
        );
        final container = _harness(
          llm,
          repo,
          key: offline ? null : 'test-only',
        );
        try {
          await _sendAndWait(container, text, allowFailure: !offline);
          if (repo.addAttempts != 0 || (await repo.list()).length != 1) {
            unexpected.add(text);
          }
          expect((await repo.list()).contains(_record), isTrue);
        } finally {
          container.dispose();
        }
      }
      expect(unexpected, isEmpty);
    });
  }
  test('明确的口语金额只记一笔，量词不能改变金额', () async {
    for (final item in {
      '午饭花了18块，记一下账': 1800,
      '坐地铁三块五，帮我记笔支出': 350,
      '记一笔地铁 6': 600,
    }.entries) {
      final repo = _WriteCountingLedger();
      final container = _harness(
        ScriptedLlmClient(responses: []),
        repo,
        key: null,
      );
      addTearDown(container.dispose);
      await _sendAndWait(container, item.key);
      expect(repo.addAttempts, 1, reason: item.key);
      expect((await repo.list()).single.amountCents, item.value);
    }
  });

  for (final error in <LlmError>[
    const Network(),
    const Timeout(),
    const BadResponse(),
    const Auth(),
  ]) {
    test('模型${error.runtimeType}降级仍查最近支出，不能把一笔当成1元写入', () async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[Fail(error)],
        ],
      );
      final repo = _WriteCountingLedger(seed: const <LedgerRecord>[_record]);
      final container = _harness(llm, repo);
      addTearDown(container.dispose);
      await _sendAndWaitForCard(container);
      final entries = container.read(chatControllerProvider).entries;
      final cards = entries.where((entry) => entry.card != null);
      expect(repo.addAttempts, 0, reason: '查询不得触发任何新增写入');
      expect(await repo.list(), const <LedgerRecord>[_record]);
      expect(cards, hasLength(1));
      expect(cards.single.card!.summary, '最近一笔支出 · ¥15.00');
      expect(
        entries.map((entry) => entry.text).join(),
        isNot(contains('已经记上')),
      );
      expect(llm.callCount, 1, reason: '降级查询不再次请求模型');
    });
  }

  test('未配密钥也可只读查询最近支出且不请求模型', () async {
    final llm = ScriptedLlmClient();
    final repo = _WriteCountingLedger(seed: const <LedgerRecord>[_record]);
    final container = _harness(llm, repo, key: null);
    addTearDown(container.dispose);
    await _sendAndWaitForCard(container);
    final cards = container
        .read(chatControllerProvider)
        .entries
        .where((entry) => entry.card != null);
    expect(repo.addAttempts, 0);
    expect(await repo.list(), const <LedgerRecord>[_record]);
    expect(cards, hasLength(1));
    expect(cards.single.card!.summary, '最近一笔支出 · ¥15.00');
    expect(llm.callCount, 0);
  });

  test('模型失败且账本为空时只给空态，不新增一元记录', () async {
    final llm = ScriptedLlmClient(
      responses: const <List<LlmEvent>>[
        <LlmEvent>[Fail(BadResponse())],
      ],
    );
    final repo = _WriteCountingLedger();
    final container = _harness(llm, repo);
    addTearDown(container.dispose);
    await _sendAndWaitForCard(container);
    final cards = container
        .read(chatControllerProvider)
        .entries
        .where((entry) => entry.card != null);
    expect(repo.addAttempts, 0);
    expect(await repo.list(), isEmpty);
    expect(cards, hasLength(1));
    expect(cards.single.card!.summary, '没有符合条件的支出记录');
    expect(llm.callCount, 1);
  });

  test('模型失败后账本读取也失败时如实返回失败卡', () async {
    final llm = ScriptedLlmClient(
      responses: const <List<LlmEvent>>[
        <LlmEvent>[Fail(BadResponse())],
      ],
    );
    final container = _harness(llm, _UnreadableLedger());
    addTearDown(container.dispose);
    await _sendAndWaitForCard(container);
    final entries = container.read(chatControllerProvider).entries;
    final cards = entries.where((entry) => entry.card != null);
    expect(cards, hasLength(1));
    expect(cards.single.card!.status, ToolStatus.failed);
    expect(cards.single.card!.summary, isNot(contains('没有符合条件')));
    expect(entries.map((entry) => entry.text).join(), isNot(contains('已经记上')));
    expect(llm.callCount, 1);
  });

  for (final sentence in <String>[
    '帮我看一下最近一笔消费花了多少钱。',
    '帮我看最近一笔消费花了多钱',
    '我最近一笔消费是多少钱？',
    '看看最近的一笔支出',
    '查一下上一次消费花了多少钱',
  ]) {
    test('单一查询只出一张最终卡且停止试查：$sentence', () async {
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          _queries(<Map<String, Object>>[
            <String, Object>{},
            <String, Object>{'month': '2026-12'},
            <String, Object>{'month': '2026-11'},
          ]),
          _queries(<Map<String, Object>>[
            <String, Object>{'date': '2026-12-05'},
          ]),
        ],
      );
      final repo = InMemoryLedgerRepository(
        seed: const <LedgerRecord>[_record],
      );
      final container = _harness(llm, repo);
      addTearDown(container.dispose);
      await _sendAndWait(container, sentence);
      final cards = container
          .read(chatControllerProvider)
          .entries
          .where((e) => e.card != null);
      expect(cards, hasLength(1), reason: '一次用户查询只呈现最终单笔，不能追加试查过程卡');
      expect(cards.single.card!.summary, '最近一笔支出 · ¥15.00');
      expect(llm.callCount, 1, reason: '已由确定性查询作答，不继续让模型猜月份');
      expect(await repo.list(), const <LedgerRecord>[_record]);
    });
  }

  test('空账本也只呈现一张明确空态卡', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        _queries(<Map<String, Object>>[
          <String, Object>{},
          <String, Object>{'month': '2026-11'},
        ]),
      ],
    );
    final container = _harness(llm, InMemoryLedgerRepository());
    addTearDown(container.dispose);
    await _sendAndWait(container, '最近一笔消费多少钱');
    final cards = container
        .read(chatControllerProvider)
        .entries
        .where((e) => e.card != null);
    expect(cards, hasLength(1));
    expect(cards.single.card!.summary, '没有符合条件的支出记录');
    expect(llm.callCount, 1);
  });

  test('明确比较两个范围时保留两个查询结果和模型续轮', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        _queries(<Map<String, Object>>[
          <String, Object>{
            'month': '2026-11',
            'latest': true,
            'direction': 'out',
          },
          <String, Object>{
            'month': '2026-12',
            'latest': true,
            'direction': 'out',
          },
        ]),
        const <LlmEvent>[TextDelta('两个月的最近一笔见卡片。'), Done()],
      ],
    );
    final container = _harness(
      llm,
      InMemoryLedgerRepository(seed: const <LedgerRecord>[_record]),
    );
    addTearDown(container.dispose);
    await _sendAndWait(container, '比较11月和12月最近一笔消费');
    final cards = container
        .read(chatControllerProvider)
        .entries
        .where((e) => e.card != null);
    expect(cards, hasLength(2));
    expect(cards.first.card!.summary, '最近一笔支出 · ¥15.00');
    expect(cards.last.card!.summary, '没有符合条件的支出记录');
    expect(llm.callCount, 2);
  });

  test('读取失败只给失败卡，不伪装成无记录或继续试查', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        _queries(<Map<String, Object>>[
          <String, Object>{},
          <String, Object>{'month': '2026-11'},
        ]),
      ],
    );
    final container = _harness(llm, _UnreadableLedger());
    addTearDown(container.dispose);
    await _sendAndWait(container, '最近一笔消费多少钱');
    final cards = container
        .read(chatControllerProvider)
        .entries
        .where((e) => e.card != null);
    expect(cards, hasLength(1));
    expect(cards.single.card!.status, ToolStatus.failed);
    expect(cards.single.card!.summary, isNot(contains('没有符合条件')));
    expect(llm.callCount, 1);
  });

  test('接连两条用户查询各有一张结果，前一条不会吞掉后一条', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        _queries(<Map<String, Object>>[
          <String, Object>{},
          <String, Object>{'month': '2026-12'},
        ]),
      ],
    );
    final container = _harness(
      llm,
      InMemoryLedgerRepository(seed: const <LedgerRecord>[_record]),
    );
    addTearDown(container.dispose);
    await _sendAndWait(container, '最近一笔消费多少钱');
    await _sendAndWait(container, '最近一笔支出多少钱');
    final cards = container
        .read(chatControllerProvider)
        .entries
        .where((e) => e.card != null);
    expect(cards, hasLength(2));
    expect(cards.map((e) => e.card!.summary), <String>[
      '最近一笔支出 · ¥15.00',
      '最近一笔支出 · ¥15.00',
    ]);
    expect(llm.callCount, 2);
  });

  test('带附件的同样原话保持模型参数与续轮，不忽略附件条件', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        _queries(<Map<String, Object>>[
          <String, Object>{'month': '2026-11', 'latest': true},
        ]),
        const <LlmEvent>[TextDelta('已按附件条件查询。'), Done()],
      ],
    );
    final container = _harness(
      llm,
      InMemoryLedgerRepository(seed: const <LedgerRecord>[_record]),
      attachmentLoader: _AttachmentLoader(),
    );
    addTearDown(container.dispose);
    await _sendAndWait(
      container,
      '最近一笔消费多少钱',
      attachments: const <ChatAttachment>[
        ChatAttachment(
          kind: AttachmentKind.text,
          name: 'scope.txt',
          bytes: 30,
          path: '/not-a-real-file',
        ),
      ],
    );
    expect(llm.callCount, 2);
    expect(
      llm.requests.last.messages.where((m) => m.role == 'tool').single.content,
      contains('1500'),
    );
  });
}
