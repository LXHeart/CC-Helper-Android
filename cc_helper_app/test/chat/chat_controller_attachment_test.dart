// ============================================================================
// test/chat/chat_controller_attachment_test.dart —— 发送链路里的附件（控制器层）
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 4~6 条
//       + 测试条目「ChatController 与历史持久化的附件用例」。
//
// 【覆盖】
//   S1 文本类附件：user 内容 = 原话 + 「【附件：文件名】」开头的正文；
//   S2 原话为空：条目 / 历史存「[附件：文件名]」占位；文本附件只发正文，
//      图片 / PDF 的文字部分用占位；
//   S3 图片 / PDF 走 images；丢页说明接在内容末尾；
//   S4 后续轮次回放历史**不再携带 images**，也不再重读附件；
//   S5 带附件时**不识别本地导航指令**；
//   S6 原话与附件内容都为空 → 不发送（就地标失败，零请求，不降级）；
//   S7 附件读不出来 → 就地标失败 + 附件原因；不走规则兜底、不驱动降级；
//      重试时重新读附件；
//   S8 附件消息 LLM 失败 → 规则兜底不接管（如实说明没处理，不落库）；
//   S9 没配密钥 → 规则模式如实说明读不了附件，零请求；
//   S10 历史只存原话 + 附件元数据（不存正文）；重启回载带元数据；
//   S11 读取在途时用户放弃 → 不留失败记录，之后的真故障照常降级。
//
// 【替身】附件经 `attachmentPayloadProvider` 注入假的读取器，LLM 用脚本客户端；
//        不依赖真实 MethodChannel，也不依赖真实图片解码。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/ai/llm_client.dart'
    hide Auth, BadResponse, HttpOther, Network, NoKey, Timeout, Unknown;
import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_payload.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;

import '../support/mocks.dart';

const String _dataUrl = 'data:image/jpeg;base64,AAAA';

const ChatAttachment _textAttachment = ChatAttachment(
  kind: AttachmentKind.text,
  name: 'notes.md',
  bytes: 512,
  path: '/cache/attachments/notes.txt',
);

const ChatAttachment _imageAttachment = ChatAttachment(
  kind: AttachmentKind.image,
  name: 'IMG_1.jpg',
  bytes: 1536 * 1024,
  path: '/cache/attachments/1.jpg',
  width: 1568,
  height: 1176,
);

AttachmentLoadResult _textPayload() {
  return const AttachmentLoadResult.loaded(
    AttachmentPayload(
      text: '【附件：notes.md】\n第一行正文',
      images: <String>[],
      notes: <String>[],
    ),
  );
}

AttachmentLoadResult _imagePayload() {
  return const AttachmentLoadResult.loaded(
    AttachmentPayload(text: '', images: <String>[_dataUrl], notes: <String>[]),
  );
}

/// 假的附件读取器（经 Provider 注入；可挂闸模拟「读取在途」）。
class _FakePayloadLoader extends AttachmentPayloadLoader {
  /// 按调用次序出队的结果；用尽后回退到 [result]。
  final List<AttachmentLoadResult> queue = <AttachmentLoadResult>[];

  /// [queue] 用尽时返回的结果。
  AttachmentLoadResult result = _imagePayload();

  /// 挂起闸：设置后 [load] 一直等到放行（模拟读取在途）。
  Completer<void>? gate;

  /// 置为真时 [load] 直接抛异常（模拟读取器违反「不抛」的契约）。
  bool throws = false;

  /// 收到的读取请求（按次序）。
  final List<ChatAttachment> loaded = <ChatAttachment>[];

