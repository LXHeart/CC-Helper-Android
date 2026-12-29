import 'package:cc_helper_app/settings/settings_store.dart'
    show cloudAsrProvider;
// ============================================================================
// test/chat/chat_page_attachment_test.dart —— 对话页**接缝**的附件用例
// ----------------------------------------------------------------------------
// 依据：契约「多附件（9 图 + 3 文件）」测试条目
//       「发送链路与附件条用例」——页面侧「待发送附件」的交接。
//
// 【为什么单列一个文件】
//   `chat_composer_attachment_test.dart` 用页面替身 `_Page` 重写了
//   `ChatPage._pendingAttachment` 的交接：输入区与控制器各自的用例都通过，
//   并不能证明**真实对话页**把附件从 `onAttachmentChanged` 交到了
//   `ChatController.send(attachments:)`。这里经真实 `CcHelperApp()`（对话页为根
//   路由）走完整链路，只把外围换成替身：
//   · 附件通道 → 假通道（`attachmentChannelProvider`）；
//   · 附件读取器 → 假读取器（`attachmentPayloadProvider`，记下收到的附件）；
//   · 模型 → 脚本客户端（零出网）。
//
// 【删掉被测逻辑时的预期失败】
//   · 删掉 `chat_page.dart` `_onSend` 里的 `attachments: attachments`，或不再给
//     `_pendingAttachments` 赋值 → 读取器收不到附件、请求不带图、条目没有附件；
//   · 页面对「移除附件」的空回报不处理（只记非空）→ 移除后再发送仍带图。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/attachment_payload.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/settings/model_pool.dart';

import '../support/attachment_model_pool.dart';

import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:flutter/widgets.dart' show Key, ValueKey, Widget;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/mocks.dart';
import 'voice_fakes.dart';

const Key _camera = Key('chat-camera-button');
const Key _attach = Key('chat-attach-button');
const Key _input = Key('chat-input');

Finder _keyWithPrefix(String prefix) {
  return find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith(prefix);
  });
}

final Finder _bar = _keyWithPrefix('chat-attachment-bar-');
final Finder _remove = _keyWithPrefix('chat-attachment-remove-');

const String _typed = '帮我看看';
const String _voiceText = '记一笔午餐 35';
const String _dataUrl = 'data:image/jpeg;base64,AAAA';

/// 假通道交出的图片（缓存文件不存在 → 附件条退回类型图标，不依赖图片解码）。
const ChatAttachment _image = ChatAttachment(
  kind: AttachmentKind.image,
  name: 'IMG_1.jpg',
  bytes: 1536 * 1024,
  path: '/nonexistent/cch-attachment-test/IMG_1.jpg',
  width: 1568,
  height: 1176,
);

/// 一段「纯文本回复」脚本。
final List<LlmEvent> _plainReply = <LlmEvent>[
  const TextDelta('收到。'),
  const Done(),
];

/// 假的附件通道：拍照按脚本出结果，用尽 = 用户取消；选文件一律取消。
class _FakeChannel implements AttachmentChannel {
  final List<AttachmentPickResult> photos = <AttachmentPickResult>[];

  @override
  Future<AttachmentPickResult> takePhoto() async {
    return photos.isEmpty
        ? const AttachmentPickResult.cancelled()
        : photos.removeAt(0);
  }

  @override
  Future<AttachmentPickResult> pickImages(int limit) async {
    return const AttachmentPickResult.cancelled();
  }

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  }) async {
    return const AttachmentPickResult.cancelled();
  }
}

/// 假的附件读取器：记下收到的附件，一律回一张图。
class _FakePayloadLoader extends AttachmentPayloadLoader {
  final List<ChatAttachment> loaded = <ChatAttachment>[];

