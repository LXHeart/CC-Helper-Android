// ============================================================================
// test/chat/notes_sentinel_test.dart —— NOTE **哨兵测试资产**（出站抓取层）
// （批 9 S7 · AD-024 / 工程设计 §6 / 需求稿 §16 NOTE-AC / CHAT-AC-45）
// ----------------------------------------------------------------------------
// 【抓取层】假 dio `HttpClientAdapter` 捕获**实际请求体**（`options.data`，
//   即真实发往传输层的 OpenAI 兼容 body），断言面不是 mock 的中间态——
//   全链路：controller → 串行队列 → agent loop → DioLlmClient 组包 → 抓取。
//
// 【哨兵纪律】笔记内容用**非真实私密哨兵串**（SENF/SENB/SENJ/SENX 前缀）；
//   断言「无意图不出站、有意图仅命中内容、裁剪后历史不带派生内容、
//   端点切换重新说明、日志/异常/重试不夹带内容」。
//
// 【候选层标注】
//   · NOTE-AC-14（说明的确认 / 记忆 / 重置 / 换端点交互）= 专业候选（Q6），
//     相关断言标注【候选层 NOTE-AC-14】；
//   · NOTE-AC-17（预算数值）断言在 test/agent/outbound_guard_test.dart，
//     同样标注候选层；
//   · NOTE-AC-10 / CHAT-AC-45 / NOTE-AC-07~13/15 为**已定层**断言（首次说明
//     本身 U8 已答；具体确认交互不在已定层断言内）。
// ============================================================================

import 'dart:convert';
import 'dart:typed_data';

import 'package:cc_helper_app/agent/cards.dart';
import 'package:cc_helper_app/agent/notes_egress.dart';
import 'package:cc_helper_app/agent/outbound_guard.dart';
import 'package:cc_helper_app/agent/serial_send_queue.dart';
import 'package:cc_helper_app/agent/send_queue.dart';
import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/notes_egress_prefs.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../support/mocks.dart';

// ── 哨兵数据 ────────────────────────────────────────────────────────────────

/// 充电器类哨兵（普通检索用；标题 / 正文各含不在当前输入中的唯一哨兵）。
const String kSentinelTitle1 = 'SENF1-充电器购买记录';
const String kSentinelBody1 = 'SENB1-白色充电器在书桌抽屉第二层';
const String kSentinelBody2 = 'SENB2-车用充电器放在车库 SENF2';

/// 体检类哨兵（明确请求用；3 条命中）。
const String kSentinelJ1 = 'SENJ1-体检日期是2026年12月15日周三上午';
const String kSentinelJ2 = 'SENJ2-体检地点在市第一医院三楼';
const String kSentinelJ3 = 'SENJ3-体检当天早上需要空腹别喝水';

/// 无关类哨兵（任何轮次都不得出站）。
const String kSentinelX1 = 'SENX1-周末去爬山带登山杖';
const String kSentinelX2 = 'SENX2-书单里还有半本三体没看完';

/// 全部哨兵串（抓取层「不含」断言的总表）。
const List<String> kAllSentinels = <String>[
  'SENF1',
  'SENB1',
  'SENB2',
  'SENF2',
  'SENJ1',
  'SENJ2',
  'SENJ3',
  'SENX1',
  'SENX2',
];

// ── 假传输层（捕获实际请求体） ────────────────────────────────────────────

/// 假 dio 适配器：捕获每个请求的**实际 body**，按脚本回 SSE 字节流
/// （脚本元素为 null = 抛 dio 网络异常，模拟失败轮）。
class CapturingSseAdapter implements HttpClientAdapter {
  CapturingSseAdapter(this.responses);

  /// 每次调用的回包脚本（用尽后重复最后一个；null = 抛网络异常）。
  final List<List<int>?> responses;

  /// 捕获的**实际请求体**（按调用次序；dio 原样传下的 Map）。
  final List<Object?> bodies = <Object?>[];

  int _calls = 0;

  /// 第 i 次请求体（编码为 JSON 文本，便于子串断言）。
  String bodyJson(int i) => jsonEncode(bodies[i]);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    bodies.add(options.data);
    final index = _calls < responses.length ? _calls : responses.length - 1;
    _calls += 1;
    final bytes = responses[index];
    if (bytes == null) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: '哨兵注入的网络异常（非真实上游报文）',
      );
    }
    return ResponseBody.fromBytes(bytes, 200);
  }

  @override
  void close({bool force = false}) {}
}

/// SSE 帧 → 字节流（OpenAI 兼容：每帧 `data: {json}\n\n`，末尾 `[DONE]`）。
List<int> sseBytes(List<Map<String, Object?>> chunks) {
  final buffer = StringBuffer();
  for (final chunk in chunks) {
    buffer.write('data: ${jsonEncode(chunk)}\n\n');
  }
  buffer.write('data: [DONE]\n\n');
  return utf8.encode(buffer.toString());
}

