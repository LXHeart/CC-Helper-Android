// ============================================================================
// test/chat/chat_composer_album_panel_test.dart —— 批 5 · 输入区附件面板与相册联动
// ----------------------------------------------------------------------------
// 覆盖输入区里「加号面板 → 相机 / 相册 / 文件 / 最近照片」的完整行为：
//   · 面板展开与收起，三个入口各自走对应通道；
//   · 相册页返回的勾选顺序就是附件顺序，改用系统选择器时回退 pickImages；
//   · 最近照片勾选、取消勾选与草稿移除双向同步；
//   · 权限 denied / permanentlyDenied / unknown、查询失败、空相册；
//   · 图片草稿点开全屏预览；
//   · 缓存清理事件清空草稿并提示；
//   · 发送前整条图片预算预检：读取 loader.imageBudgetBytes、调用 loadAll，
//     失败保留草稿，成功清空发送。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_album.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/attachment_payload.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'voice_fakes.dart';

const String _png1x1 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

const String _missingDir = '/nonexistent/cch-album-panel-test';

ChatAttachment _image({String name = 'IMG_1.jpg', String? path, int? bytes}) {
  return ChatAttachment(
    kind: AttachmentKind.image,
    name: name,
    bytes: bytes ?? 1536 * 1024,
    path: path ?? '$_missingDir/$name',
    width: 1568,
    height: 1176,
  );
}

const ChatAttachment _text = ChatAttachment(
  kind: AttachmentKind.text,
  name: 'notes.md',
  bytes: 512,
  path: '$_missingDir/notes.txt',
);

DevicePhoto _photo(int id, {DateTime? dateTaken}) {
  return DevicePhoto(
    id: id,
    name: 'IMG_$id.jpg',
    width: 1200,
    height: 900,
    dateTaken: dateTaken ?? DateTime(2026, 12, 20, 10, id),
  );
}

AttachmentPickResult _batch(List<ChatAttachment> attachments) {
  return AttachmentPickResult.batch(<AttachmentPickItem>[
    for (final attachment in attachments)
      AttachmentPickItem.attached(attachment),
  ]);
}

class _FakeChannel implements AttachmentChannel {
  final List<AttachmentPickResult> photos = <AttachmentPickResult>[];
  final List<AttachmentPickResult> images = <AttachmentPickResult>[];
  final List<AttachmentPickResult> files = <AttachmentPickResult>[];
  int photoCalls = 0;
  int imageCalls = 0;
  int fileCalls = 0;
  int? lastImageLimit;
  int? lastFileLimit;
  int? lastFileImageLimit;

  @override
  Future<AttachmentPickResult> takePhoto() async {
    photoCalls += 1;
    return _next(photos);
  }

  @override
  Future<AttachmentPickResult> pickImages(int limit) async {
    imageCalls += 1;
    lastImageLimit = limit;
    return _next(images);
  }

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  }) async {
    fileCalls += 1;
    lastFileLimit = limit;
    lastFileImageLimit = imageLimit;
    return _next(files);
  }

  AttachmentPickResult _next(List<AttachmentPickResult> script) {
    return script.isEmpty
        ? const AttachmentPickResult.cancelled()
        : script.removeAt(0);
  }
}

