import 'dart:io';

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('deleteAttachmentArtifacts', () {
    test(
      'deletes image and PDF page outputs only inside attachments cache',
      () async {
        final root = await Directory.systemTemp.createTemp(
          'cch_attachment_cache_',
        );
        addTearDown(() => root.delete(recursive: true));
        final attachments = Directory('${root.path}/attachments')
          ..createSync(recursive: true);
        final image = File('${attachments.path}/image.jpg')
          ..writeAsStringSync('image');
        final page = File('${attachments.path}/page.jpg')
          ..writeAsStringSync('page');
        final nested = Directory('${attachments.path}/nested')..createSync();
        final nestedFile = File('${nested.path}/keep.txt')
          ..writeAsStringSync('keep');
        final outside = File('${root.path}/keep.txt')
          ..writeAsStringSync('keep');
        final attachment = ChatAttachment(
          kind: AttachmentKind.pdf,
          name: 'scan.pdf',
          bytes: 3,
          path: image.path,
          pages: <AttachmentPage>[
            AttachmentPage(path: page.path, width: 10, height: 10),
            AttachmentPage(path: nestedFile.path, width: 10, height: 10),
            AttachmentPage(path: outside.path, width: 10, height: 10),
          ],
        );

        final deleted = await deleteAttachmentArtifacts(
          <ChatAttachment>[attachment],
          cacheDirectory: () async => root,
        );

        expect(deleted, isTrue);
        expect(await image.exists(), isFalse);
        expect(await page.exists(), isFalse);
        expect(await nestedFile.exists(), isTrue, reason: '不得递归删除附件子目录内容');
        expect(
          await outside.exists(),
          isTrue,
          reason: '不得删除 attachments 目录外的文件',
        );
      },
    );

    test('已不存在的产物是幂等成功', () async {
      final root = await Directory.systemTemp.createTemp(
        'cch_attachment_cache_',
      );
      addTearDown(() => root.delete(recursive: true));

      final deleted = await deleteAttachmentArtifacts(
        const <ChatAttachment>[
          ChatAttachment(
            kind: AttachmentKind.image,
            name: 'missing.jpg',
            bytes: 0,
            path: '/missing/attachments/image.jpg',
          ),
        ],
        cacheDirectory: () async => root,
      );

      expect(deleted, isTrue);
    });
  });

  group('clearAttachmentArtifacts', () {
    test('recursively clears only the attachments directory', () async {
      final root = await Directory.systemTemp.createTemp(
        'cch_attachment_cache_',
      );
      addTearDown(() => root.delete(recursive: true));
      final attachments = Directory('${root.path}/attachments/nested')
        ..createSync(recursive: true);
      final generated = File('${attachments.path}/page.jpg')
        ..writeAsStringSync('page');
      final unrelated = File('${root.path}/keep.txt')
        ..writeAsStringSync('keep');

      final cleared = await clearAttachmentArtifacts(
        cacheDirectory: () async => root,
      );

      expect(cleared, isTrue);
      expect(await generated.exists(), isFalse);
      expect(await Directory('${root.path}/attachments').exists(), isFalse);
      expect(await unrelated.exists(), isTrue);
    });

    test('不存在的附件目录也视为清理成功', () async {
      final root = await Directory.systemTemp.createTemp(
        'cch_attachment_cache_',
      );
      addTearDown(() => root.delete(recursive: true));

      expect(
        await clearAttachmentArtifacts(cacheDirectory: () async => root),
        isTrue,
      );
    });
  });
}
