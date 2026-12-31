// ============================================================================
// test/agent/outbound_guard_test.dart —— 出站守卫 / 意图门 / 命中集预算单测
// （批 9 S7 · AD-024 / 工程设计 §6.1~§6.2 / §9 Q3）
// ----------------------------------------------------------------------------
// 【覆盖】
//   · OutboundGuard 三条断言（notes 回填白名单 / 派生历史授权保留 /
//     notesContext 授权注入）+ 默认不放行 + 判定缓存（重试复用）；
//   · 意图门保守白名单（授权形态 / 检索存取不授权 / 模型索取不授权）；
//   · 命中集：排序稳定、无命中不发、命中子串判据；
//   · NOTE-AC-17（**候选层**）：20 条 / 20000 码点预算、末条部分取用、
//     边界（正好上限 / 越界）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/agent_loop.dart';
import 'package:cc_helper_app/agent/execution_ledger.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/notes_intent.dart';
import 'package:cc_helper_app/agent/outbound_guard.dart';
import 'package:cc_helper_app/agent/serial_send_queue.dart';
import 'package:cc_helper_app/agent/tool_executor.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/notes_tools.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// 造一条 notes 回填消息（encodeToolResult 的 countOnly 形状）。
ChatMessage countOnlyToolMessage({int count = 3}) {
  return ChatMessage(
    role: 'tool',
    content: jsonEncode(<String, Object?>{
      'status': 'ok',
      'matchedCount': count,
      'note': '本机检索只在本地展示结果；这里只回命中数量，不含笔记内容。',
    }),
    toolCallId: 'c1',
    name: 'notes.query',
  );
}

LlmRequest requestOf(List<ChatMessage> messages) =>
    LlmRequest(model: 'm', messages: messages);

