// ============================================================================
// test/chat/attachment_album_test.dart —— 本机相册通道与相册页
// ----------------------------------------------------------------------------
// 覆盖：
//   · MethodChannel 相册方法的状态映射、分页解析、错误映射与超时；
//   · 相册页：prompt 自动申请、按日期分组、勾选顺序、分页加载更多；
//   · 拒绝 / 永久拒绝 / 空相册 / 查询失败都保留「系统照片选择器」；
//   · 配额限制与取消返回。
// ============================================================================

import 'dart:async';
import 'dart:io';

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_album.dart';
import 'package:cc_helper_app/chat/attachment_album_page.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const MethodChannel _channel = MethodChannel(kAttachmentChannelName);

/// 分组参考时刻：固定本地中午，样本日期（20 / 19 / 18 日）就不再随
/// 真实执行日期漂移（否则隔天跑会把样本的「今天」判成「昨天」）。
final DateTime _kAlbumReference = DateTime(2026, 12, 20, 12);

DevicePhoto _photo(int id, {DateTime? date, String? name}) {
  return DevicePhoto(
    id: id,
    name: name ?? 'IMG_$id.jpg',
    width: 1200,
    height: 900,
    dateTaken: date ?? DateTime(2026, 12, 20, 10),
  );
}

class _MissingThumbnail extends Fake implements File {
  _MissingThumbnail(this.path, this.onSync, this.onAsync);
  @override
  final String path;
  final VoidCallback onSync;
  final VoidCallback onAsync;
  @override
  File get absolute => this;
  @override
  bool existsSync() {
    onSync();
    return false;
  }
  @override
  Future<int> length() async {
    onAsync();
    throw FileSystemException('missing', path);
  }
}

class _FakeAlbumChannel implements AttachmentAlbumChannel {
  _FakeAlbumChannel({
    this.status = PhotoAccessStatus.granted,
    this.requestedStatus = PhotoAccessStatus.granted,
  });

  PhotoAccessStatus status;
  PhotoAccessStatus requestedStatus;
  final List<DevicePhotoPage> pages = <DevicePhotoPage>[];
  Completer<DevicePhotoPage>? suspended;
  Object? queryError;
  int requestCalls = 0;
  int queryCalls = 0;
  final List<(int, int)> queries = <(int, int)>[];

  @override
  Future<PhotoAccessStatus> photoAccess() async => status;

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
    queries.add((offset, limit));
    final request = suspended;
    suspended = null;
    if (request != null) return request.future;
    final error = queryError;
    if (error != null) throw error;
    if (pages.isEmpty) return const DevicePhotoPage.empty();
    return pages.removeAt(0);
  }

  @override
  Future<AttachmentPickResult> processPhotos(
    List<int> ids, {
    int limit = kMaxChatImages,
  }) async {
    return const AttachmentPickResult.cancelled();
  }
}

class _AlbumRig {
  AttachmentAlbumResult? result;
  bool finished = false;
}

