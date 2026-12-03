// ============================================================================
// test/chat/message_bubble_attachment_test.dart —— 消息气泡的**紧凑附件行**
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 7 条
//       「带附件元数据的用户消息显示紧凑的附件行（图片缩略图；缓存文件已丢失时
//         只显示文件名）」。
//
// 【替身】附件路径指向不存在的文件（= 缓存被系统清掉）；唯一的真文件是一张
//        1×1 PNG，只断言「显示了缩略图控件」——**不依赖真实图片解码**。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/chat_state.dart';
import 'package:cc_helper_app/chat/widgets/message_bubble.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 一张 1×1 的 PNG。
const String _png1x1 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

const String _missingDir = '/nonexistent/cch-bubble-attachment-test';

const ChatAttachment _image = ChatAttachment(
  kind: AttachmentKind.image,
  name: 'IMG_1.jpg',
  bytes: 1536 * 1024,
  path: '$_missingDir/IMG_1.jpg',
  width: 1568,
  height: 1176,
);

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

const Key _row = Key('chat-attachment-row');
const Key _thumb = Key('attachment-thumb');
const Key _typeIcon = Key('attachment-type-icon');

ChatEntry _entry({String text = '帮我看看这个', ChatAttachment? attachment}) {
  return ChatEntry(
    id: 'm1',
    role: ChatRole.user,
    text: text,
    status: ChatStatus.done,
    createdAt: DateTime(2026, 12, 4, 10),
    attachment: attachment,
  );
}

Future<void> _pump(WidgetTester tester, ChatEntry entry) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(body: MessageBubble(entry: entry, showAvatar: false)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('带附件的用户消息：正文上方一行附件行（文件名 + 原话）', (tester) async {
    await _pump(tester, _entry(attachment: _image));

    expect(find.byKey(_row), findsOneWidget);
    expect(find.text('IMG_1.jpg'), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(_row)).dy,
      lessThan(tester.getTopLeft(find.byType(SelectableText)).dy),
      reason: '附件行在正文上方',
    );
    expect(find.textContaining('base64'), findsNothing);
  });

  testWidgets('缓存文件已丢失 → 图片 / PDF 只显示文件名（没有缩略图、不占位）', (tester) async {
    for (final attachment in <ChatAttachment>[_image, _pdf]) {
      await _pump(tester, _entry(attachment: attachment));

      expect(find.byKey(_row), findsOneWidget);
      expect(find.text(attachment.name), findsOneWidget);
      expect(find.byKey(_thumb), findsNothing);
      expect(find.byKey(_typeIcon), findsNothing);
    }
  });

  testWidgets('原话为空（占位）时附件行照常显示', (tester) async {
    await _pump(tester, _entry(text: '[附件：合同.pdf]', attachment: _pdf));

    expect(find.byKey(_row), findsOneWidget);
    expect(find.text('[附件：合同.pdf]'), findsOneWidget);
    expect(find.text('合同.pdf'), findsOneWidget);
  });

  testWidgets('文本类附件：类型图标 + 文件名', (tester) async {
    await _pump(tester, _entry(attachment: _text));

    expect(find.byKey(_row), findsOneWidget);
    expect(find.byKey(_typeIcon), findsOneWidget);
    expect(find.byKey(_thumb), findsNothing);
    expect(find.text('notes.md'), findsOneWidget);
  });

  testWidgets('缩略图文件还在 → 显示图片缩略图（不依赖解码结果）', (tester) async {
    final dir = Directory.systemTemp.createTempSync('cch_bubble_thumb_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/IMG_1.jpg')
      ..writeAsBytesSync(base64Decode(_png1x1));
    await _pump(tester, _entry(attachment: _image.copyWith(path: file.path)));

    expect(find.byKey(_thumb), findsOneWidget);
    expect(find.byKey(_typeIcon), findsNothing);
    expect(find.text('IMG_1.jpg'), findsOneWidget);
  });

  testWidgets('不带附件的消息：没有附件行（既有呈现不变）', (tester) async {
    await _pump(tester, _entry());

    expect(find.byKey(_row), findsNothing);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('帮我看看这个'), findsOneWidget);
  });

  test('类型图标：图片 / PDF / 文本类各有一种', () {
    expect(attachmentTypeIcon(_image), Icons.image_outlined);
    expect(attachmentTypeIcon(_pdf), Icons.picture_as_pdf_outlined);
    expect(attachmentTypeIcon(_text), Icons.description_outlined);
  });
}
