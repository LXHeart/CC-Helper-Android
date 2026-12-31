// ============================================================================
// test/agent/serial_send_queue_test.dart —— 发送队列单测（排队式）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-3（SendQueue）
//       + requirements/agent-chat.md §2.1（处理中=排队式，AD-012 ②）
//
// 【覆盖】
//   · 处理中继续发送 → 排队胶囊（Queued）→ 按序处理；
//   · 失败 → Failed（就地标记）+ 可重试（**同一条**重跑，不产生第二条）；
//   · 放弃排队中的 / 放弃处理中的（= 取消）；
//   · 增量文本走附加流 replies。
//
// 【D-B8-01 增补】
//   工具名**分片到达**时的队列行为：名称更新事件按 callId **回填**工具 id
//   （不留空名）/ 重复的 start **不抹掉**已知名字与已累积的参数增量。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/send_queue.dart';
import 'package:cc_helper_app/agent/serial_send_queue.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

/// 可控的假 LLM 客户端。
class _FakeLlmClient implements LlmClient {
  final List<StreamController<LlmEvent>> controllers =
      <StreamController<LlmEvent>>[];

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    final controller = StreamController<LlmEvent>();
    controllers.add(controller);
    return controller.stream;
  }
}

class _ThrowOnceLlmClient extends _FakeLlmClient {
  var _first = true;

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    if (_first) {
      _first = false;
      throw StateError('client initialization failed');
    }
    return super.chat(req);
  }
}

LlmRequest _request(String content) {
  return LlmRequest(
    model: 'test',
    messages: <ChatMessage>[ChatMessage(role: 'user', content: content)],
  );
}

