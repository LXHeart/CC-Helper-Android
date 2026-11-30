// ============================================================================
// test/agent/tool_executor_test.dart —— 工具执行引擎（含**双写消解**状态机）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-tools.md §2.1（歧义阶梯）/ §2.3（结果与失败）/
//         §2.4（幂等与重试）+ §9（TOOL-AC-01/02/03/05/14/21/24）
//       + docs/android/architecture/development-plan.md §3 C-6
//
// 【核心断言：双写消解】
//   批 1 遗留风险：同一条用户输入经「规则兜底」与「LLM 重试成功」两条路径各自
//   落库 → 同一笔账落两次。
//   批 2 消解口径：**统一执行入口 + 消息级已执行标记 + 业务身份键**。
//   本文件用「同一消息作用域先走规则路径、再走 LLM 路径」复现该场景 →
//   断言**只落一条**、第二次**复述**既有结果卡片（TOOL-AC-21）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/mocks.dart';

/// 固定「今天」。
const String kToday = '2026-11-22';

void main() {
  late InMemoryLedgerRepository ledger;
  late InMemoryExpiryRepository expiry;
  late ToolServices services;
  late ExecutionLedger ledgerBook;
  late ToolExecutor executor;

  setUp(() {
    ledger = InMemoryLedgerRepository();
    expiry = InMemoryExpiryRepository(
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
    );
    services = ToolServices(
      ledger: ledger,
      expiry: expiry,
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
    );
    ledgerBook = ExecutionLedger();
    executor = ToolExecutor(
      registry: buildDefaultToolRegistry(),
      ledger: ledgerBook,
    );
  });

  /// 造一个执行上下文；确认凭证只由应用确认卡事件注入。
  ToolContext ctx({
    RecordSource source = RecordSource.manual,
    String? confirmationId,
    String messageId = 'm0',
  }) => ToolContext(
    services: services,
    source: source,
    today: kToday,
    now: DateTime(2026, 11, 22, 9),
    messageId: messageId,
    confirmationId: confirmationId,
  );

  group('记录类工具：直接落库 + 结果卡片（AD-007）', () {
    test('记一笔午餐 35 → 卡片含支出/餐饮/¥35.00/今天（TOOL-AC-02）', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 35.0,
            'category': '午餐',
            'direction': 'out',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m1'),
        ),
      );
      expect(result.status, ToolStatus.ok);
      expect(result.card.summary, contains('¥35.00'));
      final fields = <String, String>{
        for (final item in result.card.fields) item.label: item.value,
      };
      expect(fields['收支'], '支出');
      expect(fields['分类'], '餐饮');
      expect(fields['金额'], '¥35.00');
      expect(fields['日期'], kToday);
      expect(
        result.card.actions.map((a) => a.id),
        containsAll(<String>['view', 'edit', 'delete']),
      );
      expect((await ledger.list()).length, 1, reason: '直接落库（AD-007）');
    });

    test('缺金额 → 追问一次，不落库（TOOL-AC-03）', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{'category': '打车'},
          ctx: ctx(),
          scope: ExecutionScope.message('m2'),
        ),
      );
      expect(result.status, ToolStatus.needsInput);
      final followUp = result.followUp;
      expect(followUp, isA<MissingFieldFollowUp>());
      expect((followUp! as MissingFieldFollowUp).field, 'amount');
      expect((await ledger.list()).length, 0, reason: '未补答不落库');
    });

    test('未来日期 → 拒绝并说明「不能记未来的账」，不落库（TOOL-AC-05）', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{'amount': 35.0, 'date': '2026-11-23'},
          ctx: ctx(),
          scope: ExecutionScope.message('m3'),
        ),
      );
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('不能记未来的账'));
      expect((await ledger.list()).length, 0);
    });

    test('135 斤 → 披露换算并存 67500 克（TOOL-AC-14）', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'weight.add',
          args: <String, Object>{'value': 135.0, 'unit': 'jin', 'date': kToday},
          ctx: ctx(),
          scope: ExecutionScope.message('m4'),
        ),
      );
      expect(result.status, ToolStatus.ok);
      final disclosures = result.card.disclosures
          .map((d) => d.text)
          .join(' | ');
      expect(disclosures, contains('听到 135 斤 → 记为 67.5 公斤'));
      final data = result.data!;
      expect(data['grams'], 67500);
    });
  });

  group('幂等与**双写消解**（TOOL-AC-21 / 批 1 遗留风险）', () {
    test('同一消息重试同一笔 → 不产生第二条，复述既有结果（TOOL-AC-21）', () async {
      final args = <String, Object>{
        'amount': 35.0,
        'category': '午餐',
        'date': kToday,
      };
      final first = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: args,
          ctx: ctx(),
          scope: ExecutionScope.message('m5'),
        ),
      );
      final second = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: args,
          ctx: ctx(),
          scope: ExecutionScope.message('m5'),
        ),
      );
      expect(first.status, ToolStatus.ok);
      expect(second.status, ToolStatus.ok);
      expect((await ledger.list()).length, 1, reason: '重试不得产生第二条记录');
      expect(
        second.card.disclosures.map((d) => d.text).join(),
        contains('没有重复落库'),
        reason: '复述既有结果卡片',
      );
    });

    test('规则路径先落库 → LLM 路径同一条消息再执行同一笔 → **只落一条**', () async {
      // 路径 A：本地规则兜底（解析出金额与分类）→ 执行。
      final ruleArgs = <String, Object>{
        'amount': 35.0,
        'category': '餐饮',
        'title': '午餐',
        'direction': 'out',
        'date': kToday,
      };
      final ruleResult = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: ruleArgs,
          ctx: ctx(),
          scope: ExecutionScope.message('m6'),
        ),
      );
      expect(ruleResult.status, ToolStatus.ok);

      // 路径 B：用户重试、LLM 成功 → tool_calls 执行（分类措辞与规则路径不同，
      // 但指向**同一笔生意**：同一天、同方向、同金额）。
      final llmArgs = <String, Object>{
        'amount': 35.0,
        'category': 'food',
        'direction': 'out',
        'date': kToday,
      };
      final llmResult = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: llmArgs,
          ctx: ctx(),
          scope: ExecutionScope.message('m6'),
        ),
      );
      expect(llmResult.status, ToolStatus.ok);
      expect((await ledger.list()).length, 1, reason: '双写消解：同一消息只允许一条落库路径');
      expect(
        llmResult.card.disclosures.map((d) => d.text).join(),
        contains('没有重复落库'),
        reason: '同一笔生意 → 复述既有结果卡片（TOOL-AC-21）',
      );
    });

    test('同一条消息、同额两笔但**分类不同** → 两笔均落库（AD-017 修订，'
        '不再沿用旧 TOOL-AC-06「多笔只取第一笔」）', () async {
      // 旧口径（已推翻）：isSameBusiness 只比金额+日期 → 第二笔被静默丢弃。
      // 新判据（B02-1/C01-2）：解析后分类 / 方向 / 备注不同 → 不是同一笔生意。
      final first = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m6b'),
        ),
      );
      final second = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 35.0,
            'category': '其他支出',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m6b'),
        ),
      );
      expect(first.status, ToolStatus.ok);
      expect(second.status, ToolStatus.ok);
      expect((await ledger.list()).length, 2, reason: 'AD-017：同句同额两笔逐笔落库');
      expect(
        second.card.disclosures.map((d) => d.text).join(),
        isNot(contains('已经记过一笔')),
        reason: '第二笔是另一笔生意，不是复述',
      );
    });

    test('同一条消息、同额两笔但**收支方向不同**（支出 20 / 收入 20）→ 两笔均落库', () async {
      await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 20.0,
            'category': '餐饮',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m6c'),
        ),
      );
      final second = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 20.0,
            'category': '工资',
            'direction': 'income',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m6c'),
        ),
      );
      expect(second.status, ToolStatus.ok);
      expect((await ledger.list()).length, 2, reason: '方向不同 → 不是同一笔生意');
    });

    test('同一条消息、同额同分类但**备注不同** → 两笔均落库', () async {
      await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 20.0,
            'category': '餐饮',
            'note': '午饭',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m6d'),
        ),
      );
      final second = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 20.0,
            'category': '餐饮',
            'note': '咖啡',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m6d'),
        ),
      );
      expect(second.status, ToolStatus.ok);
      expect((await ledger.list()).length, 2, reason: '备注不同 → 不是同一笔生意');
    });

    test('不同消息的同一笔账 → 允许两条（业务上确实是两笔）', () async {
      final args = <String, Object>{
        'amount': 35.0,
        'category': '餐饮',
        'date': kToday,
      };
      await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: args,
          ctx: ctx(),
          scope: ExecutionScope.message('m7'),
        ),
      );
      await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: args,
          ctx: ctx(),
          scope: ExecutionScope.message('m8'),
        ),
      );
      expect((await ledger.list()).length, 2);
    });
  });

  group('歧义阶梯与确认门（agent-tools §2.1）', () {
    test('多候选命中 → 列候选让用户选，不猜（TOOL-AC-01）', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'keyword': '牛奶'},
          ctx: ctx(),
          scope: ExecutionScope.message('m9'),
        ),
      );
      expect(result.status, ToolStatus.candidates);
      expect(result.card.rows.length, 3, reason: '3 件牛奶 → 3 个候选');
      expect(result.card.kind, CardKind.candidates);
    });

    test('删除 → 先回待确认卡，未同意前无变更（CHAT-AC-11）', () async {
      final pending = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(messageId: 'm10'),
          scope: ExecutionScope.message('m10'),
        ),
      );
      expect(pending.status, ToolStatus.confirmPending);
      expect(pending.card.kind, CardKind.confirm);
      expect(pending.card.confirm!.irreversible, contains('不可撤销'));
      expect((await expiry.list()).length, 3, reason: '未同意前不删');

      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      final registered = executor.confirmations.byId(confirmationId)!;
      expect(pending.card.confirm!.confirmationId, confirmationId);
      expect(registered.toolId, 'expiry.delete');
      expect(registered.messageId, 'm10');
      expect(registered.targetId, pending.data!['id']);
      expect(registered.targetId, 'E1');
      expect(registered.args, <String, Object>{'id': 'E1'});

      // 应用确认卡事件注入真实确认单；消息本身不提供授权。
      final done = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{
            ...registered.args,
            'id': registered.targetId!,
          },
          ctx: ctx(messageId: 'm11', confirmationId: confirmationId),
          scope: ExecutionScope.message('m11'),
        ),
      );
      expect(done.status, ToolStatus.ok);
      expect(
        (await expiry.list()).map((item) => item.id),
        unorderedEquals(<String>['E2', 'E3']),
      );
      expect(executor.confirmations.byId(confirmationId), isNull);
      final record = ledgerBook.lookup(
        ExecutionScope.confirmation(confirmationId),
        'expiry.delete',
        executor.registry.byId('expiry.delete')!.businessKey(
          <String, Object>{'id': 'E1'},
        ),
      );
      expect(record, isNotNull, reason: '执行器将消息作用域改写为确认单作用域');
      expect(record!.scope, ExecutionScope.confirmation(confirmationId));
      expect(record.args, <String, Object>{'id': 'E1'});
    });

    test('参数 confirmed 不授权：已有待确认卡，换消息仍不能删除', () async {
      final pending = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(messageId: 'm-unconfirmed'),
          scope: ExecutionScope.message('m-unconfirmed'),
        ),
      );
      expect(pending.status, ToolStatus.confirmPending);
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;

      final result = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1', 'confirmed': true},
          ctx: ctx(messageId: 'm-unrelated'),
          scope: ExecutionScope.message('m-unrelated'),
        ),
      );
      expect(result.status, ToolStatus.confirmPending);
      expect(result.card.kind, CardKind.confirm);
      expect((await expiry.list()).length, 3);
      expect(ledgerBook.length, 0, reason: '模型参数不能授权或登记成功执行');
      expect(
        executor.confirmations.byId(confirmationId)!.args,
        <String, Object>{'id': 'E1'},
        reason: 'confirmed 被剥离，不进入待确认业务参数',
      );
    });

    for (final invalid in <String>['未登记', '未执行即移除', '工具不符', '目标不符', '参数不符']) {
      test('确认单失效：$invalid → 失败且无数据变更', () async {
        final pending = await executor.execute(
          ToolInvocation(
            toolId: 'expiry.delete',
            args: <String, Object>{'id': 'E1'},
            ctx: ctx(messageId: 'm-invalid-request'),
            scope: ExecutionScope.message('m-invalid-request'),
          ),
        );
        expect(pending.status, ToolStatus.confirmPending);
        final confirmationId =
            (pending.followUp! as ConfirmFollowUp).confirmationId;
        if (invalid == '未执行即移除') {
          executor.confirmations.consume(confirmationId);
        }
        final result = await executor.execute(
          ToolInvocation(
            toolId: invalid == '工具不符' ? 'expiry.handle' : 'expiry.delete',
            args: <String, Object>{
              'id': invalid == '目标不符' ? 'E2' : 'E1',
              if (invalid == '参数不符') 'keyword': '已更改的选择条件',
            },
            ctx: ctx(
              messageId: 'm-invalid-event',
              confirmationId: invalid == '未登记'
                  ? '$confirmationId:missing'
                  : confirmationId,
            ),
            scope: ExecutionScope.message('m-invalid-event'),
          ),
        );
        expect(result.status, ToolStatus.failed);
        expect(result.card.summary, '确认已失效');
        expect(
          (await expiry.list()).map((item) => item.id),
          unorderedEquals(<String>['E1', 'E2', 'E3']),
        );
        expect(ledgerBook.length, 0);
        expect(
          executor.confirmations.byId(confirmationId),
          invalid == '未执行即移除' ? isNull : isNotNull,
          reason: '失败不消费仍有效的原确认单',
        );
      });
    }

    test('已成功确认单的账本作用域重试 → 复述，不重复删', () async {
      final pending = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(messageId: 'm12'),
          scope: ExecutionScope.message('m12'),
        ),
      );
      expect(pending.status, ToolStatus.confirmPending);
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      final first = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(messageId: 'm13', confirmationId: confirmationId),
          scope: ExecutionScope.message('m13'),
        ),
      );
      expect(first.status, ToolStatus.ok);
      expect(executor.confirmations.byId(confirmationId), isNull);
      final recordCount = ledgerBook.length;

      // 本例直接按确认单作用域重放；凭证再注入场景由下方用例覆盖。
      final second = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(messageId: 'm14'),
          scope: ExecutionScope.confirmation(confirmationId),
        ),
      );
      expect(second.status, ToolStatus.ok);
      expect(second.card.summary, first.card.summary);
      expect(second.data, first.data);
      expect(
        second.card.disclosures.map((item) => item.text),
        contains(kReplayDisclosure),
      );
      expect((await expiry.list()).length, 2, reason: '只删一条');
      expect(ledgerBook.length, recordCount, reason: '复述不新增执行记录');
    });

    test('已消费的确认卡凭证再次注入 → 复述既有结果，不重新执行', () async {
      final pending = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(messageId: 'm-consumed-request'),
          scope: ExecutionScope.message('m-consumed-request'),
        ),
      );
      expect(pending.status, ToolStatus.confirmPending);
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      final invocation = ToolInvocation(
        toolId: 'expiry.delete',
        args: <String, Object>{'id': 'E1'},
        ctx: ctx(
          messageId: 'm-consumed-event',
          confirmationId: confirmationId,
        ),
        scope: ExecutionScope.message('m-consumed-event'),
      );
      final first = await executor.execute(invocation);
      expect(first.status, ToolStatus.ok);
      expect(executor.confirmations.byId(confirmationId), isNull);
      final recordCount = ledgerBook.length;
      final remaining = await expiry.list();
      expect(remaining.map((item) => item.id), <String>['E2', 'E3']);
      final second = await executor.execute(invocation);
      expect(second.status, ToolStatus.ok);
      expect(second.card.summary, first.card.summary);
      expect(second.data, first.data);
      expect(
        second.card.disclosures.map((item) => item.text),
        contains(kReplayDisclosure),
      );
      expect(await expiry.list(), remaining, reason: '复述不改动业务数据');
      expect(ledgerBook.length, recordCount, reason: '复述不新增执行记录');
    });

    test('已执行后移除的确认单换消息再注入 → 按确认单作用域精确复述', () async {
      final pending = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(messageId: 'm-removed-request'),
          scope: ExecutionScope.message('m-removed-request'),
        ),
      );
      expect(pending.status, ToolStatus.confirmPending);
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      final first = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(
            messageId: 'm-removed-event',
            confirmationId: confirmationId,
          ),
          scope: ExecutionScope.message('m-removed-event'),
        ),
      );
      expect(first.status, ToolStatus.ok);
      expect(executor.confirmations.byId(confirmationId), isNull);
      final recordCount = ledgerBook.length;
      final remaining = await expiry.list();
      expect(remaining.map((item) => item.id), <String>['E2', 'E3']);

      // 已存在的消息别名不能为另一张确认单或不同操作提供复述授权。
      for (final invalid in <String>['未登记', '工具不符', '目标不符', '参数不符']) {
        final rejected = await executor.execute(
          ToolInvocation(
            toolId: invalid == '工具不符' ? 'expiry.handle' : 'expiry.delete',
            args: <String, Object>{
              'id': invalid == '目标不符' ? 'E2' : 'E1',
              if (invalid == '参数不符') 'keyword': '已更改的选择条件',
            },
            ctx: ctx(
              messageId: 'm-removed-event',
              confirmationId: invalid == '未登记'
                  ? '$confirmationId:missing'
                  : confirmationId,
            ),
            scope: ExecutionScope.message('m-removed-event'),
          ),
        );
        expect(rejected.status, ToolStatus.failed, reason: invalid);
        expect(rejected.card.summary, '确认已失效', reason: invalid);
        expect(await expiry.list(), remaining, reason: invalid);
        expect(ledgerBook.length, recordCount, reason: invalid);
      }

      final second = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'id': 'E1'},
          ctx: ctx(
            messageId: 'm-removed-retry',
            confirmationId: confirmationId,
          ),
          scope: ExecutionScope.message('m-removed-retry'),
        ),
      );
      expect(second.status, ToolStatus.ok);
      expect(second.card.summary, first.card.summary);
      expect(second.data, first.data);
      expect(
        second.card.disclosures.map((item) => item.text),
        contains(kReplayDisclosure),
      );
      expect(await expiry.list(), remaining, reason: '换消息复述不改动业务数据');
      expect(ledgerBook.length, recordCount, reason: '换消息复述不新增执行记录');
      expect(executor.confirmations.byId(confirmationId), isNull);
    });
  });

  group('失败口径（agent-tools §2.3 / TOOL-AC-24）', () {
    test('写盘失败 → 卡片标失败 + 原因，无成功文案，数据不出现该条', () async {
      final failing = FailingLedgerRepository();
      final failServices = ToolServices(
        ledger: failing,
        expiry: expiry,
        todo: InMemoryTodoRepository(),
        weight: InMemoryWeightRepository(),
        kit: const TransitionalKitService(),
      );
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'date': kToday,
          },
          ctx: ToolContext(
            services: failServices,
            today: kToday,
            now: DateTime(2026, 11, 22, 9),
          ),
          scope: ExecutionScope.message('m13'),
        ),
      );
      expect(result.status, ToolStatus.failed);
      expect(result.card.statusLabel, '失败');
      expect(result.card.failureReason, contains('写盘失败'));
      expect(result.card.summary, isNot(contains('已记')));
      expect(failing.records, isEmpty, reason: '写盘失败不落库');
    });

    test('未注册的工具 → 如实失败，不静默成功', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.nope',
          args: <String, Object>{},
          ctx: ctx(),
          scope: ExecutionScope.message('m14'),
        ),
      );
      expect(result.status, ToolStatus.failed);
      expect(result.card.failureReason, contains('不在当前可用的工具清单'));
    });
  });

  group('来源标记（agent-tools §8）', () {
    test('语音发起的录入落库记 voice', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'date': kToday,
          },
          ctx: ctx(source: RecordSource.voice),
          scope: ExecutionScope.message('m15'),
        ),
      );
      expect(result.status, ToolStatus.ok);
      final records = await ledger.list();
      expect(records.first.source, RecordSource.voice);
    });

    test('键盘文本录入落库记 manual', () async {
      await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m16'),
        ),
      );
      final records = await ledger.list();
      expect(records.first.source, RecordSource.manual);
    });
  });

  // ── 批 8 遗留补测（下批首项 · RESULTS.md 7.9.5 条件 3）──────────────────
  group('批 8 遗留补测 · TOOL-AC-01/22 未决子断言', () {
    test('TOOL-AC-01：「把牛奶删了」歧义触发候选列举——未选前无任何数据变更，'
        '候选行带可选 id', () async {
      final result = await executor.execute(
        ToolInvocation(
          toolId: 'expiry.delete',
          args: <String, Object>{'keyword': '牛奶'},
          ctx: ctx(),
          scope: ExecutionScope.message('m-ac01'),
        ),
      );
      // ① 歧义阶梯第 4 级：列出候选（不猜、不默认取第一条）。
      expect(result.status, ToolStatus.candidates);
      expect(result.card.kind, CardKind.candidates);
      expect(result.card.rows.length, 3, reason: 'E1/E2/E3 三件牛奶 → 3 个候选');
      // ② 未选前无变更（歧义不落库）。
      expect((await expiry.list()).length, 3, reason: '候选列举 ≠ 删除');
      // ③ 候选行携带可选 id（选择路径可达：点行 → 定位目标 → 确认门）。
      for (final row in result.card.rows) {
        expect(row.payload['id'], isNotNull, reason: '每行可定位一条');
      }
      // ④ followUp 带候选（回填给模型 → 模型向用户追问是哪一条）。
      expect(result.followUp, isA<CandidatesFollowUp>());
    });

    test('TOOL-AC-22：对话清账——确认成功路径（清除笔数如实）+ 清空后空态', () async {
      // 造 2 笔账。
      await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 35.0,
            'category': '餐饮',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m-ac22-1'),
        ),
      );
      await executor.execute(
        ToolInvocation(
          toolId: 'ledger.add',
          args: <String, Object>{
            'amount': 6.0,
            'category': '交通',
            'date': kToday,
          },
          ctx: ctx(),
          scope: ExecutionScope.message('m-ac22-2'),
        ),
      );
      // ① 未确认 → 待确认卡，无变更。
      final pending = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.clear',
          args: <String, Object>{},
          ctx: ctx(),
          scope: ExecutionScope.message('m-ac22-3'),
        ),
      );
      expect(pending.status, ToolStatus.confirmPending);
      expect(pending.card.confirm!.question, contains('清空全部记账'));
      expect((await ledger.list()).length, 2, reason: '未同意前无变更');
      // ② 从真实待确认卡取凭证注入 ctx → 清空成功，清除笔数如实。
      final confirmationId =
          (pending.followUp! as ConfirmFollowUp).confirmationId;
      expect(executor.confirmations.byId(confirmationId)!.targetId, isNull);
      final confirmed = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.clear',
          args: <String, Object>{},
          ctx: ctx(confirmationId: confirmationId),
          scope: ExecutionScope.message('m-ac22-confirm'),
        ),
      );
      expect(confirmed.status, ToolStatus.ok);
      expect(confirmed.card.summary, contains('已清空记账'));
      expect(
        confirmed.card.fields.firstWhere((f) => f.label == '清除笔数').value,
        '2',
        reason: '清除笔数如实（=确认前列数）',
      );
      expect(await ledger.list(), isEmpty);
      // ③ 空态：清空后再查 → 「没有符合条件的账目」（不伪装 0 值假数据之外
      //    的内容；F-05 全空口径的工具面）。
      final query = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.query',
          args: <String, Object>{},
          ctx: ctx(),
          scope: ExecutionScope.message('m-ac22-4'),
        ),
      );
      expect(query.status, ToolStatus.ok);
      expect(query.card.summary, contains('没有记账'), reason: '空态如实（既有文案）');
      final stats = await executor.execute(
        ToolInvocation(
          toolId: 'ledger.stats',
          args: <String, Object>{},
          ctx: ctx(),
          scope: ExecutionScope.message('m-ac22-5'),
        ),
      );
      expect(stats.status, ToolStatus.ok);
      expect(
        stats.card.trend.every((p) => p.amountFen == 0),
        isTrue,
        reason: '空库趋势全 0（零月画法归 widget 层）',
      );
    });
  });
}
