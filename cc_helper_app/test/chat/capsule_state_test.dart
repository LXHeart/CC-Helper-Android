import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/capsule_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('对话附件入口', () {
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
