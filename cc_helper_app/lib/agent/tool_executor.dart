// ============================================================================
// agent/tool_executor.dart —— 工具执行引擎（**唯一落库入口**）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-6
//       （「幂等与歧义阶梯（agent-tools §2.1）为 execute 前置公共层」）
//       + requirements/agent-tools.md §2.1（歧义阶梯）/ §2.3（结果与失败）/
//         §2.4（幂等与重试）
//
// 【职责（公共前置层）】
//   ① **参数校验**：按 `ToolSpec.jsonSchema` 校验；不过 → **不落库**、如实失败
//      （agent-tools §2.3 / OV-2）；
//   ② **幂等去重**（TOOL-AC-21 / 双写消解）：
//      命中「消息级已执行标记」→ **不重复执行**，直接复述既有结果卡片；
//   ③ **确认门**：不可逆操作先回待确认卡；确认后才执行，**同一确认单只执行一次**；
//   ④ **执行**：调用工具本体（业务语义），并把写盘失败映射为失败卡片
//      （无成功文案、可重试、内存态回滚由仓储实现承担）；
//   ⑤ **记账**：成功落库才记「已执行标记」。
//
// 【为什么执行器是「唯一落库入口」】
//   本地规则兜底路径与 LLM `tool_calls` 路径**共用**本执行器
//   → 结构上不存在「两条路径各自落库」的可能（批 1 遗留双写风险的结构性消解）。
// ============================================================================

import 'card_helpers.dart';
import 'confirmations.dart';
import 'data_repositories.dart';
import 'execution_ledger.dart';
import 'json_utils.dart';
import 'tool_registry.dart';
import 'tool_policy.dart';

// ============================================================================
// 多候选卡「确定」的**原工具重放**契约（B05-1 / C03-1 · 批 10）
// ----------------------------------------------------------------------------
// 候选行 payload 携带发起工具的来源信息：
//   · [kCandidateOriginToolId] —— 发起工具 id（如 ledger.update / notes.delete）；
//   · [kCandidateOriginArgs]  —— 发起工具的原始参数（剥离目标字段，见
//     [originArgsOf]）；重放时由调用方回填选中项 id：
//     `{…originArgs, 'id': 选中项}` → 按原工具语义执行（删除类自然落入既有
//     确认门），不再一律派发 `$module.delete`。
// ============================================================================

/// 候选行 payload 里的**发起工具 id** 键。
const String kCandidateOriginToolId = 'originToolId';

/// 候选行 payload 里的**原始参数**键。
const String kCandidateOriginArgs = 'originArgs';

/// 候选定位用的**目标字段**（构造 originArgs 时剥离；重放时由选中项回填 id）。
///
/// ⚠️ **只剥 `id`**（批 10 审查修正 · REVIEW-CORRECT P2）：早前把
///   `keyword` / `name` / `title` / `date` 一并剥离，导致 `expiry.update` /
///   `todo.update` 的**新名称/新标题/新日期**被当成选择器丢掉 → 重放时只剩
///   `id`，工具判定「没有要改的字段」却仍回「已修改」（假成功）；
///   `notes.update` 更是必失败。
///   各工具的 `resolveTarget` 首分支即 `id`（命中即返回，不读其它选择器），
///   因此保留这些字段既不会误选，又能把用户的新值带进重放。
const Set<String> kCandidateTargetArgKeys = <String>{'id'};

/// 发起工具的原始参数 → 候选行 payload 的 `originArgs`（剥离目标字段）。
Map<String, Object> originArgsOf(Map<String, Object> args) => <String, Object>{
  for (final entry in args.entries)
    if (!kCandidateTargetArgKeys.contains(entry.key)) entry.key: entry.value,
};

/// **活读类**查询工具（**排除出幂等重放**）。
///
/// 查询是「读当前状态」，不是幂等写：同一消息里重放的快照会返回旧值
/// （最典型的是「同一条消息里先写后查」——待办写完再查必须看到新值）。
/// 写类与确认门工具的重放语义**不变**。
///
/// · `todo.query`（批 9 先例）：待办写完再查不能返回写之前的快照；
/// · `scheduled_task.query`（PA-2B 步骤 7）：定时任务建 / 暂停 / 恢复 / 手动
///   执行后同消息再查，必须看到新状态（`lastRunAt` / `nextRunAt`）——
///   `dryRun` 试运行也走这个工具，它本来就只读。
const Set<String> kLiveReadToolIds = <String>{
  'todo.query',
  'scheduled_task.query',
};

