// ============================================================================
// test/chat/message_bubble_attachment_test.dart —— 消息气泡的附件展示
// ----------------------------------------------------------------------------
// 批 5：用户消息按原型顺序展示图片网格、文件卡与文字；缺文件时明确标注
// 「图片已失效 / 文件已失效」；纯附件消息不显示虚构正文，并用真实数量摘要
// 作为可访问描述；点图片进入全屏预览。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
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

const Key _grid = Key('chat-image-grid');
const Key _typeIcon = Key('attachment-type-icon');

ChatEntry _entry({
  String text = '帮我看看这个',
  List<ChatAttachment> attachments = const <ChatAttachment>[],
  ChatRole role = ChatRole.user,
}) {
  return ChatEntry(
    id: 'm1',
    role: role,
    text: text,
    status: ChatStatus.done,
    createdAt: DateTime(2026, 12, 4, 10),
    attachments: attachments,
  );
}

Future<void> _pump(WidgetTester tester, ChatEntry entry) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(
        body: SingleChildScrollView(child: MessageBubble(entry: entry)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('图片附件：网格在正文上方，缺文件显示「图片已失效」，不展示文件名正文', (tester) async {
    await _pump(tester, _entry(attachments: const <ChatAttachment>[_image]));

    expect(find.byKey(_grid), findsOneWidget);
    expect(find.byKey(const Key('chat-message-image-0')), findsOneWidget);
    expect(find.text('图片已失效'), findsOneWidget);
    expect(find.text('IMG_1.jpg'), findsNothing);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(_grid)).dy,
      lessThan(tester.getTopLeft(find.byType(SelectableText)).dy),
      reason: '附件网格在正文上方',
    );
    expect(find.textContaining('base64'), findsNothing);
  });

  testWidgets('多图网格：2 张两列、5 张三列，顺序保持选择顺序', (tester) async {
    final images = <ChatAttachment>[
      for (var index = 0; index < 5; index += 1)
        _image.copyWith(
          name: 'IMG_$index.jpg',
          path: '$_missingDir/IMG_$index.jpg',
        ),
    ];
    await _pump(tester, _entry(attachments: images));

    expect(find.byKey(_grid), findsOneWidget);
    expect(find.byKey(const Key('chat-message-image-4')), findsOneWidget);

    final first = tester.getTopLeft(
      find.byKey(const Key('chat-message-image-0')),
    );
    final second = tester.getTopLeft(
      find.byKey(const Key('chat-message-image-1')),
    );
    final third = tester.getTopLeft(
      find.byKey(const Key('chat-message-image-2')),
    );
    final fourth = tester.getTopLeft(
      find.byKey(const Key('chat-message-image-3')),
    );
    final fifth = tester.getTopLeft(
      find.byKey(const Key('chat-message-image-4')),
    );
    expect(first.dy, second.dy, reason: '前 3 张同一行');
    expect(second.dy, third.dy);
    expect(first.dx, lessThan(second.dx));
    expect(second.dx, lessThan(third.dx));
    expect(fourth.dy, greaterThan(first.dy), reason: '第 4 张换行');
    expect(fifth.dy, fourth.dy);

    // 2 张时为两列。
    await _pump(tester, _entry(attachments: images.sublist(0, 2)));
    final a = tester.getTopLeft(find.byKey(const Key('chat-message-image-0')));
    final b = tester.getTopLeft(find.byKey(const Key('chat-message-image-1')));
    expect(a.dy, b.dy);
    expect(a.dx, lessThan(b.dx));
    expect(find.byKey(const Key('chat-message-image-2')), findsNothing);
  });

  testWidgets('文件卡：名称 + 类型/大小/页数；缺文件标注「文件已失效」', (tester) async {
    await _pump(
      tester,
      _entry(attachments: const <ChatAttachment>[_pdf, _text]),
    );

    expect(find.byKey(const Key('chat-attachment-row-0')), findsOneWidget);
    expect(find.byKey(const Key('chat-attachment-row-1')), findsOneWidget);
    expect(find.text('合同.pdf'), findsOneWidget);
    expect(find.text('notes.md'), findsOneWidget);
    expect(find.text('文件已失效'), findsNWidgets(2));
    expect(find.byKey(_grid), findsNothing);
    expect(find.byKey(_typeIcon), findsNWidgets(2));
  });

  testWidgets('文件都在：显示真实类型 / 大小 / 页数', (tester) async {
    final dir = Directory.systemTemp.createTempSync('cch_bubble_files_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final page = File('${dir.path}/p0.jpg')
      ..writeAsBytesSync(base64Decode(_png1x1));
    final text = File('${dir.path}/notes.txt')..writeAsStringSync('hello');
    final pdf = _pdf.copyWith(
      pages: <AttachmentPage>[
        AttachmentPage(path: page.path, width: 904, height: 1280),
      ],
    );
    final note = _text.copyWith(path: text.path);
    await _pump(
      tester,
      _entry(attachments: <ChatAttachment>[pdf, note]),
    );

    expect(find.text('PDF · 3 页 · 245 KB'), findsOneWidget);
    expect(find.text('文本 · 512 B'), findsOneWidget);
    expect(find.text('文件已失效'), findsNothing);
    expect(find.byKey(const Key('attachment-thumb')), findsOneWidget);
    expect(find.byKey(_typeIcon), findsOneWidget);
  });

  testWidgets('纯附件消息：不显示虚构正文，并用数量摘要作可访问描述', (tester) async {
    final attachments = <ChatAttachment>[
      _image,
      _image.copyWith(name: 'IMG_2.jpg'),
      _pdf,
    ];
    final placeholder = attachmentMessagePlaceholder(attachments);
    await _pump(
      tester,
      _entry(text: placeholder, attachments: attachments),
    );

    expect(find.byKey(_grid), findsOneWidget);
    expect(find.byKey(const Key('chat-attachment-row-2')), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    expect(find.text(placeholder), findsNothing);
    expect(find.bySemanticsLabel('附件：2 张图片、1 个文件'), findsOneWidget);
  });

  testWidgets('图片 + 文件 + 文字：网格在前，文件卡在后，最后是文字', (tester) async {
    await _pump(
      tester,
      _entry(attachments: const <ChatAttachment>[_image, _pdf, _text]),
    );

    final grid = tester.getTopLeft(find.byKey(_grid));
    final file = tester.getTopLeft(
      find.byKey(const Key('chat-attachment-row-1')),
    );
    final text = tester.getTopLeft(find.byType(SelectableText));
    expect(grid.dy, lessThan(file.dy));
    expect(file.dy, lessThan(text.dy));
  });

  testWidgets('缩略图文件还在 → 显示缓存图片并可打开全屏预览', (tester) async {
    final dir = Directory.systemTemp.createTempSync('cch_bubble_thumb_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/IMG_1.jpg')
      ..writeAsBytesSync(base64Decode(_png1x1));
    final attachment = _image.copyWith(path: file.path);
    await _pump(tester, _entry(attachments: <ChatAttachment>[attachment]));

    expect(find.text('图片已失效'), findsNothing);
    final imageFinder = find.descendant(
      of: find.byKey(const Key('chat-message-image-0')),
      matching: find.byType(Image),
    );
    expect(imageFinder, findsOneWidget);

    await tester.tap(find.byKey(const Key('chat-message-image-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('attachment-preview-page')), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('IMG_1.jpg'), findsOneWidget);
    expect(find.byKey(const Key('attachment-preview-image-0')), findsOneWidget);

    await tester.tap(find.byKey(const Key('attachment-preview-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('attachment-preview-page')), findsNothing);
  });

  testWidgets('缺文件的图片：不可点开预览，但仍显示失效提示', (tester) async {
    await _pump(tester, _entry(attachments: const <ChatAttachment>[_image]));

    final tile = tester.widget<GestureDetector>(
      find.byKey(const Key('chat-message-image-0')),
    );
    expect(tile.onTap, isNull);
    await tester.tap(find.byKey(const Key('chat-message-image-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('attachment-preview-page')), findsNothing);
  });

  testWidgets('没有附件：没有附件网格 / 文件卡，原话照常显示', (tester) async {
    await _pump(tester, _entry(text: '你好'));

    expect(find.byKey(_grid), findsNothing);
    expect(find.byKey(const Key('chat-attachment-row-0')), findsNothing);
    expect(find.byType(SelectableText), findsOneWidget);
    expect(find.text('你好'), findsOneWidget);
  });

  testWidgets('助手消息即使带附件字段，也不套用用户附件的网格与文件卡', (tester) async {
    await _pump(
      tester,
      _entry(
        role: ChatRole.agent,
        text: '收到。',
        attachments: const <ChatAttachment>[_image, _pdf],
      ),
    );

    expect(find.byKey(_grid), findsNothing);
    expect(find.byKey(const Key('chat-attachment-row-1')), findsNothing);
    expect(find.text('合同.pdf'), findsNothing);
    expect(find.text('收到。'), findsOneWidget);
  });

  test('类型图标：图片 / PDF / 文本类各有一种', () {
    expect(attachmentTypeIcon(_image), 'image');
    expect(attachmentTypeIcon(_pdf), 'file');
    expect(attachmentTypeIcon(_text), 'file');
  });
}
