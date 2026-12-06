// ============================================================================
// test/chat/chat_composer_attachment_test.dart —— 输入区附件条（**界面层**）
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 5 条
//       + 测试条目「附件条渲染、移除、空文本可发送、替换、在途置灰、失败提示、
//         发送后清空、语音直发带附件」。
//
// 【替身】附件通道经 `attachmentChannelProvider` 注入假的通道（可挂闸模拟
//        「原生在途」）——**不依赖真实 MethodChannel**；附件路径指向不存在的
//        文件（缩略图退回类型图标），唯一的真文件是一张 1×1 PNG，只断言
//        「显示了缩略图控件」，**不依赖真实图片解码**。
//
// 【页面侧的模拟】`onSend` 的函数类型不变 → 附件经新增的可选回调
//        `onAttachmentChanged` 交给页面；本文件用一个最小的页面替身记住
//        「发送那一刻手里的待发送附件」（`sentWith`）。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/ai/llm_client.dart'
    hide Auth, BadResponse, HttpOther, Network, NoKey, Timeout, Unknown;
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/capsule_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:material_ui/material_ui.dart';

import 'voice_fakes.dart';

/// 一张 1×1 的 PNG（缩略图文件在的场景用；不断言解码结果）。
const String _png1x1 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

const String _missingDir = '/nonexistent/cch-attachment-test';

ChatAttachment _image({String name = 'IMG_1.jpg', String? path}) {
  return ChatAttachment(
    kind: AttachmentKind.image,
    name: name,
    bytes: 1536 * 1024,
    path: path ?? '$_missingDir/IMG_1.jpg',
    width: 1568,
    height: 1176,
  );
}

const ChatAttachment _pdf = ChatAttachment(
  kind: AttachmentKind.pdf,
  name: '合同.pdf',
  bytes: 245 * 1024,
  pages: <AttachmentPage>[
    AttachmentPage(path: '$_missingDir/p0.jpg', width: 904, height: 1280),
  ],
  totalPages: 3,
);

const ChatAttachment _text = ChatAttachment(
  kind: AttachmentKind.text,
  name: 'notes.md',
  bytes: 512,
  path: '$_missingDir/notes.txt',
);

const ChatAttachment _docx = ChatAttachment(
  kind: AttachmentKind.docx,
  name: '记录.docx',
  bytes: 2048,
  path: '$_missingDir/record.txt',
);

/// 「文件超过 20MB」的失败结果（提示行优先级用例共用）。
const AttachmentPickResult _tooLarge = AttachmentPickResult.failed(
  AttachmentFailure(
    code: AttachmentErrorCode.tooLarge,
    message: ChatCopy.attachmentTooLarge,
  ),
);

/// 假的附件通道（经 Provider 注入；可挂闸模拟原生在途；可抛异常）。
class _FakeChannel implements AttachmentChannel {
  /// 拍照的结果脚本（按调用次序取用；用尽 = 用户取消）。
  final List<AttachmentPickResult> photos = <AttachmentPickResult>[];

  /// 选文件的结果脚本（按调用次序取用；用尽 = 用户取消）。
  final List<AttachmentPickResult> files = <AttachmentPickResult>[];

  /// 挂起闸：设置后调用一直等到放行（模拟原生在途）。
  Completer<void>? gate;

  /// 设置后拍照直接抛异常（契约外的通道实装）。
  Object? photoError;

  /// 拍照调用次数。
  int photoCalls = 0;

  /// 选文件调用次数。
  int fileCalls = 0;

  @override
  Future<AttachmentPickResult> takePhoto() {
    photoCalls += 1;
    final error = photoError;
    if (error != null) return Future<AttachmentPickResult>.error(error);
    return _next(photos);
  }

  @override
  Future<AttachmentPickResult> pickFile() {
    fileCalls += 1;
    return _next(files);
  }

  Future<AttachmentPickResult> _next(List<AttachmentPickResult> script) async {
    final pending = gate;
    if (pending != null) await pending.future;
    return script.isEmpty
        ? const AttachmentPickResult.cancelled()
        : script.removeAt(0);
  }
}