/// 一次工具调用的请求。
class ToolInvocation {
  /// 构造调用请求。
  const ToolInvocation({
    required this.toolId,
    required this.args,
    required this.ctx,
    required this.scope,
    this.aliasScopes = const <String>[],
  });

  /// 工具 id（需求级稳定 ID）。
  final String toolId;

  /// 参数。
  final Map<String, Object> args;

  /// 执行上下文。
  final ToolContext ctx;

  /// 幂等作用域（消息 / 确认单）。
  final String scope;

  /// 附加作用域（同一执行同时登记到多个作用域时用）。
  final List<String> aliasScopes;

  /// 全部作用域（主 + 附加）。
  List<String> get scopes => <String>[scope, ...aliasScopes];
}

/// 工具执行引擎。
class ToolExecutor {
  /// 构造执行器。
  ToolExecutor({
    required this.registry,
    required this.ledger,
    ConfirmationRegistry? confirmations,
    this.activity,
  }) : confirmations = confirmations ?? ConfirmationRegistry();

  /// 工具注册表。
  final ToolRegistry registry;

  /// 幂等账本（消息级已执行标记）。
  final ExecutionLedger ledger;

  /// 待确认单登记（确认门状态）。
  final ConfirmationRegistry confirmations;

  /// 应用注入本地记录器。
  final ToolActivityStore? activity;

