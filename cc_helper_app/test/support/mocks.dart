// ============================================================================
// test/support/mocks.dart —— 测试替身（mock LLM / mock 密钥源 / fake 仓储）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.4 测试三层 ②
//       （integration_test 用 mock LlmClient / AsrClient / RawStore 的端到端）
//
// 【纪律】
//   · mock 只在 `test/` 与 `integration_test/` 内使用，**不进 lib/**；
//   · mock 的行为必须**显式可编排**（按次返回脚本化事件），避免
//     「测了一坨自己造的假实现」；
//   · 批 2 增补：工具调用事件脚本 + 写盘失败仓储（TOOL-AC-24 / CHAT-AC-13）。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/ai/key_store.dart';
import 'package:cc_helper_app/ai/llm_client.dart';

/// 脚本化 LLM 客户端（按调用次序返回预置事件序列）。
class ScriptedLlmClient implements LlmClient {
  /// 构造脚本化客户端。
  ///
  /// [responses] 按调用次序取用；用尽后重复最后一段。
  /// [autoClose] 为 false 时，事件灌完后**不关闭**流（用于观察「处理中」态）。
  ScriptedLlmClient({
    this.responses = const <List<LlmEvent>>[],
    this.autoClose = true,
  });

  /// 预置响应（每次调用一段）。
  final List<List<LlmEvent>> responses;

  /// 是否在灌完事件后关闭流。
  final bool autoClose;

  /// 已调用次数。
  int callCount = 0;

  /// 收到的用户输入（按次序）。
  final List<String> received = <String>[];

  /// 收到的请求（按次序；批 2 用于断言 tool_calls 回填）。
  final List<LlmRequest> requests = <LlmRequest>[];

  /// 手动控制器（autoClose = false 时用于手动收尾）。
  final List<StreamController<LlmEvent>> controllers =
      <StreamController<LlmEvent>>[];

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    final userText = req.messages
        .where((message) => message.role == 'user')
        .map((message) => message.content)
        .toList();
    if (userText.isNotEmpty) received.add(userText.last);
    requests.add(req);
    final index = callCount < responses.length
        ? callCount
        : responses.length - 1;
    callCount += 1;
    final controller = StreamController<LlmEvent>();
    controllers.add(controller);
    if (index >= 0) {
      scheduleMicrotask(() {
        for (final event in responses[index]) {
          controller.add(event);
        }
        if (autoClose) {
          unawaited(controller.close());
        }
      });
    } else if (autoClose) {
      // 无脚本且允许自动结束 → 立即收流（= 服务端立刻断流）。
      scheduleMicrotask(() => unawaited(controller.close()));
    }
    // 无脚本且 autoClose = false → **保持打开**（测试手动灌事件，模拟「处理中」）。
    return controller.stream;
  }
}

/// 构造一组工具调用事件（OpenAI 兼容：`start → args delta → end`）。
///
/// [toolId] = 需求级工具 id；[args] = 参数表（自动 JSON 序列化）。
///
/// ⚠️ 末尾附 [Done]：工具调用轮的**本轮**到此结束（`finish_reason=tool_calls`
///    之后的 `[DONE]` 哨兵）→ 队列把完整调用列表交给 agent loop。
List<LlmEvent> toolCallEvents(
  String callId,
  String toolId,
  Map<String, Object> args,
) {
  return <LlmEvent>[
    ToolCallStart(callId: callId, toolId: toolId),
    ToolCallArgsDelta(callId: callId, argsDelta: jsonEncode(args)),
    ToolCallEnd(callId: callId),
    const Done(),
  ];
}

/// 测试用密钥源。
class FakeKeyStore extends KeyStore {
  /// 构造测试密钥源。
  FakeKeyStore(this.key);

  /// 当前密钥。
  final String? key;

  @override
  String? get currentKey => key;
}

/// 写盘失败的账目仓储（TOOL-AC-24 / CHAT-AC-13：**失败不落库**）。
class FailingLedgerRepository implements LedgerRepository {
  /// 构造失败仓储（[failOnAdd] 默认 true = 新增即失败）。
  FailingLedgerRepository({this.failOnAdd = true});

  /// 新增是否失败。
  bool failOnAdd;

  /// 已尝试新增的次数（断言「失败不产生记录」用）。
  int addAttempts = 0;

  /// 内存里的记录（失败时**不写入** → 列表为空）。
  final List<LedgerRecord> records = <LedgerRecord>[];

  @override
  Future<List<LedgerRecord>> list({
    String? monthKey,
    String? dateKey,
    LedgerDirection? direction,
    String? keyword,
  }) async {
    return List<LedgerRecord>.of(records);
  }

  @override
  Future<LedgerRecord?> find(String id) async {
    for (final record in records) {
      if (record.id == id) return record;
    }
    return null;
  }

  @override
  Future<LedgerRecord> add(LedgerRecord record) async {
    addAttempts += 1;
    if (failOnAdd) {
      throw const ToolWriteException('写盘失败');
    }
    final created = LedgerRecord(
      id: record.id.isEmpty ? 'L${records.length + 1}' : record.id,
      amountCents: record.amountCents,
      direction: record.direction,
      categoryId: record.categoryId,
      categoryName: record.categoryName,
      dateKey: record.dateKey,
      note: record.note,
      source: record.source,
      edited: record.edited,
    );
    records.add(created);
    return created;
  }

  @override
  Future<LedgerRecord> update(LedgerRecord record) async {
    final index = records.indexWhere((item) => item.id == record.id);
    if (index < 0) throw const ToolWriteException('写盘失败');
    records[index] = record;
    return record;
  }

  @override
  Future<bool> remove(String id) async {
    final before = records.length;
    records.removeWhere((record) => record.id == id);
    return records.length != before;
  }

  @override
  Future<void> clear() async {
    records.clear();
  }
}