  @override
  Future<AttachmentLoadResult> loadAll(
    List<ChatAttachment> attachments, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async {
    if (attachments.isEmpty) {
      return const AttachmentLoadResult.loaded(
        AttachmentPayload(text: '', images: <String>[], notes: <String>[]),
      );
    }
    final texts = <String>[];
    final images = <String>[];
    final notes = <String>[];
    for (final attachment in attachments) {
      final result = await load(
        attachment,
        textLimit: textLimit,
        imageBudgetBytes: imageBudgetBytes,
      );
      final failure = result.failure;
      if (failure != null) return AttachmentLoadResult.failed(failure);
      final payload = result.payload!;
      if (payload.text.isNotEmpty) texts.add(payload.text);
      images.addAll(payload.images);
      notes.addAll(payload.notes);
    }
    return AttachmentLoadResult.loaded(
      AttachmentPayload(text: texts.join('\n\n'), images: images, notes: notes),
    );
  }

  @override
  Future<AttachmentLoadResult> load(
    ChatAttachment attachment, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async {
    loaded.add(attachment);
    return const AttachmentLoadResult.loaded(
      AttachmentPayload(
        text: '',
        images: <String>[_dataUrl],
        notes: <String>[],
      ),
    );
  }
}

/// 一次用例里的替身与页面容器。
class _Rig {
  const _Rig({
    required this.llm,
    required this.channel,
    required this.loader,
    required this.container,
    this.recorder,
  });

  final ScriptedLlmClient llm;
  final _FakeChannel channel;
  final _FakePayloadLoader loader;
  final ProviderContainer container;
  final FakeVoiceRecorder? recorder;
}

/// 整个应用（对话页为根路由）。
Widget _app(List<Override> overrides) {
  return ProviderScope(overrides: overrides, child: const CcHelperApp());
}

/// 启动真实应用并挂好替身，返回替身与对话页所在容器。
Future<_Rig> _pumpApp(WidgetTester tester, {bool voice = false}) async {
  final llm = ScriptedLlmClient(responses: <List<LlmEvent>>[_plainReply]);
  final channel = _FakeChannel();
  final loader = _FakePayloadLoader();
  final overrides = <Override>[
    modelPoolProvider.overrideWith(AttachmentModelPool.new),
    llmClientProvider.overrideWithValue(llm),
    keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
    chatHistoryProvider.overrideWithValue(InMemoryChatHistorySource()),
    attachmentChannelProvider.overrideWithValue(channel),
    attachmentPayloadProvider.overrideWithValue(loader),
    attachmentCacheDirectoryProvider.overrideWithValue(
      () async => Directory.systemTemp,
    ),
  ];
  FakeVoiceRecorder? recorder;
  if (voice) {
    recorder = FakeVoiceRecorder();
    overrides.addAll(<Override>[
      voiceRecorderProvider.overrideWithValue(recorder),
      cloudAsrProvider.overrideWithValue(true),
      asrClientProvider.overrideWithValue(FakeAsrClient(text: _voiceText)),
      voicePolisherProvider.overrideWithValue(
        FakeVoicePolisher(text: _voiceText),
      ),
    ]);
  }
  await tester.pumpWidget(_app(overrides));
  await tester.pumpAndSettle();
  return _Rig(
    llm: llm,
    channel: channel,
    loader: loader,
    recorder: recorder,
    container: ProviderScope.containerOf(tester.element(find.byType(ChatPage))),
  );
}

/// 点相机钮拍一张（走假通道）。
Future<void> _takePhoto(WidgetTester tester) async {
  expect(find.byKey(_camera).hitTestable(), findsOneWidget, reason: '前提：相机钮可点');
  await tester.tap(find.byKey(_camera));
  await tester.pumpAndSettle();
  final use = find.byKey(const Key('camera-preview-use'));
  if (use.evaluate().isNotEmpty) {
    await tester.tap(use);
    await tester.pumpAndSettle();
  }
}

/// 等模型被调用（发送 → 排队 → 现读附件 → 发请求都是异步路径），再等界面落定。
Future<void> _waitForSend(WidgetTester tester, ScriptedLlmClient llm) async {
  for (var i = 0; i < 100 && llm.callCount == 0; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await tester.pumpAndSettle();
}

/// 按住语音区域 500ms 后松手，等待语音直发完成。
Future<void> _releaseVoice(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(_input)),
  );
  await tester.pump(kVoiceHoldDelay);
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

/// 唯一一条满足 [predicate] 的用户条目。
///
/// ⚠️ 冷启动时对话页自己的前台扫描 / 简报闸会先写入条目，所以按条件定位，
///    不假设用户条目只有一条。
ChatEntry _userEntryWhere(
  ProviderContainer container,
  bool Function(ChatEntry entry) predicate,
) {
  final matches = container
      .read(chatControllerProvider)
      .entries
      .where(
        (ChatEntry entry) => entry.role == ChatRole.user && predicate(entry),
      );
  expect(matches, hasLength(1), reason: '匹配的用户条目恰好一条');
  return matches.first;
}

/// 文本为 [text] 的用户条目（必须恰好一条）。
ChatEntry _userEntry(ProviderContainer container, String text) =>
    _userEntryWhere(container, (ChatEntry entry) => entry.text == text);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // 长按语音会打一次 `HapticFeedback`（`flutter/platform`）；测试环境没有原生
    // 实现，统一回空成功，免得平台通道的异常混进本文件的断言。
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async => null,
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('对话页 · 待发送附件的交接（手打）', () {
    testWidgets('文字 + 拍照附件点发送 → 请求带图、条目存附件元数据、附件条清空', (tester) async {
      final rig = await _pumpApp(tester);
      rig.channel.photos.add(AttachmentPickResult.attached(_image));
      await _takePhoto(tester);
      expect(_bar, findsOneWidget, reason: '前提：附件已上条');

      await tester.enterText(find.byKey(_input), _typed);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_input));
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await _waitForSend(tester, rig.llm);

      expect(rig.llm.callCount, 1, reason: '前提：模型恰好被调用一次');
      final user = rig.llm.requests.single.messages.last;
      expect(user.role, 'user');
      expect(user.content, _typed);
      expect(user.images, <String>[_dataUrl], reason: '页面把附件交给了控制器');
      expect(rig.loader.loaded, <ChatAttachment>[_image], reason: '读的是附件条上那一张');
      final entry = _userEntry(rig.container, _typed);
      expect(entry.attachments.single, _image, reason: '条目存附件元数据');
      expect(entry.source, RecordSource.chat, reason: '手打发送记 chat');
      expect(_bar, findsNothing, reason: '发送后附件条清空');
      expect(find.byKey(_attach), findsOneWidget, reason: '文本与附件都清空后回到「添加文件」');
    });

    testWidgets('只拍了照、没打字也能点发送：条目存占位，请求同样带图', (tester) async {
      final rig = await _pumpApp(tester);
      rig.channel.photos.add(AttachmentPickResult.attached(_image));
      await _takePhoto(tester);
      expect(find.byKey(_attach), findsOneWidget, reason: '右槽始终提供附件入口');

      await tester.tap(find.byKey(_input));
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await _waitForSend(tester, rig.llm);

      expect(rig.llm.callCount, 1, reason: '空文本 + 附件必须发得出去');
      final user = rig.llm.requests.single.messages.last;
      // 占位文案的具体措辞（带不带文件名）归控制器用例管；这里只钉「是占位、不是空串」。
      expect(user.content, startsWith('[附件：'), reason: '原话为空 → 占位文案');
      expect(user.content, endsWith(']'), reason: '占位文案完整闭合');
      expect(user.images, <String>[_dataUrl]);
      expect(rig.loader.loaded, <ChatAttachment>[_image]);
      final entry = _userEntryWhere(
        rig.container,
        (ChatEntry entry) => entry.text.startsWith('[附件：'),
      );
      expect(entry.attachments.single, _image);
      expect(_bar, findsNothing, reason: '发送后附件条清空');
    });

    testWidgets('移除附件后再发送：请求不带图、不读附件、条目没有附件', (tester) async {
      final rig = await _pumpApp(tester);
      rig.channel.photos.add(AttachmentPickResult.attached(_image));
      await _takePhoto(tester);

      await tester.tap(_remove);
      await tester.pumpAndSettle();
      expect(_bar, findsNothing, reason: '前提：附件条已移除');

      await tester.enterText(find.byKey(_input), _typed);
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await _waitForSend(tester, rig.llm);

      expect(rig.llm.callCount, 1);
      final user = rig.llm.requests.single.messages.last;
      expect(user.content, _typed);
      expect(user.images, isEmpty, reason: '页面已随「移除」清掉待发送附件');
      expect(rig.loader.loaded, isEmpty, reason: '没有附件就不读附件');
      expect(_userEntry(rig.container, _typed).attachments, isEmpty);
    });
  });

  group('对话页 · 待发送附件的交接（语音直发）', () {
    testWidgets('按住说话带上附件条上的附件：请求带图，来源记 voice', (tester) async {
      final rig = await _pumpApp(tester, voice: true);
      rig.channel.photos.add(AttachmentPickResult.attached(_image));
      await _takePhoto(tester);
      expect(_bar, findsOneWidget, reason: '前提：附件已上条');

      await _releaseVoice(tester);
      expect(rig.recorder!.startCalls, 1, reason: '前提：长按确实启动了录音');
      await _waitForSend(tester, rig.llm);

      expect(rig.llm.callCount, 1);
      final user = rig.llm.requests.single.messages.last;
      expect(user.content, _voiceText);
      expect(user.images, <String>[_dataUrl], reason: '语音直发：页面同样把附件交给控制器');
      expect(rig.loader.loaded, <ChatAttachment>[_image]);
      final entry = _userEntry(rig.container, _voiceText);
      expect(entry.attachments.single, _image);
      expect(entry.source, RecordSource.voice, reason: '语音直发记 voice');
      expect(_bar, findsNothing, reason: '发完清空附件条');
    });
  });
}
