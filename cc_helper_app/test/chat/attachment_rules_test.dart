// ============================================================================
// test/chat/attachment_rules_test.dart —— 附件复核与限幅规则（纯函数）
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 2 条
//       + 测试条目「白名单复核、截断、页数上限、总量上限丢页」。
//
// 【覆盖】
//   R1 白名单复核：四类各自的扩展名通过；kind 与扩展名不匹配拒绝；kind 不在四类
//      之内拒绝；压缩包拒绝；显示名没有扩展名（原生按 MIME 判的）放行；
//      扩展名大小写不敏感；
//   R2 大小上限：恰好 20MB 通过，多 1 字节拒绝；
//   R3 文本分段指令必须包含明确范围；
//   R4 PDF 页数上限：9 页只留前 8 页；
//   R5 data URL 总量：累计不超 8MiB 的前缀保留；恰好等于上限保留；
//      第一张就超限保留 0 张；长度公式与真实 base64 逐项核对。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:flutter_test/flutter_test.dart';

ChatAttachment _image(String name, {int bytes = 1024}) {
  return ChatAttachment(
    kind: AttachmentKind.image,
    name: name,
    bytes: bytes,
    path: '/cache/attachments/1-1.jpg',
    width: 1568,
    height: 1176,
  );
}

ChatAttachment _ofKind(String kind, String name, {int bytes = 1024}) {
  return ChatAttachment(kind: kind, name: name, bytes: bytes);
}

ChatAttachment _pdf(String name, {int pages = 1}) {
  return ChatAttachment(
    kind: AttachmentKind.pdf,
    name: name,
    bytes: 2048,
    pages: <AttachmentPage>[
      for (var index = 0; index < pages; index += 1)
        AttachmentPage(
          path: '/cache/attachments/p$index.jpg',
          width: 904,
          height: 1280,
        ),
    ],
    totalPages: pages,
  );
}

