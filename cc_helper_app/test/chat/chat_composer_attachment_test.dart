// ============================================================================
// test/chat/chat_composer_attachment_test.dart —— 输入区多附件（**界面层**）
// ----------------------------------------------------------------------------
// 依据：契约「多附件（9 图 + 3 文件）」Dart 设计第 5 条
//       + 测试条目「附件条渲染、追加、逐项移除、配额、部分失败、在途置灰、
//         空文本可发送、发送后整批清空、语音直发带附件」。
//
// 【替身】附件通道经 `attachmentChannelProvider` 注入假的通道（可挂闸模拟
//        「原生在途」）——**不依赖真实 MethodChannel**；附件路径指向不存在的
//        文件（缩略图退回类型图标），唯一的真文件是一张 1×1 PNG，只断言
//        「显示了缩略图控件」，**不依赖真实图片解码**。
//
// 【页面侧的模拟】`onSend` 的函数类型不变 → 附件经 `onAttachmentChanged`
//        以列表交给页面；本文件用一个最小的页面替身记住「发送那一刻手里的
//        待发送附件列表」（`sentWith`）。
// ============================================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/ai/llm_client.dart'
    hide Auth, BadResponse, HttpOther, Network, NoKey, Timeout, Unknown;
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_album.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/attachment_payload.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/capsule_state.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:material_ui/material_ui.dart';

import '../support/attachment_model_pool.dart';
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

AttachmentPickResult _batch(List<ChatAttachment> attachments) {
  return AttachmentPickResult.batch(<AttachmentPickItem>[
    for (final attachment in attachments)
      AttachmentPickItem.attached(attachment),
  ]);
}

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

  /// 相册的结果脚本（按调用次序取用；用尽 = 用户取消）。
  final List<AttachmentPickResult> images = <AttachmentPickResult>[];

  /// 选文件的结果脚本（按调用次序取用；用尽 = 用户取消）。
  final List<AttachmentPickResult> files = <AttachmentPickResult>[];

  /// 挂起闸：设置后调用一直等到放行（模拟原生在途）。
  Completer<void>? gate;

  /// 设置后拍照直接抛异常（契约外的通道实装）。
  Object? photoError;

  int photoCalls = 0;
  int imageCalls = 0;
  int fileCalls = 0;

  int? lastImageLimit;
  int? lastFileLimit;
  int? lastFileImageLimit;

  @override
  Future<AttachmentPickResult> takePhoto() {
    photoCalls += 1;
    final error = photoError;
    if (error != null) return Future<AttachmentPickResult>.error(error);
    return _next(photos);
  }

  @override
  Future<AttachmentPickResult> pickImages(int limit) {
    imageCalls += 1;
    lastImageLimit = limit;
    return _next(images);
  }

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  }) {
    fileCalls += 1;
    lastFileLimit = limit;
    lastFileImageLimit = imageLimit;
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

/// 假的本机相册通道（面板最近照片与相册页都经 Provider 注入它）。
class _FakeAlbumChannel implements AttachmentAlbumChannel {
  PhotoAccessStatus status = PhotoAccessStatus.granted;
  PhotoAccessStatus requestedStatus = PhotoAccessStatus.granted;
  List<DevicePhoto> photos = <DevicePhoto>[];
  Object? queryError;
  Map<int, ChatAttachment> processedById = <int, ChatAttachment>{};
  AttachmentPickResult processResult = const AttachmentPickResult.cancelled();
  int photoAccessCalls = 0;
  int requestCalls = 0;
  int queryCalls = 0;
  int processCalls = 0;
  List<int>? processedIds;
  int? lastProcessLimit;

  @override
  Future<PhotoAccessStatus> photoAccess() async {
    photoAccessCalls += 1;
    return status;
  }

  @override
  Future<PhotoAccessStatus> requestPhotoAccess() async {
    requestCalls += 1;
    status = requestedStatus;
    return status;
  }

  @override
  Future<DevicePhotoPage> queryPhotos({
    int offset = 0,
    int limit = 60,
    AlbumCursor? before,
  }) async {
    queryCalls += 1;
    final error = queryError;
    if (error != null) throw error;
    final page = offset == 0
        ? photos.take(limit).toList(growable: false)
        : const <DevicePhoto>[];
    return DevicePhotoPage(
      photos: page,
      hasMore: false,
      nextOffset: offset + page.length,
    );
  }

  @override
  Future<AttachmentPickResult> processPhotos(
    List<int> ids, {
    int limit = kMaxChatImages,
  }) async {
    processCalls += 1;
    processedIds = List<int>.of(ids);
    lastProcessLimit = limit;
    if (processedById.isNotEmpty) {
      final items = <AttachmentPickItem>[
        for (final id in ids)
          if (processedById[id] case final attachment?)
            AttachmentPickItem.attached(attachment),
      ];
      if (items.isNotEmpty) return AttachmentPickResult.batch(items);
    }
    return processResult;
  }
}

/// 最小的「页面替身」：记住待发送附件列表，在 onSend 那一刻记下手里是谁。
class _Page {
  /// onSend 收到的 `origin:text`。
  final List<String> sent = <String>[];

  /// 每次 onSend 那一刻页面手里的待发送附件列表。
  final List<List<ChatAttachment>> sentWith = <List<ChatAttachment>>[];

  /// onAttachmentChanged 的回报序列（带上 / 追加 / 清空）。
  final List<List<ChatAttachment>> reported = <List<ChatAttachment>>[];

  /// 当前待发送附件（页面侧）。
  List<ChatAttachment> pending = const <ChatAttachment>[];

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
      onAttachmentChanged: (List<ChatAttachment> attachments) {
        final snapshot = List<ChatAttachment>.unmodifiable(attachments);
        reported.add(snapshot);
        pending = snapshot;
      },
    );
  }
}