/// 最小的「页面替身」：记住待发送附件，在 onSend 那一刻记下手里是谁。
class _Page {
  /// onSend 收到的 `origin:text`。
  final List<String> sent = <String>[];

  /// 每次 onSend 那一刻页面手里的待发送附件。
  final List<ChatAttachment?> sentWith = <ChatAttachment?>[];

  /// onAttachmentChanged 的回报序列（带上 / 替换 / 清空）。
  final List<ChatAttachment?> reported = <ChatAttachment?>[];

  /// 当前待发送附件（页面侧）。
  ChatAttachment? pending;

  /// 造一个输入区（接上本页面的回调）。
  ChatComposer composer({
    FakeVoiceRecorder? recorder,
    FakeAsrClient? asr,
    AgentAvailability voiceAvailability = AgentAvailability.normal,
  }) {
    return ChatComposer(
      initialText: '',
      voiceAvailability: voiceAvailability,
      voiceRecorder: recorder ?? FakeVoiceRecorder(),
      asrClient: asr ?? FakeAsrClient(text: '记一笔午餐 35'),
      onSend: (String text, DraftOrigin origin) {
        sent.add('$origin:$text');
        sentWith.add(pending);
      },
      onDraftChanged: (String _, DraftOrigin _) {},
      onAttachmentChanged: (ChatAttachment? attachment) {
        reported.add(attachment);
        pending = attachment;
      },
    );
  }
}

/// 包一层主题 + ProviderScope（附件通道与整理器都注入替身）。
Widget _host(Widget child, _FakeChannel channel) {
  return ProviderScope(
    overrides: [
      voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
      attachmentChannelProvider.overrideWithValue(channel),
    ],
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(body: child),
    ),
  );
}

const Key _bar = Key('chat-attachment-bar');
const Key _remove = Key('chat-attachment-remove');
const Key _replace = Key('chat-attachment-replace');
const Key _camera = Key('chat-camera-button');
const Key _attach = Key('chat-attach-button');
const Key _send = Key('chat-send-button');
const Key _capsule = Key('chat-capsule');
const Key _thumb = Key('attachment-thumb');
const Key _typeIcon = Key('attachment-type-icon');

