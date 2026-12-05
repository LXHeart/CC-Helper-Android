import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/ai/service_check.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

void main() {
  test('空密钥不创建客户端，不发请求', () async {
    var constructed = false;
    final checker = AiServiceChecker(
      clientFactory: (_) {
        constructed = true;
        throw StateError('should not be constructed');
      },
    );

    final result = await checker.check(' \n ');

    expect(result.isSuccess, isFalse);
    expect(result.failure, AiCheckFailure.noKey);
    expect(constructed, isFalse);
  });

  test('只发送固定合成消息和单个工具，密钥只交给客户端工厂', () async {
    const secret = 'test-secret-never-in-body';
    String? factoryKey;
    final client = _Client(
      (_) => Stream<LlmEvent>.fromIterable(_validEvents()),
    );
    final checker = AiServiceChecker(
      clientFactory: (key) {
        factoryKey = key;
        return client;
      },
    );

    final result = await checker.check(' $secret ');

    expect(result.isSuccess, isTrue);
    expect(factoryKey, secret);
    expect(client.requests, hasLength(1));
    final request = client.requests.single;
    expect(request.model, kLlmModel);
    expect(request.stream, isTrue);
    expect(request.messages.map((message) => message.role), <String>[
      'system',
      'user',
    ]);
    for (final message in request.messages) {
      expect(message.content, contains('合成连接检查'));
      expect(message.content, isNot(contains(secret)));
      expect(message.images, isEmpty);
      expect(message.toolCalls, isEmpty);
      expect(message.toolCallId, isNull);
      expect(message.name, isNull);
      expect(message.notesDerived, isFalse);
    }
    final tool = request.tools.single;
    expect(tool.id, 'ai_connection_check');
    expect(tool.jsonSchema, <String, Object>{
      'type': 'object',
      'properties': <String, Object>{
        'echo': <String, Object>{
          'type': 'string',
          'enum': <String>['cc-helper-connection-check'],
        },
      },
      'required': <String>['echo'],
      'additionalProperties': false,
    });
    expect(jsonEncode(tool.jsonSchema), isNot(contains(secret)));
    expect(tool.description, isNot(contains(secret)));
  });

  test('名称累计更新与 JSON 参数分片可以完成检查', () async {
    final result = await _check(<LlmEvent>[
      const ToolCallStart(callId: 'check-1', toolId: ''),
      const ToolCallName(callId: 'check-1', toolId: 'ai_connection_'),
      const ToolCallName(callId: 'check-1', toolId: 'ai_connection_check'),
      const ToolCallArgsDelta(callId: 'check-1', argsDelta: '{"echo":'),
      const ToolCallArgsDelta(
        callId: 'check-1',
        argsDelta: '"cc-helper-connection-check"}',
      ),
      const ToolCallEnd(callId: 'check-1'),
      const Done(),
    ]);

    expect(result.isSuccess, isTrue);
    expect(result.failure, isNull);
  });

  final invalidResponses = <(String, List<LlmEvent>, AiCheckFailure)>[
    (
      '文字回复不能证明工具调用可用',
      <LlmEvent>[const TextDelta('服务正常'), const Done()],
      AiCheckFailure.toolUnsupported,
    ),
    ('空响应', <LlmEvent>[const Done()], AiCheckFailure.badResponse),
    (
      '空白文字响应',
      <LlmEvent>[const TextDelta(' \n '), const Done()],
      AiCheckFailure.badResponse,
    ),
    (
      '错误工具名称',
      _validEvents(toolId: 'ledger.add'),
      AiCheckFailure.toolUnsupported,
    ),
    (
      '缺少完整工具名称',
      _validEvents(toolId: 'ai_connection_'),
      AiCheckFailure.toolUnsupported,
    ),
    (
      '缺少结束标记',
      <LlmEvent>[..._validEvents().take(2), const Done()],
      AiCheckFailure.badResponse,
    ),
    (
      '完整工具调用后缺少 Done',
      _validEvents().take(3).toList(),
      AiCheckFailure.badResponse,
    ),
    ('流直接关闭', <LlmEvent>[], AiCheckFailure.badResponse),
    (
      '参数引用未知调用',
      <LlmEvent>[
        const ToolCallStart(callId: 'check-1', toolId: 'ai_connection_check'),
        const ToolCallArgsDelta(callId: 'unknown', argsDelta: '{}'),
      ],
      AiCheckFailure.badResponse,
    ),
    (
      '名称引用未知调用',
      <LlmEvent>[
        const ToolCallName(callId: 'unknown', toolId: 'ai_connection_check'),
      ],
      AiCheckFailure.badResponse,
    ),
    (
      '结束引用未知调用',
      <LlmEvent>[const ToolCallEnd(callId: 'unknown')],
      AiCheckFailure.badResponse,
    ),
    (
      '空调用 id',
      <LlmEvent>[
        const ToolCallStart(callId: '', toolId: 'ai_connection_check'),
      ],
      AiCheckFailure.badResponse,
    ),
    (
      '多个工具调用',
      <LlmEvent>[
        ..._validEvents().take(3),
        const ToolCallStart(callId: 'check-2', toolId: 'ai_connection_check'),
        const Done(),
      ],
      AiCheckFailure.badResponse,
    ),
    (
      '重复结束',
      <LlmEvent>[
        ..._validEvents().take(3),
        const ToolCallEnd(callId: 'check-1'),
        const Done(),
      ],
      AiCheckFailure.badResponse,
    ),
    (
      '结束后仍追加参数',
      <LlmEvent>[
        ..._validEvents().take(3),
        const ToolCallArgsDelta(callId: 'check-1', argsDelta: ' '),
        const Done(),
      ],
      AiCheckFailure.badResponse,
    ),
    (
      '结束后修改工具名称',
      <LlmEvent>[
        ..._validEvents().take(3),
        const ToolCallName(callId: 'check-1', toolId: 'ledger.add'),
        const Done(),
      ],
      AiCheckFailure.badResponse,
    ),
  ];
  for (final (description, events, failure) in invalidResponses) {
    test(description, () async {
      final result = await _check(events);
      expect(result.isSuccess, isFalse);
      expect(result.failure, failure);
    });
  }

  final invalidArguments = <String, String>{
    '无参数': '',
    '无 echo 字段': '{}',
    '错误 echo 值': '{"echo":"wrong"}',
    '错误字段类型': '{"echo":true}',
    '额外参数': '{"echo":"cc-helper-connection-check","extra":1}',
    '不完整 JSON': '{"echo":"cc-helper-connection-check"',
    '尾部多余内容': '{"echo":"cc-helper-connection-check"} garbage',
    '数组': '["cc-helper-connection-check"]',
    'null': 'null',
    '过长参数': 'x' * 4097,
  };
  for (final entry in invalidArguments.entries) {
    test('拒绝${entry.key}', () async {
      final result = await _check(_validEvents(arguments: entry.value));
      expect(result.failure, AiCheckFailure.badResponse);
    });
  }

  final errors = <(LlmError, AiCheckFailure)>[
    (const NoKey(), AiCheckFailure.noKey),
    (const Auth(), AiCheckFailure.auth),
    (const Network(), AiCheckFailure.network),
    (const Timeout(), AiCheckFailure.timeout),
    (const BadResponse(), AiCheckFailure.badResponse),
    (const HttpOther(401), AiCheckFailure.auth),
    (const HttpOther(403), AiCheckFailure.auth),
    (const HttpOther(408), AiCheckFailure.timeout),
    (const HttpOther(429), AiCheckFailure.rateLimited),
    (const HttpOther(503), AiCheckFailure.service),
    (const HttpOther(400), AiCheckFailure.service),
    (const Unknown(), AiCheckFailure.unknown),
    (const OutboundBlocked(), AiCheckFailure.unknown),
  ];
  for (var index = 0; index < errors.length; index++) {
    final (error, failure) = errors[index];
    test('错误分类 $index 映射为 ${failure.name}', () async {
      final result = await _check(<LlmEvent>[Fail(error)]);
      expect(result.failure, failure);
      expect(result.message, isNotEmpty);
    });
  }

  test('工厂、客户端、流抛出包含密钥的异常时，只返回固定安全文案', () async {
    const secret = 'secret-in-exception-must-not-escape';
    final error = StateError('Authorization: Bearer $secret');
    final factories = <LlmClient Function(String)>[
      (_) => throw error,
      (_) => _Client((_) => throw error),
      (_) => _Client((_) => Stream<LlmEvent>.error(error)),
    ];

    for (final factory in factories) {
      final result = await AiServiceChecker(clientFactory: factory)
          .check(secret);
      expect(result.failure, AiCheckFailure.unknown);
      expect(result.message, '连接检查未完成，请重试。');
      expect(result.message, isNot(contains(secret)));
      expect(result.message, isNot(contains('Authorization')));
    }
  });

  test('流抛出的 TimeoutException 映射为超时', () async {
    final checker = AiServiceChecker(
      clientFactory: (_) => _Client(
        (_) => Stream<LlmEvent>.error(TimeoutException('unsafe-detail')),
      ),
    );
    final result = await checker.check('test-secret');
    expect(result.failure, AiCheckFailure.timeout);
    expect(result.message, isNot(contains('unsafe-detail')));
  });

  test('成功终态会取消保持打开的流，不等待服务端关闭', () async {
    final source = _ControlledSource();
    final pending = source.checker.check('test-secret');
    for (final event in _validEvents()) {
      source.controller.add(event);
    }

    expect((await pending).isSuccess, isTrue);
    expect(source.cancelCount, 1);
    expect(source.controller.hasListener, isFalse);
    await source.controller.close();
  });

  test('完整工具调用仍须等待 Done 才能通过检查', () async {
    final source = _ControlledSource();
    var completed = false;
    final pending = source.checker.check('test-secret').then((result) {
      completed = true;
      return result;
    });
    for (final event in _validEvents().take(3)) {
      source.controller.add(event);
    }
    await Future<void>.delayed(Duration.zero);

    expect(completed, isFalse);
    expect(source.cancelCount, 0);
    source.controller.add(const Done());
    expect((await pending).isSuccess, isTrue);
    expect(source.cancelCount, 1);
    await source.controller.close();
  });

  test('失败终态会取消订阅，后续有效事件不能改为成功', () async {
    final source = _ControlledSource();
    final pending = source.checker.check('test-secret');
    source.controller.add(const Fail(Auth()));
    for (final event in _validEvents()) {
      source.controller.add(event);
    }

    expect((await pending).failure, AiCheckFailure.auth);
    expect(source.cancelCount, 1);
    await source.controller.close();
  });

  testWidgets('总超时不被持续收到的分片延长，并取消源订阅', (tester) async {
    final source = _ControlledSource(timeout: const Duration(seconds: 3));
    AiCheckResult? result;
    unawaited(
      source.checker.check('test-secret').then((value) {
        result = value;
      }),
    );
    source.controller.add(const TextDelta('正在处理'));
    await tester.pump(const Duration(seconds: 1));
    source.controller.add(const TextDelta('仍在处理'));
    await tester.pump(const Duration(seconds: 1));
    expect(result, isNull);
    expect(source.cancelCount, 0);
    source.controller.add(const TextDelta('继续处理'));
    await tester.pump(const Duration(seconds: 1));

    expect(result?.failure, AiCheckFailure.timeout);
    expect(source.cancelCount, 1);
    expect(source.controller.hasListener, isFalse);
    unawaited(source.controller.close());
    await tester.pump();
  });

  test('显式取消立即结束检查，不等待超时或远端 Done', () async {
    final source = _ControlledSource();
    source.checker.cancel();
    final pending = source.checker.check('test-secret');

    source.checker.cancel();
    source.checker.cancel();

    expect((await pending).failure, AiCheckFailure.unknown);
    expect(source.cancelCount, 1);
    expect(source.controller.hasListener, isFalse);
    for (final event in _validEvents()) {
      source.controller.add(event);
    }
    await source.controller.close();
  });

  test('新检查取消旧请求，旧请求完成不会取消新请求', () async {
    final first = _ControlledSource();
    final second = _ControlledSource();
    var count = 0;
    final checker = AiServiceChecker(
      clientFactory: (_) => count++ == 0 ? first.client : second.client,
    );
    final firstPending = checker.check('first-secret');
    final secondPending = checker.check('second-secret');

    expect((await firstPending).failure, AiCheckFailure.unknown);
    expect(first.cancelCount, 1);
    expect(second.cancelCount, 0);
    for (final event in _validEvents()) {
      first.controller.add(event);
    }
    expect(second.controller.hasListener, isTrue);
    for (final event in _validEvents()) {
      second.controller.add(event);
    }
    expect((await secondPending).isSuccess, isTrue);
    expect(second.cancelCount, 1);
    await first.controller.close();
    await second.controller.close();
  });

  test('新空密钥检查也会取消旧检查', () async {
    final source = _ControlledSource();
    final pending = source.checker.check('test-secret');
    final empty = await source.checker.check(' ');

    expect(empty.failure, AiCheckFailure.noKey);
    expect((await pending).failure, AiCheckFailure.unknown);
    expect(source.cancelCount, 1);
    expect(source.client.requests, hasLength(1));
    await source.controller.close();
  });
}

