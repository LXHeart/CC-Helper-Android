// ============================================================================
// test/chat/attachment_channel_test.dart —— 拍照与选文件的原生通道封装
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 3 条
//       + 测试条目「成功、取消返回 null、busy、超时、错误码到文案的映射」。
//
// 【方法】用 `TestDefaultBinaryMessengerBinding` 给 `cc_helper/attachment`
//   打桩（**不碰真机、不依赖真实 MethodChannel 实现**）：
//   · 成功 / 取消 / busy / 各错误码 / 结构不对 → 假处理器直接回包或抛异常；
//   · 超时 → 假处理器永不回包，用 testWidgets 的假时钟推过 2 分钟；
//   · 通道缺失 → 不挂处理器（MissingPluginException）；
//   · 另钉住附件模型的 JSON 往返（toJson 只写非空字段，fromJson 宽容读回）。
// ============================================================================

import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const MethodChannel _platformChannel = MethodChannel('cc_helper/attachment');

const ChatAttachment _expectedImage = ChatAttachment(
  kind: 'image',
  name: '拍照-20261204-101010.jpg',
  bytes: 102400,
  path: '/cache/attachments/1-1.jpg',
  width: 1568,
  height: 1176,
);

/// 原生返回值的样子（键与 AttachmentNative.kt 的返回字段一致）。
const Map<Object?, Object?> _imageReply = <Object?, Object?>{
  'kind': 'image',
  'name': '拍照-20261204-101010.jpg',
  'bytes': 102400,
  'path': '/cache/attachments/1-1.jpg',
  'width': 1568,
  'height': 1176,
};

const Map<Object?, Object?> _pdfReply = <Object?, Object?>{
  'kind': 'pdf',
  'name': '报告.pdf',
  'bytes': 204800,
  'pages': <Object?>[
    <Object?, Object?>{
      'path': '/cache/attachments/2-1.jpg',
      'width': 904,
      'height': 1280,
    },
    <Object?, Object?>{
      'path': '/cache/attachments/2-2.jpg',
      'width': 904,
      'height': 1280,
    },
  ],
  'totalPages': 5,
};

const Map<Object?, Object?> _docxReply = <Object?, Object?>{
  'kind': 'docx',
  'name': '说明.docx',
  'bytes': 4096,
  'path': '/cache/attachments/3-1.txt',
};

class _FakeChannel implements AttachmentChannel {
  _FakeChannel(this._result);

  final AttachmentPickResult _result;
  int takePhotoCalls = 0;
  int pickFileCalls = 0;

  @override
  Future<AttachmentPickResult> takePhoto() async {
    takePhotoCalls += 1;
    return _result;
  }

  @override
  Future<AttachmentPickResult> pickFile() async {
    pickFileCalls += 1;
    return _result;
  }
}