/// 按住语音区域 500ms 后松手，等待语音直发完成。
Future<void> _releaseVoice(WidgetTester tester) async {
  final gesture = await tester.startGesture(
    tester.getCenter(find.byKey(const Key('chat-input'))),
  );
  await tester.pump(kVoiceHoldDelay);
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

/// 拍一张（走假通道的 photos 脚本）。
Future<void> _takePhoto(WidgetTester tester) async {
  await tester.tap(find.byKey(_camera));
  await tester.pumpAndSettle();
}

/// 选一个文件（走假通道的 files 脚本）。
Future<void> _pickFile(WidgetTester tester) async {
  await tester.tap(find.byKey(_attach));
  await tester.pumpAndSettle();
}

/// 临时 SnackBar 的反馈（没有反馈 = 空串），输入框下不保留提示行。
String _feedbackText(WidgetTester tester) {
  expect(find.byKey(const Key('chat-voice-hint')), findsNothing);
  final finder = find.byType(SnackBar);
  if (finder.evaluate().isEmpty) return '';
  return tester
          .widget<Text>(
            find.descendant(of: finder, matching: find.byType(Text)),
          )
          .data ??
      '';
}

/// 某个钮当前是否可点（InkWell.onTap 为空 = 置灰）。
bool _tappable(WidgetTester tester, Key key) {
  return tester.widget<InkWell>(find.byKey(key)).onTap != null;
}

void main() {
  late _FakeChannel channel;
  late _Page page;

  setUp(() {
    channel = _FakeChannel();
    page = _Page();
  });

  Future<_FakeChannel> pump(WidgetTester tester) async {
    await tester.pumpWidget(_host(page.composer(), channel));
    await tester.pumpAndSettle();
    return channel;
  }

  group('附件条 · 渲染', () {
    testWidgets('320dp与2倍字号：出网说明自然换行完整显示，移除仍可操作', (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      channel.photos.add(AttachmentPickResult.attached(_image()));
      await tester.pumpWidget(
        _host(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: page.composer(),
          ),
          channel,
        ),
      );
      await tester.pumpAndSettle();
      await _takePhoto(tester);
      final detail = tester.widget<Text>(
        find.byKey(const Key('chat-attachment-detail')),
      );
      expect(detail.maxLines, isNull);
      expect(detail.overflow, isNot(TextOverflow.ellipsis));
      expect(detail.data, contains('随问题发送给你配置的 AI 服务'));
      expect(
        tester.getSize(find.byKey(const Key('chat-attachment-detail'))).height,
        greaterThan(36),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(_remove));
      await tester.pumpAndSettle();
      expect(find.byKey(_bar), findsNothing);
    });

    testWidgets('拍照得到图片 → 胶囊上方显示附件条：文件名 + 大小 + 移除钮', (tester) async {
      final image = _image();
      channel.photos.add(AttachmentPickResult.attached(image));
      await pump(tester);
      expect(find.byKey(_bar), findsNothing);

      await _takePhoto(tester);

      expect(channel.photoCalls, 1);
      expect(find.byKey(_bar), findsOneWidget);
      // 方向 C：附件条 = 白卡（card）+ r-sm 圆角 + sh1 卡上小件投影（AD-046 §五）。
      final barDecoration =
          tester.widget<Container>(find.byKey(_bar)).decoration!
              as BoxDecoration;
      expect(barDecoration.color, AppTokens.light.color('card'));
      expect(
        barDecoration.borderRadius,
        BorderRadius.all(AppTokens.light.radius('r-sm')),
      );
      expect(barDecoration.boxShadow, AppTokens.light.shadow('sh1'));
      expect(find.text('IMG_1.jpg'), findsOneWidget);
      // 方向 C 副标：{类型计数} · {大小} · 出网口径（ChatCopy.attachmentEgressNote）。
      expect(find.text('1 张图片 · 1.5 MB · 随问题发送给你配置的 AI 服务'), findsOneWidget);
      expect(find.byKey(_remove), findsOneWidget);
      expect(page.reported, <ChatAttachment?>[image]);
      // 附件条在胶囊上方。
      expect(
        tester.getTopLeft(find.byKey(_bar)).dy,
        lessThan(tester.getTopLeft(find.byKey(_capsule)).dy),
      );
    });

    testWidgets('文本为空也显示发送钮（加号让位）', (tester) async {
      channel.photos.add(AttachmentPickResult.attached(_image()));
      await pump(tester);
      expect(find.byKey(_send), findsNothing);
      expect(find.byKey(_attach), findsOneWidget);

      await _takePhoto(tester);

      expect(find.byKey(_send), findsOneWidget);
      expect(find.byKey(_attach), findsNothing);
    });

    testWidgets('缓存文件不在 → 缩略图位退回类型图标；PDF 显示页数，文本显示大小', (tester) async {
      channel.files.addAll(<AttachmentPickResult>[
        const AttachmentPickResult.attached(_pdf),
        const AttachmentPickResult.attached(_text),
      ]);
      await pump(tester);

      await _pickFile(tester);
      expect(find.byKey(_typeIcon), findsOneWidget);
      expect(find.byKey(_thumb), findsNothing);
      expect(find.text('合同.pdf'), findsOneWidget);
      expect(
        find.text('1 份 PDF · 3 页 · 245 KB · 随问题发送给你配置的 AI 服务'),
        findsOneWidget,
      );

      // 点附件条 = 重新选文件（替换）。
      await tester.tap(find.byKey(_replace));
      await tester.pumpAndSettle();
      expect(find.byKey(_typeIcon), findsOneWidget);
      expect(find.text('notes.md'), findsOneWidget);
      expect(find.text('1 个文本 · 512 B · 随问题发送给你配置的 AI 服务'), findsOneWidget);
      expect(find.text('合同.pdf'), findsNothing);
      expect(page.reported, <ChatAttachment?>[_pdf, _text]);
    });

    testWidgets('长 PDF 发送前披露截页，取消或失败保留，替换或移除后同步', (tester) async {
      final pages = List<AttachmentPage>.generate(
        8,
        (index) => AttachmentPage(
          path: '$_missingDir/long-$index.jpg',
          width: 904,
          height: 1280,
        ),
      );
      final longPdf = _pdf.copyWith(
        name: 'long.pdf',
        pages: pages,
        totalPages: 12,
      );
      final fullPdf = longPdf.copyWith(name: 'full.pdf', totalPages: 8);
      channel.files.addAll(<AttachmentPickResult>[
        AttachmentPickResult.attached(longPdf),
        const AttachmentPickResult.cancelled(),
        _tooLarge,
        AttachmentPickResult.attached(fullPdf),
        AttachmentPickResult.attached(longPdf),
      ]);
      await pump(tester);
      await _pickFile(tester);
      const note = '（这份 PDF 共 12 页，只附上了前 8 页。）';
      expect(find.text(note), findsOneWidget);
      expect(page.sent, isEmpty);

      await tester.tap(find.byKey(_replace));
      await tester.pumpAndSettle();
      expect(find.text(note), findsOneWidget);
      expect(find.text('long.pdf'), findsOneWidget);

      await tester.tap(find.byKey(_replace));
      await tester.pumpAndSettle();
      expect(find.text(note), findsOneWidget);
      expect(_feedbackText(tester), ChatCopy.attachmentTooLarge);

      await tester.tap(find.byKey(_replace));
      await tester.pumpAndSettle();
      expect(find.text('full.pdf'), findsOneWidget);
      expect(find.text(note), findsNothing);
      expect(find.byKey(const Key('chat-attachment-note')), findsNothing);

      await tester.tap(find.byKey(_replace));
      await tester.pumpAndSettle();
      expect(find.text(note), findsOneWidget);
      await tester.tap(find.byKey(_remove));
      await tester.pumpAndSettle();
      expect(find.text(note), findsNothing);
      expect(find.byKey(_bar), findsNothing);
      expect(page.sent, isEmpty);
    });

    testWidgets('缩略图文件还在 → 显示图片缩略图（不依赖解码结果）', (tester) async {
      final dir = Directory.systemTemp.createTempSync('cch_attachment_thumb_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/IMG_2.jpg')
        ..writeAsBytesSync(base64Decode(_png1x1));
      final attachment = _image(name: 'IMG_2.jpg', path: file.path);
      channel.photos.add(AttachmentPickResult.attached(attachment));
      await pump(tester);

      await _takePhoto(tester);

      expect(find.byKey(_thumb), findsOneWidget);
      expect(find.byKey(_typeIcon), findsNothing);
      expect(find.text('IMG_2.jpg'), findsOneWidget);
    });

    testWidgets('PDF 首页文件还在 → 显示首页缩略图', (tester) async {
      final dir = Directory.systemTemp.createTempSync('cch_attachment_pdf_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/p0.jpg')
        ..writeAsBytesSync(base64Decode(_png1x1));
      final attachment = _pdf.copyWith(
        pages: <AttachmentPage>[
          AttachmentPage(path: file.path, width: 904, height: 1280),
        ],
      );
      channel.files.add(AttachmentPickResult.attached(attachment));
      await pump(tester);

      await _pickFile(tester);

      expect(find.byKey(_thumb), findsOneWidget);
    });
  });

  group('附件条 · 移除', () {
    testWidgets('移除钮热区不小于 44dp；点击后附件条消失并回报空', (tester) async {
      channel.photos.add(AttachmentPickResult.attached(_image()));
      await pump(tester);
      await _takePhoto(tester);

      final size = tester.getSize(find.byKey(_remove));
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
      expect(find.bySemanticsLabel(ChatCopy.attachmentRemove), findsOneWidget);

      await tester.tap(find.byKey(_remove));
      await tester.pumpAndSettle();

      expect(find.byKey(_bar), findsNothing);
      expect(page.reported, <ChatAttachment?>[_image(), null]);
      // 文本为空且没有附件 → 回到「添加文件」。
      expect(find.byKey(_send), findsNothing);
      expect(find.byKey(_attach), findsOneWidget);
    });

    testWidgets('移除后不影响输入框里已有的文字', (tester) async {
      channel.photos.add(AttachmentPickResult.attached(_image()));
      await pump(tester);
      await tester.enterText(find.byKey(const Key('chat-input')), '帮我看看');
      await tester.pumpAndSettle();
      await _takePhoto(tester);

      await tester.tap(find.byKey(_remove));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('chat-input')))
            .controller!
            .text,
        '帮我看看',
      );
      expect(find.byKey(_send), findsOneWidget);
    });
  });

  group('附件 · 替换与取消', () {
    testWidgets('已有附件时再次拍照 → 替换（只有一条附件条）', (tester) async {
      final first = _image();
      final second = _image(name: 'IMG_2.jpg');
      channel.photos.addAll(<AttachmentPickResult>[
        AttachmentPickResult.attached(first),
        AttachmentPickResult.attached(second),
      ]);
      await pump(tester);
      await _takePhoto(tester);
      await _takePhoto(tester);

      expect(find.byKey(_bar), findsOneWidget);
      expect(find.text('IMG_1.jpg'), findsNothing);
      expect(find.text('IMG_2.jpg'), findsOneWidget);
      expect(page.reported, <ChatAttachment?>[first, second]);
      expect(page.pending, second);
    });

    testWidgets('用户取消 → 不提示、不上附件条；原有附件保持不动', (tester) async {
      final image = _image();
      channel.photos.add(AttachmentPickResult.attached(image));
      await pump(tester);
      await _takePhoto(tester);
      final callsBefore = channel.photoCalls;

      // 脚本用尽 = 用户取消。
      await _takePhoto(tester);

      expect(channel.photoCalls, callsBefore + 1);
      expect(find.byKey(_bar), findsOneWidget);
      expect(find.text('IMG_1.jpg'), findsOneWidget);
      expect(_feedbackText(tester), isEmpty);
      expect(page.reported, <ChatAttachment?>[image]);
    });
  });

  group('附件 · 原生在途', () {
    testWidgets('在途期间相机钮与加号禁用且不增加底部提示行', (tester) async {
      channel
        ..gate = Completer<void>()
        ..photos.add(AttachmentPickResult.attached(_image()));
      await pump(tester);
      expect(_tappable(tester, _camera), isTrue);
      expect(_tappable(tester, _attach), isTrue);

      await tester.tap(find.byKey(_camera));
      await tester.pump();

      // 置灰：不可点（不只靠颜色）。
      expect(_tappable(tester, _camera), isFalse);
      expect(_tappable(tester, _attach), isFalse);
      expect(_feedbackText(tester), isEmpty);
      // ⚠️ C2：胶囊钮 = 24 栅格线性图标（LineIcon），置灰走 faint 令牌
      //   （chat_composer._capsuleAction），不再是旧 Material Icon。
      expect(
        tester
            .widget<LineIcon>(
              find.descendant(
                of: find.byKey(_camera),
                matching: find.byType(LineIcon),
              ),
            )
            .color,
        AppTokens.light.color('faint'),
      );
      // 点了也不发起调用。
      await tester.tap(find.byKey(_attach));
      await tester.tap(find.byKey(_camera));
      await tester.pump();
      expect(channel.fileCalls, 0);
      expect(channel.photoCalls, 1);
      expect(find.byKey(_bar), findsNothing);

      // 原生回来 → 恢复可点、附件上条。
      channel.gate!.complete();
      await tester.pumpAndSettle();
      expect(_tappable(tester, _camera), isTrue);
      expect(find.byKey(_bar), findsOneWidget);
      expect(_feedbackText(tester), isEmpty);
    });

    testWidgets('已有附件时在途：附件条保持，更换入口同样不可点', (tester) async {
      channel.photos.add(AttachmentPickResult.attached(_image()));
      await pump(tester);
      await _takePhoto(tester);
      expect(_tappable(tester, _replace), isTrue);

      channel
        ..gate = Completer<void>()
        ..photos.add(AttachmentPickResult.attached(_image(name: 'IMG_2.jpg')));
      await tester.tap(find.byKey(_camera));
      await tester.pump();

      expect(_tappable(tester, _replace), isFalse);
      expect(_tappable(tester, _camera), isFalse);
      expect(find.text('IMG_1.jpg'), findsOneWidget);

      channel.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('IMG_2.jpg'), findsOneWidget);
    });
  });

  group('附件 · 失败提示', () {
    testWidgets('失败 → 临时SnackBar给可读原因；无底部提示行；不上附件条', (tester) async {
      channel.photos.add(
        const AttachmentPickResult.failed(
          AttachmentFailure(
            code: AttachmentErrorCode.tooLarge,
            message: ChatCopy.attachmentTooLarge,
          ),
        ),
      );
      await pump(tester);

      await _takePhoto(tester);

      expect(find.text(ChatCopy.attachmentTooLarge), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(ChatCopy.attachmentTooLarge),
        ),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byKey(_bar), findsNothing);
      expect(page.reported, isEmpty);
      expect(_tappable(tester, _camera), isTrue, reason: '失败后恢复可点');
    });

    testWidgets('超时 → 超时文案', (tester) async {
      channel.files.add(
        AttachmentPickResult.failed(
          attachmentFailureOf(AttachmentErrorCode.timeout),
        ),
      );
      await pump(tester);

      await _pickFile(tester);

      expect(_feedbackText(tester), ChatCopy.attachmentTimeout);
      expect(find.byKey(_bar), findsNothing);
    });

    testWidgets('通道实装抛了异常 → 也只提示一句，输入区不崩', (tester) async {
      channel.photoError = StateError('boom');
      await pump(tester);

      await _takePhoto(tester);

      expect(_feedbackText(tester), ChatCopy.attachmentFailed);
      expect(find.byKey(const Key('chat-input')), findsOneWidget);
      expect(_tappable(tester, _camera), isTrue);
    });

    testWidgets('失败不清掉已有附件', (tester) async {
      final image = _image();
      channel.photos.addAll(<AttachmentPickResult>[
        AttachmentPickResult.attached(image),
        AttachmentPickResult.failed(
          attachmentFailureOf(AttachmentErrorCode.ioFailed),
        ),
      ]);
      await pump(tester);
      await _takePhoto(tester);
      await _takePhoto(tester);

      expect(_feedbackText(tester), ChatCopy.attachmentIoFailed);
      expect(find.byKey(_bar), findsOneWidget);
      expect(find.text('IMG_1.jpg'), findsOneWidget);
      expect(page.reported, <ChatAttachment?>[image]);
    });

    // 附件失败通过临时反馈可见，不受当前语音可用性影响。

    testWidgets('输入框已有手打文字：拍照失败显示附件失败原因，不是语音置灰文案', (tester) async {
      channel.photos.add(_tooLarge);
      await pump(tester);
      await tester.enterText(find.byKey(const Key('chat-input')), '帮我看看');
      await tester.pumpAndSettle();
      expect(_feedbackText(tester), isEmpty, reason: '手打稿不增加底部常驻提示');

      await _takePhoto(tester);

      expect(channel.photoCalls, 1);
      expect(_feedbackText(tester), ChatCopy.attachmentTooLarge);
      expect(find.text(ChatCopy.attachmentTooLarge), findsOneWidget);
      expect(
        find.text(ChatCopy.voiceBlockedHandTyped),
        findsNothing,
        reason: '语音置灰说明给附件失败原因让位',
      );
      expect(find.byKey(_bar), findsNothing);
      expect(_tappable(tester, _camera), isTrue, reason: '失败后恢复可点');
    });

    testWidgets('未配置 key：选文件失败显示附件失败原因，不是语音置灰文案', (tester) async {
      channel.files.add(_tooLarge);
      final composer = page.composer(
        voiceAvailability: AgentAvailability.noKey,
      );
      await tester.pumpWidget(_host(composer, channel));
      await tester.pumpAndSettle();
      expect(_feedbackText(tester), isEmpty, reason: '未尝试录音时不显示反馈');

      await _pickFile(tester);

      expect(channel.fileCalls, 1);
      expect(_feedbackText(tester), ChatCopy.attachmentTooLarge);
      expect(find.text(ChatCopy.attachmentTooLarge), findsOneWidget);
      expect(
        find.text(ChatCopy.voiceBlockedNoKey),
        findsNothing,
        reason: '语音置灰说明给附件失败原因让位',
      );
      expect(find.byKey(_bar), findsNothing);
    });

    testWidgets('离线：拍照在途与失败原因都照常显示，不是语音置灰文案', (tester) async {
      channel
        ..gate = Completer<void>()
        ..photos.add(_tooLarge);
      final composer = page.composer(
        voiceAvailability: AgentAvailability.offline,
      );
      await tester.pumpWidget(_host(composer, channel));
      await tester.pumpAndSettle();
      expect(_feedbackText(tester), isEmpty, reason: '离线不增加底部常驻提示');

      await tester.tap(find.byKey(_camera));
      await tester.pump();

      // 在途：按钮置灰，原因照常说明（置灰不只靠颜色）。
      expect(_tappable(tester, _camera), isFalse);
      expect(_feedbackText(tester), isEmpty);
      expect(
        find.text(ChatCopy.voiceBlockedOffline),
        findsNothing,
        reason: '在途说明不被语音置灰文案顶替',
      );

      channel.gate!.complete();
      await tester.pumpAndSettle();

      expect(channel.photoCalls, 1);
      expect(_feedbackText(tester), ChatCopy.attachmentTooLarge);
      expect(
        find.text(ChatCopy.voiceBlockedOffline),
        findsNothing,
        reason: '语音置灰说明给附件失败原因让位',
      );
      expect(_tappable(tester, _camera), isTrue, reason: '失败后恢复可点');
    });
  });

  group('附件 · 发送', () {
    testWidgets('文本为空 + 有附件 → 可发送；发送后清空附件', (tester) async {
      final image = _image();
      channel.photos.add(AttachmentPickResult.attached(image));
      await pump(tester);
      await _takePhoto(tester);

      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();

      expect(page.sent, <String>['${DraftOrigin.none}:']);
      expect(page.sentWith, <ChatAttachment?>[image]);
      expect(find.byKey(_bar), findsNothing);
      expect(page.pending, isNull);
      expect(page.reported, <ChatAttachment?>[image, null]);
      expect(find.byKey(_send), findsNothing);
      expect(find.byKey(_attach), findsOneWidget);
    });

    testWidgets('文字 + 附件 → 发送原话，附件随发送清空', (tester) async {
      final image = _image();
      channel.photos.add(AttachmentPickResult.attached(image));
      await pump(tester);
      await _takePhoto(tester);
      await tester.enterText(find.byKey(const Key('chat-input')), '帮我看看');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();

      expect(page.sent, <String>['${DraftOrigin.handTyped}:帮我看看']);
      expect(page.sentWith, <ChatAttachment?>[image]);
      expect(find.byKey(_bar), findsNothing);
    });

    testWidgets('语音直发同样带上待发送附件，发完清空', (tester) async {
      final image = _image();
      channel.photos.add(AttachmentPickResult.attached(image));
      await pump(tester);
      await _takePhoto(tester);
      expect(find.byKey(_bar), findsOneWidget);

      await _releaseVoice(tester);

      expect(page.sent, <String>['${DraftOrigin.voice}:记一笔午餐 35']);
      expect(page.sentWith, <ChatAttachment?>[image]);
      expect(find.byKey(_bar), findsNothing);
      expect(page.pending, isNull);
      expect(page.reported, <ChatAttachment?>[image, null]);
    });

    testWidgets('语音稿命中「打开设置」但带着附件：照常发送且无成功提示残留', (tester) async {
      // 页面在带附件时不识别导航指令（按普通消息发送）→ 这稿确实发了消息，
      // 输入区不能因为文本像导航命令就不提示「已整理并发送」。
      channel.files.add(const AttachmentPickResult.attached(_text));
      await tester.pumpWidget(
        _host(page.composer(asr: FakeAsrClient(text: '打开设置')), channel),
      );
      await tester.pumpAndSettle();
      await _pickFile(tester);
      expect(find.byKey(_bar), findsOneWidget);

      await _releaseVoice(tester);

      expect(page.sent, <String>['${DraftOrigin.voice}:打开设置']);
      expect(page.sentWith, <ChatAttachment?>[
        _text,
      ], reason: '带附件 → 页面不识别导航指令，按普通消息发送');
      expect(find.byKey(_bar), findsNothing);
      expect(_feedbackText(tester), isEmpty);
    });
  });

  group('纯规则', () {
    test('右槽：文本为空但带了附件 → 发送', () {
      expect(resolveRightSlot(hasText: false), CapsuleRightSlot.attach);
      expect(
        resolveRightSlot(hasText: false, hasAttachment: true),
        CapsuleRightSlot.send,
      );
      expect(
        resolveRightSlot(hasText: true, hasAttachment: true),
        CapsuleRightSlot.send,
      );
    });

    test('可发送：有附件时空白可发；超限规则不变', () {
      expect(
        evaluateComposer(text: '', voiceAvailable: false).canSend,
        isFalse,
      );
      expect(
        evaluateComposer(
          text: '',
          voiceAvailable: false,
          hasAttachment: true,
        ).canSend,
        isTrue,
      );
      expect(
        evaluateComposer(
          text: '   ',
          voiceAvailable: false,
          hasAttachment: true,
        ).canSend,
        isTrue,
      );
      expect(
        evaluateComposer(
          text: 'a' * (kMaxInputChars + 1),
          voiceAvailable: false,
          hasAttachment: true,
        ).canSend,
        isFalse,
      );
    });

    test('副标题：类型计数 · 大小或页数 · 出网口径（方向 C）', () {
      expect(attachmentSubtitle(_image()), '1 张图片 · 1.5 MB · 随问题发送给你配置的 AI 服务');
      expect(
        attachmentSubtitle(_pdf),
        '1 份 PDF · 3 页 · 245 KB · 随问题发送给你配置的 AI 服务',
      );
      expect(attachmentSubtitle(_text), '1 个文本 · 512 B · 随问题发送给你配置的 AI 服务');
      expect(attachmentTypeCountLabel(_image()), '1 张图片');
      expect(attachmentTypeCountLabel(_pdf), '1 份 PDF');
      expect(attachmentTypeCountLabel(_text), '1 个文本');
      expect(attachmentTypeCountLabel(_docx), '1 个文档');
      expect(attachmentSizeLabel(0), '0 B');
      expect(attachmentSizeLabel(1024), '1 KB');
      expect(attachmentSizeLabel(12345), '12.1 KB');
      expect(attachmentSizeLabel(20 * 1024 * 1024), '20 MB');
    });

    test('缩略图路径：图片本身 / PDF 首页 / 文本类没有', () {
      expect(attachmentThumbPath(_image()), '$_missingDir/IMG_1.jpg');
      expect(attachmentThumbPath(_pdf), '$_missingDir/p0.jpg');
      expect(attachmentThumbPath(_text), isNull);
      expect(
        attachmentThumbPath(_pdf.copyWith(pages: const <AttachmentPage>[])),
        isNull,
      );
      expect(attachmentThumbFileExists(_image()), isFalse);
    });

    test('占位与页数读法逐字一致', () {
      expect(ChatCopy.attachmentPlaceholder('合同.pdf'), '[附件：合同.pdf]');
      expect(ChatCopy.attachmentPagesLabel(3), '3 页');
    });
  });

  testWidgets('不传 onAttachmentChanged 时附件照样能带上、能发送（可选回调）', (tester) async {
    var sends = 0;
    channel.photos.add(AttachmentPickResult.attached(_image()));
    await tester.pumpWidget(
      _host(
        ChatComposer(
          initialText: '',
          voiceAvailability: AgentAvailability.normal,
          voiceRecorder: FakeVoiceRecorder(),
          asrClient: FakeAsrClient(),
          onSend: (String _, DraftOrigin _) => sends++,
          onDraftChanged: (String _, DraftOrigin _) {},
        ),
        channel,
      ),
    );
    await tester.pumpAndSettle();
    await _takePhoto(tester);
    expect(find.byKey(_bar), findsOneWidget);

    await tester.tap(find.byKey(_send));
    await tester.pumpAndSettle();

    expect(sends, 1);
    expect(find.byKey(_bar), findsNothing);
  });
}