List<LlmEvent> _validEvents({
  String toolId = 'ai_connection_check',
  String arguments = '{"echo":"cc-helper-connection-check"}',
}) => <LlmEvent>[
  ToolCallStart(callId: 'check-1', toolId: toolId),
  ToolCallArgsDelta(callId: 'check-1', argsDelta: arguments),
  const ToolCallEnd(callId: 'check-1'),
  const Done(),
];

Future<AiCheckResult> _check(List<LlmEvent> events) => AiServiceChecker(
  clientFactory: (_) => _Client((_) => Stream<LlmEvent>.fromIterable(events)),
).check('test-secret');

class _Client implements LlmClient {
  _Client(this.respond);

  final Stream<LlmEvent> Function(LlmRequest) respond;
  final List<LlmRequest> requests = <LlmRequest>[];

  @override
  Stream<LlmEvent> chat(LlmRequest req) {
    requests.add(req);
    return respond(req);
  }
}

class _ControlledSource {
  _ControlledSource({Duration timeout = const Duration(seconds: 15)}) {
    controller = StreamController<LlmEvent>(onCancel: () => cancelCount++);
    client = _Client((_) => controller.stream);
    checker = AiServiceChecker(clientFactory: (_) => client, timeout: timeout);
  }

  late final StreamController<LlmEvent> controller;
  late final _Client client;
  late final AiServiceChecker checker;
  int cancelCount = 0;
}