void main() {
  group('SerialSendQueue · 异常与生命周期收尾', () {
    test('客户端同步抛错也结算失败，并继续下一条', () async {
      final llm = _ThrowOnceLlmClient();
      final queue = SerialSendQueue(
        llm: llm,
        requestBuilder: (message) => _request(message.content),
      );
      addTearDown(queue.dispose);
      final events = <QueueEvent>[];
      queue.events.listen(events.add);
      const first = ChatMessage(role: 'user', content: '初始化失败');
      const second = ChatMessage(role: 'user', content: '后续消息');
      queue.enqueue(first);
      queue.enqueue(second);
      await Future<void>.delayed(Duration.zero);

      expect(events.whereType<Failed>().single.message, same(first));
      expect(events.whereType<Failed>().single.error, isA<Unknown>());
      expect(llm.controllers, hasLength(1));
      llm.controllers.single.add(const Done());
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<Succeeded>().single.message, same(second));
    });

    test('工具轮耗尽是独立终态，空文本时不发成功事件，下一条继续', () async {
      final llm = _FakeLlmClient();
      final dispatched = <String>[];
      final queue = SerialSendQueue(
        llm: llm,
        maxToolRounds: 1,
        requestBuilder: (m) => _request(m.content),
        onToolCalls: (_, req, calls) {
          dispatched.addAll(calls.map((c) => c.toolId));
          return req;
        },
      );
      addTearDown(queue.dispose);
      final events = <QueueEvent>[];
      final replies = <QueueReply>[];
      queue.events.listen(events.add);
      queue.replies.listen(replies.add);
      const first = ChatMessage(role: 'user', content: '操作');
      const second = ChatMessage(role: 'user', content: '后续消息');
      queue.enqueue(first);
      queue.enqueue(second);
      for (final tool in ['ledger.add', 'todo.add']) {
        await Future<void>.delayed(Duration.zero);
        llm.controllers.last
          ..add(ToolCallStart(callId: tool, toolId: tool))
          ..add(const Done());
      }
      await Future<void>.delayed(Duration.zero);
      expect(dispatched, ['ledger.add']);
      final stopped = events.whereType<ToolLimitReached>().single;
      expect(stopped.message, same(first));
      expect(stopped.pending, ['todo.add']);
      expect(events.whereType<Succeeded>(), isEmpty);
      expect(replies.whereType<QueueTextDone>(), isEmpty);
      expect(llm.controllers, hasLength(3));
      llm.controllers.last
        ..add(const TextDelta('下一条'))
        ..add(const Done());
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<Succeeded>().single.message, same(second));
      expect(replies.whereType<QueueTextDone>().single.text, '下一条');
    });

    test('工具轮意外抛错时释放队列，保留同一消息重试能力', () async {
      final llm = _FakeLlmClient();
      var builds = 0;
      final queue = SerialSendQueue(
        llm: llm,
        requestBuilder: (message) {
          builds += 1;
          return _request(message.content);
        },
        onToolCalls: (_, _, _) async => throw StateError('tool read failed'),
      );
      addTearDown(queue.dispose);
      final events = <QueueEvent>[];
      queue.events.listen(events.add);
      const first = ChatMessage(role: 'user', content: '工具异常');
      const second = ChatMessage(role: 'user', content: '后续消息');
      queue.enqueue(first);
      queue.enqueue(second);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first
        ..add(const ToolCallStart(callId: 'c1', toolId: 'todo.query'))
        ..add(const Done());
      await Future<void>.delayed(Duration.zero);

      expect(events.whereType<Failed>().single.message, same(first));
      expect(llm.controllers, hasLength(2));
      llm.controllers.last.add(const Done());
      await Future<void>.delayed(Duration.zero);
      queue.retry(first);
      await Future<void>.delayed(Duration.zero);
      expect(builds, 2, reason: '重试仍使用首次请求，不重新检索或扩大上下文');
      llm.controllers.last.add(const Done());
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<Succeeded>().map((event) => event.message), [
        second,
        first,
      ]);
    });

    test('关闭时异步准备迟到失败不回写已关闭流，也不处理后续消息', () async {
      final prepared = Completer<LlmRequest>();
      final llm = _FakeLlmClient();
      final queue = SerialSendQueue(
        llm: llm,
        requestBuilder: (_) => prepared.future,
      );
      final events = <QueueEvent>[];
      queue.events.listen(events.add);
      queue.enqueue(const ChatMessage(role: 'user', content: '准备中'));
      queue.enqueue(const ChatMessage(role: 'user', content: '排队中'));
      await Future<void>.delayed(Duration.zero);
      await queue.dispose();
      prepared.completeError(StateError('late storage failure'));
      await Future<void>.delayed(Duration.zero);

      expect(events.whereType<Failed>(), isEmpty);
      expect(events.whereType<Succeeded>(), isEmpty);
      expect(llm.controllers, isEmpty);
    });

    test('放弃后的工具迟到异常不结算正在处理的下一条', () async {
      final toolResult = Completer<LlmRequest?>();
      final toolStarted = Completer<void>();
      final llm = _FakeLlmClient();
      final outcomes = <LlmError>[];
      final queue = SerialSendQueue(
        llm: llm,
        requestBuilder: (message) => _request(message.content),
        onLlmOutcome: outcomes.add,
        onToolCalls: (_, _, _) {
          toolStarted.complete();
          return toolResult.future;
        },
      );
      addTearDown(queue.dispose);
      final events = <QueueEvent>[];
      final replies = <QueueReply>[];
      queue.events.listen(events.add);
      queue.replies.listen(replies.add);
      const first = ChatMessage(role: 'user', content: '取消工具轮');
      const second = ChatMessage(role: 'user', content: '下一条继续');
      queue.enqueue(first);
      queue.enqueue(second);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first
        ..add(const ToolCallStart(callId: 'c1', toolId: 'todo.query'))
        ..add(const Done());
      await toolStarted.future;
      queue.abandon(first);
      await Future<void>.delayed(Duration.zero);
      expect(llm.controllers, hasLength(2));

      toolResult.completeError(StateError('late tool read failed'));
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<Failed>(), isEmpty);
      expect(events.whereType<Succeeded>(), isEmpty);
      expect(outcomes, isEmpty, reason: '取消后的本地异常不驱动下一条的降级');

      llm.controllers.last
        ..add(const TextDelta('继续完成'))
        ..add(const Done());
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<Abandoned>().single.message, same(first));
      expect(events.whereType<Succeeded>().single.message, same(second));
      expect(replies.whereType<QueueTextDone>().single.text, '继续完成');
    });

    test('同一消息快速重复重试只入队一次', () async {
      final llm = _FakeLlmClient();
      final queue = SerialSendQueue(
        llm: llm,
        requestBuilder: (message) => _request(message.content),
      );
      addTearDown(queue.dispose);
      final events = <QueueEvent>[];
      queue.events.listen(events.add);
      const message = ChatMessage(role: 'user', content: '重试');
      const ahead = ChatMessage(role: 'user', content: '当前消息');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first.add(const Fail(LlmError.network));
      await Future<void>.delayed(Duration.zero);
      queue.enqueue(ahead);
      queue.retry(message);
      queue.retry(message);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.last.add(const Done());
      await Future<void>.delayed(Duration.zero);
      queue.retry(message);
      llm.controllers.last.add(const Done());
      await Future<void>.delayed(Duration.zero);

      expect(llm.controllers, hasLength(3));
      expect(
        events.whereType<Queued>().where((e) => e.message == message),
        hasLength(2),
      );
      expect(
        events.whereType<Succeeded>().where((e) => e.message == message),
        hasLength(1),
      );
    });
  });

  group('SerialSendQueue', () {
    late _FakeLlmClient llm;
    late SerialSendQueue queue;
    late List<QueueEvent> events;
    late List<QueueReply> replies;

    setUp(() {
      llm = _FakeLlmClient();
      queue = SerialSendQueue(
        llm: llm,
        requestBuilder: (message) => _request(message.content),
      );
      events = <QueueEvent>[];
      replies = <QueueReply>[];
      queue.events.listen(events.add);
      queue.replies.listen(replies.add);
    });

    tearDown(() async {
      await queue.dispose();
    });

    test('CC-0310 同一对象和同一编号仅发送一次，同文不同编号依次发送', () async {
      const first = ChatMessage(role: 'user', content: '同一内容');
      const second = ChatMessage(
        role: 'user',
        content: '同一内容',
        localMessageId: 'b',
      );
      const duplicate = ChatMessage(
        role: 'user',
        content: '异步重建',
        localMessageId: 'b',
      );
      const third = ChatMessage(
        role: 'user',
        content: '同一内容',
        localMessageId: 'c',
      );
      queue
        ..enqueue(first)
        ..enqueue(first)
        ..enqueue(second)
        ..enqueue(duplicate)
        ..enqueue(third);
      for (var i = 1; i <= 3; i++) {
        await pumpEventQueue();
        expect(llm.controllers, hasLength(i));
        llm.controllers.last.add(const Done());
      }
      await pumpEventQueue();
      queue
        ..enqueue(first)
        ..enqueue(duplicate)
        ..retry(duplicate);
      await pumpEventQueue();
      expect(llm.controllers, hasLength(3));
      expect(events.whereType<Queued>().map((e) => e.message), [
        first,
        second,
        third,
      ]);
      expect(events.whereType<Succeeded>().map((e) => e.message), [
        first,
        second,
        third,
      ]);
    });

    test('入队 → 立即 Queued → 立即 Started（第一条不排队）', () async {
      const message = ChatMessage(role: 'user', content: '第一条');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      expect(events[0], isA<Queued>());
      expect(events[1], isA<Started>());
      expect(llm.controllers.length, 1);
    });

    test('处理中继续发送 → 第二条排队，按序处理', () async {
      const first = ChatMessage(role: 'user', content: '第一条');
      const second = ChatMessage(role: 'user', content: '第二条');
      queue.enqueue(first);
      await Future<void>.delayed(Duration.zero);
      queue.enqueue(second);
      await Future<void>.delayed(Duration.zero);

      expect(events.whereType<Queued>().length, 2);
      expect(events.whereType<Started>().length, 1, reason: '第二条还在排队');
      expect(llm.controllers.length, 1);

      // 第一条完成 → 第二条才开始。
      llm.controllers.first.add(const Done());
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<Started>().length, 2);
      expect(llm.controllers.length, 2);
    });

    test('增量文本走 replies 流，完成后给完整文本', () async {
      const message = ChatMessage(role: 'user', content: '你好');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first.add(const TextDelta('记好'));
      llm.controllers.first.add(const TextDelta('了'));
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first.add(const Done());
      await Future<void>.delayed(Duration.zero);

      final deltas = replies
          .whereType<QueueTextDelta>()
          .map((e) => e.text)
          .toList();
      expect(deltas, <String>['记好', '了']);
      final done = replies.whereType<QueueTextDone>().single;
      expect(done.text, '记好了');
      expect(events.whereType<Succeeded>().length, 1);
    });

    test('失败 → Failed 事件（带错误分类），可重试同一条', () async {
      const message = ChatMessage(role: 'user', content: '会失败');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first.add(const Fail(LlmError.network));
      await Future<void>.delayed(Duration.zero);

      final failed = events.whereType<Failed>().single;
      expect(failed.error, isA<Network>());

      // 重试：同一条消息重跑（不产生第二条记录）。
      queue.retry(message);
      await Future<void>.delayed(Duration.zero);
      expect(llm.controllers.length, 2);
      expect(events.whereType<Queued>().length, 2);
    });

    test('失败会回调错误分类（驱动降级状态机）', () async {
      final kinds = <LlmError>[];
      final local = SerialSendQueue(
        llm: llm,
        requestBuilder: (message) => _request(message.content),
        onLlmOutcome: kinds.add,
      );
      local.enqueue(const ChatMessage(role: 'user', content: 'x'));
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first.add(const Fail(LlmError.timeout));
      await Future<void>.delayed(Duration.zero);
      expect(kinds.single, isA<Timeout>());
      await local.dispose();
    });

    test('放弃排队中的消息 → Abandoned，且不会被处理', () async {
      const first = ChatMessage(role: 'user', content: '第一条');
      const second = ChatMessage(role: 'user', content: '第二条');
      queue.enqueue(first);
      await Future<void>.delayed(Duration.zero);
      queue.enqueue(second);
      await Future<void>.delayed(Duration.zero);
      queue.abandon(second);
      await Future<void>.delayed(Duration.zero);

      expect(events.whereType<Abandoned>().single.message.content, '第二条');
      llm.controllers.first.add(const Done());
      await Future<void>.delayed(Duration.zero);
      expect(llm.controllers.length, 1, reason: '被放弃的消息不再处理');
    });

    test('放弃处理中的消息 → 取消当前请求（不再报失败）', () async {
      const message = ChatMessage(role: 'user', content: '处理中');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      queue.abandon(message);
      await Future<void>.delayed(Duration.zero);

      expect(events.whereType<Abandoned>().length, 1);
      expect(events.whereType<Failed>().length, 0, reason: '取消不是失败');
    });

    test('异步请求构造尚未完成时放弃 → 不发起 LLM 请求', () async {
      final prepared = Completer<LlmRequest>();
      var builds = 0;
      final local = SerialSendQueue(
        llm: llm,
        requestBuilder: (_) {
          builds++;
          return prepared.future;
        },
      );
      const message = ChatMessage(role: 'user', content: '异步准备');
      local.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      local.abandon(message);
      prepared.complete(_request('late'));
      await Future<void>.delayed(Duration.zero);
      expect(builds, 1);
      expect(llm.controllers, isEmpty);
      await local.dispose();
    });

    test('流异常结束（无 Done）→ 映射为失败（中断）', () async {
      const message = ChatMessage(role: 'user', content: '断流');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      await llm.controllers.first.close();
      await Future<void>.delayed(Duration.zero);
      expect(events.whereType<Failed>().length, 1);
    });
  });

  // ==========================================================================
  // D-B8-01：工具名分片到达时，队列要按 callId 回填，不能留空名。
  // ==========================================================================
  group('SerialSendQueue · 工具名回填（D-B8-01）', () {
    late _FakeLlmClient llm;
    late SerialSendQueue queue;
    late List<QueueReply> replies;

    setUp(() {
      llm = _FakeLlmClient();
      queue = SerialSendQueue(
        llm: llm,
        requestBuilder: (message) => _request(message.content),
      );
      replies = <QueueReply>[];
      queue.replies.listen(replies.add);
    });

    tearDown(() async {
      await queue.dispose();
    });

    test('id 先到、name 后到 → 最终 toolId 非空（名字分片不丢）', () async {
      const message = ChatMessage(role: 'user', content: '农历');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first.add(const ToolCallStart(callId: 'c1', toolId: ''));
      llm.controllers.first.add(
        const ToolCallName(callId: 'c1', toolId: 'kit.lunar'),
      );
      llm.controllers.first.add(
        const ToolCallArgsDelta(
          callId: 'c1',
          argsDelta: '{"date":"2026-11-22"}',
        ),
      );
      llm.controllers.first.add(const ToolCallEnd(callId: 'c1'));
      llm.controllers.first.add(const Done());
      await Future<void>.delayed(Duration.zero);

      final ready = replies.whereType<QueueToolCallsReady>().single;
      final call = ready.calls.single;
      expect(call.toolId, 'kit.lunar', reason: '名字后到 → 按 callId 回填，不能留空名');
      expect(call.callId, 'c1');
      expect(call.args['date'], '2026-11-22');
    });

    test('名称更新事件即时反映到轨迹（回执里的工具名不空）', () async {
      const message = ChatMessage(role: 'user', content: '农历');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first.add(const ToolCallStart(callId: 'c1', toolId: ''));
      llm.controllers.first.add(
        const ToolCallName(callId: 'c1', toolId: 'kit.lunar'),
      );
      await Future<void>.delayed(Duration.zero);

      final traces = replies
          .whereType<QueueToolCall>()
          .map((e) => e.trace)
          .toList();
      expect(traces.last.toolId, 'kit.lunar');
    });

    test('重复的 start 不抹掉工具名，也不丢已累积的参数增量', () async {
      const message = ChatMessage(role: 'user', content: '农历');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      llm.controllers.first.add(
        const ToolCallStart(callId: 'c2', toolId: 'kit.lunar'),
      );
      llm.controllers.first.add(
        const ToolCallArgsDelta(callId: 'c2', argsDelta: '{"date":'),
      );
      // 网关重复下发 id 的分片：不得把名字抹成空、不得清掉已累积的参数。
      llm.controllers.first.add(
        const ToolCallStart(callId: 'c2', toolId: 'kit.lunar'),
      );
      llm.controllers.first.add(
        const ToolCallArgsDelta(callId: 'c2', argsDelta: '"2026-11-22"}'),
      );
      llm.controllers.first.add(const ToolCallEnd(callId: 'c2'));
      llm.controllers.first.add(const Done());
      await Future<void>.delayed(Duration.zero);

      final ready = replies.whereType<QueueToolCallsReady>().single;
      final call = ready.calls.single;
      expect(call.toolId, 'kit.lunar');
      expect(
        call.args['date'],
        '2026-11-22',
        reason: '参数增量按序拼接，重复 start 不能把前半段吃掉',
      );
      expect(call.rawArgs, '{"date":"2026-11-22"}');
    });

    // ── 批 8 复核 P3 加固补测（REVIEW-correct-parser-b8 需补证三项）────────
    test('多 index（index 1）：两个调用各自成轨迹，名字 / 参数互不串线', () async {
      const message = ChatMessage(role: 'user', content: '记两笔');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      final controller = llm.controllers.first;
      controller.add(const ToolCallStart(callId: 'c1', toolId: 'ledger.add'));
      controller.add(
        const ToolCallArgsDelta(callId: 'c1', argsDelta: '{"amount":35}'),
      );
      controller.add(const ToolCallEnd(callId: 'c1'));
      controller.add(const ToolCallStart(callId: 'c2', toolId: 'todo.add'));
      controller.add(
        const ToolCallArgsDelta(callId: 'c2', argsDelta: '{"title":"取件"}'),
      );
      controller.add(const ToolCallEnd(callId: 'c2'));
      controller.add(const Done());
      await Future<void>.delayed(Duration.zero);

      final ready = replies.whereType<QueueToolCallsReady>().single;
      expect(ready.calls.length, 2, reason: '两个 index → 两条完整调用');
      final byId = <String, ToolCallRequest>{
        for (final call in ready.calls) call.callId: call,
      };
      expect(byId['c1']!.toolId, 'ledger.add');
      expect(byId['c1']!.args['amount'], 35);
      expect(byId['c2']!.toolId, 'todo.add');
      expect(byId['c2']!.args['title'], '取件');
    });

    test('args-before-id 残留：空名轨迹不产出「空名调用」（P3① 加固）', () async {
      const message = ChatMessage(role: 'user', content: '农历');
      queue.enqueue(message);
      await Future<void>.delayed(Duration.zero);
      final controller = llm.controllers.first;
      // 网关在 id 之前先下发 arguments → 以 callId '' 建出空名轨迹
      //（dio_llm_client 的 knownCallId ?? '' 残留路径）。
      controller.add(const ToolCallArgsDelta(callId: '', argsDelta: '{"x":1}'));
      // 正常调用照常到达。
      controller.add(const ToolCallStart(callId: 'c1', toolId: 'kit.lunar'));
      controller.add(
        const ToolCallArgsDelta(
          callId: 'c1',
          argsDelta: '{"date":"2026-11-22"}',
        ),
      );
      controller.add(const ToolCallEnd(callId: 'c1'));
      controller.add(const Done());
      await Future<void>.delayed(Duration.zero);

      final ready = replies.whereType<QueueToolCallsReady>().single;
      expect(ready.calls.length, 1, reason: '空名轨迹不产出第二个（空名）调用');
      expect(
        ready.calls.single.toolId,
        'kit.lunar',
        reason: '不会出现「「」不在当前可用的工具清单里」的空名失败卡来源',
      );
    });
  });
}
