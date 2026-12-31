import 'dart:async';

import 'package:cc_helper_app/local_agent/routing.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/model_pool_page.dart';
import 'package:cc_helper_app/settings/model_pool_service.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_secure_secret_store.dart';

const _root = 'https://supplier.invalid';
const _replies = <AiProtocol, Map<String, Object>>{
  AiProtocol.chatCompletions: {
    'choices': [
      {
        'message': {'role': 'assistant', 'content': 'OK'},
      },
    ],
  },
  AiProtocol.anthropicMessages: {
    'content': [
      {'type': 'text', 'text': 'OK'},
    ],
  },
  AiProtocol.googleInteractions: {
    'outputs': [
      {'type': 'text', 'text': 'OK'},
    ],
  },
  AiProtocol.googleGenerateContent: {
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': 'OK'},
          ],
        },
      },
    ],
  },
  AiProtocol.responses: {
    'output': [
      {
        'type': 'message',
        'content': [
          {'type': 'output_text', 'text': 'OK'},
        ],
      },
    ],
  },
};

class _Server {
  _Server() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          requests.add(options);
          final data = await replies.removeAt(0);
          if (data is DioException) {
            handler.reject(data);
            return;
          }
          handler.resolve(
            Response<Object?>(
              requestOptions: options,
              statusCode: 200,
              data: data,
            ),
          );
        },
      ),
    );
  }

  final dio = Dio();
  final requests = <RequestOptions>[];
  final replies = <FutureOr<Object?>>[];
  late final service = ModelPoolService(
    dio: dio,
    operationTimeout: const Duration(seconds: 5),
  );

  Future<List<String>> fetch(AiProtocol protocol) =>
      service.fetchModels(baseUrl: _root, protocol: protocol, key: 'stub');
}

Future<_Server> _open(WidgetTester tester, AiProtocol protocol) async {
  tester.view.physicalSize = const Size(620, 1300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = _Server();
  final pool = ModelPoolConfig(
    providers: [
      PoolProvider(
        id: 'a',
        name: '供应商',
        baseUrl: _root,
        protocol: protocol,
        models: const [
          PoolModel(id: 'alpha'),
          PoolModel(id: 'beta'),
        ],
      ),
    ],
  );
  final secrets = FakeSecureSecretStore({'${kModelPoolSecretPrefix}a': 'stub'});
  final prefs = MemorySettingsPrefs({kModelPoolPref: pool.encode()});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsPrefsProvider.overrideWith((_) async => prefs),
        activeModelsProvider.overrideWith((_) async => <String>{}),
        secureSecretStoreProvider.overrideWithValue(secrets),
        modelPoolServiceProvider.overrideWithValue(server.service),
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const ModelPoolPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byType(PopupMenuButton<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('编辑'));
  await tester.pumpAndSettle();
  return server;
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).first);
  await tester.pumpAndSettle();
}

List<CheckboxListTile> _tiles(WidgetTester tester) =>
    tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)).toList();