/// 包一层主题 + ProviderScope（附件通道与整理器都注入替身）。
Widget _host(
  Widget child,
  _FakeChannel channel, {
  _FakeAlbumChannel? album,
  AttachmentPayloadLoader? payloadLoader,
  Future<Directory> Function()? cacheDirectory,
}) {
  return ProviderScope(
    overrides: [
      modelPoolProvider.overrideWith(AttachmentModelPool.new),
      voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
      attachmentChannelProvider.overrideWithValue(channel),
      attachmentAlbumProvider.overrideWithValue(album ?? _FakeAlbumChannel()),
      if (payloadLoader != null)
        attachmentPayloadProvider.overrideWithValue(payloadLoader),
      if (cacheDirectory != null)
        attachmentCacheDirectoryProvider.overrideWithValue(cacheDirectory),
    ],
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(body: child),
    ),
  );
}

const Key _camera = Key('chat-camera-button');
const Key _attach = Key('chat-attach-button');
const Key _send = Key('chat-send-button');
const Key _capsule = Key('chat-capsule');
const Key _thumb = Key('attachment-thumb');
const Key _typeIcon = Key('attachment-type-icon');
const Key _input = Key('chat-input');

Finder _keyWithPrefix(String prefix) {
  return find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith(prefix);
  });
}

final Finder _bars = _keyWithPrefix('chat-attachment-bar-');
final Finder _names = _keyWithPrefix('chat-attachment-name-');
final Finder _details = _keyWithPrefix('chat-attachment-detail-');
final Finder _notes = _keyWithPrefix('chat-attachment-note-');
final Finder _removes = _keyWithPrefix('chat-attachment-remove-');

Key _barKey(int id) => Key('chat-attachment-bar-a$id');

Finder _imageSemantics(String name) {
  return find.bySemanticsLabel(RegExp('^图片 ${RegExp.escape(name)}'));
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

/// 拍一张（走假通道的 photos 脚本）。
Future<void> _takePhoto(WidgetTester tester) async {
  await tester.tap(find.byKey(_camera));
  await tester.pumpAndSettle();
  final use = find.byKey(const Key('camera-preview-use'));
  if (use.evaluate().isNotEmpty) {
    await tester.tap(use);
    await tester.pumpAndSettle();
  }
}

/// 选文件（走假通道的 files 脚本）。
Future<void> _pickFiles(WidgetTester tester) async {
  await tester.tap(find.byKey(_attach));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('attachment-action-file')));
  await tester.pumpAndSettle();
}