/// 文本回复帧。
List<int> sseText(String text) => sseBytes(<Map<String, Object?>>[
  <String, Object?>{
    'choices': <Object?>[
      <String, Object?>{
        'delta': <String, Object?>{'content': text},
      },
    ],
  },
]);

/// tool_calls 回复帧（start → args → finish_reason）。
List<int> sseToolCall(String callId, String toolId, Map<String, Object> args) =>
    sseBytes(<Map<String, Object?>>[
      <String, Object?>{
        'choices': <Object?>[
          <String, Object?>{
            'delta': <String, Object?>{
              'tool_calls': <Object?>[
                <String, Object?>{
                  'index': 0,
                  'id': callId,
                  'function': <String, Object?>{'name': toolId},
                },
              ],
            },
          },
        ],
      },
      <String, Object?>{
        'choices': <Object?>[
          <String, Object?>{
            'delta': <String, Object?>{
              'tool_calls': <Object?>[
                <String, Object?>{
                  'index': 0,
                  'function': <String, Object?>{'arguments': jsonEncode(args)},
                },
              ],
            },
          },
        ],
      },
      <String, Object?>{
        'choices': <Object?>[
          <String, Object?>{
            'delta': <String, Object?>{},
            'finish_reason': 'tool_calls',
          },
        ],
      },
    ]);

/// LlmRequest 录制口（包住 DioLlmClient；重试同一性断言用）。
class RecordingLlmClient implements LlmClient {
  RecordingLlmClient(this.inner);

  final LlmClient inner;

  /// 收到的请求对象（按次序；**同一性**断言用）。
  final List<LlmRequest> requests = <LlmRequest>[];

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    requests.add(req);
    return inner.chat(req);
  }
}

// ── 夹具 ──────────────────────────────────────────────────────────────────

/// 让事件循环把挂起的微任务跑完。
Future<void> settle() async {
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 内存后端存储会话（共享 [store] 即「重启不换盘」）。
Future<StorageSession> buildSession(MemoryRawStore store) async {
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

/// 一套哨兵夹具：抓取适配器 + 录制客户端 + 容器。
class Harness {
  Harness._(this.adapter, this.recording, this.container, this.egressStore);

  final CapturingSseAdapter adapter;
  final RecordingLlmClient recording;
  final ProviderContainer container;
  final MemoryNotesEgressConsentStore egressStore;

  static Future<Harness> build({
    required List<List<int>?> responses,
    MemoryRawStore? store,
    MemoryNotesEgressConsentStore? egress,
    NotesEgressEndpoint? endpoint,
  }) async {
    final rawStore = store ?? MemoryRawStore();
    final session = await buildSession(rawStore);
    final adapter = CapturingSseAdapter(responses);
    final dio = Dio()..httpClientAdapter = adapter;
    final inner = DioLlmClient(keyProvider: () => 'sk-test', dio: dio);
    final recording = RecordingLlmClient(inner);
    final egressStore = egress ?? MemoryNotesEgressConsentStore();
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(recording),
        keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
        storageSessionProvider.overrideWithValue(session),
        notesEgressStoreProvider.overrideWith((ref) async => egressStore),
        // 端点身份可注入（换端点重新说明的对照实验用；默认 = 真实常量端点）。
        if (endpoint != null)
          notesEgressEndpointProvider.overrideWithValue(endpoint),
      ],
    );
    return Harness._(adapter, recording, container, egressStore);
  }

  ChatController get controller =>
      container.read(chatControllerProvider.notifier);

  ChatState get state => container.read(chatControllerProvider);

  /// 播种一条笔记（真实命令层路径）。
  Future<void> seedNote(String? title, String body) async {
    final commands = container.read(toolServicesProvider).notesCommands!;
    final outcome = await commands.add(title: title, body: body);
    if (!outcome.ok) fail('播种笔记失败：${outcome.reason}');
  }

  /// 找到首张「出网说明卡」条目。
  ChatEntry? consentCardEntry() {
    for (final entry in state.entries.reversed) {
      final card = entry.card;
      if (card == null) continue;
      final ids = card.actions.map((action) => action.id);
      if (ids.contains('notes_egress_allow') ||
          ids.contains('notes_egress_deny')) {
        return entry;
      }
    }
    return null;
  }

  /// 点说明卡（默认「允许发送」）。
  void answerConsent({bool allow = true}) {
    final entry = consentCardEntry();
    if (entry == null) fail('没有找到出网说明卡');
    controller.onCardAction(
      CardAction(
        id: allow ? 'notes_egress_allow' : 'notes_egress_deny',
        label: allow ? '允许发送' : '本次不发',
      ),
    );
  }

  void dispose() => container.dispose();
}

