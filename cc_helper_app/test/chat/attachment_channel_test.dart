import 'dart:async';
import 'dart:convert';

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_channel.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const MethodChannel _platformChannel = MethodChannel('cc_helper/attachment');

const ChatAttachment _image = ChatAttachment(
  kind: AttachmentKind.image,
  name: 'IMG_1.jpg',
  bytes: 102400,
  path: '/cache/attachments/1.jpg',
  width: 1568,
  height: 1176,
);

const Map<Object?, Object?> _imageReply = <Object?, Object?>{
  'kind': 'image',
  'name': 'IMG_1.jpg',
  'bytes': 102400,
  'path': '/cache/attachments/1.jpg',
  'width': 1568,
  'height': 1176,
};

const Map<Object?, Object?> _pdfReply = <Object?, Object?>{
  'kind': 'pdf',
  'name': '报告.pdf',
  'bytes': 204800,
  'pages': <Object?>[
    <Object?, Object?>{
      'path': '/cache/attachments/2.jpg',
      'width': 904,
      'height': 1280,
    },
  ],
  'totalPages': 5,
};

class _FakeChannel implements AttachmentChannel {
  _FakeChannel(this.result);

  final AttachmentPickResult result;
  int photoCalls = 0;
  int imageCalls = 0;
  int fileCalls = 0;
  int? lastImageLimit;
  int? lastFileLimit;
  int? lastFileImageLimit;

  @override
  Future<AttachmentPickResult> takePhoto() async {
    photoCalls += 1;
    return result;
  }