  @override
  Future<AttachmentLoadResult> load(
    ChatAttachment attachment, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async {
    loaded.add(attachment);
    final pending = gate;
    if (pending != null) await pending.future;
    if (throws) throw StateError('读取器炸了');
    return queue.isEmpty ? result : queue.removeAt(0);
  }
}

/// 让事件循环把挂起的微任务跑完（控制器内部有 `unawaited` 的异步路径）。
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

List<LlmEvent> _say(String text) => <LlmEvent>[TextDelta(text), const Done()];

void main() {
  late ScriptedLlmClient llm;
  late _FakePayloadLoader loader;
  late InMemoryChatHistorySource history;

  setUp(() {
    llm = ScriptedLlmClient(responses: <List<LlmEvent>>[_say('好')]);
    loader = _FakePayloadLoader();
    history = InMemoryChatHistorySource();
  });

  ProviderContainer makeContainer({String? key = 'sk-test'}) {
    final container = ProviderContainer(
      overrides: [
        llmClientProvider.overrideWithValue(llm),
        keyStoreProvider.overrideWithValue(FakeKeyStore(key)),
        attachmentPayloadProvider.overrideWithValue(loader),
        chatHistoryProvider.overrideWithValue(history),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  ChatEntry userEntry(ProviderContainer container, [int index = 0]) {
    return container
        .read(chatControllerProvider)
        .entries
        .where((ChatEntry entry) => entry.role == ChatRole.user)
        .elementAt(index);
  }

  group('发送当轮的 user 内容', () {
    test('文本类附件：原话在前，「【附件：文件名】」开头的正文接在后面', () async {
      loader.result = _textPayload();
      final container = makeContainer();
      final controller = container.read(chatControllerProvider.notifier);

      final target = controller.send('帮我看看这个文件', attachment: _textAttachment);
      await _settle();

      expect(target, isNull);
      expect(llm.callCount, 1);
      final user = llm.requests.single.messages.last;
      expect(user.role, 'user');
      expect(user.content, '帮我看看这个文件\n\n【附件：notes.md】\n第一行正文');
      expect(user.images, isEmpty);
      expect(loader.loaded, <ChatAttachment>[_textAttachment]);

      final entry = userEntry(container);
      expect(entry.text, '帮我看看这个文件', reason: '条目只存原话');
      expect(entry.attachment, _textAttachment, reason: '条目存附件元数据');
      expect(entry.status, ChatStatus.done);
    });

    test('原话为空 + 文本附件：条目存占位，内容只有正文', () async {
      loader.result = _textPayload();
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('', attachment: _textAttachment);
      await _settle();

      expect(llm.requests.single.messages.last.content, '【附件：notes.md】\n第一行正文');
      expect(userEntry(container).text, '[附件：notes.md]');
    });

    test('图片：以 images 字段携带，文字部分是原话', () async {
      loader.result = _imagePayload();
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('这张图里写了什么', attachment: _imageAttachment);
      await _settle();

      final user = llm.requests.single.messages.last;
      expect(user.content, '这张图里写了什么');
      expect(user.images, <String>[_dataUrl]);
    });

    test('原话为空 + 图片：条目与文字部分都是占位', () async {
      loader.result = _imagePayload();
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('', attachment: _imageAttachment);
      await _settle();

      expect(llm.requests.single.messages.last.content, '[附件：IMG_1.jpg]');
      expect(llm.requests.single.messages.last.images, <String>[_dataUrl]);
      expect(userEntry(container).text, '[附件：IMG_1.jpg]');
    });

    test('PDF 丢页说明接在内容末尾', () async {
      loader.result = const AttachmentLoadResult.loaded(
        AttachmentPayload(
          text: '',
          images: <String>[_dataUrl],
          notes: <String>['（这份 PDF 共 12 页，只附上了前 8 页。）'],
        ),
      );
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('总结一下', attachment: _textAttachment);
      await _settle();

      final user = llm.requests.single.messages.last;
      expect(user.content, '总结一下\n\n（这份 PDF 共 12 页，只附上了前 8 页。）');
      expect(user.images, <String>[_dataUrl]);
    });
  });

  group('历史回放与发送判定', () {
    test('后续轮次回放历史不再携带 images，也不再重读附件', () async {
      llm.responses.addAll(<List<LlmEvent>>[_say('好'), _say('再说一遍')]);
      final container = makeContainer();
      final controller = container.read(chatControllerProvider.notifier);

      controller.send('看看这张图', attachment: _imageAttachment);
      await _settle();
      controller.send('再说一遍');
      await _settle();

      expect(llm.requests, hasLength(2));
      final replayed = llm.requests[1].messages
          .where((ChatMessage message) => message.role == 'user')
          .toList();
      expect(replayed, hasLength(2));
      expect(replayed.first.content, '看看这张图');
      expect(replayed.first.images, isEmpty, reason: '回放历史不带图片');
      expect(loader.loaded, hasLength(1), reason: '附件只在发送当轮读一次');
    });

    test('后续轮次也带附件：回放的前一轮不沾上本轮的图片与正文', () async {
      llm.responses.addAll(<List<LlmEvent>>[_say('好'), _say('看完了')]);
      loader.queue.addAll(<AttachmentLoadResult>[
        _imagePayload(),
        _textPayload(),
      ]);
      final container = makeContainer();
      final controller = container.read(chatControllerProvider.notifier);

      controller.send('看看这张图', attachment: _imageAttachment);
      await _settle();
      controller.send('帮我看看这个文件', attachment: _textAttachment);
      await _settle();

      expect(llm.requests, hasLength(2));
      final users = llm.requests[1].messages
          .where((ChatMessage message) => message.role == 'user')
          .toList();
      expect(users, hasLength(2));
      // 前一轮：只有原话（没有图片，也不拼本轮的附件正文）。
      expect(users.first.content, '看看这张图');
      expect(users.first.images, isEmpty);
      // 本轮：原话 + 本轮附件的正文。
      expect(users.last.content, '帮我看看这个文件\n\n【附件：notes.md】\n第一行正文');
      expect(users.last.images, isEmpty);
      // agent 那一轮照常回放。
      final agent = llm.requests[1].messages
          .where((ChatMessage message) => message.role == 'assistant')
          .toList();
      expect(agent.single.content, '好');
      expect(loader.loaded, <ChatAttachment>[
        _imageAttachment,
        _textAttachment,
      ]);
    });

    test('带附件时不识别本地导航指令，按普通消息发送', () async {
      final container = makeContainer();
      final controller = container.read(chatControllerProvider.notifier);

      // 对照：不带附件时同一句话被识别为导航指令，不进消息流。
      expect(controller.send('请打开，数据中心！'), isNotNull);
      expect(container.read(chatControllerProvider).entries, isEmpty);

      expect(
        controller.send('请打开，数据中心！', attachment: _imageAttachment),
        isNull,
      );
      await _settle();
      expect(userEntry(container).text, '请打开，数据中心！');
      expect(llm.callCount, 1);
    });

    test('原话与附件内容都为空 → 不发送：就地标失败、零请求、不降级', () async {
      loader.result = const AttachmentLoadResult.loaded(
        AttachmentPayload(text: '', images: <String>[], notes: <String>[]),
      );
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('', attachment: _imageAttachment);
      await _settle();

      final entry = userEntry(container);
      expect(entry.status, ChatStatus.failed);
      expect(entry.errorKind, 'attachment');
      expect(entry.reason, ChatCopy.attachmentNothingToSend);
      expect(llm.callCount, 0);
      expect(container.read(connectivityProvider), AgentAvailability.normal);
      expect(container.read(chatControllerProvider).processing, isFalse);
    });

    test('不带附件时空白仍然不可发送', () async {
      final container = makeContainer();
      expect(
        container.read(chatControllerProvider.notifier).send('   '),
        isNull,
      );
      expect(container.read(chatControllerProvider).entries, isEmpty);
      expect(llm.callCount, 0);
    });
  });

  group('附件读不出来', () {
    test('就地标失败 + 附件原因；不走规则兜底、不驱动降级；重试时重读', () async {
      loader.result = const AttachmentLoadResult.failed(
        AttachmentFailure(
          code: AttachmentErrorCode.ioFailed,
          message: ChatCopy.attachmentFileMissing,
        ),
      );
      final container = makeContainer();
      final controller = container.read(chatControllerProvider.notifier);

      controller.send('看看', attachment: _imageAttachment);
      await _settle();

      final entry = userEntry(container);
      expect(entry.status, ChatStatus.failed);
      expect(entry.errorKind, 'attachment');
      expect(entry.reason, ChatCopy.attachmentFileMissing);
      expect(llm.callCount, 0, reason: '请求根本没发出');
      expect(container.read(connectivityProvider), AgentAvailability.normal);
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((ChatEntry item) => item.role == ChatRole.agent),
        isEmpty,
        reason: '规则兜底不接管',
      );

      // 缓存文件回来了 → 点「重试」重新读附件并发送。
      loader.result = _imagePayload();
      controller.retry(entry.id);
      await _settle();

      expect(loader.loaded, hasLength(2));
      expect(llm.callCount, 1);
      expect(userEntry(container).status, ChatStatus.done);
      expect(llm.requests.single.messages.last.images, <String>[_dataUrl]);
    });

    test('读取器自己抛异常 → 同样按附件失败处理，不误报成模型故障', () async {
      loader.throws = true;
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('看看', attachment: _imageAttachment);
      await _settle();

      final entry = userEntry(container);
      expect(entry.status, ChatStatus.failed);
      expect(entry.errorKind, 'attachment');
      expect(entry.reason, ChatCopy.attachmentFailed);
      expect(llm.callCount, 0);
      expect(container.read(connectivityProvider), AgentAvailability.normal);
      expect(
        container
            .read(chatControllerProvider)
            .entries
            .where((ChatEntry item) => item.role == ChatRole.agent),
        isEmpty,
      );

      // 读取器恢复后重试 → 正常发出。
      loader
        ..throws = false
        ..result = _imagePayload();
      container.read(chatControllerProvider.notifier).retry(entry.id);
      await _settle();
      expect(llm.callCount, 1);
      expect(llm.requests.single.messages.last.images, <String>[_dataUrl]);
      expect(userEntry(container).status, ChatStatus.done);
    });

    test('附件消息 LLM 失败 → 规则兜底不接管：如实说明没处理，不落库', () async {
      llm.responses
        ..clear()
        ..add(<LlmEvent>[const Fail(LlmError.network)]);
      loader.result = _textPayload();
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('记一笔午餐 35', attachment: _textAttachment);
      await _settle();

      final entry = userEntry(container);
      expect(entry.status, ChatStatus.failed);
      expect(entry.errorKind, 'network');
      final replies = container
          .read(chatControllerProvider)
          .entries
          .where((ChatEntry item) => item.role == ChatRole.agent)
          .map((ChatEntry item) => item.text)
          .toList();
      expect(replies, hasLength(1));
      expect(replies.single, contains(ChatCopy.attachmentRuleFallback));
      final ledger = container.read(toolServicesProvider).ledger;
      expect(await ledger.list(), isEmpty, reason: '不拿原话去猜指令、不落库');
      expect(container.read(connectivityProvider), AgentAvailability.offline);
    });

    test('附件读成功后模型真失败（Unknown）→ 照常报告降级', () async {
      llm.responses
        ..clear()
        ..add(<LlmEvent>[const Fail(LlmError.unknown)]);
      loader.result = _imagePayload();
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('看看', attachment: _imageAttachment);
      await _settle();

      expect(llm.callCount, 1);
      expect(userEntry(container).status, ChatStatus.failed);
      expect(
        container.read(connectivityProvider),
        AgentAvailability.llmDegraded,
      );
    });

    test('读取在途时用户放弃 → 不留失败记录；之后的真故障照常降级', () async {
      loader
        ..gate = Completer<void>()
        ..result = const AttachmentLoadResult.failed(
          AttachmentFailure(
            code: AttachmentErrorCode.ioFailed,
            message: ChatCopy.attachmentFileMissing,
          ),
        );
      final container = makeContainer();
      final controller = container.read(chatControllerProvider.notifier);

      controller.send('看看', attachment: _imageAttachment);
      final entryId = userEntry(container).id;
      controller.abandon(entryId);
      await _settle();
      expect(userEntry(container).status, ChatStatus.abandoned);

      // 放行在途读取：这条已被放弃 → 登记与否都不该影响后面的消息。
      loader.gate!.complete();
      await _settle();
      expect(userEntry(container).status, ChatStatus.abandoned);
      expect(userEntry(container).reason, isNull);

      // 之后一条普通消息遇到真故障（Unknown）→ 必须照常驱动降级状态机。
      llm.responses
        ..clear()
        ..add(<LlmEvent>[const Fail(LlmError.unknown)]);
      controller.send('你好');
      await _settle();
      expect(llm.callCount, 1);
      expect(
        container.read(connectivityProvider),
        AgentAvailability.llmDegraded,
      );
    });
  });

  group('规则模式（没配密钥）', () {
    test('如实说明读不了附件：零请求、消息标完成', () async {
      final container = makeContainer(key: null);
      container
          .read(chatControllerProvider.notifier)
          .send('', attachment: _imageAttachment);
      await _settle();

      expect(llm.callCount, 0);
      expect(loader.loaded, isEmpty);
      final state = container.read(chatControllerProvider);
      expect(state.entries.first.status, ChatStatus.done);
      expect(state.entries.last.text, ChatCopy.attachmentRuleMode);
    });
  });

  group('历史持久化', () {
    test('只存原话 + 附件元数据：不存正文，agent 条目不带附件', () async {
      loader.result = _textPayload();
      final container = makeContainer();
      container
          .read(chatControllerProvider.notifier)
          .send('帮我看看这个文件', attachment: _textAttachment);
      await _settle();

      final page = await history.loadOlder();
      final stored = page.entries.first;
      expect(stored.role, 'user');
      expect(stored.text, '帮我看看这个文件');
      expect(stored.attachment, _textAttachment.toJson());
      expect(
        jsonEncode(<Object?>[stored.text, stored.attachment]),
        isNot(contains('第一行正文')),
        reason: '历史里不存附件正文',
      );
      expect(page.entries.last.attachment, isNull);
    });

    test('重启回载：条目带回附件元数据', () async {
      loader.result = _imagePayload();
      makeContainer()
          .read(chatControllerProvider.notifier)
          .send('看看这张图', attachment: _imageAttachment);
      await _settle();

      final restarted = makeContainer();
      await restarted.read(chatControllerProvider.notifier).initHistory();
      await _settle();

      final entry = restarted
          .read(chatControllerProvider)
          .entries
          .firstWhere((ChatEntry item) => item.role == ChatRole.user);
      expect(entry.text, '看看这张图');
      expect(entry.attachment, _imageAttachment);
    });
  });
}