void main() {
  // ==========================================================================
  // R1 · 白名单复核
  // ==========================================================================
  group('白名单复核（按 kind 与扩展名）', () {
    test('四类各自的扩展名全部通过', () {
      const passing = <String, List<String>>{
        AttachmentKind.image: <String>[
          'a.jpg',
          'b.jpeg',
          'c.png',
          'd.webp',
          'e.heic',
          'f.heif',
          'g.gif',
          'h.bmp',
        ],
        AttachmentKind.pdf: <String>['x.pdf'],
        AttachmentKind.text: <String>['a.txt', 'b.md', 'c.csv', 'd.json'],
        AttachmentKind.docx: <String>['a.docx'],
      };
      for (final entry in passing.entries) {
        for (final name in entry.value) {
          expect(
            reviewAttachment(_ofKind(entry.key, name)),
            isNull,
            reason: '${entry.key} / $name 应通过',
          );
        }
      }
    });

    test('kind 与扩展名不匹配 → unsupported_type 文案', () {
      const mismatching = <(String, String)>[
        (AttachmentKind.image, 'a.pdf'),
        (AttachmentKind.image, 'a.exe'),
        (AttachmentKind.pdf, 'a.jpg'),
        (AttachmentKind.pdf, 'a.docx'),
        (AttachmentKind.text, 'a.docx'),
        (AttachmentKind.text, 'a.pdf'),
        (AttachmentKind.docx, 'a.txt'),
      ];
      for (final (kind, name) in mismatching) {
        final failure = reviewAttachment(_ofKind(kind, name));
        expect(failure, isNotNull, reason: '$kind / $name 应拒绝');
        expect(failure!.code, AttachmentErrorCode.unsupportedType);
        expect(failure.message, ChatCopy.attachmentUnsupportedType);
      }
    });

    test('压缩包 → 拒绝（哪怕 kind 报的是 text）', () {
      for (final name in <String>[
        'notes.zip',
        'pack.rar',
        'x.7z',
        'a.tar.gz',
      ]) {
        final failure = reviewAttachment(_ofKind(AttachmentKind.text, name));
        expect(failure, isNotNull, reason: '$name 应拒绝');
        expect(failure!.code, AttachmentErrorCode.unsupportedType);
      }
    });

    test('kind 不在四类之内 → 拒绝', () {
      for (final kind in <String>['video', 'audio', '']) {
        final failure = reviewAttachment(_ofKind(kind, 'a.mp4'));
        expect(failure, isNotNull, reason: 'kind="$kind" 应拒绝');
        expect(failure!.code, AttachmentErrorCode.unsupportedType);
      }
    });

    test('显示名没有扩展名（原生按 MIME 判的）→ 只认 kind，放行', () {
      expect(reviewAttachment(_ofKind(AttachmentKind.text, 'README')), isNull);
      expect(reviewAttachment(_image('IMG_20261204_101010')), isNull);
      expect(reviewAttachment(_ofKind(AttachmentKind.text, 'notes.')), isNull);
    });

    test('扩展名大小写不敏感', () {
      expect(reviewAttachment(_image('A.JPG')), isNull);
      expect(reviewAttachment(_image('Photo.PNG')), isNull);
      expect(
        reviewAttachment(_ofKind(AttachmentKind.pdf, 'Report.PDF')),
        isNull,
      );
      expect(
        reviewAttachment(_ofKind(AttachmentKind.text, 'README.MD')),
        isNull,
      );
    });

    test('attachmentExtensionOf：取最后一个小数点之后', () {
      expect(attachmentExtensionOf('report.final.pdf'), 'pdf');
      expect(attachmentExtensionOf('a.tar.gz'), 'gz');
      expect(attachmentExtensionOf('.bashrc'), isNull);
      expect(attachmentExtensionOf('trailing.'), isNull);
      expect(attachmentExtensionOf('noext'), isNull);
    });
  });

  // ==========================================================================
  // R2 · 大小上限
  // ==========================================================================
  group('大小上限', () {
    test('上限是 20MB', () {
      expect(kAttachmentMaxSourceBytes, 20 * 1024 * 1024);
    });

    test('恰好 20MB 通过，多 1 字节拒绝', () {
      expect(
        reviewAttachment(_image('a.jpg', bytes: kAttachmentMaxSourceBytes)),
        isNull,
      );
      final failure = reviewAttachment(
        _image('a.jpg', bytes: kAttachmentMaxSourceBytes + 1),
      );
      expect(failure, isNotNull);
      expect(failure!.code, AttachmentErrorCode.tooLarge);
      expect(failure.message, ChatCopy.attachmentTooLarge);
    });
  });

  // ==========================================================================
  // R3 · 文本分段
  // ==========================================================================
  group('文本分段', () {
    test('仅接受问题末尾的明确选段指令', () {
      expect(attachmentSection('解释第1段的内容'), isNull);
      expect(attachmentSection('不只读附件第1段，请解释全文'), isNull);
      expect(attachmentSection('不要只读附件第1段'), isNull);
      expect(attachmentSection('请核对日期，只读附件第2段。'), 2);
      expect(attachmentSection('请核对日期，只读附件最后一段'), 0);
    });

    test('正文开头是「【附件：文件名】」', () {
      expect(attachmentTextHeader('季度报告.docx'), '【附件：季度报告.docx】');
    });
  });

  // ==========================================================================
  // R4 · PDF 页数上限
  // ==========================================================================
  group('PDF 页数上限', () {
    test('上限是 8 页', () {
      expect(kAttachmentPdfPageLimit, 8);
    });

    test('9 页只留前 8 页（丢的是末尾的）', () {
      final pages = _pdf('a.pdf', pages: 9).pages;
      final kept = capAttachmentPages(pages);
      expect(kept.length, 8);
      for (var index = 0; index < 8; index += 1) {
        expect(kept[index].path, '/cache/attachments/p$index.jpg');
      }
    });

    test('不超过 8 页原样保留', () {
      final pages = _pdf('a.pdf', pages: 3).pages;
      expect(capAttachmentPages(pages), orderedEquals(pages));
    });

    test('总页数：原生报的与实际返回的取大者', () {
      expect(
        attachmentPdfTotalPages(
          _pdf('a.pdf', pages: 8).copyWith(totalPages: 12),
        ),
        12,
      );
      expect(attachmentPdfTotalPages(_pdf('a.pdf', pages: 3)), 3);
      expect(
        attachmentPdfTotalPages(
          _pdf('a.pdf', pages: 3).copyWith(totalPages: 2),
        ),
        3,
      );
    });

    test('丢页说明逐字一致', () {
      expect(attachmentPagesDroppedNote(12, 8), '（这份 PDF 共 12 页，只附上了前 8 页。）');
      expect(
        attachmentImagesDroppedNote(3, 2),
        '（图片内容超过上限，有 2 张没能附上，只附了前 3 张。）',
      );
    });
  });

  // ==========================================================================
  // R5 · 图片 data URL 总量上限
  // ==========================================================================
  group('图片 data URL 总量上限', () {
    test('上限是 8MiB，按 data URL 字符串长度计', () {
      expect(kAttachmentImageBudgetBytes, 8 * 1024 * 1024);
    });

    test('长度公式 = 前缀 + 无换行 base64（与真实编码逐项一致）', () {
      expect(kAttachmentJpegDataUrlPrefix, 'data:image/jpeg;base64,');
      for (var size = 0; size <= 12; size += 1) {
        final bytes = List<int>.filled(size, 0xFF);
        final real = '$kAttachmentJpegDataUrlPrefix${base64Encode(bytes)}';
        expect(real.length, attachmentDataUrlLength(size), reason: '$size 字节');
      }
    });

    test('累计不超上限的前缀保留，后面的全丢', () {
      const budget = kAttachmentImageBudgetBytes;
      expect(attachmentDataUrlKeepCount(const <int>[]), 0);
      expect(attachmentDataUrlKeepCount(<int>[budget]), 1);
      expect(attachmentDataUrlKeepCount(<int>[budget - 1, 1]), 2);
      expect(attachmentDataUrlKeepCount(<int>[budget - 1, 2]), 1);
      expect(attachmentDataUrlKeepCount(<int>[budget ~/ 2, budget ~/ 2, 5]), 2);
    });

    test('第一张就超限 → 保留 0 张', () {
      expect(
        attachmentDataUrlKeepCount(<int>[kAttachmentImageBudgetBytes + 1, 10]),
        0,
      );
    });

    test('预算可传入（供读取器与测试调小）', () {
      expect(
        attachmentDataUrlKeepCount(<int>[60, 30, 30], budgetBytes: 100),
        2,
      );
    });
  });
}
