// ============================================================================
// test/chat/attachment_draft_quota_test.dart —— 草稿配额与附件摘要（纯规则）
// ----------------------------------------------------------------------------
// 契约：每条待发送消息最多 9 张图片、3 个非图片文件，两套配额分别计数；
// 处理中与已成功项占用配额，失败项自动释放；纯附件占位按数量摘要。
// ============================================================================

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const ChatAttachment _image = ChatAttachment(
  kind: AttachmentKind.image,
  name: 'a.jpg',
  bytes: 10,
  path: '/cache/a.jpg',
  width: 10,
  height: 10,
);

const ChatAttachment _text = ChatAttachment(
  kind: AttachmentKind.text,
  name: 'a.txt',
  bytes: 10,
  path: '/cache/a.txt',
);

const ChatAttachment _pdf = ChatAttachment(
  kind: AttachmentKind.pdf,
  name: 'a.pdf',
  bytes: 10,
  pages: <AttachmentPage>[],
  totalPages: 0,
);

const ChatAttachment _docx = ChatAttachment(
  kind: AttachmentKind.docx,
  name: 'a.docx',
  bytes: 10,
  path: '/cache/a.txt',
);

const AttachmentFailure _failed = AttachmentFailure(
  code: AttachmentErrorCode.ioFailed,
  message: '读取失败',
);

DraftAttachment _ready(String id, ChatAttachment attachment) {
  return DraftAttachment.ready(
    id: id,
    source: AttachmentSource.file,
    attachment: attachment,
  );
}

void main() {
  group('草稿配额', () {
    test('processing 与 ready 占用配额，failed 不占配额', () {
      const processing = DraftAttachment.processing(
        id: 'p1',
        source: AttachmentSource.camera,
        quota: AttachmentQuota.image,
      );
      final drafts = <DraftAttachment>[
        processing,
        _ready('r1', _image),
        _ready('r2', _pdf),
        const DraftAttachment.failed(
          id: 'f1',
          source: AttachmentSource.file,
          failure: _failed,
        ),
      ];

      expect(processing.occupiesQuota, isTrue);
      expect(processing.reservedQuota, AttachmentQuota.image);
      expect(attachmentQuotaUsed(drafts, AttachmentQuota.image), 2);
      expect(attachmentQuotaUsed(drafts, AttachmentQuota.file), 1);
      expect(remainingAttachmentQuota(drafts, AttachmentQuota.image), 7);
      expect(remainingAttachmentQuota(drafts, AttachmentQuota.file), 2);
    });

    test('ready 按附件类型自动占用对应配额', () {
      expect(_ready('i', _image).reservedQuota, AttachmentQuota.image);
      expect(_ready('t', _text).reservedQuota, AttachmentQuota.file);
      expect(_ready('p', _pdf).reservedQuota, AttachmentQuota.file);
      expect(_ready('d', _docx).reservedQuota, AttachmentQuota.file);
    });

    test('9 图 + 3 文件可同时占满，两套配额互不挤占', () {
      final drafts = <DraftAttachment>[
        for (var index = 0; index < 9; index += 1) _ready('i$index', _image),
        for (var index = 0; index < 3; index += 1) _ready('f$index', _text),
      ];

      expect(attachmentQuotaUsed(drafts, AttachmentQuota.image), 9);
      expect(attachmentQuotaUsed(drafts, AttachmentQuota.file), 3);
      expect(remainingAttachmentQuota(drafts, AttachmentQuota.image), 0);
      expect(remainingAttachmentQuota(drafts, AttachmentQuota.file), 0);
    });

    test('剩余配额不会出现负数（超限脏数据也夹到 0）', () {
      final drafts = <DraftAttachment>[
        for (var index = 0; index < 11; index += 1) _ready('i$index', _image),
        for (var index = 0; index < 4; index += 1) _ready('f$index', _text),
      ];

      expect(remainingAttachmentQuota(drafts, AttachmentQuota.image), 0);
      expect(remainingAttachmentQuota(drafts, AttachmentQuota.file), 0);
    });

    test('attachmentsWithinQuota：0/8/9 图与 0/2/3 文件边界', () {
      final nineImages = List<ChatAttachment>.filled(9, _image);
      final tenImages = List<ChatAttachment>.filled(10, _image);
      final threeFiles = List<ChatAttachment>.filled(3, _text);
      final fourFiles = List<ChatAttachment>.filled(4, _text);

      expect(attachmentsWithinQuota(const <ChatAttachment>[]), isTrue);
      expect(attachmentsWithinQuota(nineImages), isTrue);
      expect(attachmentsWithinQuota(tenImages), isFalse);
      expect(attachmentsWithinQuota(threeFiles), isTrue);
      expect(attachmentsWithinQuota(fourFiles), isFalse);
      expect(
        attachmentsWithinQuota(<ChatAttachment>[...nineImages, ...threeFiles]),
        isTrue,
      );
    });
  });

  group('附件摘要与占位', () {
    test('按图片 / 非图片分别计数，顺序固定为图片在前', () {
      expect(attachmentSummaryLabel(const <ChatAttachment>[]), '');
      expect(attachmentSummaryLabel(<ChatAttachment>[_image]), '1 张图片');
      expect(
        attachmentSummaryLabel(<ChatAttachment>[_pdf, _image]),
        '1 张图片、1 个文件',
      );
      expect(
        attachmentSummaryLabel(<ChatAttachment>[_text, _pdf, _image, _image]),
        '2 张图片、2 个文件',
      );
    });

    test('单个附件保留文件名；多个附件用数量摘要', () {
      expect(
        attachmentMessagePlaceholder(<ChatAttachment>[_pdf]),
        '[附件：a.pdf]',
      );
      expect(
        attachmentMessagePlaceholder(<ChatAttachment>[_image, _text, _docx]),
        '[附件：1 张图片、2 个文件]',
      );
    });
  });
}