  /// 执行一次工具调用。
  Future<ToolResult> execute(ToolInvocation invocation) async {
    final spec = registry.byId(invocation.toolId);
    if (spec == null) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: CardModule.kit,
          summary: '这个操作暂时用不了',
          reason: '「${invocation.toolId}」不在当前可用的工具清单里。',
        ),
      );
    }

    final risk = ToolPolicy.risk(spec, invocation.args);
    final confirmation = invocation.ctx.confirmationId;
    final confirmed =
        confirmation != null &&
        confirmations.bindsInvocation(confirmation, spec.id, invocation.args);
    final result = risk == null
        ? ToolResult(
            status: ToolStatus.failed,
            card: failureCard(
              module: spec.module,
              summary: '操作未获授权',
              reason: '请在应用中检查并手动操作。',
            ),
          )
        : await _execute(invocation, spec);
    await activity?.record(
      spec,
      ToolPolicy.action(spec, invocation.args),
      result.status,
      confirmed,
    );
    return result;
  }

  Future<ToolResult> _execute(ToolInvocation invocation, ToolSpec spec) async {
    final validation = validateAgainstSchema(
      spec.jsonSchema,
      invocation.args,
      askable: spec.askableFields.toSet(),
    );
    if (!validation.isValid) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: spec.module,
          summary: '这条没能记上',
          reason: validation.error!,
        ),
      );
    }

    // 确认门只接受应用确认卡事件注入的 confirmationId。
    // 工具参数中的任何授权标记都不参与认证；从转发参数中剥离后再交给工具，
    // 防止模型控制字段进入业务执行层。
    var scope = invocation.scope;
    final aliasScopes = <String>[...invocation.aliasScopes];
    final ctx = invocation.ctx;
    final executionArgs = Map<String, Object>.of(invocation.args)
      ..remove('confirmed');
    final confirmationId = ctx.confirmationId;
    final hasConfirmation = confirmationId != null && confirmationId.isNotEmpty;
    if (confirmationId != null && confirmationId.isNotEmpty) {
      scope = ExecutionScope.confirmation(confirmationId);
      if (!aliasScopes.contains(invocation.scope)) {
        aliasScopes.add(invocation.scope);
      }
    }
    final scopes = <String>[scope, ...aliasScopes];

    final businessKey = spec.businessKey(executionArgs);

    // ① 精确命中已执行标记 → 复述既有结果（TOOL-AC-21 / AD-041①）。
    // 已消费的确认单仍可复述，但必须命中该确认单本身及完整参数；
    // 消息别名或仅业务键相同都不能替代确认凭证。
    final replayScopes = hasConfirmation ? <String>[scope] : scopes;
    // Queries are live reads, not idempotent writes: replaying a ledger snapshot
    // would return stale data (notably after a todo write in the same message).
    // Keep write/confirmation replay semantics unchanged.
    // 查询工具清单见 [kLiveReadToolIds]（`todo.query` / `scheduled_task.query`）。
    if (!kLiveReadToolIds.contains(spec.id)) {
      for (final item in replayScopes) {
        final existing = ledger.lookup(item, spec.id, businessKey);
        if (existing != null &&
            (!hasConfirmation ||
                canonicalJson(existing.args) == canonicalJson(executionArgs))) {
          return _replay(existing, kReplayDisclosure);
        }
      }
    }

    if (confirmationId != null && confirmationId.isNotEmpty) {
      final pending = confirmations.byId(confirmationId);
      if (pending == null ||
          pending.toolId != spec.id ||
          (spec.id == 'expiry.category.delete' &&
              (pending.targetId == null || pending.targetId!.isEmpty)) ||
          !confirmations.bindsInvocation(
            confirmationId,
            spec.id,
            executionArgs,
          )) {
        return ToolResult(
          status: ToolStatus.failed,
          card: failureCard(
            module: spec.module,
            summary: '确认已失效',
            reason: '请从当前确认卡重新确认这项操作。',
          ),
        );
      }

      // Confirmation credentials bind the originally resolved entity, not a
      // mutable name/keyword selector. Replaying by the captured id prevents
      // target drift.
      final boundId = pending.targetId;
      if (boundId != null && boundId.isNotEmpty) {
        executionArgs['id'] = boundId;
      }
    }

    // ② 写类工具：同作用域同工具的**同一笔生意** → 不重复添加
    //    （只消解「重试 / 规则与 LLM 路径对同一笔账措辞不同」的双写；
    //    「同一笔生意」判据由各工具 isSameBusiness 给出——ledger.add 现为
    //    金额+日期+解析后分类+收支方向+备注。同句同额两笔判据不命中 →
    //    **逐笔落库**（AD-017 修订；旧 TOOL-AC-06「多笔只取第一笔」已推翻，
    //    勿回引旧口径）。
    if (spec.isWrite) {
      for (final item in scopes) {
        for (final existing in ledger.recordsOf(item, spec.id)) {
          if (spec.isSameBusiness(existing.args, executionArgs)) {
            return _replay(existing, kDuplicateWriteDisclosure);
          }
        }
      }
    }

    // ③ 执行。
    ToolResult result;
    try {
      result = await spec.execute(executionArgs, ctx);
    } on ToolReadException catch (error) {
      // ⚠️ **读不出来 ≠ 没写进去** → 单独一句文案（不谎报「已保存」）。
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: spec.module,
          summary: '数据读不出来',
          reason: '${error.reason}（这次没有改动任何数据，可以稍后再试一次）',
        ),
      );
    } on ToolWriteException catch (error) {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: spec.module,
          summary: '这条没能记上',
          reason: '${error.reason}（数据没写进去，可以再试一次）',
        ),
      );
    } on Object {
      return ToolResult(
        status: ToolStatus.failed,
        card: failureCard(
          module: spec.module,
          summary: '这条没能记上',
          reason: '执行的时候出了点问题，数据没有写进去，可以再试一次。',
        ),
      );
    }

    // ④ 待确认 → 登记待确认单（确认后才执行）。
    final followUp = result.followUp;
    if (result.status == ToolStatus.confirmPending &&
        followUp is ConfirmFollowUp) {
      confirmations.put(
        PendingConfirmation(
          confirmationId: followUp.confirmationId,
          toolId: spec.id,
          args: Map<String, Object>.of(executionArgs),
          messageId: ctx.messageId ?? '',
          question: followUp.question,
          targetId: result.data?['id']?.toString(),
        ),
      );
    }

    // 确认门被消费 → 移除待确认单（同一确认单只能执行一次）。
    if (result.status == ToolStatus.ok && ctx.confirmationId != null) {
      confirmations.consume(ctx.confirmationId!);
    }

    // ⑤ 只有**成功落库**才记已执行标记（失败 / 待确认 / 待追问都不记）。
    if (result.status == ToolStatus.ok) {
      ledger.record(
        scope: scope,
        aliasScopes: aliasScopes,
        toolId: spec.id,
        businessKey: businessKey,
        result: result,
        args: executionArgs,
      );
    }
    return ToolResult(
      status: result.status,
      card: result.card,
      data: result.data,
      followUp: result.followUp,
      toolId: spec.id,
      // ⚠️ 批 9 S2（AD-024 占位）：把注册面上的出站策略带给回填编码层
      //   （`agent_loop.encodeToolResult` 据此对 countOnly 工具最小化回填）。
      outboundPolicy: spec.outboundPolicy,
    );
  }

  /// 复述既有结果卡片。
  ToolResult _replay(ExecutionRecord existing, String disclosure) {
    return ToolResult(
      status: existing.result.status,
      card: replayCard(existing.result.card, disclosure: disclosure),
      data: existing.result.data,
      followUp: existing.result.followUp,
      toolId: existing.result.toolId ?? existing.toolId,
      outboundPolicy: existing.result.outboundPolicy,
    );
  }
}