Future<_AlbumRig> _openAlbum(
  WidgetTester tester,
  AttachmentAlbumChannel album, {
  int remainingImages = 9,
  DateTime? referenceNow,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final rig = _AlbumRig();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [attachmentAlbumProvider.overrideWithValue(album)],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const Key('open-album'),
                onPressed: () async {
                  rig.result = await Navigator.of(context)
                      .push<AttachmentAlbumResult>(
                        MaterialPageRoute<AttachmentAlbumResult>(
                          builder: (_) => AttachmentAlbumPage(
                            remainingImages: remainingImages,
                            referenceNow: referenceNow,
                          ),
                        ),
                      );
                  rig.finished = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('open-album')));
  await tester.pumpAndSettle();
  return rig;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  group('相册通道 · MethodChannel', () {
    test('photoAccess / requestPhotoAccess 映射原生状态', () async {
      const channel = MethodChannelAttachmentAlbumChannel();
      final responses = <String, PhotoAccessStatus>{
        'granted': PhotoAccessStatus.granted,
        'prompt': PhotoAccessStatus.prompt,
        'denied': PhotoAccessStatus.denied,
        'permanently_denied': PhotoAccessStatus.permanentlyDenied,
        'something_else': PhotoAccessStatus.unknown,
      };
      for (final entry in responses.entries) {
        messenger.setMockMethodCallHandler(
          _channel,
          (call) async => entry.key,
        );
        expect(await channel.photoAccess(), entry.value);
        expect(await channel.requestPhotoAccess(), entry.value);
      }
      expect(parsePhotoAccessStatus(null), PhotoAccessStatus.unknown);
      expect(parsePhotoAccessStatus('denied'), PhotoAccessStatus.denied);
      expect(
        parsePhotoAccessStatus('permanently_denied'),
        PhotoAccessStatus.permanentlyDenied,
      );
    });

    test('通道异常或缺失 → unknown（不抛给界面）', () async {
      const channel = MethodChannelAttachmentAlbumChannel();
      messenger.setMockMethodCallHandler(_channel, (call) async {
        throw PlatformException(code: 'boom');
      });
      expect(await channel.photoAccess(), PhotoAccessStatus.unknown);
      expect(await channel.requestPhotoAccess(), PhotoAccessStatus.unknown);

      messenger.setMockMethodCallHandler(_channel, null);
      expect(await channel.photoAccess(), PhotoAccessStatus.unknown);
    });

    test('queryPhotos 解析照片列表与分页信息', () async {
      late MethodCall seen;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        seen = call;
        return <String, Object?>{
          'items': <Object?>[
            <String, Object?>{
              'id': 7,
              'name': 'IMG_7.jpg',
              'width': 1200,
              'height': 900,
              'dateTaken': 1766200000000,
              'thumbPath': '/cache/album/thumb-7.jpg',
            },
            <String, Object?>{
              'id': 8,
              'name': '',
              'width': 0,
              'height': 0,
              'dateTaken': 1766100000000,
            },
          ],
          'hasMore': true,
          'nextOffset': 62,
        };
      });
      const channel = MethodChannelAttachmentAlbumChannel();
      final page = await channel.queryPhotos(offset: 2, limit: 60);
      expect(seen.method, kAlbumQueryPhotosMethod);
      expect(seen.arguments, <String, Object?>{'offset': 2, 'limit': 60});
      expect(page.hasMore, isTrue);
      expect(page.nextOffset, 62);
      expect(page.photos, hasLength(2));
      expect(page.photos[0].id, 7);
      expect(page.photos[0].name, 'IMG_7.jpg');
      expect(page.photos[0].width, 1200);
      expect(page.photos[0].height, 900);
      expect(page.photos[0].dateTaken.millisecondsSinceEpoch, 1766200000000);
      expect(page.photos[0].thumbPath, '/cache/album/thumb-7.jpg');
      expect(page.photos[1].name, 'IMG_8.jpg', reason: '缺名字时回退 IMG_<id>.jpg');
      expect(page.photos[1].thumbPath, isNull);
    });

    test('queryPhotos 错误：malformed / permissionDenied / timeout', () async {
      const channel = MethodChannelAttachmentAlbumChannel();
      messenger.setMockMethodCallHandler(_channel, (call) async => 'oops');
      await expectLater(
        channel.queryPhotos(),
        throwsA(
          isA<AttachmentAlbumException>().having(
            (error) => error.code,
            'code',
            'malformed',
          ),
        ),
      );

      messenger.setMockMethodCallHandler(_channel, (call) async {
        throw PlatformException(code: AttachmentErrorCode.permissionDenied);
      });
      await expectLater(
        channel.queryPhotos(),
        throwsA(
          isA<AttachmentAlbumException>()
              .having(
                (error) => error.code,
                'code',
                AttachmentErrorCode.permissionDenied,
              )
              .having(
                (error) => error.message,
                'message',
                ChatCopy.attachmentAlbumPermissionDenied,
              ),
        ),
      );

      messenger.setMockMethodCallHandler(
        _channel,
        (call) => Completer<Object?>().future,
      );
      const timed = MethodChannelAttachmentAlbumChannel(
        timeout: Duration(milliseconds: 20),
      );
      await expectLater(
        timed.queryPhotos(),
        throwsA(
          isA<AttachmentAlbumException>().having(
            (error) => error.code,
            'code',
            AttachmentErrorCode.timeout,
          ),
        ),
      );
    });

    test('processPhotos 传入顺序与配额，并解析批量结果', () async {
      late MethodCall seen;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        seen = call;
        return <String, Object?>{
          'items': <Object?>[
            <String, Object?>{
              'attachment': <String, Object?>{
                'kind': 'image',
                'name': 'IMG_3.jpg',
                'bytes': 1024,
                'path': '/cache/attachments/3.jpg',
                'width': 800,
                'height': 600,
              },
            },
            <String, Object?>{
              'error': <String, Object?>{
                'code': AttachmentErrorCode.ioFailed,
                'name': 'IMG_4.jpg',
              },
            },
          ],
        };
      });
      const channel = MethodChannelAttachmentAlbumChannel();
      final result = await channel.processPhotos(<int>[3, 4], limit: 5);
      expect(seen.method, kAlbumProcessPhotosMethod);
      expect(seen.arguments, <String, Object?>{
        'ids': <int>[3, 4],
        'limit': 5,
      });
      expect(result.items, hasLength(2));
      expect(result.attachments.single.name, 'IMG_3.jpg');
      expect(result.itemFailures.single.name, 'IMG_4.jpg');
      expect(result.itemFailures.single.code, AttachmentErrorCode.ioFailed);
      expect(result.itemFailures.single.message, ChatCopy.attachmentIoFailed);
    });

    test('processPhotos 边界：空列表 / 配额 0 / 权限拒绝 / malformed', () async {
      var calls = 0;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        calls += 1;
        return null;
      });
      const channel = MethodChannelAttachmentAlbumChannel();
      expect((await channel.processPhotos(<int>[])).isCancelled(), isTrue);
      expect(calls, 0);
      final zero = await channel.processPhotos(<int>[1], limit: 0);
      expect(zero.failure?.code, AttachmentErrorCode.imageQuotaExceeded);
      expect(calls, 0);
      expect((await channel.processPhotos(<int>[1, 2])).isCancelled(), isTrue);
      expect(calls, 1);

      messenger.setMockMethodCallHandler(_channel, (call) async {
        throw PlatformException(
          code: AttachmentErrorCode.permissionDenied,
          message: 'denied',
        );
      });
      final denied = await channel.processPhotos(<int>[1]);
      expect(denied.failure?.code, AttachmentErrorCode.permissionDenied);
      expect(
        denied.failure?.message,
        ChatCopy.attachmentAlbumPermissionDenied,
      );

      messenger.setMockMethodCallHandler(_channel, (call) async => 'bad');
      final malformed = await channel.processPhotos(<int>[1]);
      expect(malformed.failure?.code, AttachmentErrorCode.malformed);
    });
  });

  group('相册页', () {
    testWidgets('CC-0045 冷缓存滚动时缺失缩略图异步回退，无同步探测', (tester) async {
      final album = _FakeAlbumChannel()..pages.add(DevicePhotoPage(
        photos: List.generate(40, (i) => DevicePhoto(
          id: i + 1, name: '$i.jpg', width: 900, height: 900,
          dateTaken: _kAlbumReference, thumbPath: '/missing/thumb-$i.jpg',
        )), hasMore: false, nextOffset: 40,
      ));
      var sync = 0;
      var asyncReads = 0;
      await IOOverrides.runZoned(() async {
        await _openAlbum(tester, album, referenceNow: _kAlbumReference);
        await tester.drag(
          find.byKey(const Key('attachment-album-photo-10')),
          const Offset(0, -320),
        );
        await tester.pumpAndSettle();
        expect(sync, 0);
        expect(asyncReads, greaterThanOrEqualTo(40));
        expect(find.byWidgetPredicate((w) => w is LineIcon && w.name == 'image'),
            findsAtLeastNWidgets(4));
      }, createFile: (path) => _MissingThumbnail(path, () => sync++, () => asyncReads++));
    });

    testWidgets('首次进入 prompt → 自动申请权限；按日期分组；勾选顺序即返回顺序', (tester) async {
      final album = _FakeAlbumChannel(status: PhotoAccessStatus.prompt)
        ..pages.add(
          DevicePhotoPage(
            photos: <DevicePhoto>[
              _photo(2, date: DateTime(2026, 12, 20, 9)),
              _photo(1, date: DateTime(2026, 12, 20, 8)),
              _photo(3, date: DateTime(2026, 12, 19, 20)),
            ],
            hasMore: false,
            nextOffset: 3,
          ),
        );

      final rig = await _openAlbum(
        tester,
        album,
        referenceNow: _kAlbumReference,
      );
      expect(album.requestCalls, 1);
      expect(find.byKey(const Key('attachment-album-page')), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-album-grid-今天')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('attachment-album-grid-昨天')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('attachment-album-photo-1')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-photo-2')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-photo-3')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-day-今天')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-day-昨天')), findsOneWidget);

      // 先选 2 再选 1：序号 1 在 2 上，序号 2 在 1 上。
      await tester.tap(find.byKey(const Key('attachment-album-photo-2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('attachment-album-photo-1')));
      await tester.pump();
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('attachment-album-order-2')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '1',
      );
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('attachment-album-order-1')),
                matching: find.byType(Text),
              ),
            )
            .data,
        '2',
      );
      expect(find.text(ChatCopy.attachmentAlbumDone(2, 9)), findsOneWidget);

      // 取消选中 2，再重新选 → 顺序变为 [1, 2]。
      await tester.tap(find.byKey(const Key('attachment-album-photo-2')));
      await tester.pump();
      expect(
        find.byKey(const Key('attachment-album-order-2')),
        findsNothing,
      );
      expect(find.text(ChatCopy.attachmentAlbumDone(1, 9)), findsOneWidget);
      await tester.tap(find.byKey(const Key('attachment-album-photo-2')));
      await tester.pump();

      await tester.tap(find.byKey(const Key('attachment-album-done')));
      await tester.pumpAndSettle();
      expect(rig.finished, isTrue);
      expect(rig.result!.useSystemPicker, isFalse);
      expect(rig.result!.photoIds, <int>[1, 2]);
    });

    testWidgets('多日期分组连续勾选不触发 Sliver 子节点顺序断言', (tester) async {
      final album = _FakeAlbumChannel()
        ..pages.add(
          DevicePhotoPage(
            photos: <DevicePhoto>[
              for (var i = 0; i < 8; i++)
                _photo(i + 1, date: DateTime(2026, 12, 20, 10, i)),
              for (var i = 0; i < 8; i++)
                _photo(i + 20, date: DateTime(2026, 12, 19, 10, i)),
              for (var i = 0; i < 8; i++)
                _photo(i + 40, date: DateTime(2026, 12, 18, 10, i)),
            ],
            hasMore: false,
            nextOffset: 24,
          ),
        );

      final rig = await _openAlbum(
        tester,
        album,
        referenceNow: _kAlbumReference,
      );
      expect(
        find.byKey(const Key('attachment-album-grid-今天')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('attachment-album-grid-昨天')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('attachment-album-grid-2026年12月18日')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('attachment-album-photo-1')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('attachment-album-photo-2')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text(ChatCopy.attachmentAlbumDone(2, 9)), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-album-order-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('attachment-album-order-2')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('attachment-album-done')));
      await tester.pumpAndSettle();
      expect(rig.finished, isTrue);
      expect(rig.result!.photoIds, <int>[1, 2]);
    });

    testWidgets('跨三天依次选 3、1、2 后取消中间项，角标重排且返回顺序正确', (tester) async {
      final album = _FakeAlbumChannel()
        ..pages.add(
          DevicePhotoPage(
            photos: <DevicePhoto>[
              _photo(1, date: DateTime(2026, 12, 20, 10)),
              _photo(2, date: DateTime(2026, 12, 19, 10)),
              _photo(3, date: DateTime(2026, 12, 18, 10)),
            ],
            hasMore: false,
            nextOffset: 3,
          ),
        );
      final rig = await _openAlbum(
        tester,
        album,
        referenceNow: _kAlbumReference,
      );
      expect(
        find.byKey(const Key('attachment-album-grid-今天')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('attachment-album-grid-昨天')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('attachment-album-grid-2026年12月18日')),
        findsOneWidget,
      );

      String orderOf(int photoId) => tester
              .widget<Text>(
                find.descendant(
                  of: find.byKey(
                    Key('attachment-album-order-$photoId'),
                  ),
                  matching: find.byType(Text),
                ),
              )
              .data ??
          '';

      for (final id in <int>[3, 1, 2]) {
        await tester.tap(find.byKey(Key('attachment-album-photo-$id')));
        await tester.pump();
      }
      expect(orderOf(3), '1');
      expect(orderOf(1), '2');
      expect(orderOf(2), '3');
      expect(find.text(ChatCopy.attachmentAlbumDone(3, 9)), findsOneWidget);

      await tester.tap(find.byKey(const Key('attachment-album-photo-1')));
      await tester.pump();
      expect(find.byKey(const Key('attachment-album-order-1')), findsNothing);
      expect(orderOf(3), '1');
      expect(orderOf(2), '2');
      expect(find.text(ChatCopy.attachmentAlbumDone(2, 9)), findsOneWidget);

      await tester.tap(find.byKey(const Key('attachment-album-done')));
      await tester.pumpAndSettle();
      expect(rig.finished, isTrue);
      expect(rig.result!.photoIds, <int>[3, 2]);
    });

    testWidgets('CC-0071 第 2 页挂起时恢复前台，旧页不污染新游标和选择', (tester) async {
      final album = _FakeAlbumChannel()
        ..pages.addAll([
          DevicePhotoPage(photos: [_photo(1)], hasMore: true, nextOffset: 1),
          DevicePhotoPage(photos: [_photo(2), _photo(1)], hasMore: true, nextOffset: 2),
          DevicePhotoPage(photos: [_photo(1), _photo(3)], hasMore: false, nextOffset: 4),
        ]);
      final rig = await _openAlbum(tester, album);
      await tester.tap(find.byKey(const Key('attachment-album-photo-1')));
      await tester.pump();
      final oldPage = album.suspended = Completer<DevicePhotoPage>();
      final more = find.byKey(const Key('attachment-album-load-more'));
      await tester.tap(more);
      await tester.pump();
      expect(album.queries.last, (1, 60));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-album-order-1')), findsOneWidget);
      oldPage.complete(DevicePhotoPage(photos: [_photo(9)], hasMore: false, nextOffset: 99));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-album-photo-9')), findsNothing);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(album.queries, [(0, 60), (1, 60), (0, 60), (2, 60)]);
      for (final id in [1, 2, 3]) {
        expect(find.byKey(Key('attachment-album-photo-$id')), findsOneWidget);
      }
      await tester.tap(find.byKey(const Key('attachment-album-done')));
      await tester.pumpAndSettle();
      expect(rig.result!.photoIds, [1]);
    });

    testWidgets('CC-0072 分页期间插入和删除同秒照片，续查不重不漏，刷新可见新图', (tester) async {
      final ids = <int>[5, 4, 3, 2, 1];
      final cursors = <int?>[];
      messenger.setMockMethodCallHandler(_channel, (call) async {
        if (call.method == kAlbumPhotoAccessMethod) return 'granted';
        expect(call.method, kAlbumQueryPhotosMethod);
        final args = call.arguments as Map<Object?, Object?>;
        final before = args['beforeId'] as int?;
        cursors.add(before);
        if (before != null) expect(args['beforeAdded'], 1000);
        final page = ids.where((id) => before == null || id < before).toList();
        return {
          'items': [
            for (final id in page.take(2))
              {'id': id, 'name': '$id.jpg', 'width': 10, 'height': 10, 'dateTaken': 1766200000000},
          ],
          'cursor': {'added': 1000},
          'hasMore': page.length > 2,
          'nextOffset': (args['offset']! as int) + page.take(2).length,
        };
      });
      await _openAlbum(tester, const MethodChannelAttachmentAlbumChannel());
      ids.insertAll(0, [7, 6]);
      Future<void> more() async {
        await tester.tap(find.byKey(const Key('attachment-album-load-more')));
        await tester.pumpAndSettle();
      }
      await more();
      ids.removeWhere((id) => id >= 4);
      await more();
      expect(cursors, [null, 4, 2]);
      for (var id = 1; id <= 5; id++) {
        expect(find.byKey(Key('attachment-album-photo-$id')), findsOneWidget);
      }
      ids.insert(0, 8);
      await tester.tap(find.byTooltip('刷新相册'));
      await tester.pumpAndSettle();
      expect(cursors.last, isNull);
      expect(find.byKey(const Key('attachment-album-photo-8')), findsOneWidget);
    });

    testWidgets('granted → 不弹申请；支持「加载更多」分页追加', (tester) async {
      final album = _FakeAlbumChannel()
        ..pages.addAll(<DevicePhotoPage>[
          DevicePhotoPage(
            photos: <DevicePhoto>[_photo(1), _photo(2)],
            hasMore: true,
            nextOffset: 2,
          ),
          DevicePhotoPage(
            photos: <DevicePhoto>[_photo(2), _photo(3)],
            hasMore: false,
            nextOffset: 4,
          ),
        ]);

      await _openAlbum(tester, album);
      expect(album.requestCalls, 0);
      expect(album.queries, <(int, int)>[(0, 60)]);
      expect(find.byKey(const Key('attachment-album-photo-1')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-load-more')), findsOneWidget);

      await tester.tap(find.byKey(const Key('attachment-album-load-more')));
      await tester.pumpAndSettle();
      expect(album.queries, <(int, int)>[(0, 60), (2, 60)]);
      expect(find.byKey(const Key('attachment-album-photo-2')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-photo-3')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-load-more')), findsNothing);
    });

    testWidgets('拒绝权限 → 说明 + 允许重试 + 系统照片选择器兜底', (tester) async {
      final album = _FakeAlbumChannel(
        status: PhotoAccessStatus.denied,
        requestedStatus: PhotoAccessStatus.granted,
      )..pages.add(
          DevicePhotoPage(
            photos: <DevicePhoto>[_photo(1)],
            hasMore: false,
            nextOffset: 1,
          ),
        );

      final rig = await _openAlbum(tester, album);
      expect(find.text(ChatCopy.attachmentAlbumPermissionDenied), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-allow')), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-album-system-picker')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('attachment-album-allow')));
      await tester.pumpAndSettle();
      expect(album.requestCalls, 1);
      expect(find.byKey(const Key('attachment-album-photo-1')), findsOneWidget);
      expect(rig.finished, isFalse);
    });

    testWidgets('拒绝后改用系统照片选择器 → 返回 systemPicker 结果', (tester) async {
      final album = _FakeAlbumChannel(status: PhotoAccessStatus.denied);
      final rig = await _openAlbum(tester, album);

      await tester.tap(find.byKey(const Key('attachment-album-system-picker')));
      await tester.pumpAndSettle();
      expect(rig.finished, isTrue);
      expect(rig.result!.useSystemPicker, isTrue);
      expect(rig.result!.photoIds, isEmpty);
    });

    testWidgets('永久拒绝 → 去系统设置 + 重新检查权限 + 系统选择器可用', (tester) async {
      final album = _FakeAlbumChannel(status: PhotoAccessStatus.permanentlyDenied);
      final rig = await _openAlbum(tester, album);
      expect(find.text(ChatCopy.attachmentAlbumPermissionBlocked), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-album-open-settings')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('attachment-album-allow')), findsOneWidget);
      expect(find.text('重新检查权限'), findsOneWidget);

      await tester.tap(find.byKey(const Key('attachment-album-system-picker')));
      await tester.pumpAndSettle();
      expect(rig.result!.useSystemPicker, isTrue);
    });

    testWidgets('空相册 → 空态说明 + 系统照片选择器', (tester) async {
      final album = _FakeAlbumChannel();
      final rig = await _openAlbum(tester, album);
      expect(find.text(ChatCopy.attachmentAlbumEmpty), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-album-system-picker')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('attachment-album-system-picker')));
      await tester.pumpAndSettle();
      expect(rig.result!.useSystemPicker, isTrue);
    });

    testWidgets('查询失败 → 错误文案 + 重试成功 + 系统选择器', (tester) async {
      final album = _FakeAlbumChannel()
        ..queryError = const AttachmentAlbumException(
          'failed',
          ChatCopy.attachmentAlbumUnavailable,
        );
      await _openAlbum(tester, album);

      expect(find.text(ChatCopy.attachmentAlbumUnavailable), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-retry')), findsOneWidget);
      expect(
        find.byKey(const Key('attachment-album-system-picker')),
        findsOneWidget,
      );

      album
        ..queryError = null
        ..pages.add(
          DevicePhotoPage(
            photos: <DevicePhoto>[_photo(5)],
            hasMore: false,
            nextOffset: 1,
          ),
        );
      await tester.tap(find.byKey(const Key('attachment-album-retry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attachment-album-photo-5')), findsOneWidget);
      expect(find.text(ChatCopy.attachmentAlbumUnavailable), findsNothing);
    });

    testWidgets('超过剩余图片配额不能继续勾选，并给出说明', (tester) async {
      final album = _FakeAlbumChannel()
        ..pages.add(
          DevicePhotoPage(
            photos: <DevicePhoto>[_photo(1), _photo(2), _photo(3)],
            hasMore: false,
            nextOffset: 3,
          ),
        );
      final rig = await _openAlbum(tester, album, remainingImages: 2);

      await tester.tap(find.byKey(const Key('attachment-album-photo-1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('attachment-album-photo-2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('attachment-album-photo-3')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('attachment-album-order-3')),
        findsNothing,
      );
      expect(find.text(ChatCopy.attachmentAlbumLimitReached(0)), findsOneWidget);
      expect(find.text(ChatCopy.attachmentAlbumDone(2, 2)), findsOneWidget);

      await tester.tap(find.byKey(const Key('attachment-album-done')));
      await tester.pumpAndSettle();
      expect(rig.result!.photoIds, <int>[1, 2]);
    });

    testWidgets('回到前台 → 重读相册（分组刷新）且已选顺序保留', (tester) async {
      final album = _FakeAlbumChannel()
        ..pages.add(
          DevicePhotoPage(
            photos: <DevicePhoto>[
              _photo(1, date: DateTime(2026, 12, 20, 10)),
              _photo(2, date: DateTime(2026, 12, 19, 10)),
            ],
            hasMore: false,
            nextOffset: 2,
          ),
        );
      await _openAlbum(tester, album, referenceNow: _kAlbumReference);
      await tester.tap(find.byKey(const Key('attachment-album-photo-2')));
      await tester.pump();
      expect(find.byKey(const Key('attachment-album-order-2')), findsOneWidget);

      // 用户在系统相册拍了一张新照片后回到本页。
      album.pages.add(
        DevicePhotoPage(
          photos: <DevicePhoto>[_photo(3, date: DateTime(2026, 12, 20, 11))],
          hasMore: false,
          nextOffset: 1,
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(album.queries, <(int, int)>[(0, 60), (0, 60)]);
      expect(find.byKey(const Key('attachment-album-photo-3')), findsOneWidget);
      expect(find.byKey(const Key('attachment-album-photo-1')), findsNothing);
      expect(
        find.byKey(const Key('attachment-album-order-2')),
        findsNothing,
        reason: '重读后的清单里没有 2，勾选标记随之消失',
      );
      expect(
        find.text(ChatCopy.attachmentAlbumDone(1, 9)),
        findsOneWidget,
        reason: '已选 ID 保留（清单变化不清选择）',
      );
    });

    testWidgets('取消 → 返回 null', (tester) async {
      final album = _FakeAlbumChannel()
        ..pages.add(
          DevicePhotoPage(
            photos: <DevicePhoto>[_photo(1)],
            hasMore: false,
            nextOffset: 1,
          ),
        );
      final rig = await _openAlbum(tester, album);
      await tester.tap(find.byKey(const Key('attachment-album-cancel')));
      await tester.pumpAndSettle();
      expect(rig.finished, isTrue);
      expect(rig.result, isNull);
    });
  });

  test('照片日期分组：今天 / 昨天 / 年月日', () {
    final now = DateTime(2026, 12, 20, 12);
    expect(photoDayLabel(DateTime(2026, 12, 20, 1), now: now), '今天');
    expect(photoDayLabel(DateTime(2026, 12, 19, 23), now: now), '昨天');
    expect(photoDayLabel(DateTime(2026, 12, 18, 8), now: now), '2026年12月18日');
  });

  test('照片日期分组：相邻自然日边界（月初 / 元旦 / 闰日 / 跨零点）', () {
    // 月初：3 月 1 日的昨天是 2 月 28 日（平年）。
    final march1 = DateTime(2026, 3, 1, 12);
    expect(photoDayLabel(DateTime(2026, 3, 1, 0, 1), now: march1), '今天');
    expect(photoDayLabel(DateTime(2026, 2, 28, 23, 59), now: march1), '昨天');

    // 元旦：1 月 1 日的昨天是上一年的 12 月 31 日。
    final newYear = DateTime(2027, 1, 1, 12);
    expect(photoDayLabel(DateTime(2026, 12, 31, 23, 59), now: newYear), '昨天');
    expect(
      photoDayLabel(DateTime(2026, 12, 30, 8), now: newYear),
      '2026年12月30日',
    );

    // 闰日：2028 年 2 月 29 日的昨天是 2 月 28 日，前天是 2 月 27 日。
    final leapDay = DateTime(2028, 2, 29, 12);
    expect(photoDayLabel(DateTime(2028, 2, 28, 23, 59), now: leapDay), '昨天');
    expect(photoDayLabel(DateTime(2028, 2, 27, 0), now: leapDay), '2028年2月27日');

    // 跨零点：23:59 与次日 00:01 是相邻自然日，不是「不足 24 小时」。
    final justAfterMidnight = DateTime(2026, 12, 21, 0, 1);
    expect(
      photoDayLabel(DateTime(2026, 12, 20, 23, 59), now: justAfterMidnight),
      '昨天',
    );
    expect(
      photoDayLabel(DateTime(2026, 12, 21, 0, 0), now: justAfterMidnight),
      '今天',
    );
  });

  test('照片日期分组：按自然日而非 24 小时比较（夏令时地区仍算昨天）', () {
    // 构造「基准时刻与样本只差 23 小时、但落在相邻日历日」的一对时刻：
    // 若用 `difference(...).inDays` 会被算成 0（今天），按自然日应为昨天。
    final sample = DateTime(2026, 12, 20, 23, 30);
    final now = sample.add(const Duration(hours: 23));
    expect(now.day, 21, reason: '前置：仅差 23 小时但已跨自然日');
    expect(photoDayLabel(sample, now: now), '昨天');
  });
}