/// 找用户条目 id（重试 / 放弃入口用）。
String userEntryIdOf(ChatState state, {int index = 0}) {
  final users = state.entries
      .where((entry) => entry.role == ChatRole.user)
      .toList();
  return users[index].id;
}

/// 请求体里是否存在 `[notesContext]` **注入段**（消息级判定）。
///
/// ⚠️ 不能对整包做 `contains(kNotesContextMarker)`：system 提示词的工具规则
///   里**提到了**这个哨兵词（对模型的行为规格）→ 每个请求体都会命中。
///   注入段是**以哨兵词开头**的独立消息段 → 按消息首前缀判定才准。
bool hasNotesContextSegment(String bodyJson) {
  final body = jsonDecode(bodyJson) as Map<String, Object?>;
  final messages = body['messages']! as List<Object?>;
  for (final message in messages) {
    final content = '${(message! as Map<String, Object?>)['content']}';
    if (content.trimLeft().startsWith(kNotesContextMarker)) return true;
  }
  return false;
}

void main() {
  tearDown(() {});

  // ── 已定层 · NOTE-AC-07 ────────────────────────────────────────────────
  test('NOTE-AC-07 普通检索：本地卡展示命中；回填与模型请求无已存哨兵标题/正文', () async {
    final harness = await Harness.build(
      responses: <List<int>?>[
        sseToolCall('c1', 'notes.query', <String, Object>{'keyword': '充电器'}),
        sseText('本机找到了 2 条充电器相关的笔记，在卡片上。'),
      ],
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelBody1); // 标题派生 = SENB1-…首行
    await harness.seedNote(kSentinelTitle1, kSentinelBody1);
    await harness.seedNote('SENF2-充电器清单', kSentinelBody2);

    harness.controller.send('找一下充电器');
    await settle();

    // 本地卡展示命中条目（含哨兵标题 → 本机可见）。
    final queryCardText = harness.state.entries
        .map(
          (entry) => entry.card?.rows.map((row) => row.title).join('|') ?? '',
        )
        .join();
    expect(queryCardText.contains('SENF'), isTrue, reason: '命中条目在本机卡上可见');

    // 两次出站（首请求 + 工具回填续跑）都**不含已存哨兵**。
    expect(harness.adapter.bodies.length, 2, reason: '首请求 + countOnly 续跑');
    for (var i = 0; i < harness.adapter.bodies.length; i++) {
      final body = harness.adapter.bodyJson(i);
      expect(body.contains('SENB1'), isFalse, reason: '请求 $i 不含已存正文哨兵');
      expect(body.contains('SENB2'), isFalse, reason: '请求 $i 不含已存正文哨兵');
      expect(body.contains('SENF1'), isFalse, reason: '请求 $i 不含已存标题哨兵');
      expect(body.contains('SENF2'), isFalse, reason: '请求 $i 不含已存标题哨兵');
    }
    // 用户当前输入的检索词「充电器」本身不算持久内容泄漏（固有出网面）。
    expect(harness.adapter.bodyJson(0).contains('充电器'), isTrue);

    // 续跑的 notes 回填是白名单最小集（结构性断言面）。
    final continuation =
        jsonDecode(harness.adapter.bodyJson(1)) as Map<String, Object?>;
    final messages = continuation['messages']! as List<Object?>;
    final toolMessages = messages
        .whereType<Map<String, Object?>>()
        .where((message) => message['role'] == 'tool')
        .toList();
    expect(toolMessages, hasLength(1));
    final backfill = jsonDecode(
      toolMessages.first['content']! as String,
    ) as Map<String, Object?>;
    expect(backfill.keys.toSet(), <String>{'status', 'matchedCount', 'note'});
    expect(backfill['matchedCount'], 3, reason: '播种的 3 条充电器笔记全部命中（数量在回填，内容不在）');
  });

  // ── 已定层 · NOTE-AC-08 ────────────────────────────────────────────────
  test('NOTE-AC-08 无关轮次（记一笔 / 问待办）：请求内容与工具结果均不含笔记内容', () async {
    final harness = await Harness.build(
      responses: <List<int>?>[
        sseToolCall('c1', 'ledger.add', <String, Object>{
          'direction': 'out',
          'amount': 20,
          'category': '餐饮',
          'date': '2026-11-27',
        }),
        sseText('记好了。'),
        sseText('今天没有到期提醒。'),
      ],
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelJ1);
    await harness.seedNote(null, kSentinelJ2);
    await harness.seedNote('爬山计划', kSentinelX1);

    harness.controller.send('记一笔午饭 20');
    await settle();
    harness.controller.send('今天有什么待办');
    await settle();

    for (var i = 0; i < harness.adapter.bodies.length; i++) {
      final body = harness.adapter.bodyJson(i);
      for (final sentinel in kAllSentinels) {
        expect(
          body.contains(sentinel),
          isFalse,
          reason: '请求 $i 不含哨兵 $sentinel',
        );
      }
      expect(
        hasNotesContextSegment(body),
        isFalse,
        reason: '无关轮不注入 notesContext',
      );
    }
  });

  // ── 已定层 · NOTE-AC-07 补充：写类回填不夹带已存内容（安全审查 §1）──────
  test('写类工具回填最小化：append 多候选轮（未授权）请求体不含已存标题/首行，本机卡仍显示标题', () async {
    // ⚠️ 安全审查 REVIEW-SECURITY §1：写类工具的**旧**回填是全量 payload →
    //   summary 带 displayTitle、候选卡 tag 带正文首行，且未授权轮也一样。
    //   本用例走**真实抓取层**（假 dio 捕获实际请求体）钉住修复后的口径。
    final harness = await Harness.build(
      responses: <List<int>?>[
        sseToolCall('c1', 'notes.append', <String, Object>{
          'keyword': '充电器', // 命中 2 条 → 候选卡（不猜）
          'text': '补一句',
        }),
        sseText('有两条都像，选一条吧。'),
      ],
    );
    addTearDown(harness.dispose);
    // 两条都含 SENF，且正文首行各不相同（候选卡 tag 会带首行）。
    await harness.seedNote('SENF1-充电器购买记录', kSentinelBody1);
    await harness.seedNote('SENF2-充电器清单', kSentinelBody2);

    harness.controller.send('给充电器那条补一句「已换成新线」');
    await settle();

    // ① 本地卡片仍显示标题（修复只动出网内容，不动卡片——§1 判据 d(ii)）。
    final cardTitles = harness.state.entries
        .map(
          (entry) => entry.card?.rows.map((row) => row.title).join('|') ?? '',
        )
        .join();
    expect(
      cardTitles.contains('SENF1'),
      isTrue,
      reason: '本机候选卡仍显示已存标题（卡片读 CardPayload，不读回填）',
    );

    // ② 每一次实际出站请求体都不含已存标题 / 正文首行。
    expect(harness.adapter.bodies, isNotEmpty, reason: '至少首请求已出站');
    for (var i = 0; i < harness.adapter.bodies.length; i++) {
      final body = harness.adapter.bodyJson(i);
      expect(body.contains('SENF1'), isFalse, reason: '请求 $i 不含已存标题 SENF1');
      expect(body.contains('SENF2'), isFalse, reason: '请求 $i 不含已存标题 SENF2');
      expect(body.contains('SENB1'), isFalse, reason: '请求 $i 不含已存正文首行 SENB1');
      expect(body.contains('SENB2'), isFalse, reason: '请求 $i 不含已存正文首行 SENB2');
    }

    // ③ 续跑的写类回填是白名单最小集（结构性断言面）。
    expect(
      harness.adapter.bodies.length,
      greaterThanOrEqualTo(2),
      reason: '首请求 + 工具回填续跑',
    );
    final continuation =
        jsonDecode(harness.adapter.bodyJson(1)) as Map<String, Object?>;
    final messages = continuation['messages']! as List<Object?>;
    final toolMessage = messages.whereType<Map<String, Object?>>().firstWhere(
      (message) => message['role'] == 'tool',
    );
    final backfill =
        jsonDecode(toolMessage['content']! as String) as Map<String, Object?>;
    for (final key in backfill.keys) {
      expect(
        kNotesWriteBackfillKeys.contains(key.toString()),
        isTrue,
        reason: '写类回填键 $key 不在最小集白名单内',
      );
    }
    expect(backfill['matchedCount'], 2, reason: '只回候选条数，不回候选内容');
    expect(backfill.containsKey('summary'), isFalse);
    expect(backfill.containsKey('followUp'), isFalse, reason: '候选卡问句/首行不回填');
  });

  // ── 已定层 · NOTE-AC-10 ────────────────────────────────────────────────
  test('NOTE-AC-10 首次明确按笔记回答：发送前给出说明；取消则不发笔记内容', () async {
    final harness = await Harness.build(
      responses: <List<int>?>[sseText('（未使用笔记内容的普通回复）')],
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelJ1);
    await harness.seedNote(null, kSentinelJ2);
    await harness.seedNote(null, kSentinelJ3);
    await harness.seedNote('爬山计划', kSentinelX1);
    await harness.seedNote('书单', kSentinelX2);

    harness.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();

    // 说明卡已出现，且**在说明前没有出站**（哨兵资产的关键时序断言）。
    final card = harness.consentCardEntry();
    expect(card, isNotNull, reason: '首次按笔记回答 → 先出说明卡');
    expect(harness.adapter.bodies, isEmpty, reason: '说明之前零出站');
    final cardPayload = card!.card!;
    expect(
      cardPayload.disclosures.map((d) => d.text).join(),
      contains('已存笔记内容将发往当前配置的模型服务商'),
    );
    expect(cardPayload.summary, contains('允许发送笔记内容'));

    // 【候选层 NOTE-AC-14】用户取消 → 本轮请求不带任何笔记内容出站。
    harness.answerConsent(allow: false);
    await settle();
    expect(harness.adapter.bodies.length, 1, reason: '取消后本轮请求仍发（用户自己的话固有出网）');
    final body = harness.adapter.bodyJson(0);
    for (final sentinel in kAllSentinels) {
      expect(body.contains(sentinel), isFalse, reason: '取消则不发：不含 $sentinel');
    }
    expect(hasNotesContextSegment(body), isFalse, reason: '取消 → 无注入段');
    // 端点仍处于未说明 → 再次明确请求会**重新说明**（候选口径：取消不记忆）。
    expect(await harness.egressStore.explainedCount(), 0);
    harness.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();
    expect(harness.consentCardEntry(), isNotNull, reason: '未说明过的端点重新说明');
  });

  // ── 已定层 · NOTE-AC-09 ────────────────────────────────────────────────
  test('NOTE-AC-09 明确请求：说明后仅发命中的 3 条，不发无关的 2 条', () async {
    final harness = await Harness.build(
      responses: <List<int>?>[sseText('你下次体检是 2026-12-15 周三上午（SENJ1）。')],
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelJ1);
    await harness.seedNote(null, kSentinelJ2);
    await harness.seedNote(null, kSentinelJ3);
    await harness.seedNote('爬山计划', kSentinelX1);
    await harness.seedNote('书单', kSentinelX2);

    harness.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();
    harness.answerConsent(allow: true);
    await settle();

    expect(harness.adapter.bodies.length, 1);
    final body = harness.adapter.bodyJson(0);
    expect(body.contains('SENJ1'), isTrue, reason: '命中条目 1 注入');
    expect(body.contains('SENJ2'), isTrue, reason: '命中条目 2 注入');
    expect(body.contains('SENJ3'), isTrue, reason: '命中条目 3 注入');
    expect(body.contains('SENX1'), isFalse, reason: '无关笔记不发');
    expect(body.contains('SENX2'), isFalse, reason: '无关笔记不发');
    expect(hasNotesContextSegment(body), isTrue, reason: '专用注入段（当前轮授权）');
    // 说明已被记住（同端点不再重复 · 候选口径）。
    expect(await harness.egressStore.explainedCount(), 1);
  });

  // ── 已定层 · NOTE-AC-11 ────────────────────────────────────────────────
  test('NOTE-AC-11 本地卡含哨兵后，普通聊天与重启重载历史均不回带已存内容', () async {
    final store = MemoryRawStore();
    final harness = await Harness.build(
      responses: <List<int>?>[
        sseToolCall('c1', 'notes.query', <String, Object>{'keyword': '体检'}),
        sseText('本机有 1 条体检相关的笔记，在卡片上。'),
        sseText('记好了。'),
      ],
      store: store,
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelJ1);
    await harness.seedNote('爬山计划', kSentinelX1);

    // ① 普通检索：卡上有哨兵（本机）。
    harness.controller.send('找一下体检');
    await settle();
    final cards = harness.state.entries
        .map((entry) => entry.card)
        .whereType<CardPayload>()
        .toList();
    expect(
      cards.map((card) => card.rows.map((row) => row.title).join()).join(),
      contains('SENJ1'),
    );

    // ② 同会话普通聊天：请求不带哨兵。
    harness.controller.send('帮我记一笔晚餐 30');
    await settle();
    final lastBody = harness.adapter.bodyJson(
      harness.adapter.bodies.length - 1,
    );
    expect(lastBody.contains('SENJ1'), isFalse, reason: '普通轮不回带已存标题/正文');
    expect(lastBody.contains('SENX1'), isFalse);

    // ③ 重启重载历史后普通轮：仍不回带。
    final harness2 = await Harness.build(
      responses: <List<int>?>[sseText('记好了（重启后）。')],
      store: store,
      egress: harness.egressStore,
    );
    addTearDown(harness2.dispose);
    await harness2.controller.initHistory();
    harness2.controller.send('再记一笔宵夜 11');
    await settle();
    final body = harness2.adapter.bodyJson(0);
    for (final sentinel in kAllSentinels) {
      expect(body.contains(sentinel), isFalse, reason: '重启后历史不回带 $sentinel');
    }
  });

  // ── 已定层 · NOTE-AC-12（Q3 占位替换） ─────────────────────────────────
  test('NOTE-AC-12 前轮授权回复打 notesDerived 标记；重启重载后普通轮占位替换不回带', () async {
    final store = MemoryRawStore();
    // 系统提示自带设备当天日期，体检日期要能在整份请求中独立识别。
    final examYear = DateTime.now().year + 2;
    final examDate = '$examYear-12-15';
    final harness = await Harness.build(
      responses: <List<int>?>[
        sseText('你下次体检是 $examDate（SENJ1），记得空腹（SENJ3）。'),
        // 第 2 轮（普通轮）给独立回复：脚本复用会让「普通轮」复述派生内容，
        // 那是夹具伪影（真实链路里普通轮根本没有内容可复述）。
        sseText('好的。'),
      ],
      store: store,
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, 'SENJ1-体检日期是$examYear年12月15日上午');
    await harness.seedNote(null, kSentinelJ3);

    harness.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();
    harness.answerConsent(allow: true);
    await settle();

    // 派生回复已在会话流 + 持久历史里打标记。
    final derivedEntry = harness.state.entries.lastWhere(
      (entry) => entry.role == ChatRole.agent && entry.text.isNotEmpty,
    );
    expect(derivedEntry.text, contains(examDate), reason: '前提：本地派生回复确实有体检日期');
    expect(derivedEntry.notesDerived, isTrue, reason: '授权轮 assistant 派生回复打标记');
    final rawEnvelope = await store.read(StorageKeys.chat);
    final decoded =
        jsonDecode(rawEnvelope.value! as String) as Map<String, Object?>;
    final derivedPersisted = (decoded['entries']! as List<Object?>)
        .whereType<Map<String, Object?>>()
        .any(
          (entry) =>
              entry['notesDerived'] == true &&
              (entry['text']! as String).contains('SENJ1'),
        );
    expect(derivedPersisted, isTrue, reason: '持久信封含 notesDerived 标记');

    // 同会话普通轮：派生文本按当前轮授权裁剪为占位（Q3 推荐口径）。
    harness.controller.send('好的，谢谢');
    await settle();
    final sameBody = harness.adapter.bodyJson(
      harness.adapter.bodies.length - 1,
    );
    expect(sameBody.contains('SENJ1'), isFalse, reason: '未授权轮派生文本不回带');
    expect(
      sameBody.contains(kNotesDerivedPlaceholder),
      isTrue,
      reason: '占位替换（Q3）',
    );

    // 重启重载：派生文本不随普通轮回带，占位说明保留轮次结构。
    final harness2 = await Harness.build(
      responses: <List<int>?>[sseText('不客气。')],
      store: store,
      egress: harness.egressStore,
    );
    addTearDown(harness2.dispose);
    await harness2.controller.initHistory();
    // This must remain an ordinary model turn; standalone weekday questions
    // are answered locally and intentionally produce no captured HTTP body.
    harness2.controller.send('你好，随便聊聊');
    await settle();
    final body = harness2.adapter.bodyJson(0);
    expect(body.contains('SENJ1'), isFalse, reason: '派生回复不回带（NOTE-AC-12）');
    expect(body.contains('SENJ3'), isFalse, reason: '派生回复不回带（NOTE-AC-12）');
    expect(body.contains(examDate), isFalse, reason: '派生摘要亦不回带');
    expect(
      body.contains(kNotesDerivedPlaceholder),
      isTrue,
      reason: '占位替换保留轮次结构（Q3）',
    );
  });

  // ── 已定层 · NOTE-AC-13（含重试复用同一请求） ──────────────────────────
  test('NOTE-AC-13 成功/失败/重试：日志异常文案与请求不含哨兵；重试复用同一请求不扩大命中', () async {
    final harness = await Harness.build(
      responses: <List<int>?>[
        null, // 第 1 次：网络异常（哨兵注入的假异常，非真实上游报文）。
        sseText('你下次体检是 2026-12-15（SENJ1）。'),
      ],
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelJ1);
    await harness.seedNote('爬山计划', kSentinelX1);

    harness.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();
    harness.answerConsent(allow: true);
    await settle();

    // 失败轮：就地失败 + 规则兜底；可见失败原因不夹带哨兵。
    final userEntry = harness.state.entries.firstWhere(
      (entry) => entry.role == ChatRole.user && entry.text.contains('体检'),
    );
    expect(userEntry.status, ChatStatus.failed);
    for (final entry in harness.state.entries) {
      expect(
        (entry.reason ?? '').contains('SENJ1'),
        isFalse,
        reason: '失败文案白名单化',
      );
      expect((entry.reason ?? '').contains('SENX1'), isFalse);
    }

    // 重试：复用**同一** LlmRequest 对象（不重组装 → 不二次取数 / 不扩大命中）。
    final firstRequest = harness.recording.requests.first;
    harness.controller.retry(userEntry.id);
    await settle();
    expect(harness.recording.requests.length, 2);
    expect(
      identical(harness.recording.requests[1], firstRequest),
      isTrue,
      reason: '重试复用同一请求对象（§6.2 重试隔离点）',
    );
    final retryBody = harness.adapter.bodyJson(
      harness.adapter.bodies.length - 1,
    );
    expect(retryBody.contains('SENJ1'), isTrue, reason: '授权范围内的命中集合不变');
    expect(retryBody.contains('SENX1'), isFalse, reason: '重试不扩大命中范围');
  });

  // ── 已定层 · NOTE-AC-15 ────────────────────────────────────────────────
  test('NOTE-AC-15 授权只算当前轮：授权轮之后普通轮不自动继续发送；模型自发索取不构成授权', () async {
    final harness = await Harness.build(
      responses: <List<int>?>[
        sseText('你下次体检是 2026-12-15（SENJ1）。'),
        // 普通轮：模型**自发**调用 notes.query（索取）。
        sseToolCall('c2', 'notes.query', <String, Object>{'keyword': '全部'}),
        sseText('我在本机帮你查了，结果在卡片上；要看内容请明确说按笔记回答。'),
      ],
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelJ1);
    await harness.seedNote('爬山计划', kSentinelX1);

    // ① 授权轮：说明 + 允许 → 命中出站。
    harness.controller.send('根据我的笔记总结一下我下周的体检安排');
    await settle();
    harness.answerConsent(allow: true);
    await settle();
    final authorizedBody = harness.adapter.bodyJson(0);
    expect(authorizedBody.contains('SENJ1'), isTrue);

    // ② 普通轮（模型自发索取）：请求不带任何笔记内容；回填仍是 countOnly。
    harness.controller.send('好了谢谢');
    await settle();
    final normalBody = harness.adapter.bodyJson(1);
    expect(hasNotesContextSegment(normalBody), isFalse, reason: '普通轮不自动继续发送');
    expect(normalBody.contains('SENJ1'), isFalse, reason: '普通轮历史中派生文本按当前轮授权裁剪');
    final continuationBody = harness.adapter.bodyJson(2);
    expect(continuationBody.contains('SENJ1'), isFalse, reason: '自发索取的回填无内容');
    final continuation = jsonDecode(continuationBody) as Map<String, Object?>;
    final toolMessages = (continuation['messages']! as List<Object?>)
        .whereType<Map<String, Object?>>()
        .where((message) => message['role'] == 'tool')
        .toList();
    expect(toolMessages, hasLength(1));
    final backfill = jsonDecode(
      toolMessages.first['content']! as String,
    ) as Map<String, Object?>;
    expect(backfill.keys.toSet(), <String>{'status', 'matchedCount', 'note'});
  });

  // ── 已定层 · CHAT-AC-45 ────────────────────────────────────────────────
  test('CHAT-AC-45 普通检索本地展示不出网；说明后明确请求仅发命中内容（组件断言）', () async {
    final harness = await Harness.build(
      responses: <List<int>?>[
        sseToolCall('c1', 'notes.query', <String, Object>{'keyword': '充电器'}),
        sseText('本机找到 1 条充电器相关笔记，在卡片上。'),
        sseText('你的体检是 2026-12-15（SENJ1）。'),
      ],
    );
    addTearDown(harness.dispose);
    await harness.seedNote(kSentinelTitle1, kSentinelBody1);
    await harness.seedNote(null, kSentinelJ1);
    await harness.seedNote('爬山计划', kSentinelX1);

    // 第一步：普通检索（回填只有命中数，卡片本机展示）。
    harness.controller.send('找一下充电器');
    await settle();
    var body = harness.adapter.bodyJson(0);
    expect(body.contains('SENF1'), isFalse);
    expect(body.contains('SENB1'), isFalse);
    final cardVisible = harness.state.entries
        .map((entry) => entry.card?.rows.map((row) => row.title).join() ?? '')
        .any((text) => text.contains('SENF1'));
    expect(cardVisible, isTrue, reason: '普通检索的命中条目只在本机卡片展示');

    // 第二步：明确请求（首次说明 → 允许 → 仅命中内容出站）。
    harness.controller.send('根据笔记总结：我下次体检是哪天？');
    await settle();
    expect(harness.adapter.bodies.length, 2, reason: '说明卡在途时不发请求');
    harness.answerConsent(allow: true);
    await settle();
    body = harness.adapter.bodyJson(2);
    expect(body.contains('SENJ1'), isTrue, reason: '明确请求仅发命中内容');
    expect(body.contains('SENX1'), isFalse, reason: '无关笔记不发');
    expect(body.contains('SENB1'), isFalse, reason: '检索类内容不因授权扩大而顺带出站');
  });

  // ── 【候选层 NOTE-AC-14】换端点重新说明 ────────────────────────────────
  test('【候选层 NOTE-AC-14】同端点不重复说明；换服务商/端点重新说明', () async {
    final sharedEgress = MemoryNotesEgressConsentStore();
    final harness = await Harness.build(
      responses: <List<int>?>[sseText('你下次体检是 2026-12-15（SENJ1）。')],
      egress: sharedEgress,
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelJ1);

    // 端点 A：首次说明 → 允许 → 记录。
    harness.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();
    expect(harness.consentCardEntry(), isNotNull);
    harness.answerConsent(allow: true);
    await settle();
    expect(await sharedEgress.explainedCount(), 1);

    // 同端点再来一次 → 不重复说明。
    final harnessAgain = await Harness.build(
      responses: <List<int>?>[sseText('SENJ1。')],
      egress: sharedEgress,
    );
    addTearDown(harnessAgain.dispose);
    await harnessAgain.seedNote(null, kSentinelJ1);
    harnessAgain.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();
    expect(harnessAgain.consentCardEntry(), isNull, reason: '同端点不重复说明');
    expect(harnessAgain.adapter.bodies.length, 1);

    // 换端点 B（换模型即换身份）→ 重新说明。
    const endpointB = NotesEgressEndpoint(
      providerId: 'minimax',
      baseUrl: 'https://api.minimaxi.com/v1',
      model: 'MiniMax-Other',
    );
    final harnessB = await Harness.build(
      responses: <List<int>?>[sseText('SENJ1。')],
      egress: sharedEgress,
      endpoint: endpointB,
    );
    addTearDown(harnessB.dispose);
    await harnessB.seedNote(null, kSentinelJ1);
    harnessB.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();
    expect(harnessB.consentCardEntry(), isNotNull, reason: '换端点重新说明（§6.3）');
    expect(harnessB.adapter.bodies, isEmpty, reason: '重新说明前不出站');
  });

  // ── 【候选层 NOTE-AC-14】说明在途时放弃消息 → 不出网、不挂死 ──────────
  test('【候选层 NOTE-AC-14】说明在途时放弃该消息：请求不发出、无残留挂起', () async {
    final harness = await Harness.build(
      responses: <List<int>?>[sseText('不应被调用。')],
    );
    addTearDown(harness.dispose);
    await harness.seedNote(null, kSentinelJ1);

    harness.controller.send('根据我的笔记回答：我下次体检是哪天？');
    await settle();
    expect(harness.consentCardEntry(), isNotNull);
    expect(harness.adapter.bodies, isEmpty);

    harness.controller.abandon(userEntryIdOf(harness.state));
    await settle();

    // 不出网；消息按放弃结算；端点保持未说明。
    expect(harness.adapter.bodies, isEmpty, reason: '放弃 → 请求终止，不出网');
    expect(
      harness.state.entries
          .firstWhere((entry) => entry.role == ChatRole.user)
          .status,
      ChatStatus.abandoned,
    );
    expect(await harness.egressStore.explainedCount(), 0);
  });

  // ── 已定层 · NOTE-AC-13 失败默认不出网（队列级） ────────────────────────
  test('NOTE-AC-13 失败默认不放行：组装出口守卫违规 → 结算 OutboundBlocked、零出站', () async {
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        <LlmEvent>[const TextDelta('不应被发出')],
      ],
    );
    final queue = SerialSendQueue(
      llm: llm,
      requestBuilder: (message) async {
        // 模拟组装出口守卫发现违规（结构性断言失败）。
        throw const OutboundViolation(kViolationDerivedWithoutAuthorization);
      },
    );
    final events = <QueueEvent>[];
    queue.events.listen(events.add);
    addTearDown(queue.dispose);

    const message = ChatMessage(role: 'user', content: '根据我的笔记回答：体检？');
    queue.enqueue(message);
    await settle();

    final failed = events.whereType<Failed>().single;
    expect(failed.error, isA<OutboundBlocked>(), reason: '默认不放行的诚实结算');
    expect(llm.callCount, 0, reason: '违规请求一帧都没有出站');
    // 错误分类不驱动降级（本地拦截 ≠ 服务商故障）由 controller 侧映射保证。
  });
}