  @override
  Future<AttachmentPickResult> pickImages(int limit) async {
    imageCalls += 1;
    lastImageLimit = limit;
    return result;
  }

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  }) async {
    fileCalls += 1;
    lastFileLimit = limit;
    lastFileImageLimit = imageLimit;
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(_platformChannel, null);
  });

  test('通道常量与多选契约一致', () {
    expect(kAttachmentChannelName, 'cc_helper/attachment');
    expect(kAttachmentTakePhotoMethod, 'takePhoto');
    expect(kAttachmentPickImagesMethod, 'pickImages');
    expect(kAttachmentPickFilesMethod, 'pickFiles');
    expect(kAttachmentTimeout, const Duration(minutes: 2));
  });

  test('takePhoto 无参数调用，返回单个附件', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(_platformChannel, (call) async {
      calls.add(call);
      return _imageReply;
    });

    final result = await const MethodChannelAttachmentChannel().takePhoto();

    expect(result.attachments, <ChatAttachment>[_image]);
    expect(calls.single.method, 'takePhoto');
    expect(calls.single.arguments, isNull);
  });

  test('pickImages 传入剩余图片配额，按原顺序解析成功与逐项失败', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(_platformChannel, (call) async {
      calls.add(call);
      return <Object?, Object?>{
        'items': <Object?>[
          <Object?, Object?>{'attachment': _imageReply},
          <Object?, Object?>{
            'error': <Object?, Object?>{
              'code': AttachmentErrorCode.decodeFailed,
              'name': '坏图.png',
            },
          },
          <Object?, Object?>{'attachment': _pdfReply},
        ],
      };
    });

    final result = await const MethodChannelAttachmentChannel().pickImages(7);

    expect(calls.single.method, 'pickImages');
    expect(calls.single.arguments, <String, Object?>{'limit': 7});
    expect(result.hasPartialFailure(), isTrue);
    expect(result.attachments, hasLength(2));
    expect(result.attachments.first, _image);
    expect(result.attachments.last.kind, AttachmentKind.pdf);
    expect(result.itemFailures.single.code, AttachmentErrorCode.decodeFailed);
    expect(result.itemFailures.single.name, '坏图.png');
    expect(result.itemFailures.single.message, ChatCopy.attachmentDecodeFailed);
    expect(
      result.items.map((item) => item.attachment != null),
      <bool>[true, false, true],
    );
  });

  test('pickFiles 分别传图片与文件配额，并保留逐项配额失败', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(_platformChannel, (call) async {
      calls.add(call);
      return <Object?, Object?>{
        'items': <Object?>[
          <Object?, Object?>{
            'error': <Object?, Object?>{
              'code': AttachmentErrorCode.fileQuotaExceeded,
              'name': '第四个.pdf',
            },
          },
          <Object?, Object?>{'attachment': _imageReply},
        ],
      };
    });

    final result = await const MethodChannelAttachmentChannel().pickFiles(
      3,
      imageLimit: 9,
    );

    expect(calls.single.method, 'pickFiles');
    expect(calls.single.arguments, <String, Object?>{
      'imageLimit': 9,
      'fileLimit': 3,
    });
    expect(result.itemFailures.single.code, AttachmentErrorCode.fileQuotaExceeded);
    expect(result.itemFailures.single.message, ChatCopy.attachmentFileQuotaExceeded);
    expect(result.attachments.single, _image);
  });

  test('用户取消返回 cancelled，不是失败', () async {
    messenger.setMockMethodCallHandler(_platformChannel, (call) async => null);

    final result = await const MethodChannelAttachmentChannel().pickImages(3);

    expect(result.isCancelled(), isTrue);
    expect(result.isFailed(), isFalse);
    expect(result.items, isEmpty);
  });

  test('剩余配额为零时在 Dart 侧直接拒绝，不调原生', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(_platformChannel, (call) async {
      calls += 1;
      return null;
    });
    const channel = MethodChannelAttachmentChannel();

    final noImages = await channel.pickImages(0);
    final noFiles = await channel.pickFiles(0, imageLimit: 0);

    expect(noImages.failure!.code, AttachmentErrorCode.imageQuotaExceeded);
    expect(noImages.failure!.message, ChatCopy.attachmentImageQuotaExceeded);
    expect(noFiles.failure!.code, AttachmentErrorCode.fileQuotaExceeded);
    expect(noFiles.failure!.message, ChatCopy.attachmentFileQuotaExceeded);
    expect(calls, 0);
  });

  test('原生错误码映射到 ChatCopy，未知码保留原码', () async {
    const expected = <String, String>{
      'busy': ChatCopy.attachmentBusy,
      'no_camera': ChatCopy.attachmentNoCamera,
      'unsupported_type': ChatCopy.attachmentUnsupportedType,
      'too_large': ChatCopy.attachmentTooLarge,
      'decode_failed': ChatCopy.attachmentDecodeFailed,
      'pdf_encrypted': ChatCopy.attachmentPdfEncrypted,
      'pdf_damaged': ChatCopy.attachmentPdfDamaged,
      'pdf_render_failed': ChatCopy.attachmentPdfRenderFailed,
      'pdf_save_failed': ChatCopy.attachmentPdfSaveFailed,
      'io_failed': ChatCopy.attachmentIoFailed,
    };
    for (final entry in expected.entries) {
      messenger.setMockMethodCallHandler(_platformChannel, (call) async {
        throw PlatformException(code: entry.key, message: '内部细节');
      });
      final result = await const MethodChannelAttachmentChannel().pickImages(2);
      expect(result.failure!.code, entry.key);
      expect(result.failure!.message, entry.value);
    }
    expect(
      attachmentFailureOf('future_code').message,
      ChatCopy.attachmentFailed,
    );
  });

  test('通道缺失与异常都收成可读失败', () async {
    const channel = MethodChannelAttachmentChannel();
    final missing = await channel.takePhoto();
    expect(missing.failure!.code, AttachmentErrorCode.unavailable);
    expect(missing.failure!.message, ChatCopy.cameraNotAvailable);

    messenger.setMockMethodCallHandler(_platformChannel, (call) async {
      throw StateError('engine exploded');
    });
    final failed = await channel.pickFiles(1, imageLimit: 1);
    expect(failed.failure!.code, AttachmentErrorCode.failed);
    expect(failed.failure!.message, ChatCopy.attachmentFailed);
  });

  test('批量结构不符合契约时整体失败为 malformed', () async {
    final badReplies = <Object?>[
      'oops',
      <Object?, Object?>{'items': 'not-a-list'},
      <Object?, Object?>{
        'items': <Object?>['not-a-map'],
      },
      <Object?, Object?>{
        'items': <Object?>[
          <Object?, Object?>{'neither': 'attachment-nor-error'},
        ],
      },
      <Object?, Object?>{
        'items': <Object?>[
          <Object?, Object?>{
            'error': <Object?, Object?>{'name': 'missing-code.txt'},
          },
        ],
      },
    ];
    for (final reply in badReplies) {
      messenger.setMockMethodCallHandler(
        _platformChannel,
        (call) async => reply,
      );
      final result = await const MethodChannelAttachmentChannel().pickFiles(2);
      expect(result.failure!.code, AttachmentErrorCode.malformed, reason: '$reply');
    }
  });

  testWidgets('超时返回 timeout，迟到结果被丢弃', (tester) async {
    final completer = Completer<Object?>();
    messenger.setMockMethodCallHandler(_platformChannel, (call) {
      return completer.future;
    });
    AttachmentPickResult? result;
    unawaited(
      const MethodChannelAttachmentChannel().pickImages(3).then((value) {
        result = value;
      }),
    );
    await tester.pump();
    await tester.pump(kAttachmentTimeout + const Duration(milliseconds: 1));
    expect(result!.failure!.code, AttachmentErrorCode.timeout);

    completer.complete(<Object?, Object?>{
      'items': <Object?>[
        <Object?, Object?>{'attachment': _imageReply},
      ],
    });
    await tester.pump();
    expect(result!.failure!.code, AttachmentErrorCode.timeout);
  });

  test('provider 默认实装，也可注入假通道并传递配额', () async {
    final fake = _FakeChannel(AttachmentPickResult.attached(_image));
    final container = ProviderContainer(
      overrides: [attachmentChannelProvider.overrideWithValue(fake)],
    );
    addTearDown(container.dispose);
    final channel = container.read(attachmentChannelProvider);

    expect(identical(channel, fake), isTrue);
    expect((await channel.pickImages(4)).attachments.single, _image);
    await channel.pickFiles(2, imageLimit: 6);
    expect(fake.lastImageLimit, 4);
    expect(fake.lastFileLimit, 2);
    expect(fake.lastFileImageLimit, 6);
  });

  group('附件模型 JSON', () {
    test('image / pdf / text 往返只写非空字段', () {
      final pdf = ChatAttachment.fromNative(_pdfReply);
      const text = ChatAttachment(
        kind: AttachmentKind.text,
        name: '备注.txt',
        bytes: 60,
        path: '/cache/attachments/3.txt',
      );

      expect(ChatAttachment.fromJson(_image.toJson()), _image);
      expect(ChatAttachment.fromJson(pdf.toJson()), pdf);
      expect(ChatAttachment.fromJson(text.toJson()), text);
      expect(jsonEncode(pdf.toJson()), isNot(contains('base64')));
    });

    test('读回宽容：坏字段读成空值，不是 Map 的页跳过', () {
      final odd = ChatAttachment.fromJson(const <String, Object?>{
        'kind': 'pdf',
        'name': 'a.pdf',
        'bytes': 'many',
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
      expect(odd.pages.single.width, 0);
      expect(odd.totalPages, 2);
    });
  });
}