void main() {
  testWidgets('自动检测要再次确认，取消不发请求，检测后显示通过和未通过的能力', (tester) async {
    final server = await _open(tester, AiProtocol.googleInteractions);
    await _tap(tester, '自动检测');
    expect(find.textContaining('可能产生费用'), findsWidgets);
    expect(server.requests, isEmpty);
    await _tap(tester, '取消');
    expect(server.requests, isEmpty);
    server.replies.add(_replies[AiProtocol.googleInteractions]);
    await _tap(tester, '自动检测');
    await _tap(tester, '开始检测');
    expect(server.requests, hasLength(1));
    expect(find.textContaining('已验证 · 文字'), findsOneWidget);
    expect(find.textContaining('未通过 · 用量回执'), findsOneWidget);
  });
  testWidgets('取消正在等待首个流式分片的检测，不再发图片、工具或语音请求', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    final pending = Completer<ResponseBody>();
    server.replies.addAll([
      {
        'choices': [
          {
            'finish_reason': 'stop',
            'message': {'content': 'OK'},
          },
        ],
        'usage': {'prompt_tokens': 5, 'completion_tokens': 1},
      },
      pending.future,
    ]);
    await _tap(tester, '自动检测');
    await _tap(tester, '开始检测');
    expect(server.requests, hasLength(2));
    await _tap(tester, '取消连接');
    pending.complete(ResponseBody.fromString('data: [DONE]\n\n', 200));
    await tester.pumpAndSettle();
    expect(server.requests, hasLength(2));
    expect(find.text('正在连接…'), findsNothing);
    expect(find.text('自动检测'), findsNWidgets(2));
    expect(_tiles(tester).every((item) => item.value == true), isTrue);
    expect(find.textContaining('已验证'), findsNothing);
  });

  testWidgets('语音检测通过但其他请求连接异常，保留原有文字和工具声明', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    await _tap(tester, '设置能力');
    await _tap(tester, '工具调用');
    await _tap(tester, '确定');
    server.replies.addAll([
      for (var i = 0; i < 4; i++)
        DioException.connectionError(
          requestOptions: RequestOptions(path: _root),
          reason: 'fixture',
        ),
      {'text': ''},
    ]);
    await _tap(tester, '自动检测');
    await _tap(tester, '开始检测');
    expect(find.textContaining('声明未验证 · 文字、工具调用'), findsOneWidget);
    expect(find.textContaining('已验证 · 语音识别'), findsOneWidget);
    expect(server.requests, hasLength(5));
  });

  testWidgets('纯语音供应商手动添加后发送合成静音，保存后可选作语音识别，不出现在文字选项', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    await _tap(tester, '手动添加模型');
    await tester.enterText(find.byType(TextField).last, 'audio-only');
    await _tap(tester, '语音识别');
    await tester.tap(find.widgetWithText(FilterChip, '文字'));
    await tester.pumpAndSettle();
    await _tap(tester, '确定');
    server.replies.add({'text': ''});
    await _tap(tester, '测试连接');
    expect(server.requests.single.uri.path, '/audio/transcriptions');
    await _tap(tester, 'audio-only');
    await tester.ensureVisible(find.text('保存供应商修改'));
    await tester.pumpAndSettle();
    await _tap(tester, '保存供应商修改');
    await _tap(tester, 'AI 能力');
    await _tap(tester, '文字对话');
    expect(find.textContaining('audio-only'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, '语音识别');
    expect(find.text('云端 · audio-only · 供应商'), findsOneWidget);
    expect(find.textContaining('云端 · alpha'), findsNothing);
  });

  testWidgets('CC-0040 离线、拒绝、协议错误和空清单分别提示，不回显响应', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    final request = RequestOptions(path: _root);
    for (final (reply, hint) in [
      (
        DioException.connectionError(requestOptions: request, reason: 'hidden'),
        '检查网络',
      ),
      (
        DioException.badResponse(
          statusCode: 403,
          requestOptions: request,
          response: Response<Object?>(
            requestOptions: request,
            statusCode: 403,
            data: 'hidden',
          ),
        ),
        '读取权限',
      ),
      ({'data': 'hidden'}, '列表格式不正确'),
      ({'data': []}, '没有可用模型'),
    ]) {
      server.replies.add(reply);
      await _tap(tester, '重新获取模型');
      expect(find.textContaining(hint), findsOneWidget);
      expect(find.textContaining('hidden'), findsNothing);
    }
  });

  testWidgets('可以直接停用旧模型，重新启用前仍须测试通过', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    expect(_tiles(tester).first.value, isTrue);
    await _tap(tester, 'alpha');
    expect(_tiles(tester).first.value, isFalse);
    expect(_tiles(tester).first.onChanged, isNull);
    expect(server.requests, isEmpty);
    server.replies.add(_replies[AiProtocol.chatCompletions]);
    await _tap(tester, '测试连接');
    await _tap(tester, 'alpha');
    expect(_tiles(tester).first.value, isTrue);
  });

  for (final protocol in AiProtocol.values) {
    testWidgets('CC-0002 ${protocol.name} 仅有效文本回复可以勾选', (tester) async {
      final server = await _open(tester, protocol);
      final valid = _replies[protocol]!;
      server.replies.addAll([
        <String, Object>{},
        {
          ...valid,
          'error': {'message': 'failed'},
        },
        _replies[AiProtocol.values[(protocol.index + 1) %
            AiProtocol.values.length]],
        valid,
      ]);
      for (var i = 0; i < 3; i++) {
        await _tap(tester, '测试连接');
        expect(_tiles(tester).first.onChanged, isNull);
        expect(_tiles(tester).first.value, isFalse);
      }
      await _tap(tester, '测试连接');
      expect(_tiles(tester).first.onChanged, isNotNull);
      await _tap(tester, 'alpha');
      expect(_tiles(tester).first.value, isTrue);
    });
  }

  testWidgets('CC-0002 回显、错误和被过滤的正文都不能启用模型', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    const assistant = {'role': 'assistant', 'content': 'partial'};
    for (final choice in [
      {
        'message': {'role': 'user', 'content': 'Reply with OK.'},
      },
      {
        'message': {'content': 'Reply with OK.'},
      },
      {
        'message': {...assistant, 'error': 'failed'},
      },
      {'message': assistant, 'finish_reason': 'error'},
      {'message': assistant, 'finish_reason': 'content_filter'},
      {
        'message': assistant,
        'error': {'message': 'failed'},
      },
    ]) {
      server.replies.add({
        'choices': [choice],
      });
      await _tap(tester, '测试连接');
      await _tap(tester, 'alpha');
      expect(_tiles(tester).first.onChanged, isNull);
      expect(_tiles(tester).first.value, isFalse);
    }
  });

  test('CC-0002 其他协议同样拒绝错误角色或失败状态的非空内容', () async {
    final server = _Server();
    for (final (protocol, reply) in [
      (
        AiProtocol.anthropicMessages,
        {..._replies[AiProtocol.anthropicMessages]!, 'role': 'user'},
      ),
      (
        AiProtocol.responses,
        {
          'output': [
            {
              'type': 'message',
              'status': 'failed',
              'content': [
                {'type': 'output_text', 'text': 'partial'},
              ],
            },
          ],
        },
      ),
      (
        AiProtocol.googleInteractions,
        {
          'outputs': [
            {'type': 'text', 'role': 'user', 'text': 'echo'},
          ],
        },
      ),
      (
        AiProtocol.googleGenerateContent,
        {
          'candidates': [
            {
              'finishReason': 'SAFETY',
              'content': {
                'parts': [
                  {'text': 'partial'},
                ],
              },
            },
          ],
        },
      ),
    ]) {
      server.replies.add(reply);
      expect(
        await server.service.testModel(
          baseUrl: _root,
          protocol: protocol,
          key: 'stub',
          model: 'alpha',
        ),
        isFalse,
        reason: protocol.name,
      );
    }
  });

  testWidgets('CC-0001 获取和测试均可在超时后立即重试', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    for (final label in ['重新获取模型', '测试连接']) {
      final delayed = Completer<Object?>();
      server.replies.add(delayed.future);
      await _tap(tester, label);
      expect(find.text('取消连接'), findsOneWidget);
      final options = server.requests.last;
      expect(options.connectTimeout, isNotNull);
      expect(options.receiveTimeout, isNotNull);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('连接超时，请重试'), findsOneWidget);
      expect(options.cancelToken!.isCancelled, isTrue);
      server.replies.add(
        label == '测试连接'
            ? _replies[AiProtocol.chatCompletions]
            : {
                'data': [
                  {'id': 'alpha'},
                ],
              },
      );
      await _tap(tester, label);
      delayed.complete(<String, Object>{});
      await tester.pumpAndSettle();
      expect(find.text('连接超时，请重试'), findsNothing);
      expect(find.text('beta'), findsNothing);
    }
    expect(find.text('已通过'), findsOneWidget);
    expect(server.requests, hasLength(4));
  });

  for (final field in ['地址', '密钥', '协议']) {
    testWidgets('CC-0003 修改$field 清除已通过状态并拒绝迟到回复', (tester) async {
      final server = await _open(tester, AiProtocol.chatCompletions);
      final delayed = Completer<Object?>();
      server.replies.addAll([
        _replies[AiProtocol.chatCompletions],
        delayed.future,
      ]);
      await _tap(tester, '测试连接');
      expect(find.text('已通过'), findsOneWidget);
      await _tap(tester, '测试连接');
      expect(server.requests, hasLength(2));
      if (field == '协议') {
        await _tap(tester, AiProtocol.chatCompletions.label);
        await tester.tap(find.text(AiProtocol.responses.label).last);
      } else {
        await tester.enterText(
          find.byType(TextField).at(field == '地址' ? 1 : 2),
          field == '地址' ? 'https://other.invalid' : 'replacement',
        );
      }
      await tester.pumpAndSettle();
      expect(server.requests.last.cancelToken!.isCancelled, isTrue);
      delayed.complete(_replies[AiProtocol.chatCompletions]);
      await tester.pumpAndSettle();
      expect(find.text('已通过'), findsNothing);
      for (final tile in _tiles(tester)) {
        expect(tile.value, isFalse);
        expect(tile.onChanged, isNull);
      }
      await _tap(tester, '保存供应商修改');
      expect(find.text('请测试并选择至少一个模型'), findsOneWidget);
    });
  }

  testWidgets('编辑供应商更换域名后，必须重新填写密钥才能连接', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    await tester.enterText(find.byType(TextField).at(2), 'not-yet-saved');
    await tester.enterText(
      find.byType(TextField).at(1),
      'https://other.invalid/v1',
    );
    server.replies.add(_replies[AiProtocol.chatCompletions]);
    await _tap(tester, '测试连接');
    expect(server.requests, isEmpty);
    expect(find.text('API 地址已更换，请重新填写密钥'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(2), 'replacement');
    await _tap(tester, '测试连接');
    expect(server.requests.single.uri.host, 'other.invalid');
    expect(find.text('已通过'), findsOneWidget);
  });

  testWidgets('CC-0039 失败不清空两个选中项，成功再按 ID 合并并提示移除项', (tester) async {
    final server = await _open(tester, AiProtocol.chatCompletions);
    server.replies.addAll([
      _replies[AiProtocol.chatCompletions],
      _replies[AiProtocol.chatCompletions],
      <String, Object>{},
      {
        'data': [
          {'id': 'gamma'},
          {'id': 'beta'},
        ],
      },
    ]);
    await _tap(tester, '测试连接');
    await _tap(tester, '测试连接');
    await _tap(tester, '重新获取模型');
    expect(find.textContaining('模型列表格式不正确'), findsOneWidget);
    expect(_tiles(tester).map((tile) => tile.value), [true, true]);
    expect(find.text('已通过'), findsNWidgets(2));
    await _tap(tester, '重新获取模型');
    expect(find.textContaining('不再提供：alpha'), findsOneWidget);
    expect(_tiles(tester).map((tile) => tile.value), [false, true]);
    expect(find.text('已通过'), findsOneWidget);
  });

  test('CC-0041 同 ID 保留首次，同名不同 ID 均保留', () async {
    final server = _Server();
    server.replies.add({
      'data': [
        {'id': 'a', 'name': 'A'},
        {'id': ' a ', 'name': 'B'},
        {'id': 'b', 'name': 'A'},
      ],
    });
    expect(await server.fetch(AiProtocol.responses), ['a', 'b']);
  });

  test('CC-0063 Google 及 Anthropic 各读取两页，跨页去重', () async {
    for (final protocol in [
      AiProtocol.googleGenerateContent,
      AiProtocol.googleInteractions,
      AiProtocol.anthropicMessages,
    ]) {
      final server = _Server();
      final google = protocol != AiProtocol.anthropicMessages;
      server.replies.addAll(
        google
            ? [
                {
                  'models': [
                    {'name': 'models/a'},
                  ],
                  'nextPageToken': 'p2',
                },
                {
                  'models': [
                    {'name': 'a'},
                    {'name': 'models/b'},
                  ],
                },
              ]
            : [
                {
                  'data': [
                    {'id': 'a'},
                  ],
                  'has_more': true,
                  'last_id': 'p2',
                },
                {
                  'data': [
                    {'id': 'a'},
                    {'id': 'b'},
                  ],
                  'has_more': false,
                },
              ],
      );
      expect(await server.fetch(protocol), ['a', 'b']);
      expect(server.requests.last.queryParameters, {
        if (google) 'pageToken': 'p2' else 'after_id': 'p2',
      });
    }
  });

  testWidgets('CC-0063 用户取消第二页后不应用部分列表', (tester) async {
    final server = await _open(tester, AiProtocol.googleInteractions);
    final pending = Completer<Object?>();
    server.replies.addAll([
      {
        'models': [
          {'name': 'models/new'},
        ],
        'nextPageToken': 'p2',
      },
      pending.future,
    ]);
    await _tap(tester, '重新获取模型');
    expect(server.requests, hasLength(2));
    await _tap(tester, '取消连接');
    expect(server.requests.last.cancelToken!.isCancelled, isTrue);
    pending.complete({
      'models': [
        {'name': 'models/newer'},
      ],
    });
    await tester.pumpAndSettle();
    expect(find.text('重新获取模型'), findsOneWidget);
    expect(find.text('new'), findsNothing);
    expect(_tiles(tester).map((tile) => tile.value), [true, true]);
  });
}