/// 把横向缩略条拖到最右端（懒加载列表只会构建可见项）。
Future<void> _scrollStripToEnd(WidgetTester tester) async {
  await tester.drag(
    find.byKey(const Key('chat-attachment-strip')),
    const Offset(-4000, 0),
  );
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

String _nameAt(WidgetTester tester, int index) {
  return tester.widget<Text>(_names.at(index)).data ?? '';
}

String _detailAt(WidgetTester tester, int index) {
  return tester.widget<Text>(_details.at(index)).data ?? '';
}

void main() {
  late _FakeChannel channel;
  late _FakeAlbumChannel album;
  late _Page page;

  setUp(() {
    channel = _FakeChannel();
    album = _FakeAlbumChannel();
    page = _Page();
  });

  Future<_FakeChannel> pump(WidgetTester tester) async {
    // 多附件用例会同时挂出多张附件卡；给足高度，避免把布局溢出混进断言。
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(page.composer(), channel, album: album));
    await tester.pumpAndSettle();
    return channel;
  }

  group('附件条 · 渲染', () {
    testWidgets('320dp与2倍字号：出网说明自然换行完整显示，移除仍可操作', (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      channel.photos.add(_batch(<ChatAttachment>[_image()]));
      await tester.pumpWidget(
        _host(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: page.composer(),
          ),
          channel,
          album: album,
        ),
      );
      await tester.pumpAndSettle();
      await _takePhoto(tester);
      final note = tester.widget<Text>(
        find.byKey(const Key('chat-attachment-egress-note')),
      );
      expect(note.maxLines, isNull);
      expect(note.overflow, isNot(TextOverflow.ellipsis));
      expect(note.data, contains('随问题发送给你配置的 AI 服务'));
      expect(
        tester
            .getSize(find.byKey(const Key('chat-attachment-egress-note')))
            .height,
        greaterThan(36),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(_removes);
      await tester.pumpAndSettle();
      expect(_bars, findsNothing);
    });

    testWidgets('320dp与2倍字号：文件卡与失败卡动态加高，不溢出且移除可点', (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      channel.files.add(
        AttachmentPickResult.batch(<AttachmentPickItem>[
          const AttachmentPickItem.attached(_text),
          const AttachmentPickItem.failed(
            AttachmentFailure(
              code: AttachmentErrorCode.tooLarge,
              message: ChatCopy.attachmentTooLarge,
              name: '超大文件.pdf',
            ),
          ),
        ]),
      );
      await tester.pumpWidget(
        _host(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: page.composer(),
          ),
          channel,
          album: album,
        ),
      );
      await tester.pumpAndSettle();
      await _pickFiles(tester);

      expect(_bars, findsNWidgets(2));
      expect(tester.takeException(), isNull);
      final removeSize = tester.getSize(
        find.byKey(const Key('chat-attachment-remove-a1')),
      );
      expect(removeSize.width, greaterThanOrEqualTo(44));
      expect(removeSize.height, greaterThanOrEqualTo(44));
      await tester.tap(find.byKey(const Key('chat-attachment-remove-a1')));
      await tester.pumpAndSettle();
      expect(_bars, findsOneWidget);
      expect(find.byKey(_barKey(1)), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('拍照得到图片 → 胶囊上方显示缩略格、出网说明与移除钮', (tester) async {
      final image = _image();
      channel.photos.add(_batch(<ChatAttachment>[image]));
      await pump(tester);
      expect(_bars, findsNothing);

      await _takePhoto(tester);

      expect(channel.photoCalls, 1);
      expect(_bars, findsOneWidget);
      expect(_imageSemantics('IMG_1.jpg'), findsOneWidget);
      expect(
        find.byKey(const Key('chat-attachment-egress-note')),
        findsOneWidget,
      );
      expect(find.text(ChatCopy.attachmentEgressNote), findsOneWidget);
      expect(_removes, findsOneWidget);
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[image],
      ]);
      // 缩略条在胶囊上方。
      expect(
        tester
            .getTopLeft(find.byKey(const Key('chat-attachment-strip-wrap')))
            .dy,
        lessThan(tester.getTopLeft(find.byKey(_capsule)).dy),
      );
    });

    testWidgets('文本为空带附件时保留加号并显示发送钮', (tester) async {
      channel.photos.add(_batch(<ChatAttachment>[_image()]));
      await pump(tester);
      expect(find.byKey(_attach), findsOneWidget);
      expect(find.byKey(_send), findsNothing);

      await _takePhoto(tester);

      expect(find.byKey(_attach), findsOneWidget);
      expect(find.byKey(_send), findsOneWidget);
      expect(_tappable(tester, _send), isTrue);
    });

    testWidgets('文件卡显示名称 + 类型/页数/大小；PDF 截页说明与文件卡样式正确', (tester) async {
      final dir = Directory.systemTemp.createTempSync('cch_composer_files_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final pageFile = File('${dir.path}/p0.jpg')
        ..writeAsBytesSync(base64Decode(_png1x1));
      final textFile = File('${dir.path}/notes.txt')
        ..writeAsStringSync('hello');
      final pdf = _pdf.copyWith(
        pages: <AttachmentPage>[
          AttachmentPage(path: pageFile.path, width: 904, height: 1280),
        ],
      );
      final textAttachment = _text.copyWith(path: textFile.path);
      channel.files.add(_batch(<ChatAttachment>[pdf, textAttachment]));
      await pump(tester);

      await _pickFiles(tester);
      expect(_bars, findsNWidgets(2));
      expect(find.byKey(_thumb), findsNothing);
      expect(_nameAt(tester, 0), '合同.pdf');
      expect(_detailAt(tester, 0), '仅前 1 页');
      expect(find.text(attachmentPagesDroppedNote(3, 1)), findsOneWidget);
      expect(_nameAt(tester, 1), 'notes.md');
      expect(_detailAt(tester, 1), '文本 · 512 B');
      final fileTile = tester.widget<Container>(find.byKey(_barKey(1)));
      final decoration = fileTile.decoration! as BoxDecoration;
      expect(decoration.color, AppTokens.light.color('card'));
      expect(
        decoration.borderRadius,
        BorderRadius.all(AppTokens.light.radius('r-md')),
      );
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[pdf, textAttachment],
      ]);
    });

    testWidgets('长 PDF 发送前披露截页；取消或失败保留，追加与逐项移除后同步', (tester) async {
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
        _batch(<ChatAttachment>[longPdf]),
        const AttachmentPickResult.cancelled(),
        _tooLarge,
        _batch(<ChatAttachment>[fullPdf]),
      ]);
      await pump(tester);
      await _pickFiles(tester);
      const note = '（这份 PDF 共 12 页，只附上了前 8 页。）';
      expect(find.text(note), findsOneWidget);
      expect(page.sent, isEmpty);

      // 取消：原有附件与截页说明保持。
      await _pickFiles(tester);
      expect(find.text('long.pdf'), findsOneWidget);
      expect(find.text(note), findsOneWidget);

      // 整体失败：原有附件与截页说明保持，并有失败反馈。
      await _pickFiles(tester);
      expect(find.text('long.pdf'), findsOneWidget);
      expect(find.text(note), findsOneWidget);
      expect(_feedbackText(tester), ChatCopy.attachmentTooLarge);

      // 追加完整 PDF：两张卡都在，只有长 PDF 有截页说明。
      await _pickFiles(tester);
      expect(_bars, findsNWidgets(2));
      expect(find.text('full.pdf'), findsOneWidget);
      expect(_notes, findsOneWidget);
      expect(find.text(note), findsOneWidget);

      // 移除第二项（full.pdf）：第一项与说明不受影响。
      await tester.tap(_removes.at(1));
      await tester.pumpAndSettle();
      expect(_bars, findsOneWidget);
      expect(find.text('full.pdf'), findsNothing);
      expect(find.text(note), findsOneWidget);

      // 移除最后一项：说明一并消失。
      await tester.tap(_removes);
      await tester.pumpAndSettle();
      expect(_notes, findsNothing);
      expect(_bars, findsNothing);
      expect(page.sent, isEmpty);
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[longPdf],
        <ChatAttachment>[longPdf, fullPdf],
        <ChatAttachment>[longPdf],
        <ChatAttachment>[],
      ]);
    });

    testWidgets('图片文件还在 → 缩略格显示缓存图片；图片格本身不展示文件名正文', (tester) async {
      final dir = Directory.systemTemp.createTempSync('cch_attachment_thumb_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/IMG_2.jpg')
        ..writeAsBytesSync(base64Decode(_png1x1));
      final attachment = _image(name: 'IMG_2.jpg', path: file.path);
      channel.photos.add(_batch(<ChatAttachment>[attachment]));
      await pump(tester);

      await _takePhoto(tester);

      expect(
        find.descendant(of: _bars, matching: find.byType(Image)),
        findsOneWidget,
      );
      expect(_imageSemantics('IMG_2.jpg'), findsOneWidget);
      expect(find.text('IMG_2.jpg'), findsNothing);
      expect(find.byKey(_thumb), findsNothing);
      expect(find.byKey(_typeIcon), findsNothing);
    });

    testWidgets('PDF 在草稿条里按文件卡显示（名称 + 页数），不用首页缩略图替代', (tester) async {
      final dir = Directory.systemTemp.createTempSync('cch_attachment_pdf_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/p0.jpg')
        ..writeAsBytesSync(base64Decode(_png1x1));
      final attachment = _pdf.copyWith(
        pages: <AttachmentPage>[
          AttachmentPage(path: file.path, width: 904, height: 1280),
        ],
        totalPages: 1,
      );
      channel.files.add(_batch(<ChatAttachment>[attachment]));
      await pump(tester);

      await _pickFiles(tester);

      expect(_nameAt(tester, 0), '合同.pdf');
      expect(_detailAt(tester, 0), 'PDF · 1 页');
      expect(find.byKey(_thumb), findsNothing);
      expect(find.byKey(_barKey(1)), findsOneWidget);
    });
  });

  group('拍照 · 预览与重拍', () {
    testWidgets('拍照先预览，使用后才加入草稿', (tester) async {
      final first = _image();
      channel.photos.add(_batch(<ChatAttachment>[first]));
      await pump(tester);

      await tester.tap(find.byKey(_camera));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('camera-preview-dialog')), findsOneWidget);
      expect(_bars, findsNothing, reason: '预览阶段还没有占用草稿');

      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('camera-preview-dialog')), findsNothing);
      expect(_bars, findsOneWidget);
      expect(_imageSemantics('IMG_1.jpg'), findsOneWidget);
    });

    testWidgets('重拍成功只保留新照片，旧候选不入草稿', (tester) async {
      final first = _image();
      final second = _image(name: 'IMG_2.jpg', path: '$_missingDir/IMG_2.jpg');
      channel.photos.addAll(<AttachmentPickResult>[
        _batch(<ChatAttachment>[first]),
        _batch(<ChatAttachment>[second]),
      ]);
      await pump(tester);

      await tester.tap(find.byKey(_camera));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-retake')));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('camera-preview-dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();

      expect(_bars, findsOneWidget);
      expect(_imageSemantics('IMG_1.jpg'), findsNothing);
      expect(_imageSemantics('IMG_2.jpg'), findsOneWidget);
      expect(page.pending.single.name, 'IMG_2.jpg');
    });

    testWidgets('重拍被系统取消时保留原候选，仍可使用', (tester) async {
      final first = _image();
      channel.photos.add(_batch(<ChatAttachment>[first]));
      await pump(tester);

      await tester.tap(find.byKey(_camera));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-retake')));
      await tester.pumpAndSettle();
      expect(channel.photoCalls, 2, reason: '重拍会再调一次系统相机，取消由通道返回空结果');
      expect(find.byKey(const Key('camera-preview-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();
      expect(page.pending.single.name, 'IMG_1.jpg');
    });

    testWidgets('预览里取消 → 不加附件，也不占用配额', (tester) async {
      channel.photos.add(_batch(<ChatAttachment>[_image()]));
      await pump(tester);
      await tester.tap(find.byKey(_camera));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-cancel')));
      await tester.pumpAndSettle();

      expect(_bars, findsNothing);
      expect(page.pending, isEmpty);
      expect(page.reported, isEmpty);
    });

    testWidgets('八图时取消拍照回八张，成功到九张，满额不再启动相机', (tester) async {
      final eight = <ChatAttachment>[
        for (var index = 0; index < 8; index += 1)
          _image(name: 'IMG_$index.jpg', path: '$_missingDir/IMG_$index.jpg'),
      ];
      channel.photos.add(_batch(eight));
      await pump(tester);
      await _takePhoto(tester);
      expect(_bars, findsNWidgets(8));

      await tester.tap(find.byKey(_camera));
      await tester.pumpAndSettle();
      expect(_bars, findsNWidgets(8), reason: '系统相机取消，仍是八张');
      expect(channel.photoCalls, 2);

      channel.photos.add(_batch(<ChatAttachment>[_image(name: 'IMG_8.jpg')]));
      await tester.tap(find.byKey(_camera));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();
      expect(_bars, findsNWidgets(9));
      expect(page.pending, hasLength(9));

      await tester.tap(find.byKey(_camera));
      await tester.pumpAndSettle();
      expect(channel.photoCalls, 3, reason: '满九张不再调起系统相机');
      expect(_feedbackText(tester), ChatCopy.attachmentImageQuotaExceeded);
    });
  });

  group('附件条 · 移除', () {
    testWidgets('移除钮热区不小于 44dp；点击后附件条消失并回报空', (tester) async {
      final image = _image();
      channel.photos.add(_batch(<ChatAttachment>[image]));
      await pump(tester);
      await _takePhoto(tester);

      final size = tester.getSize(_removes);
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
      expect(find.bySemanticsLabel(ChatCopy.attachmentRemove), findsOneWidget);

      await tester.tap(_removes);
      await tester.pumpAndSettle();

      expect(_bars, findsNothing);
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[image],
        <ChatAttachment>[],
      ]);
      expect(find.byKey(_attach), findsOneWidget);
      expect(find.byKey(_send), findsNothing);
    });

    testWidgets('移除后不影响输入框里已有的文字', (tester) async {
      channel.photos.add(_batch(<ChatAttachment>[_image()]));
      await pump(tester);
      await tester.enterText(find.byKey(_input), '帮我看看');
      await tester.pumpAndSettle();
      await _takePhoto(tester);

      await tester.tap(_removes);
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(find.byKey(_input)).controller!.text,
        '帮我看看',
      );
    });

    testWidgets('多个附件逐项移除：顺序与草稿编号保持稳定', (tester) async {
      final first = _text.copyWith(name: 'a.md');
      final second = _text.copyWith(name: 'b.md');
      final third = _text.copyWith(name: 'c.md');
      channel.files.add(_batch(<ChatAttachment>[first, second, third]));
      await pump(tester);
      await _pickFiles(tester);
      expect(find.byKey(_barKey(1)), findsOneWidget);
      expect(find.byKey(_barKey(2)), findsOneWidget);
      expect(find.byKey(_barKey(3)), findsOneWidget);

      await tester.tap(_removes.at(1));
      await tester.pumpAndSettle();

      expect(_bars, findsNWidgets(2));
      expect(find.byKey(_barKey(1)), findsOneWidget);
      expect(find.byKey(_barKey(2)), findsNothing);
      expect(find.byKey(_barKey(3)), findsOneWidget);
      expect(_nameAt(tester, 0), 'a.md');
      expect(_nameAt(tester, 1), 'c.md');
      expect(page.reported.last, <ChatAttachment>[first, third]);

      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();
      expect(page.sentWith.single, <ChatAttachment>[first, third]);
    });
  });

  group('多附件 · 追加、配额与部分失败', () {
    testWidgets('已有附件时再次拍照 → 追加（两张都保留，按选择顺序）', (tester) async {
      final first = _image();
      final second = _image(name: 'IMG_2.jpg', path: '$_missingDir/IMG_2.jpg');
      channel.photos.addAll(<AttachmentPickResult>[
        _batch(<ChatAttachment>[first]),
        _batch(<ChatAttachment>[second]),
      ]);
      await pump(tester);
      await _takePhoto(tester);
      await _takePhoto(tester);

      expect(_bars, findsNWidgets(2));
      expect(_imageSemantics('IMG_1.jpg'), findsOneWidget);
      expect(_imageSemantics('IMG_2.jpg'), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(_barKey(1))).dx,
        lessThan(tester.getTopLeft(find.byKey(_barKey(2))).dx),
      );
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[first],
        <ChatAttachment>[first, second],
      ]);
      expect(page.pending, <ChatAttachment>[first, second]);
    });

    testWidgets('9 张图片 + 3 个文件 + 文字可以一起发送', (tester) async {
      final images = <ChatAttachment>[
        for (var index = 0; index < 9; index += 1)
          _image(name: 'IMG_$index.jpg', path: '$_missingDir/IMG_$index.jpg'),
      ];
      final files = <ChatAttachment>[
        for (var index = 0; index < 3; index += 1)
          _text.copyWith(name: 'doc_$index.md'),
      ];
      final all = <ChatAttachment>[...images, ...files];
      channel.files.add(_batch(all));
      await pump(tester);
      await _pickFiles(tester);

      expect(channel.lastFileLimit, kMaxChatFiles);
      expect(channel.lastFileImageLimit, kMaxChatImages);
      expect(page.reported.last, all);
      expect(all, hasLength(12));
      await _scrollStripToEnd(tester);
      expect(find.byKey(_barKey(12)), findsOneWidget);
      expect(find.text('doc_2.md'), findsOneWidget);
      expect(_imageSemantics('IMG_8.jpg'), findsOneWidget);

      await tester.enterText(find.byKey(_input), '一起看看');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();

      expect(page.sent, <String>['${DraftOrigin.handTyped}:一起看看']);
      expect(page.sentWith.single, all);
      expect(_bars, findsNothing);
      expect(page.reported.last, isEmpty);
    });

    testWidgets('超出配额的项目变成失败卡：第 10 张图片、第 4 个文件不占配额', (tester) async {
      final images = <ChatAttachment>[
        for (var index = 0; index < 10; index += 1)
          _image(name: 'IMG_$index.jpg', path: '$_missingDir/IMG_$index.jpg'),
      ];
      channel.photos.add(_batch(images));
      await pump(tester);
      await _takePhoto(tester);

      expect(page.reported.single, hasLength(9));
      expect(
        _feedbackText(tester),
        'IMG_9.jpg：${ChatCopy.attachmentImageQuotaExceeded}',
      );
      await _scrollStripToEnd(tester);
      expect(
        find.descendant(
          of: find.byKey(_barKey(10)),
          matching: find.text('IMG_9.jpg'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(_barKey(10)),
          matching: find.text(ChatCopy.attachmentImageQuotaExceeded),
        ),
        findsOneWidget,
      );

      final files = <ChatAttachment>[
        for (var index = 0; index < 4; index += 1)
          _text.copyWith(name: 'doc_$index.md'),
      ];
      channel.files.add(_batch(files));
      await _pickFiles(tester);

      expect(page.reported.last, hasLength(12));
      await _scrollStripToEnd(tester);
      expect(
        find.descendant(
          of: find.byKey(_barKey(14)),
          matching: find.text('doc_3.md'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(_barKey(14)),
          matching: find.text(ChatCopy.attachmentFileQuotaExceeded),
        ),
        findsOneWidget,
      );
    });

    testWidgets('配额占满后入口给出对应提示且不再调用原生通道', (tester) async {
      final images = <ChatAttachment>[
        for (var index = 0; index < 9; index += 1)
          _image(name: 'IMG_$index.jpg', path: '$_missingDir/IMG_$index.jpg'),
      ];
      final files = <ChatAttachment>[
        for (var index = 0; index < 3; index += 1)
          _text.copyWith(name: 'doc_$index.md'),
      ];
      channel.files.add(_batch(<ChatAttachment>[...images, ...files]));
      await pump(tester);
      await _pickFiles(tester);
      expect(page.reported.last, hasLength(12));

      final photoCalls = channel.photoCalls;
      final fileCalls = channel.fileCalls;
      await tester.tap(find.byKey(_camera));
      await tester.pumpAndSettle();
      expect(_feedbackText(tester), ChatCopy.attachmentImageQuotaExceeded);
      expect(channel.photoCalls, photoCalls);

      await tester.tap(find.byKey(_attach));
      await tester.pumpAndSettle();
      expect(_feedbackText(tester), ChatCopy.attachmentAllQuotasReached);
      expect(channel.fileCalls, fileCalls);
    });

    testWidgets('图片满但文件未满：加号仍可用，并按剩余 0 图 / 3 文件传入配额', (tester) async {
      channel.photos.add(
        _batch(<ChatAttachment>[
          for (var index = 0; index < 9; index += 1)
            _image(name: 'IMG_$index.jpg', path: '$_missingDir/IMG_$index.jpg'),
        ]),
      );
      await pump(tester);
      await _takePhoto(tester);

      await tester.tap(find.byKey(_attach));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chat-attachment-panel')), findsOneWidget);
      await tester.tap(find.byKey(const Key('attachment-action-file')));
      await tester.pumpAndSettle();

      expect(channel.fileCalls, 1);
      expect(channel.lastFileImageLimit, 0);
      expect(channel.lastFileLimit, kMaxChatFiles);
    });

    testWidgets('部分成功 + 部分失败：成功项保留、失败卡原位显示、失败项不占配额', (tester) async {
      final first = _image();
      const second = _text;
      channel.files.add(
        AttachmentPickResult.batch(<AttachmentPickItem>[
          AttachmentPickItem.attached(first),
          const AttachmentPickItem.failed(
            AttachmentFailure(
              code: AttachmentErrorCode.tooLarge,
              message: ChatCopy.attachmentTooLarge,
              name: 'bad.pdf',
            ),
          ),
          const AttachmentPickItem.attached(_text),
        ]),
      );
      await pump(tester);
      await _pickFiles(tester);

      expect(_bars, findsNWidgets(3));
      expect(_imageSemantics('IMG_1.jpg'), findsOneWidget);
      expect(_nameAt(tester, 0), 'bad.pdf');
      expect(_detailAt(tester, 0), ChatCopy.attachmentTooLarge);
      expect(_nameAt(tester, 1), 'notes.md');
      expect(page.reported.single, <ChatAttachment>[first, second]);
      expect(_feedbackText(tester), 'bad.pdf：${ChatCopy.attachmentTooLarge}');

      // 失败项不占文件配额：后面两个文件仍可加入（共 3 个就绪文件）。
      channel.files.add(
        _batch(<ChatAttachment>[
          _text.copyWith(name: 'a.md'),
          _text.copyWith(name: 'b.md'),
        ]),
      );
      await _pickFiles(tester);
      expect(page.reported.last, hasLength(4));
      expect(_bars, findsNWidgets(5));

      // 失败卡也能移除；它不占配额，因此不影响已就绪附件的回报。
      final reportsBefore = page.reported.length;
      await tester.tap(find.byKey(const Key('chat-attachment-remove-a2')));
      await tester.pumpAndSettle();
      expect(_bars, findsNWidgets(4));
      expect(find.text('bad.pdf'), findsNothing);
      expect(page.reported.length, reportsBefore);
      expect(page.reported.last, hasLength(4));
    });

    testWidgets('两文档补拍后混合选文件：按类型呈现配额失败与坏文件，移除归还配额', (tester) async {
      final firstDoc = _text.copyWith(name: 'first.md');
      final secondDoc = _text.copyWith(name: 'second.md');
      final cameraPhoto = _image(name: 'camera.jpg');
      final batchPhoto = _image(name: 'batch.jpg');
      final thirdDoc = _text.copyWith(name: 'third.md');
      final fourthDoc = _text.copyWith(name: 'fourth.md');
      final fifthDoc = _text.copyWith(name: 'fifth.md');
      channel.files.add(_batch(<ChatAttachment>[firstDoc, secondDoc]));
      await pump(tester);
      await _pickFiles(tester);
      expect(_bars, findsNWidgets(2));

      channel.photos.add(_batch(<ChatAttachment>[cameraPhoto]));
      await _takePhoto(tester);
      expect(_bars, findsNWidgets(3));

      channel.files.add(
        AttachmentPickResult.batch(<AttachmentPickItem>[
          AttachmentPickItem.attached(batchPhoto),
          AttachmentPickItem.attached(thirdDoc),
          const AttachmentPickItem.failed(
            AttachmentFailure(
              code: AttachmentErrorCode.ioFailed,
              message: ChatCopy.attachmentIoFailed,
              name: 'bad.bin',
            ),
          ),
          AttachmentPickItem.attached(fourthDoc),
        ]),
      );
      await _pickFiles(tester);

      expect(_bars, findsNWidgets(7));
      expect(find.byKey(const Key('chat-attachment-bar-a4')), findsOneWidget);
      expect(find.byKey(const Key('chat-attachment-bar-a5')), findsOneWidget);
      expect(find.byKey(const Key('chat-attachment-bar-a6')), findsOneWidget);
      expect(find.byKey(const Key('chat-attachment-bar-a7')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(_barKey(6)),
          matching: find.text('bad.bin'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(_barKey(6)),
          matching: find.text(ChatCopy.attachmentIoFailed),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(_barKey(7)),
          matching: find.text('fourth.md'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(_barKey(7)),
          matching: find.text(ChatCopy.attachmentFileQuotaExceeded),
        ),
        findsOneWidget,
      );
      expect(page.reported.last, <ChatAttachment>[
        firstDoc,
        secondDoc,
        cameraPhoto,
        batchPhoto,
        thirdDoc,
      ]);

      await tester.tap(find.byKey(const Key('chat-attachment-remove-a5')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chat-attachment-remove-a4')));
      await tester.pumpAndSettle();
      expect(_bars, findsNWidgets(5));
      expect(page.reported.last, <ChatAttachment>[
        firstDoc,
        secondDoc,
        cameraPhoto,
      ]);

      await _pickFiles(tester);
      expect(channel.fileCalls, 3);
      expect(channel.lastFileLimit, 1, reason: '两文档已占两格');
      expect(channel.lastFileImageLimit, 8, reason: '移除新图后图片配额归还');
      expect(_bars, findsNWidgets(5));

      channel.files.add(_batch(<ChatAttachment>[fifthDoc]));
      await _pickFiles(tester);
      expect(_bars, findsNWidgets(6));
      expect(page.reported.last, <ChatAttachment>[
        firstDoc,
        secondDoc,
        cameraPhoto,
        fifthDoc,
      ]);

      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();
      expect(page.sent, <String>['${DraftOrigin.none}:']);
      expect(page.sentWith.single, <ChatAttachment>[
        firstDoc,
        secondDoc,
        cameraPhoto,
        fifthDoc,
      ]);
      expect(_bars, findsNothing);
      expect(page.pending, isEmpty);
    });

    testWidgets('撤销与失败混杂的批次：按原顺序追加，成功项写回页面', (tester) async {
      final a = _text.copyWith(name: 'a.md');
      final b = _text.copyWith(name: 'b.md');
      final c = _text.copyWith(name: 'c.md');
      channel.files.add(
        AttachmentPickResult.batch(<AttachmentPickItem>[
          const AttachmentPickItem.failed(
            AttachmentFailure(
              code: AttachmentErrorCode.ioFailed,
              message: ChatCopy.attachmentIoFailed,
              name: 'f1.pdf',
            ),
          ),
          AttachmentPickItem.attached(a),
          const AttachmentPickItem.failed(
            AttachmentFailure(
              code: AttachmentErrorCode.ioFailed,
              message: ChatCopy.attachmentIoFailed,
              name: 'f2.pdf',
            ),
          ),
          AttachmentPickItem.attached(b),
          const AttachmentPickItem.failed(
            AttachmentFailure(
              code: AttachmentErrorCode.ioFailed,
              message: ChatCopy.attachmentIoFailed,
              name: 'f3.pdf',
            ),
          ),
          AttachmentPickItem.attached(c),
        ]),
      );
      await pump(tester);
      await _pickFiles(tester);

      // 三个失败项不占文件配额 → 三个成功文件全部接受。
      expect(_bars, findsNWidgets(6));
      expect(page.reported.single, <ChatAttachment>[a, b, c]);
      expect(_nameAt(tester, 0), 'f1.pdf');
      expect(_nameAt(tester, 1), 'a.md');
      expect(_nameAt(tester, 5), 'c.md');
    });

    testWidgets('用户取消 → 不提示、不改变已有附件', (tester) async {
      final image = _image();
      channel.photos.add(_batch(<ChatAttachment>[image]));
      await pump(tester);
      await _takePhoto(tester);
      final callsBefore = channel.photoCalls;

      // 脚本用尽 = 用户取消。
      await _takePhoto(tester);

      expect(channel.photoCalls, callsBefore + 1);
      expect(_bars, findsOneWidget);
      expect(_imageSemantics('IMG_1.jpg'), findsOneWidget);
      expect(_feedbackText(tester), isEmpty);
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[image],
      ]);
    });
  });

  group('附件 · 原生在途', () {
    testWidgets('在途期间相机钮与加号禁用且不增加底部提示行', (tester) async {
      channel
        ..gate = Completer<void>()
        ..photos.add(_batch(<ChatAttachment>[_image()]));
      await pump(tester);
      await tester.enterText(find.byKey(_input), '先写好的草稿');
      await tester.pump();
      expect(_tappable(tester, _camera), isTrue);
      expect(_tappable(tester, _attach), isTrue);
      expect(_tappable(tester, _send), isTrue);

      await tester.tap(find.byKey(_camera));
      await tester.pump();

      expect(_tappable(tester, _camera), isFalse);
      expect(_tappable(tester, _attach), isFalse);
      expect(_tappable(tester, _send), isFalse);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(page.sent, isEmpty, reason: '附件仍在读取时键盘也不能提交草稿');
      expect(
        tester.widget<TextField>(find.byKey(_input)).controller!.text,
        '先写好的草稿',
      );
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
      expect(_bars, findsNothing);

      // 原生回来 → 恢复可点、附件上条。
      channel.gate!.complete();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();
      expect(_tappable(tester, _camera), isTrue);
      expect(_tappable(tester, _send), isTrue);
      expect(_bars, findsOneWidget);
      expect(_feedbackText(tester), isEmpty);
    });

    testWidgets('已有附件时在途：原有附件条保持，入口不可点，返回后追加', (tester) async {
      channel.photos.add(_batch(<ChatAttachment>[_image()]));
      await pump(tester);
      await _takePhoto(tester);

      channel
        ..gate = Completer<void>()
        ..photos.add(
          _batch(<ChatAttachment>[
            _image(name: 'IMG_2.jpg', path: '$_missingDir/IMG_2.jpg'),
          ]),
        );
      await tester.tap(find.byKey(_camera));
      await tester.pump();

      expect(_tappable(tester, _camera), isFalse);
      expect(_tappable(tester, _attach), isFalse);
      expect(find.byKey(_send), findsNothing);
      expect(_imageSemantics('IMG_1.jpg'), findsOneWidget);

      channel.gate!.complete();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();
      expect(_bars, findsNWidgets(2));
      expect(_imageSemantics('IMG_2.jpg'), findsOneWidget);
    });

    testWidgets('选择器返回前输入区已卸载：刚生成的缓存产物仍被清理', (tester) async {
      late Directory cacheRoot;
      late File photo;
      await tester.runAsync(() async {
        cacheRoot = await Directory.systemTemp.createTemp(
          'cch_composer_unmount_',
        );
        final attachments = Directory(
          '${cacheRoot.path}${Platform.pathSeparator}attachments',
        );
        await attachments.create(recursive: true);
        photo = File('${attachments.path}${Platform.pathSeparator}photo.jpg');
        await photo.writeAsString('image');
      });
      addTearDown(() => cacheRoot.delete(recursive: true));
      channel
        ..gate = Completer<void>()
        ..photos.add(_batch(<ChatAttachment>[_image(path: photo.path)]));

      await tester.pumpWidget(
        _host(
          page.composer(),
          channel,
          album: album,
          cacheDirectory: () async => cacheRoot,
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(_camera));
      await tester.pump();
      expect(channel.photoCalls, 1);
      expect(page.reported, isEmpty, reason: '原生还在处理，附件尚未上条');

      await tester.pumpWidget(const SizedBox.shrink());
      channel.gate!.complete();
      var gone = false;
      for (var i = 0; i < 40 && !gone; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
        await tester.runAsync(() async {
          gone = !await photo.exists();
        });
      }
      expect(gone, isTrue, reason: '卸载后返回的附件不能留成孤儿缓存');
    });
  });

  group('附件 · 失败提示', () {
    testWidgets('整体失败 → 临时SnackBar给可读原因；无底部提示行；不上附件条', (tester) async {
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
      expect(_bars, findsNothing);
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

      await _pickFiles(tester);

      expect(_feedbackText(tester), ChatCopy.attachmentTimeout);
      expect(_bars, findsNothing);
    });

    testWidgets('通道实装抛了异常 → 也只提示一句，输入区不崩', (tester) async {
      channel.photoError = StateError('boom');
      await pump(tester);

      await _takePhoto(tester);

      expect(_feedbackText(tester), ChatCopy.attachmentFailed);
      expect(find.byKey(_input), findsOneWidget);
      expect(_tappable(tester, _camera), isTrue);
    });

    testWidgets('整体失败不清掉已有附件', (tester) async {
      final image = _image();
      channel.photos.addAll(<AttachmentPickResult>[
        _batch(<ChatAttachment>[image]),
        AttachmentPickResult.failed(
          attachmentFailureOf(AttachmentErrorCode.ioFailed),
        ),
      ]);
      await pump(tester);
      await _takePhoto(tester);
      await _takePhoto(tester);

      expect(_feedbackText(tester), ChatCopy.attachmentIoFailed);
      expect(_bars, findsOneWidget);
      expect(_imageSemantics('IMG_1.jpg'), findsOneWidget);
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[image],
      ]);
    });

    testWidgets('输入框已有手打文字：拍照失败显示附件失败原因，不是语音置灰文案', (tester) async {
      channel.photos.add(_tooLarge);
      await pump(tester);
      await tester.enterText(find.byKey(_input), '帮我看看');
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
      expect(_bars, findsNothing);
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

      await _pickFiles(tester);

      expect(channel.fileCalls, 1);
      expect(_feedbackText(tester), ChatCopy.attachmentTooLarge);
      expect(find.text(ChatCopy.attachmentTooLarge), findsOneWidget);
      expect(
        find.text(ChatCopy.voiceBlockedNoKey),
        findsNothing,
        reason: '语音置灰说明给附件失败原因让位',
      );
      expect(_bars, findsNothing);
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
      channel.photos.add(_batch(<ChatAttachment>[image]));
      await pump(tester);
      await _takePhoto(tester);

      expect(find.byKey(_attach), findsOneWidget);
      expect(find.byKey(_send), findsOneWidget);
      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();

      expect(page.sent, <String>['${DraftOrigin.none}:']);
      expect(page.sentWith.single, <ChatAttachment>[image]);
      expect(_bars, findsNothing);
      expect(page.pending, isEmpty);
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[image],
        <ChatAttachment>[],
      ]);
      expect(find.byKey(_attach), findsOneWidget);
      expect(find.byKey(_send), findsNothing);
    });

    testWidgets('文字 + 多个附件 → 发送原话，整批随发送清空', (tester) async {
      final image = _image();
      channel.photos.add(_batch(<ChatAttachment>[image, _text]));
      await pump(tester);
      await _takePhoto(tester);
      await tester.enterText(find.byKey(_input), '帮我看看');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();

      expect(page.sent, <String>['${DraftOrigin.handTyped}:帮我看看']);
      expect(page.sentWith.single, <ChatAttachment>[image, _text]);
      expect(_bars, findsNothing);
    });

    testWidgets('键盘发送继续可用，提交后清空草稿', (tester) async {
      await pump(tester);
      await tester.enterText(find.byKey(_input), '键盘发送');
      await tester.pumpAndSettle();
      expect(find.byKey(_send), findsOneWidget);

      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();

      expect(page.sent, <String>['${DraftOrigin.handTyped}:键盘发送']);
      expect(
        tester.widget<TextField>(find.byKey(_input)).controller!.text,
        isEmpty,
      );
      expect(find.byKey(_send), findsNothing);
    });

    testWidgets('语音直发同样带上待发送附件列表，发完清空', (tester) async {
      final image = _image();
      channel.photos.add(_batch(<ChatAttachment>[image, _text]));
      await pump(tester);
      await _takePhoto(tester);
      expect(_bars, findsNWidgets(2));

      await _releaseVoice(tester);

      expect(page.sent, <String>['${DraftOrigin.voice}:记一笔午餐 35']);
      expect(page.sentWith.single, <ChatAttachment>[image, _text]);
      expect(_bars, findsNothing);
      expect(page.pending, isEmpty);
      expect(page.reported, <List<ChatAttachment>>[
        <ChatAttachment>[image, _text],
        <ChatAttachment>[],
      ]);
    });

    testWidgets('语音稿命中「打开设置」但带着附件：照常发送且无成功提示残留', (tester) async {
      // 页面在带附件时不识别导航指令（按普通消息发送）→ 这稿确实发了消息，
      // 输入区不能因为文本像导航命令就不提示「已整理并发送」。
      channel.files.add(_batch(<ChatAttachment>[_text]));
      await tester.pumpWidget(
        _host(page.composer(asr: FakeAsrClient(text: '打开设置')), channel),
      );
      await tester.pumpAndSettle();
      await _pickFiles(tester);
      expect(_bars, findsOneWidget);

      await _releaseVoice(tester);

      expect(page.sent, <String>['${DraftOrigin.voice}:打开设置']);
      expect(page.sentWith.single, <ChatAttachment>[
        _text,
      ], reason: '带附件 → 页面不识别导航指令，按普通消息发送');
      expect(_bars, findsNothing);
      expect(_feedbackText(tester), isEmpty);
    });
  });

  group('纯规则', () {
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

    test('占位与页数读法逐字一致；多附件摘要按类型计数', () {
      expect(ChatCopy.attachmentPlaceholder('合同.pdf'), '[附件：合同.pdf]');
      expect(ChatCopy.attachmentPagesLabel(3), '3 页');
      expect(
        attachmentSummaryLabel(<ChatAttachment>[_image(), _image(), _pdf]),
        '2 张图片、1 个文件',
      );
      expect(
        attachmentMessagePlaceholder(<ChatAttachment>[
          _image(),
          _image(),
          _pdf,
        ]),
        '[附件：2 张图片、1 个文件]',
      );
      expect(
        attachmentMessagePlaceholder(<ChatAttachment>[_pdf]),
        '[附件：合同.pdf]',
      );
    });
  });

  testWidgets('不传 onAttachmentChanged 时附件照样能带上、能发送（可选回调）', (tester) async {
    var sends = 0;
    channel.photos.add(_batch(<ChatAttachment>[_image()]));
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
    expect(_bars, findsOneWidget);

    await tester.tap(find.byKey(_send));
    await tester.pumpAndSettle();

    expect(sends, 1);
    expect(_bars, findsNothing);
  });
}