class _FakeAlbumChannel implements AttachmentAlbumChannel {
  PhotoAccessStatus status = PhotoAccessStatus.granted;
  PhotoAccessStatus requestedStatus = PhotoAccessStatus.granted;
  List<DevicePhoto> photos = <DevicePhoto>[];
  Object? queryError;
  AttachmentPickResult processResult = const AttachmentPickResult.cancelled();
  Map<int, ChatAttachment> processedById = <int, ChatAttachment>{};
  int photoAccessCalls = 0;
  int requestCalls = 0;
  int queryCalls = 0;
  int processCalls = 0;
  final List<List<int>> processedHistory = <List<int>>[];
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
    final page = photos.skip(offset).take(limit).toList(growable: false);
    final next = offset + page.length;
    return DevicePhotoPage(
      photos: page,
      hasMore: next < photos.length,
      nextOffset: next,
    );
  }

  @override
  Future<AttachmentPickResult> processPhotos(
    List<int> ids, {
    int limit = kMaxChatImages,
  }) async {
    processCalls += 1;
    processedIds = List<int>.of(ids);
    processedHistory.add(List<int>.of(ids));
    lastProcessLimit = limit;
    if (processedById.isNotEmpty) {
      return AttachmentPickResult.batch(<AttachmentPickItem>[
        for (final id in ids)
          if (processedById[id] case final attachment?)
            AttachmentPickItem.attached(attachment)
          else
            AttachmentPickItem.failed(
              AttachmentFailure(
                code: AttachmentErrorCode.decodeFailed,
                message: '图片无法读取',
                name: 'IMG_$id.jpg',
              ),
            ),
      ]);
    }
    return processResult;
  }
}

class _RecordingLoader extends AttachmentPayloadLoader {
  _RecordingLoader({
    this.budget = 64,
    this.nextResult = const AttachmentLoadResult.loaded(
      AttachmentPayload(text: '', images: <String>[], notes: <String>[]),
    ),
  });

  final int budget;
  AttachmentLoadResult nextResult;
  final List<List<ChatAttachment>> loadAllCalls = <List<ChatAttachment>>[];
  final List<int> loadAllBudgets = <int>[];

  @override
  int get imageBudgetBytes => budget;

  @override
  Future<AttachmentLoadResult> loadAll(
    List<ChatAttachment> attachments, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async {
    loadAllCalls.add(List<ChatAttachment>.of(attachments));
    loadAllBudgets.add(imageBudgetBytes);
    return nextResult;
  }
}

class _Page {
  final List<String> sent = <String>[];
  final List<List<ChatAttachment>> sentWith = <List<ChatAttachment>>[];
  final List<List<ChatAttachment>> reported = <List<ChatAttachment>>[];
  List<ChatAttachment> pending = const <ChatAttachment>[];

