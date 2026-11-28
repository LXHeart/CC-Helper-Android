// ============================================================================
// agent/execution_ledger.dart —— 幂等账本（**消息级已执行标记**）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §2.4（幂等与重试：同一用户消息的发送重试
//       不得产生第二条相同业务记录；已落库的，重发直接复述既有结果卡片）
//       + TOOL-AC-21 + docs/android/architecture/development-plan.md §3 C-6
//         （「幂等：同一消息重试不产生第二条记录」）
//
// 【它解决什么】
//   批 1 遗留的**双写风险**（`chat_controller.dart` / `serial_send_queue.dart`
//   两处 TODO）：同一条用户输入可能经**两条路径**到达落库——
//     路径 A：LLM 失败 → 本地规则兜底接管（解析并执行）；
//     路径 B：用户点「重试」→ LLM 成功 → tool_calls 执行。
//   两条路径各自落库 → 同一笔账落两次。
//
// 【消解方案（批 2 定案）】
//   **统一执行入口 + 消息级已执行标记 + 业务身份键**（三件套）：
//     ① **统一执行入口**：所有落库都必须经 `tool_executor.dart`
//        （规则兜底路径与 LLM tool_calls 路径**共用同一个执行器**），
//        → 结构上不存在「两条路径各自落库」；
//     ② **消息级已执行标记**：执行器按**作用域**（消息 id / 确认单 id）
//        记录已成功执行的工具调用；
//     ③ **业务身份键**（[ToolSpec.businessKey]）：标记的是**业务身份**
//        （如「同一天同一方向同一金额的一笔账」），不是参数逐字比对
//        → 规则路径与 LLM 路径只要指向同一条业务记录，键就相同。
//   命中标记 → **不重复执行**，直接复述既有结果卡片（TOOL-AC-21 口径）。
//
// 【为什么不是「规则只解析不执行」】
//   候选①（规则接管只解析不执行、落库统一由 LLM 成功路径执行）与
//   agent-chat.md §4 冲突：**本地规则指令模式**的定位就是「无 key / LLM 不可用时
//   可用的受限模式：按规则句式解析用户输入并**执行**对应工具」；若规则永不执行，
//   则无 key 场景下什么也记不了，降级通道形同虚设。
//   → 本席取**方案②**（统一入口 + 已执行标记 + 业务身份键），
//     并把①的合理内核保留为「**同一作用域内只允许一条落库路径**」。
//
// 【持久化】
//   本账本为**内存态**（会话内有效）；冷启动后账目本身仍在（存储层负责），
//   但「已执行标记」不跨冷启动 → 与 agent-chat §2.4「冷启动不重放未完成的
//   写入操作」一致（**不重放** ≠ 允许重复写入）。
// ============================================================================

import 'tool_registry.dart';

/// 执行作用域。
class ExecutionScope {
  const ExecutionScope._();

  /// 消息作用域（`message:<消息 id>`）。
  ///
  /// 规则兜底路径与 LLM tool_calls 路径**共用**同一作用域 → 双写消解的根。
  static String message(String messageId) => 'message:$messageId';

  /// 确认单作用域（`confirm:<确认单 id>`）。
  ///
  /// 确认门执行后，同一确认单**只能执行一次**（重复点「确认」→ 复述结果）。
  static String confirmation(String confirmationId) =>
      'confirm:$confirmationId';
}

/// 一条已执行记录。
class ExecutionRecord {
  /// 构造执行记录。
  const ExecutionRecord({
    required this.scope,
    required this.toolId,
    required this.businessKey,
    required this.result,
    required this.args,
  });

  /// 作用域。
  final String scope;

  /// 工具 id。
  final String toolId;

  /// 业务身份键。
  final String businessKey;

  /// 执行结果（用于复述既有结果卡片）。
  final ToolResult result;

  /// 执行时的参数（用于「是否同一条业务」比对）。
  final Map<String, Object> args;
}

/// 幂等账本（消息级已执行标记）。
class ExecutionLedger {
  /// 构造账本。
  ExecutionLedger();

  final Map<String, ExecutionRecord> _records = <String, ExecutionRecord>{};

  /// 记录键（作用域 + 工具 + 业务身份键）。
  static String _key(String scope, String toolId, String businessKey) =>
      '$scope|$toolId|$businessKey';

  /// 查一条已执行记录。
  ExecutionRecord? lookup(String scope, String toolId, String businessKey) =>
      _records[_key(scope, toolId, businessKey)];

  /// 某作用域下某工具的全部成功记录。
  List<ExecutionRecord> recordsOf(String scope, String toolId) {
    return _records.values
        .where((record) => record.scope == scope && record.toolId == toolId)
        .toList(growable: false);
  }

  /// 记一条已执行（**仅成功落库才记**；失败 / 待确认 / 待追问都不记）。
  void record({
    required String scope,
    required String toolId,
    required String businessKey,
    required ToolResult result,
    required Map<String, Object> args,
    List<String> aliasScopes = const <String>[],
  }) {
    final entry = ExecutionRecord(
      scope: scope,
      toolId: toolId,
      businessKey: businessKey,
      result: result,
      args: args,
    );
    _records[_key(scope, toolId, businessKey)] = entry;
    for (final alias in aliasScopes) {
      _records[_key(alias, toolId, businessKey)] = entry;
    }
  }

  /// 清空（会话重置 / 测试用）。
  void clear() => _records.clear();

  /// 记录条数（测试与诊断用）。
  int get length => _records.length;
}

/// 复述既有结果时追加的披露文案。
const String kReplayDisclosure = '这条之前已经执行过了，直接复述结果，没有重复落库。';

/// 复述既有结果时追加的披露文案（同工具但业务身份不同的重复写）。
const String kDuplicateWriteDisclosure = '同一条消息里已经记过一笔了，这次没有重复添加。';

/// 复述既有结果卡（保留原状态与字段，追加披露行）。
CardPayload replayCard(CardPayload original, {required String disclosure}) {
  final disclosures = <CardDisclosure>[
    ...original.disclosures,
    CardDisclosure(text: disclosure, tone: 'hint'),
  ];
  return original.copyWith(disclosures: disclosures);
}
