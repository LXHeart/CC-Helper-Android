import 'package:cc_helper_app/chat/capsule_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('胶囊右槽状态', () {
    test('空文本显示附件入口', () {
      expect(resolveRightSlot(hasText: false), CapsuleRightSlot.attach);
    });

    test('有文本显示发送入口', () {
      expect(resolveRightSlot(hasText: true), CapsuleRightSlot.send);
    });

    test('附件动作已打开（拍照与选文件的原生通道已接入）', () {
      expect(kAttachmentsEnabled, isTrue);
      expect(AttachmentSource.values, <AttachmentSource>[
        AttachmentSource.camera,
        AttachmentSource.gallery,
        AttachmentSource.file,
      ]);
    });
  });
}