  ChatComposer composer() {
    return ChatComposer(
      initialText: '',
      voiceRecorder: FakeVoiceRecorder(),
      asrClient: FakeAsrClient(text: '记一笔午餐 35'),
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

Widget _host(
  Widget child,
  _FakeChannel channel, {
  required _FakeAlbumChannel album,
  AttachmentPayloadLoader? payloadLoader,
}) {
  return ProviderScope(
    overrides: [
      voicePolisherProvider.overrideWithValue(FakeVoicePolisher()),
      attachmentChannelProvider.overrideWithValue(channel),
      attachmentAlbumProvider.overrideWithValue(album),
      if (payloadLoader != null)
        attachmentPayloadProvider.overrideWithValue(payloadLoader),
    ],
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(body: child),
    ),
  );
}

const Key _attach = Key('chat-attach-button');
const Key _send = Key('chat-send-button');
const Key _input = Key('chat-input');
const Key _panel = Key('chat-attachment-panel');

Finder _keyWithPrefix(String prefix) {
  return find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith(prefix);
  });
}

final Finder _bars = _keyWithPrefix('chat-attachment-bar-');

String _feedbackText(WidgetTester tester) {
  final finder = find.byType(SnackBar);
  if (finder.evaluate().isEmpty) return '';
  return tester
          .widget<Text>(
            find.descendant(of: finder, matching: find.byType(Text)),
          )
          .data ??
      '';
}

double _barX(WidgetTester tester, String id) {
  return tester.getTopLeft(find.byKey(Key('chat-attachment-bar-$id'))).dx;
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

  Future<void> pump(
    WidgetTester tester, {
    AttachmentPayloadLoader? loader,
  }) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _host(page.composer(), channel, album: album, payloadLoader: loader),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openPanel(WidgetTester tester) async {
    await tester.tap(find.byKey(_attach));
    await tester.pumpAndSettle();
  }

  group('附件面板 · 入口', () {
    testWidgets('点加号展开面板，再点一次收起', (tester) async {
      await pump(tester);
      expect(find.byKey(_panel), findsNothing);

      await openPanel(tester);
      expect(find.byKey(_panel), findsOneWidget);
      expect(find.byKey(const Key('attachment-action-camera')), findsOneWidget);
      expect(find.byKey(const Key('attachment-action-album')), findsOneWidget);
      expect(find.byKey(const Key('attachment-action-file')), findsOneWidget);
      final albumRect = tester.getRect(
        find.byKey(const Key('attachment-action-album')),
      );
      final cameraRect = tester.getRect(
        find.byKey(const Key('attachment-action-camera')),
      );
      final fileRect = tester.getRect(
        find.byKey(const Key('attachment-action-file')),
      );
      expect(albumRect.center.dy, cameraRect.center.dy);
      expect(fileRect.center.dy, cameraRect.center.dy);
      expect(albumRect.right, lessThanOrEqualTo(cameraRect.left));
      expect(cameraRect.right, lessThanOrEqualTo(fileRect.left));

      await tester.tap(find.byKey(_attach));
      await tester.pumpAndSettle();
      expect(find.byKey(_panel), findsNothing);
    });

    testWidgets('面板里的相机走 takePhoto 并收起面板', (tester) async {
      channel.photos.add(_batch(<ChatAttachment>[_image()]));
      await pump(tester);
      await openPanel(tester);

      await tester.tap(find.byKey(const Key('attachment-action-camera')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();

      expect(channel.photoCalls, 1);
      expect(find.byKey(_panel), findsNothing);
      expect(_bars, findsOneWidget);
    });

    testWidgets('面板里的文件走 pickFiles，并带上剩余配额', (tester) async {
      channel.files.add(_batch(<ChatAttachment>[_text]));
      await pump(tester);
      await openPanel(tester);

      await tester.tap(find.byKey(const Key('attachment-action-file')));
      await tester.pumpAndSettle();

      expect(channel.fileCalls, 1);
      expect(channel.lastFileLimit, kMaxChatFiles);
      expect(channel.lastFileImageLimit, kMaxChatImages);
      expect(find.byKey(_panel), findsNothing);
      expect(_bars, findsOneWidget);
    });
  });

  group('相册页 · 与输入区联动', () {
    testWidgets('相册勾选顺序 = processPhotos 顺序 = 草稿顺序，并带上剩余图片配额', (tester) async {
      channel.photos.add(
        _batch(<ChatAttachment>[
          _image(name: 'OLD_1.jpg'),
          _image(name: 'OLD_2.jpg'),
        ]),
      );
      album
        ..photos = <DevicePhoto>[_photo(1), _photo(2), _photo(3)]
        ..processedById = <int, ChatAttachment>{
          1: _image(name: 'IMG_1.jpg'),
          2: _image(name: 'IMG_2.jpg'),
          3: _image(name: 'IMG_3.jpg'),
        };
      await pump(tester);

      await tester.tap(find.byKey(const Key('chat-camera-button')));
      await tester.pumpAndSettle();
      expect(_bars, findsNWidgets(2));

      await openPanel(tester);
      await tester.tap(find.byKey(const Key('attachment-action-album')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-album-page')), findsOneWidget);
      expect(find.byKey(_panel), findsNothing);

      await tester.tap(find.byKey(const Key('attachment-album-photo-3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('attachment-album-photo-1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('attachment-album-photo-2')));
      await tester.pump();
      expect(find.byKey(const Key('attachment-album-order-3')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-order-1')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-order-2')), findsOneWidget);
      await tester.tap(find.byKey(const Key('attachment-album-done')));
      await tester.pumpAndSettle();

      expect(album.processedIds, <int>[3, 1, 2]);
      expect(album.lastProcessLimit, 7);
      expect(_bars, findsNWidgets(5));
      expect(_barX(tester, 'a1') < _barX(tester, 'a2'), isTrue);
      expect(_barX(tester, 'a2') < _barX(tester, 'a3'), isTrue);
      expect(_barX(tester, 'a3') < _barX(tester, 'a4'), isTrue);
      expect(_barX(tester, 'a4') < _barX(tester, 'a5'), isTrue);
    });

    testWidgets('相册页改用系统照片选择器 → 回退 pickImages', (tester) async {
      album.status = PhotoAccessStatus.denied;
      channel.images.add(_batch(<ChatAttachment>[_image(name: 'SYS_1.jpg')]));
      await pump(tester);
      await openPanel(tester);

      await tester.tap(find.byKey(const Key('attachment-action-album')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-album-page')), findsOneWidget);

      await tester.tap(find.byKey(const Key('attachment-album-system-picker')));
      await tester.pumpAndSettle();

      expect(channel.imageCalls, 1);
      expect(channel.lastImageLimit, kMaxChatImages);
      expect(album.processCalls, 0);
      expect(find.byKey(const Key('attachment-album-page')), findsNothing);
      expect(_bars, findsOneWidget);
    });

    testWidgets('相册页取消返回 → 不处理照片、不改变草稿', (tester) async {
      album.photos = <DevicePhoto>[_photo(1)];
      await pump(tester);
      await openPanel(tester);
      await tester.tap(find.byKey(const Key('attachment-action-album')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('attachment-album-cancel')));
      await tester.pumpAndSettle();

      expect(album.processCalls, 0);
      expect(_bars, findsNothing);
      expect(page.reported, isEmpty);
    });
  });

  group('附件面板 · 最近照片', () {
    testWidgets('向下滑可跨页选图，返回首行后保留编号', (tester) async {
      album.photos = List.generate(34, (i) => _photo(i + 1));
      album.processedById = {
        1: _image(name: 'first.jpg'),
        34: _image(name: 'last.jpg'),
      };
      await pump(tester);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await openPanel(tester);
      final grid = find.byKey(const Key('attachment-panel-recent-grid'));
      await tester.tap(find.byKey(const Key('attachment-recent-photo-1')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.drag(grid, const Offset(0, -220));
        await tester.pumpAndSettle();
      }
      expect(album.queryCalls, 3);
      await tester.tap(find.byKey(const Key('attachment-recent-photo-34')));
      await tester.pumpAndSettle();
      expect(album.processedHistory, [
        [1],
        [34],
      ]);
      await tester.drag(grid, const Offset(0, 1800));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('attachment-recent-order-1')),
        findsOneWidget,
      );
    });

    testWidgets('已授权时展示最近照片，按勾选顺序给出编号', (tester) async {
      album
        ..photos = <DevicePhoto>[_photo(1), _photo(2), _photo(3)]
        ..processedById = <int, ChatAttachment>{
          1: _image(name: 'IMG_1.jpg'),
          2: _image(name: 'IMG_2.jpg'),
          3: _image(name: 'IMG_3.jpg'),
        };
      await pump(tester);
      await openPanel(tester);

      expect(
        find.byKey(const Key('attachment-panel-recent-grid')),
        findsOneWidget,
      );
      expect(album.queryCalls, 1);

      await tester.tap(find.byKey(const Key('attachment-recent-photo-1')));
      await tester.pumpAndSettle();
      expect(album.processedHistory.last, <int>[1]);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('attachment-recent-order-1')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '1',
      );

      await tester.tap(find.byKey(const Key('attachment-recent-photo-3')));
      await tester.pumpAndSettle();
      expect(album.processedHistory.last, <int>[3]);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('attachment-recent-order-3')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '2',
      );
      expect(find.byKey(const Key('chat-attachment-bar-a1')), findsOneWidget);
      expect(find.byKey(const Key('chat-attachment-bar-a2')), findsOneWidget);
      expect(page.pending.map((a) => a.name), <String>[
        'IMG_1.jpg',
        'IMG_3.jpg',
      ]);
    });

    testWidgets('再点已选最近照片可取消勾选，编号随之重排', (tester) async {
      album
        ..photos = <DevicePhoto>[_photo(1), _photo(2)]
        ..processedById = <int, ChatAttachment>{
          1: _image(name: 'IMG_1.jpg'),
          2: _image(name: 'IMG_2.jpg'),
        };
      await pump(tester);
      await openPanel(tester);
      await tester.tap(find.byKey(const Key('attachment-recent-photo-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('attachment-recent-photo-2')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('attachment-recent-photo-1')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('attachment-recent-order-1')), findsNothing);
      expect(
        find.byKey(const Key('attachment-recent-order-2')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('attachment-recent-order-2')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '1',
      );
      expect(find.byKey(const Key('chat-attachment-bar-a1')), findsNothing);
      expect(find.byKey(const Key('chat-attachment-bar-a2')), findsOneWidget);
      expect(page.pending.map((a) => a.name), <String>['IMG_2.jpg']);
    });

    testWidgets('移除草稿条里的最近照片 → 面板取消选中，可再次点选', (tester) async {
      album
        ..photos = <DevicePhoto>[_photo(1)]
        ..processedById = <int, ChatAttachment>{1: _image(name: 'IMG_1.jpg')};
      await pump(tester);
      await openPanel(tester);
      await tester.tap(find.byKey(const Key('attachment-recent-photo-1')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('attachment-recent-order-1')),
        findsOneWidget,
      );

      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.byKey(_panel), findsNothing);
      await tester.tap(find.byKey(const Key('chat-attachment-remove-a1')));
      await tester.pumpAndSettle();

      expect(_bars, findsNothing);
      await openPanel(tester);
      expect(find.byKey(const Key('attachment-recent-order-1')), findsNothing);
      expect(album.processCalls, 1);

      await tester.tap(find.byKey(const Key('attachment-recent-photo-1')));
      await tester.pumpAndSettle();
      expect(album.processCalls, 2);
      expect(album.processedHistory.last, <int>[1]);
      expect(_bars, findsOneWidget);
      expect(
        find.byKey(const Key('attachment-recent-order-1')),
        findsOneWidget,
      );
    });

    testWidgets('图片配额用完后最近照片不再可加', (tester) async {
      album
        ..photos = <DevicePhoto>[_photo(1), _photo(2)]
        ..processedById = <int, ChatAttachment>{
          1: _image(name: 'IMG_1.jpg'),
          2: _image(name: 'IMG_2.jpg'),
        };
      channel.photos.add(
        _batch(<ChatAttachment>[
          for (var index = 0; index < kMaxChatImages; index += 1)
            _image(name: 'FULL_$index.jpg'),
        ]),
      );
      await pump(tester);
      await tester.tap(find.byKey(const Key('chat-camera-button')));
      await tester.pumpAndSettle();
      expect(_bars, findsNWidgets(kMaxChatImages));

      await openPanel(tester);
      await tester.tap(find.byKey(const Key('attachment-recent-photo-1')));
      await tester.pumpAndSettle();

      expect(album.processCalls, 0);
      expect(_feedbackText(tester), ChatCopy.attachmentImageQuotaExceeded);
      expect(find.byKey(const Key('attachment-recent-order-1')), findsNothing);
      expect(_bars, findsNWidgets(kMaxChatImages));
    });
  });

  group('附件面板 · 权限与错误状态', () {
    testWidgets('未授权 → 显示允许按钮；允许后加载最近照片', (tester) async {
      album
        ..status = PhotoAccessStatus.denied
        ..requestedStatus = PhotoAccessStatus.granted
        ..photos = <DevicePhoto>[_photo(1)]
        ..processedById = <int, ChatAttachment>{1: _image(name: 'IMG_1.jpg')};
      await pump(tester);
      await openPanel(tester);

      expect(find.text(ChatCopy.attachmentPanelRecentHint), findsOneWidget);
      expect(find.byKey(const Key('attachment-panel-allow')), findsOneWidget);
      expect(album.queryCalls, 0);

      await tester.tap(find.byKey(const Key('attachment-panel-allow')));
      await tester.pumpAndSettle();

      expect(album.requestCalls, 1);
      expect(album.queryCalls, 1);
      expect(
        find.byKey(const Key('attachment-panel-recent-grid')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('attachment-panel-allow')), findsNothing);
    });

    testWidgets('永久拒绝 → 提供去系统设置与系统选择器兜底', (tester) async {
      album.status = PhotoAccessStatus.permanentlyDenied;
      await pump(tester);
      await openPanel(tester);

      expect(find.text(ChatCopy.attachmentPanelDeniedHint), findsOneWidget);
      expect(find.byKey(const Key('attachment-panel-allow')), findsNothing);
      expect(
        find.byKey(const Key('attachment-panel-open-settings')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('attachment-panel-system-picker')),
        findsOneWidget,
      );
      expect(album.queryCalls, 0);
    });

    testWidgets('状态未知 → 只给系统选择器，不显示允许按钮', (tester) async {
      album.status = PhotoAccessStatus.unknown;
      await pump(tester);
      await openPanel(tester);

      expect(find.text(ChatCopy.attachmentPanelDeniedHint), findsOneWidget);
      expect(find.byKey(const Key('attachment-panel-allow')), findsNothing);
      expect(
        find.byKey(const Key('attachment-panel-system-picker')),
        findsOneWidget,
      );
      expect(album.queryCalls, 0);
      expect(album.requestCalls, 0);
    });

    testWidgets('最近照片读取失败 → 显示原因与重试，重试后恢复网格', (tester) async {
      album
        ..queryError = const AttachmentAlbumException(
          AttachmentErrorCode.failed,
          '读取失败',
        )
        ..photos = <DevicePhoto>[_photo(1)];
      await pump(tester);
      await openPanel(tester);

      expect(find.text('读取失败'), findsOneWidget);
      expect(find.byKey(const Key('attachment-panel-retry')), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-panel-system-picker')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('attachment-panel-recent-grid')),
        findsNothing,
      );

      album.queryError = null;
      await tester.tap(find.byKey(const Key('attachment-panel-retry')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('attachment-panel-recent-grid')),
        findsOneWidget,
      );
      expect(find.text('读取失败'), findsNothing);
    });

    testWidgets('查询返回权限拒绝 → 切换到未授权说明', (tester) async {
      album.queryError = const AttachmentAlbumException(
        AttachmentErrorCode.permissionDenied,
        ChatCopy.attachmentAlbumPermissionDenied,
      );
      await pump(tester);
      await openPanel(tester);

      expect(find.text(ChatCopy.attachmentPanelRecentHint), findsOneWidget);
      expect(find.byKey(const Key('attachment-panel-allow')), findsOneWidget);
    });

    testWidgets('空相册 → 空态说明；系统选择器仍可回退选图', (tester) async {
      channel.images.add(_batch(<ChatAttachment>[_image(name: 'SYS_1.jpg')]));
      await pump(tester);
      await openPanel(tester);

      expect(find.text(ChatCopy.attachmentPanelNoPhotos), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-panel-system-picker')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('attachment-panel-system-picker')));
      await tester.pumpAndSettle();

      expect(channel.imageCalls, 1);
      expect(channel.lastImageLimit, kMaxChatImages);
      expect(find.byKey(_panel), findsNothing);
      expect(_bars, findsOneWidget);
    });
  });

  group('图片草稿 · 全屏预览', () {
    testWidgets('点图片草稿打开全屏预览，按图片顺序定位并显示张数', (tester) async {
      final dir = Directory.systemTemp.createTempSync('cch_composer_preview_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final first = File('${dir.path}/IMG_1.jpg')
        ..writeAsBytesSync(base64Decode(_png1x1));
      final second = File('${dir.path}/IMG_2.jpg')
        ..writeAsBytesSync(base64Decode(_png1x1));
      channel.photos.add(
        _batch(<ChatAttachment>[
          _image(name: 'IMG_1.jpg', path: first.path),
          _image(name: 'IMG_2.jpg', path: second.path),
          _text,
        ]),
      );
      await pump(tester);
      await tester.tap(find.byKey(const Key('chat-camera-button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chat-attachment-bar-a1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-preview-page')), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('IMG_1.jpg'), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-preview-image-0')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('attachment-preview-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-preview-page')), findsNothing);

      await tester.tap(find.byKey(const Key('chat-attachment-bar-a2')));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('IMG_2.jpg'), findsOneWidget);

      await tester.tap(find.byKey(const Key('attachment-preview-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-preview-page')), findsNothing);
    });
  });

  group('缓存清理与发送预检', () {
    testWidgets('缓存清理事件 → 清空草稿、回报页面并提示', (tester) async {
      channel.photos.add(_batch(<ChatAttachment>[_image()]));
      await pump(tester);
      await tester.tap(find.byKey(const Key('chat-camera-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();
      expect(_bars, findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(ChatComposer)),
      );
      container.read(attachmentCacheClearedProvider.notifier).noteCleared();
      await tester.pumpAndSettle();

      expect(_bars, findsNothing);
      expect(page.pending, isEmpty);
      expect(page.reported.last, isEmpty);
      expect(_feedbackText(tester), ChatCopy.attachmentCacheCleared);
    });

    testWidgets('发送预检读取 loader.imageBudgetBytes 与 loadAll；失败保留草稿，成功清空发送', (
      tester,
    ) async {
      final dir = Directory.systemTemp.createTempSync('cch_preflight_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/IMG_1.jpg')
        ..writeAsBytesSync(base64Decode(_png1x1));
      final image = _image(
        name: 'IMG_1.jpg',
        path: file.path,
        bytes: file.lengthSync(),
      );
      final loader = _RecordingLoader(
        budget: 64,
        nextResult: const AttachmentLoadResult.failed(
          AttachmentFailure(
            code: AttachmentErrorCode.imageBudgetExceeded,
            message: ChatCopy.attachmentImageBudgetExceeded,
          ),
        ),
      );
      channel.photos.add(_batch(<ChatAttachment>[image]));
      await pump(tester, loader: loader);
      await tester.tap(find.byKey(const Key('chat-camera-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(_input), '图上说了什么');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();

      expect(loader.loadAllCalls, hasLength(1));
      expect(loader.loadAllBudgets.single, 64);
      expect(loader.loadAllCalls.single, <ChatAttachment>[image]);
      expect(page.sent, isEmpty);
      expect(_bars, findsOneWidget);
      expect(find.byKey(_send), findsOneWidget);
      expect(_feedbackText(tester), ChatCopy.attachmentImageBudgetExceeded);
      expect(
        tester.widget<TextField>(find.byKey(_input)).controller!.text,
        '图上说了什么',
      );

      loader.nextResult = const AttachmentLoadResult.loaded(
        AttachmentPayload(
          text: '',
          images: <String>['data:image/jpeg;base64,AA=='],
          notes: <String>[],
        ),
      );
      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();

      expect(loader.loadAllCalls, hasLength(2));
      expect(page.sent, <String>['${DraftOrigin.handTyped}:图上说了什么']);
      expect(page.sentWith.single, <ChatAttachment>[image]);
      expect(_bars, findsNothing);
      expect(find.byKey(_send), findsNothing);
      expect(
        tester.widget<TextField>(find.byKey(_input)).controller!.text,
        isEmpty,
      );
      expect(page.pending, isEmpty);
    });

    testWidgets('未超预算时不调用 loadAll，直接发送', (tester) async {
      final image = _image(bytes: 512);
      final loader = _RecordingLoader(budget: 8 * 1024 * 1024);
      channel.photos.add(_batch(<ChatAttachment>[image]));
      await pump(tester, loader: loader);
      await tester.tap(find.byKey(const Key('chat-camera-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('camera-preview-use')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(_send));
      await tester.pumpAndSettle();

      expect(loader.loadAllCalls, isEmpty);
      expect(page.sent, <String>['${DraftOrigin.none}:']);
      expect(page.sentWith.single, <ChatAttachment>[image]);
      expect(_bars, findsNothing);
    });
  });
}