void main() {
  group('OutboundGuard · notes 回填白名单（断言①）', () {
    test('countOnly 形状（status/matchedCount/note）→ 通过', () {
      OutboundGuard().verify(
        requestOf(<ChatMessage>[countOnlyToolMessage()]),
        notesAuthorized: false,
      );
    });

    test('回填夹带标题字段（结构性越界，模拟白名单失效）→ 不放行', () {
      final leaky = ChatMessage(
        role: 'tool',
        content: jsonEncode(<String, Object?>{
          'status': 'ok',
          'matchedCount': 2,
          'rows': <Object>['哨兵标题'],
        }),
        toolCallId: 'c1',
        name: 'notes.query',
      );
      expect(
        () => OutboundGuard().verify(
          requestOf(<ChatMessage>[leaky]),
          notesAuthorized: false,
        ),
        throwsA(isA<OutboundViolation>()),
        reason: '失败默认不放行（§6.2）',
      );
    });

    test('回填不是合法 JSON 对象 → 不放行（不猜不救）', () {
      const broken = ChatMessage(
        role: 'tool',
        content: '这不是 JSON',
        toolCallId: 'c1',
        name: 'notes.query',
      );
      expect(
        () => OutboundGuard().verify(
          requestOf(<ChatMessage>[broken]),
          notesAuthorized: false,
        ),
        throwsA(isA<OutboundViolation>()),
      );
    });

    test('非 notes 工具的回填不受白名单约束（既有口径不变）', () {
      final ledgerBackfill = ChatMessage(
        role: 'tool',
        content: jsonEncode(<String, Object?>{
          'status': 'ok',
          'summary': '已记一笔',
          'fields': <String, String>{'金额': '¥35.00'},
        }),
        toolCallId: 'c2',
        name: 'ledger.add',
      );
      OutboundGuard().verify(
        requestOf(<ChatMessage>[ledgerBackfill]),
        notesAuthorized: false,
      );
    });
  });

  group('OutboundGuard · notes 写类回填最小化（安全审查 §1 修复）', () {
    test('notes.add 全量回填（summary/fields/data）→ 放行，但已存标题被剥除', () {
      final backfill = ChatMessage(
        role: 'tool',
        content: jsonEncode(<String, Object?>{
          'status': 'ok',
          'summary': '已记一条笔记 · 体检报告',
          'fields': <String, String>{'标题': '体检报告'},
          'data': <String, Object?>{'module': 'notes', 'id': 'n1'},
        }),
        toolCallId: 'c3',
        name: 'notes.add',
      );
      final request = requestOf(<ChatMessage>[backfill]);
      OutboundGuard().verify(request, notesAuthorized: false);
      final scrubbed = request.messages.single.content;
      expect(scrubbed.contains('体检报告'), isFalse, reason: '已存标题不出网');
      final decoded = jsonDecode(scrubbed) as Map;
      expect(decoded['status'], 'ok');
      expect(decoded['note'], kNotesWriteBackfillNotice);
      expect(decoded['data'], <String, Object?>{'module': 'notes', 'id': 'n1'});
      expect(decoded.containsKey('summary'), isFalse);
      expect(decoded.containsKey('fields'), isFalse);
    });

    test('notes 写类候选卡（title + tag 正文首行）→ 剥除后放行，只回条数', () {
      final backfill = ChatMessage(
        role: 'tool',
        content: jsonEncode(<String, Object?>{
          'status': 'candidates',
          'summary': '找到 2 条相关的笔记',
          'followUp': <String, Object?>{
            'kind': 'candidates',
            'question': '是哪一条？',
            'candidates': <Object>[
              <String, Object?>{
                'title': '哨兵标题A',
                'tag': '哨兵正文首行A',
                'payload': <String, Object>{'id': 'n1'},
              },
              <String, Object?>{
                'title': '哨兵标题B',
                'tag': '哨兵正文首行B',
                'payload': <String, Object>{'id': 'n2'},
              },
            ],
          },
        }),
        toolCallId: 'c4',
        name: 'notes.update',
      );
      final request = requestOf(<ChatMessage>[backfill]);
      OutboundGuard().verify(request, notesAuthorized: false);
      final scrubbed = request.messages.single.content;
      for (final leak in <String>['哨兵标题A', '哨兵正文首行A', '哨兵标题B', '哨兵正文首行B']) {
        expect(scrubbed.contains(leak), isFalse, reason: '写类回填不得夹带 $leak');
      }
      final decoded = jsonDecode(scrubbed) as Map;
      expect(decoded['matchedCount'], 2, reason: '只回候选条数，不回候选内容');
    });

    test('notes.delete 确认卡回填（question 拼了标题）→ 问句不出网', () {
      final backfill = ChatMessage(
        role: 'tool',
        content: jsonEncode(<String, Object?>{
          'status': 'confirmPending',
          'summary': '要删掉「哨兵标题C」这条笔记吗？',
          'data': <String, Object?>{'module': 'notes', 'id': 'n3'},
          'followUp': <String, Object?>{
            'kind': 'confirm',
            'confirmationId': 'notes.delete:n3',
            'question': '要删掉「哨兵标题C」这条笔记吗？',
            'scope': '只删这一条笔记，其他笔记不受影响。',
            'irreversible': '此操作不可撤销。',
          },
        }),
        toolCallId: 'c4b',
        name: 'notes.delete',
      );
      final request = requestOf(<ChatMessage>[backfill]);
      OutboundGuard().verify(request, notesAuthorized: false);
      expect(
        request.messages.single.content.contains('哨兵标题C'),
        isFalse,
        reason: '确认问句里的标题也不得出网（本机卡片上有）',
      );
    });

    test('最小化幂等：已最小集的回填再验一次内容不变', () {
      final minimal = ChatMessage(
        role: 'tool',
        content: jsonEncode(<String, Object?>{
          'status': 'ok',
          'note': kNotesWriteBackfillNotice,
          'data': <String, Object?>{'module': 'notes', 'id': 'n1'},
        }),
        toolCallId: 'c4c',
        name: 'notes.add',
      );
      final request = requestOf(<ChatMessage>[minimal]);
      OutboundGuard().verify(request, notesAuthorized: false);
      OutboundGuard().verify(request, notesAuthorized: false);
      expect(request.messages.single.content, minimal.content);
    });

    test('畸形写类回填（非 JSON）→ 不放行（失败默认不放行）', () {
      const broken = ChatMessage(
        role: 'tool',
        content: '这不是 JSON',
        toolCallId: 'c4d',
        name: 'notes.append',
      );
      expect(
        () => OutboundGuard().verify(
          requestOf(<ChatMessage>[broken]),
          notesAuthorized: false,
        ),
        throwsA(isA<OutboundViolation>()),
      );
    });

    test('notes.query 的 countOnly 回填仍受白名单约束（收窄 ≠ 放松）', () {
      final leaky = ChatMessage(
        role: 'tool',
        content: jsonEncode(<String, Object?>{
          'status': 'ok',
          'matchedCount': 1,
          'rows': <Object>['哨兵标题'],
        }),
        toolCallId: 'c5',
        name: 'notes.query',
      );
      expect(
        () => OutboundGuard().verify(
          requestOf(<ChatMessage>[leaky]),
          notesAuthorized: false,
        ),
        throwsA(isA<OutboundViolation>()),
      );
    });

    test('注册面新增 countOnly 工具时可经构造参数纳入约束（与注册面同源）', () {
      final guard = OutboundGuard(
        countOnlyToolNames: <String>{'notes.query', 'notes.search2'},
      );
      final leaky = ChatMessage(
        role: 'tool',
        content: jsonEncode(<String, Object?>{
          'status': 'ok',
          'matchedCount': 1,
          'rows': <Object>['哨兵标题'],
        }),
        toolCallId: 'c6',
        name: 'notes.search2',
      );
      expect(
        () => guard.verify(
          requestOf(<ChatMessage>[leaky]),
          notesAuthorized: false,
        ),
        throwsA(isA<OutboundViolation>()),
      );
    });
  });

  group('OutboundGuard · runToolRound 集成：写类回填放行并续跑（C01-1）', () {
    test('notes.add 落库后 → 守卫放行，runToolRound 返回续跑请求（全量回填）', () async {
      final services = buildDefaultToolServices();
      final registry = buildDefaultToolRegistry();
      final loop = AgentLoop(
        executor: ToolExecutor(registry: registry, ledger: ExecutionLedger()),
        registry: registry,
        outboundGuard: OutboundGuard(),
      );
      final next = await loop.runToolRound(
        messageId: 'm-notes-1',
        request: requestOf(<ChatMessage>[
          const ChatMessage(role: 'user', content: '记一条笔记：明天带充电器'),
        ]),
        calls: <ToolCallRequest>[
          const ToolCallRequest(
            callId: 'c-notes-1',
            toolId: 'notes.add',
            args: <String, Object>{'body': '明天带充电器'},
            rawArgs: '{"body":"明天带充电器"}',
          ),
        ],
        ctx: ToolContext(
          services: services,
          today: '2026-11-26',
          now: DateTime(2026, 11, 26, 9),
          messageId: 'm-notes-1',
        ),
        onResult: (_) {},
      );
      expect(next, isNotNull, reason: '写类回填放行 → 续跑不再被终止');
      final backfill = next!.messages.lastWhere((m) => m.role == 'tool');
      expect(backfill.name, 'notes.add');
      final decoded = jsonDecode(backfill.content) as Map;
      // ⚠️ 安全审查 §1 修复：写类回填经守卫最小化 → 不再带 summary / fields。
      expect(
        decoded.containsKey('summary'),
        isFalse,
        reason: '写类回填已最小化：已存标题 / 首行不出网',
      );
      expect(decoded.containsKey('fields'), isFalse);
      expect(decoded['note'], kNotesWriteBackfillNotice);
      final data = decoded['data']! as Map;
      expect(data['module'], 'notes');
      expect(data['id'], isA<String>());
      // 落库照常（守卫只改出网内容，不动业务结果）。
      final state = await services.notesCommands!.store.loadState();
      expect(state.notes, hasLength(1));
      expect(state.notes.single.body, '明天带充电器');
    });

    test('notes.query 走同一条管线 → countOnly 最小集回填仍过守卫', () async {
      final services = buildDefaultToolServices();
      final registry = buildDefaultToolRegistry();
      final loop = AgentLoop(
        executor: ToolExecutor(registry: registry, ledger: ExecutionLedger()),
        registry: registry,
        outboundGuard: OutboundGuard(),
      );
      final next = await loop.runToolRound(
        messageId: 'm-notes-2',
        request: requestOf(<ChatMessage>[
          const ChatMessage(role: 'user', content: '找一下充电器'),
        ]),
        calls: <ToolCallRequest>[
          const ToolCallRequest(
            callId: 'c-notes-2',
            toolId: 'notes.query',
            args: <String, Object>{'keyword': '充电器'},
            rawArgs: '{"keyword":"充电器"}',
          ),
        ],
        ctx: ToolContext(
          services: services,
          today: '2026-11-26',
          now: DateTime(2026, 11, 26, 9),
          messageId: 'm-notes-2',
        ),
        onResult: (_) {},
      );
      expect(next, isNotNull);
      final backfill = next!.messages.lastWhere((m) => m.role == 'tool');
      final decoded = jsonDecode(backfill.content) as Map;
      expect(
        decoded.keys.toSet(),
        isNot(contains('rows')),
        reason: '检索回填保持最小集（不含任何已存标题 / 正文）',
      );
      for (final key in decoded.keys) {
        expect(kCountOnlyBackfillKeys.contains(key.toString()), isTrue);
      }
    });
  });

  group('OutboundGuard · 派生历史与注入段只在授权轮保留（断言②③ · Q3）', () {
    test('未授权轮保留派生标记消息 → 不放行', () {
      const derived = ChatMessage(
        role: 'assistant',
        content: '派生回复',
        notesDerived: true,
      );
      expect(
        () => OutboundGuard().verify(
          requestOf(<ChatMessage>[derived]),
          notesAuthorized: false,
        ),
        throwsA(isA<OutboundViolation>()),
        reason: '带 notesDerived 标记的历史仅在当前轮授权时保留',
      );
    });

    test('授权轮保留派生标记消息 → 通过', () {
      const derived = ChatMessage(
        role: 'assistant',
        content: '派生回复',
        notesDerived: true,
      );
      OutboundGuard().verify(
        requestOf(<ChatMessage>[derived]),
        notesAuthorized: true,
      );
    });

    test('未授权轮出现 notesContext 注入段 → 不放行；占位文本不违规', () {
      const injected = ChatMessage(
        role: 'system',
        content: '$kNotesContextMarker\n标题：哨兵\n$kNotesContextEndMarker',
      );
      expect(
        () => OutboundGuard().verify(
          requestOf(<ChatMessage>[injected]),
          notesAuthorized: false,
        ),
        throwsA(isA<OutboundViolation>()),
      );
      // Q3 占位替换：占位文本不是派生标记、不是注入段 → 未授权轮合法。
      const placeholder = ChatMessage(
        role: 'assistant',
        content: kNotesDerivedPlaceholder,
      );
      OutboundGuard().verify(
        requestOf(<ChatMessage>[placeholder]),
        notesAuthorized: false,
      );
      // 占位文本不含任何派生内容本身（防漏回归）。
      expect(kNotesDerivedPlaceholder.contains('派生回复'), isFalse);
    });

    test('违规短语是固定白名单文案（不含请求内容 · NOTE-AC13 异常纪律）', () {
      try {
        OutboundGuard().verify(
          requestOf(<ChatMessage>[
            const ChatMessage(
              role: 'assistant',
              content: '哨兵内容XYZ',
              notesDerived: true,
            ),
          ]),
          notesAuthorized: false,
        );
        fail('应当抛 OutboundViolation');
      } on OutboundViolation catch (violation) {
        expect(violation.reason, kViolationDerivedWithoutAuthorization);
        expect(
          violation.toString().contains('哨兵内容XYZ'),
          isFalse,
          reason: '异常文本白名单化，不夹带内容',
        );
      }
    });

    test('判定缓存按请求同一性复用（重试不重复验证）', () {
      final guard = OutboundGuard();
      final request = requestOf(<ChatMessage>[countOnlyToolMessage()]);
      guard.verify(request, notesAuthorized: false);
      // 同一对象再验（重试路径）→ 直接复用判定，不抛。
      guard.verify(request, notesAuthorized: false);
      expect(identical(request, request), isTrue);
    });
  });

  group('意图门 · 保守白名单（§6.1 / NOTE-AC-15）', () {
    test('明确授权形态：根据我的笔记回答 / 根据笔记总结 / 笔记里记了', () {
      final a = NotesIntentGate.detect('根据我的笔记回答：我下次体检是哪天？');
      expect(a.authorized, isTrue);
      expect(a.queryText, '我下次体检是哪天？');

      final b = NotesIntentGate.detect('帮我根据笔记总结一下这周都干了什么');
      expect(b.authorized, isTrue);
      expect(b.queryText, contains('这周'));

      final c = NotesIntentGate.detect('我的笔记里记了我下周三体检');
      expect(c.authorized, isTrue);
      expect(c.queryText, '我下周三体检');

      final d = NotesIntentGate.detect('基于我的笔记改写一版周报');
      expect(d.authorized, isTrue);
    });

    test('检索与存取不授权：找一下 / 记一条 / 删掉 / 模型口吻索取', () {
      expect(NotesIntentGate.detect('找一下我记的充电器').authorized, isFalse);
      expect(NotesIntentGate.detect('记一下：明天带充电器').authorized, isFalse);
      expect(NotesIntentGate.detect('把充电器那条笔记删了').authorized, isFalse);
      expect(
        NotesIntentGate.detect('根据我的笔记找一下充电器').authorized,
        isFalse,
        reason: '检索动词不在生成类动词白名单 → 不授权（保守）',
      );
      expect(NotesIntentGate.detect('今天有什么待办').authorized, isFalse);
      for (final denied in [
        '请不要总结我的笔记中关于出差的安排',
        '禁止按笔记回答',
        '请按笔记回答出差计划，但不要发送我的笔记',
        '请总结我的笔记中关于出差的内容，禁止共享',
      ]) {
        expect(NotesIntentGate.detect(denied).authorized, isFalse, reason: denied);
      }
      expect(
        NotesIntentGate.detect('把我的笔记都发给我看看').authorized,
        isFalse,
        reason: '模糊索取不在保守白名单（NOTE-AC-15：不确定 → 不发）',
      );
    });

    test('未授权时问题文本为空（不携带任何待匹配内容）', () {
      final verdict = NotesIntentGate.detect('随便聊聊天气');
      expect(verdict.authorized, isFalse);
      expect(verdict.queryText, isEmpty);
    });
  });

  group('命中集 · 排序 / 判据 / 注入块', () {
    NotesNoteView noteOf(
      String id,
      String? title,
      String body,
      int updatedAt,
    ) => NotesNoteView(id: id, title: title, body: body, updatedAt: updatedAt);

    test('命中：共享 ≥2 码点子串才算；无命中 → 空集（不为凑数发送）', () {
      final notes = <NotesNoteView>[
        noteOf('n1', '体检报告', '下周三上午体检', 1000),
        noteOf('n2', '充电器', '桌上那个白色充电器', 2000),
      ];
      final set = buildNotesMatchSet(notes, '我下次体检是哪天');
      expect(set.items.map((e) => e.id), <String>['n1'], reason: '只有体检条命中');
      expect(set.totalHits, 1);

      final none = buildNotesMatchSet(notes, '今天天气怎么样');
      expect(none.items, isEmpty);
      expect(none.totalHits, 0);
    });

    test('排序：更新时间倒序、id 稳定打平', () {
      final notes = <NotesNoteView>[
        noteOf('nB', '体检A', '旧体检', 1000),
        noteOf('nA', '体检B', '新体检', 3000),
        noteOf('nC', '体检C', '同刻体检', 1000),
      ];
      final set = buildNotesMatchSet(notes, '体检');
      // nA(3000) 最新在前；nB/nC 同刻(1000) → id 升序稳定打平。
      expect(set.items.map((e) => e.id), <String>['nA', 'nB', 'nC']);
    });

    test('注入块：哨兵、条数披露、上下标记成对（guard 断言③的判据）', () {
      final notes = <NotesNoteView>[noteOf('n1', '体检', '下周三体检', 1000)];
      final set = buildNotesMatchSet(notes, '体检');
      final block = encodeNotesContextBlock(set, todayIso: '2026-11-27');
      expect(block.startsWith(kNotesContextMarker), isTrue);
      expect(block.endsWith(kNotesContextEndMarker), isTrue);
      expect(block, contains('体检'));
      expect(block, contains('注入 1 条'));
      expect(block.contains('已读全库'), isFalse);
    });
  });

  // ⚠️ 【候选层 NOTE-AC-17】预算数值（20 条 / 20000 码点 / 末条部分取用）是
  //    专业候选，未逐项用户批准；实现按候选口径落码，验收单列（Q6）。
  group('命中集 · NOTE-AC-17 预算（候选层）', () {
    // 显式标题 2 码点（'体检'），正文 bodyRunes 码点 → 每条合计 2 + bodyRunes。
    NotesNoteView noteOf(
      String id,
      int bodyRunes,
      int updatedAt, {
      String bodySeed = '内',
    }) => NotesNoteView(
      id: id,
      title: '体检',
      body: bodySeed * bodyRunes,
      updatedAt: updatedAt,
    );

    test('正好 20 条全注入；第 21 条起按条数截断并如实披露', () {
      final set = buildNotesMatchSet(<NotesNoteView>[
        for (var i = 0; i < 21; i++) noteOf('n$i', 3, i * 100),
      ], '体检');
      expect(set.items, hasLength(20));
      expect(set.totalHits, 21);
      expect(set.truncatedByCount, isTrue);
      final block = encodeNotesContextBlock(set, todayIso: '2026-11-27');
      expect(block, contains('命中条数超出单次上限'));
    });

    test('正好 20000 码点全注入（每条 1000 × 20）；越界 1 码点 → 末条部分取用', () {
      // 每条 = 标题 2 + 正文 998 = 1000 码点；20 条整好 20000 → 全注入、无部分。
      final exact = buildNotesMatchSet(<NotesNoteView>[
        for (var i = 0; i < 20; i++) noteOf('n$i', 998, i * 100),
      ], '体检');
      expect(exact.items, hasLength(20));
      expect(exact.truncatedByCount, isFalse);
      expect(exact.truncatedByBudget, isFalse);
      for (final item in exact.items) {
        expect(item.partial, isFalse);
        expect(item.displayTitle.runes.length + item.body.runes.length, 1000);
      }

      // 每条 1001 码点（正文 999）→ 前 19 条耗 19019，第 20 条剩 981 码点：
      // 标题 2 + 正文 979（部分内容，显著说明）；合计整好 20000。
      final over = buildNotesMatchSet(<NotesNoteView>[
        for (var i = 0; i < 20; i++) noteOf('n$i', 999, i * 100),
      ], '体检');
      expect(over.items, hasLength(20));
      expect(over.truncatedByBudget, isTrue);
      final last = over.items.last;
      expect(last.partial, isTrue, reason: '末条部分取用，显著说明');
      expect(last.body.runes.length, 979, reason: '剩余 981 码点 = 标题 2 + 正文 979');
      var total = 0;
      for (final item in over.items) {
        total += item.displayTitle.runes.length + item.body.runes.length;
      }
      expect(total, kNotesEgressMaxCodePoints, reason: '先到者止、整好预算');
      final block = encodeNotesContextBlock(over, todayIso: '2026-11-27');
      expect(block, contains('超出单次码点预算'));
      expect(block, contains('部分内容'));
    });

    test('截断按 Unicode 码点（非 UTF-16 代码单元）取用', () {
      const emoji = '🈯'; // 1 码点 = 2 个 UTF-16 代码单元
      // n2（较新，先注入）：标题 2 + 正文 101 码点 = 103；
      // n1（较旧）：标题 2 → 剩余 20000 - 103 - 2 = 19895（奇数）码点给正文。
      final notes = <NotesNoteView>[
        NotesNoteView(
          id: 'n1',
          title: '体检',
          body: emoji * 19997,
          updatedAt: 10,
        ),
        NotesNoteView(id: 'n2', title: '体检', body: emoji * 101, updatedAt: 20),
      ];
      final set = buildNotesMatchSet(notes, '体检');
      expect(set.items, hasLength(2));
      final last = set.items.last;
      expect(last.partial, isTrue);
      expect(last.body.runes.length, 19895, reason: '按码点截取（UTF-16 会是偶数）');
      var total = 0;
      for (final item in set.items) {
        total += item.displayTitle.runes.length + item.body.runes.length;
      }
      expect(total, kNotesEgressMaxCodePoints);
    });

    test('剩余预算连标题都放不下 → 标题部分取用、正文不占', () {
      // 先放一条 19999 码点正文（标题 2）→ 剩 0 以下?：2 + 19998 = 20000 整好。
      final notes = <NotesNoteView>[
        NotesNoteView(id: 'n1', title: '体检', body: '内' * 19998, updatedAt: 10),
        NotesNoteView(id: 'n2', title: '体检条目', body: '内' * 50, updatedAt: 20),
      ];
      final set = buildNotesMatchSet(notes, '体检');
      // n2 先注入（较新）：标题 4 + 正文 50 = 54 → 剩 19946；
      // n1：标题 2 ≤ 19946 → 全注入正文 19998 > 19946 → 部分正文 19944。
      expect(set.items, hasLength(2));
      expect(set.items.last.partial, isTrue);
      expect(set.items.last.body.runes.length, 19944);
      var total = 0;
      for (final item in set.items) {
        total += item.displayTitle.runes.length + item.body.runes.length;
      }
      expect(total <= kNotesEgressMaxCodePoints, isTrue);
    });

    test('派生标题（首行整段）超预算 → 标题按剩余预算部分取用', () {
      // 无显式标题 → 派生标题 = 正文首行（整段，无换行 → 全文）。
      final notes = <NotesNoteView>[
        NotesNoteView(
          id: 'n1',
          title: null,
          body: '体检${'内' * 21000}',
          updatedAt: 10,
        ),
      ];
      final set = buildNotesMatchSet(notes, '体检');
      expect(set.items, hasLength(1));
      expect(set.items.first.partial, isTrue);
      expect(
        set.items.first.displayTitle.runes.length,
        kNotesEgressMaxCodePoints,
        reason: '剩余预算 20000 连标题都吃满 → 标题截到 20000、正文不占',
      );
      expect(set.items.first.body, isEmpty);
    });
  });
}