void main() {
  // ⚠️ 平台通道替身要靠测试绑定（必须先初始化）。
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    // ⚠️ 拆掉通道替身（别漏到别的用例）。
    messenger.setMockMethodCallHandler(_platformChannel, null);
  });

  group('通道常量与契约一致', () {
    test('通道名 / 方法名 / 整体超时', () {
      expect(kAttachmentChannelName, 'cc_helper/attachment');
      expect(kAttachmentTakePhotoMethod, 'takePhoto');
      expect(kAttachmentPickFileMethod, 'pickFile');
      expect(kAttachmentTimeout, const Duration(minutes: 2));
    });
  });

  group('MethodChannelAttachmentChannel', () {
    test('成功：原生返回的 Map 解析成附件，调用不带参数', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(_platformChannel, (call) async {
        calls.add(call);
        return _imageReply;
      });

      final result = await const MethodChannelAttachmentChannel().takePhoto();

      expect(result.isCancelled(), isFalse);
      expect(result.isFailed(), isFalse);
      expect(result.attachment, _expectedImage);
      expect(calls.single.method, 'takePhoto');
      expect(calls.single.arguments, isNull, reason: '契约：takePhoto 无参数');
    });

    test('成功：pdf 的 pages / totalPages 与 text·docx 的 path 各就各位', () async {
      const channel = MethodChannelAttachmentChannel();
      var reply = _pdfReply;
      messenger.setMockMethodCallHandler(
        _platformChannel,
        (call) async => reply,
      );

      final pdf = await channel.pickFile();
      expect(pdf.attachment, isNotNull);
      expect(pdf.attachment!.kind, AttachmentKind.pdf);
      expect(pdf.attachment!.path, isNull, reason: 'pdf 没有顶层 path');
      expect(pdf.attachment!.pages, hasLength(2));
      expect(
        pdf.attachment!.pages.first,
        const AttachmentPage(
          path: '/cache/attachments/2-1.jpg',
          width: 904,
          height: 1280,
        ),
      );
      expect(pdf.attachment!.totalPages, 5);

      reply = _docxReply;
      final docx = await channel.pickFile();
      expect(docx.attachment!.isTextual(), isTrue);
      expect(docx.attachment!.path, '/cache/attachments/3-1.txt');
      expect(docx.attachment!.pages, isEmpty);
    });

    test('用户取消：原生返回 null → isCancelled，不是失败', () async {
      messenger.setMockMethodCallHandler(
        _platformChannel,
        (call) async => null,
      );

      final result = await const MethodChannelAttachmentChannel().pickFile();

      expect(result.isCancelled(), isTrue);
      expect(result.isFailed(), isFalse);
      expect(result.attachment, isNull);
      expect(result.failure, isNull);
    });

    test('在途时再次调用：原生回 busy → busy 文案，不抛异常', () async {
      messenger.setMockMethodCallHandler(_platformChannel, (call) async {
        throw PlatformException(code: 'busy');
      });

      final result = await const MethodChannelAttachmentChannel().takePhoto();

      expect(result.isFailed(), isTrue);
      expect(result.attachment, isNull);
      expect(result.failure!.code, AttachmentErrorCode.busy);
      expect(result.failure!.message, ChatCopy.attachmentBusy);
    });

    test('8 个原生错误码 → ChatCopy 文案，逐个经通道核对', () async {
      const expected = <String, String>{
        'busy': ChatCopy.attachmentBusy,
        'no_camera': ChatCopy.attachmentNoCamera,
        'unsupported_type': ChatCopy.attachmentUnsupportedType,
        'too_large': ChatCopy.attachmentTooLarge,
        'decode_failed': ChatCopy.attachmentDecodeFailed,
        'pdf_encrypted': ChatCopy.attachmentPdfEncrypted,
        'pdf_damaged': ChatCopy.attachmentPdfDamaged,
        'io_failed': ChatCopy.attachmentIoFailed,
      };
      expect(expected, hasLength(8), reason: '契约「原生设计」列的 8 个错误码');
      for (final entry in expected.entries) {
        messenger.setMockMethodCallHandler(_platformChannel, (call) async {
          throw PlatformException(code: entry.key, message: '内部细节不应回显');
        });
        final result = await const MethodChannelAttachmentChannel().pickFile();
        expect(result.isFailed(), isTrue, reason: entry.key);
        expect(result.failure!.code, entry.key);
        expect(
          result.failure!.message,
          entry.value,
          reason: '${entry.key} 的文案',
        );
      }
    });

    test('attachmentFailureOf：Dart 侧错误码与未知错误码', () {
      expect(
        attachmentFailureOf(AttachmentErrorCode.timeout).message,
        ChatCopy.attachmentTimeout,
      );
      final unknown = attachmentFailureOf('something_new');
      expect(unknown.code, 'something_new', reason: '未知错误码保留原码');
      expect(unknown.message, ChatCopy.attachmentFailed);
    });

    test('通道缺失：拍照 → cameraNotAvailable；选文件 → attachNotAvailable', () async {
      // 不挂处理器 = 没有 Kotlin 侧实现（MissingPluginException）。
      const channel = MethodChannelAttachmentChannel();

      final photo = await channel.takePhoto();
      expect(photo.isFailed(), isTrue);
      expect(photo.failure!.code, AttachmentErrorCode.unavailable);
      expect(photo.failure!.message, ChatCopy.cameraNotAvailable);

      final picked = await channel.pickFile();
      expect(picked.isFailed(), isTrue);
      expect(picked.failure!.code, AttachmentErrorCode.unavailable);
      expect(picked.failure!.message, ChatCopy.attachNotAvailable);
    });

    test('返回结构不符合契约 → 通用失败文案，code = malformed', () async {
      const badReplies = <Object?>[
        'oops',
        <Object?, Object?>{'kind': 'video', 'name': 'a.mp4', 'bytes': 1},
        <Object?, Object?>{'kind': 'image', 'name': 'a.jpg'},
        <Object?, Object?>{
          'kind': 'image',
          'name': 'a.jpg',
          'bytes': 10,
          'path': '/cache/a.jpg',
          'width': 'wide',
          'height': 20,
        },
        <Object?, Object?>{
          'kind': 'pdf',
          'name': 'a.pdf',
          'bytes': 10,
          'totalPages': 2,
        },
        <Object?, Object?>{
          'kind': 'pdf',
          'name': 'a.pdf',
          'bytes': 10,
          'pages': <Object?>['not-a-map'],
          'totalPages': 2,
        },
        <Object?, Object?>{'kind': 'docx', 'name': 'a.docx', 'bytes': 10},
      ];
      for (final reply in badReplies) {
        messenger.setMockMethodCallHandler(
          _platformChannel,
          (call) async => reply,
        );
        final result = await const MethodChannelAttachmentChannel().pickFile();
        expect(result.isFailed(), isTrue, reason: '应判为结构不对：$reply');
        expect(
          result.failure!.code,
          AttachmentErrorCode.malformed,
          reason: '$reply',
        );
        expect(result.failure!.message, ChatCopy.attachmentFailed);
      }
    });

    test('处理器抛出 PlatformException 之外的异常 → 不抛出，回通用失败文案', () async {
      // 原生处理器若抛了 Kotlin 侧未兜住的异常，引擎回的是 code=error 的信封，
      // 不是契约里的 8 个错误码；通道封装必须把它收成一句可读的失败。
      messenger.setMockMethodCallHandler(_platformChannel, (call) async {
        throw StateError('engine exploded');
      });

      final result = await const MethodChannelAttachmentChannel().takePhoto();

      expect(result.isFailed(), isTrue);
      expect(result.attachment, isNull);
      expect(result.failure!.code, AttachmentErrorCode.failed);
      expect(result.failure!.message, ChatCopy.attachmentFailed);
    });

    testWidgets('超时：2 分钟内没有结果 → 超时文案；之后迟到的结果被丢弃', (tester) async {
      final completer = Completer<Object?>();
      var invoked = 0;
      messenger.setMockMethodCallHandler(_platformChannel, (call) {
        invoked += 1;
        return completer.future;
      });

      AttachmentPickResult? result;
      var settled = false;
      unawaited(
        const MethodChannelAttachmentChannel().takePhoto().then((value) {
          result = value;
          settled = true;
        }),
      );

      await tester.pump(); // 让调用真正发出去
      expect(invoked, 1);
      expect(settled, isFalse);

      await tester.pump(kAttachmentTimeout - const Duration(milliseconds: 1));
      expect(settled, isFalse, reason: '2 分钟内不算超时');

      await tester.pump(const Duration(milliseconds: 2));
      expect(settled, isTrue, reason: '过了 2 分钟要兜底');
      expect(result!.isFailed(), isTrue);
      expect(result!.failure!.code, AttachmentErrorCode.timeout);
      expect(result!.failure!.message, ChatCopy.attachmentTimeout);

      // 原生迟到的成功结果：必须被丢弃，不能把超时结果改掉，也不能抛未处理异常。
      completer.complete(_imageReply);
      await tester.pump();
      expect(result!.failure!.code, AttachmentErrorCode.timeout);
      expect(result!.attachment, isNull);
    });

    test('超时后迟到的错误同样被丢弃', () async {
      final completer = Completer<Object?>();
      messenger.setMockMethodCallHandler(
        _platformChannel,
        (call) => completer.future,
      );
      const channel = MethodChannelAttachmentChannel(
        timeout: Duration(milliseconds: 20),
      );

      // 外层再兜一道 5 秒：实现里若没了超时，用例 5 秒内失败，而不是干等到用例超时。
      final result = await channel.pickFile().timeout(
        const Duration(seconds: 5),
      );
      expect(result.failure!.code, AttachmentErrorCode.timeout);

      completer.completeError(PlatformException(code: 'io_failed'));
      await Future<void>.delayed(Duration.zero);
      expect(result.failure!.code, AttachmentErrorCode.timeout);
    });
  });

  group('attachmentChannelProvider', () {
    test('默认是 MethodChannel 实装', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(attachmentChannelProvider),
        isA<MethodChannelAttachmentChannel>(),
      );
    });

    test('用 override 注入假通道（不依赖真实 MethodChannel）', () async {
      final fake = _FakeChannel(
        const AttachmentPickResult.attached(_expectedImage),
      );
      final container = ProviderContainer(
        overrides: [attachmentChannelProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);

      final channel = container.read(attachmentChannelProvider);
      expect(identical(channel, fake), isTrue);
      expect((await channel.takePhoto()).attachment, _expectedImage);
      expect((await channel.pickFile()).attachment, _expectedImage);
      expect(fake.takePhotoCalls, 1);
      expect(fake.pickFileCalls, 1);
    });
  });

  // ==========================================================================
  // 附件模型 ⇄ JSON（后续任务把它作为附件元数据持久化；这里先钉住往返一致）
  // ==========================================================================
  group('附件模型 · JSON 往返', () {
    test('image → JSON 只写非空字段；读回相等', () {
      final json = _expectedImage.toJson();

      expect(json, <String, Object?>{
        'kind': 'image',
        'name': '拍照-20261204-101010.jpg',
        'bytes': 102400,
        'path': '/cache/attachments/1-1.jpg',
        'width': 1568,
        'height': 1176,
      });
      expect(ChatAttachment.fromJson(json), _expectedImage);
    });

    test('pdf → JSON 字符串逐字一致（pages / totalPages）；解码读回相等', () {
      final pdf = ChatAttachment.fromNative(_pdfReply);

      expect(
        jsonEncode(pdf.toJson()),
        '{"kind":"pdf","name":"报告.pdf","bytes":204800,'
        '"pages":['
        '{"path":"/cache/attachments/2-1.jpg","width":904,"height":1280},'
        '{"path":"/cache/attachments/2-2.jpg","width":904,"height":1280}],'
        '"totalPages":5}',
      );
      final decoded =
          jsonDecode(jsonEncode(pdf.toJson())) as Map<String, Object?>;
      expect(ChatAttachment.fromJson(decoded), pdf);
    });

    test('text / docx → JSON 不带尺寸与页；读回相等', () {
      const text = ChatAttachment(
        kind: AttachmentKind.text,
        name: '备注.txt',
        bytes: 60,
        path: '/cache/attachments/3-1.txt',
      );

      expect(text.toJson(), <String, Object?>{
        'kind': 'text',
        'name': '备注.txt',
        'bytes': 60,
        'path': '/cache/attachments/3-1.txt',
      });
      expect(ChatAttachment.fromJson(text.toJson()), text);

      final docx = ChatAttachment.fromNative(_docxReply);
      expect(ChatAttachment.fromJson(docx.toJson()), docx);
    });

    test('读回宽容：缺字段 / 类型不符 → 空串、0、空列表；不是 Map 的页跳过', () {
      final empty = ChatAttachment.fromJson(const <String, Object?>{});

      expect(empty.kind, '');
      expect(empty.name, '');
      expect(empty.bytes, 0);
      expect(empty.path, isNull);
      expect(empty.pages, isEmpty);
      expect(empty.totalPages, isNull);

      final odd = ChatAttachment.fromJson(const <String, Object?>{
        'kind': 'pdf',
        'name': 'a.pdf',
        'bytes': 'many',
        'path': 7,
        'pages': <Object?>[
          <Object?, Object?>{
            'path': '/cache/p1.jpg',
            'width': 'wide',
            'height': 20,
          },
          'not-a-map',
        ],
        'totalPages': 2.0,
      });

      expect(odd.bytes, 0);
      expect(odd.path, isNull);
      expect(odd.pages, hasLength(1));
      expect(
        odd.pages.single,
        const AttachmentPage(path: '/cache/p1.jpg', width: 0, height: 20),
      );
      expect(odd.totalPages, 2, reason: '整数形的 num（2.0）按整数读');
    });
  });
}
