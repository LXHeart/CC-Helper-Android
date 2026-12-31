// ============================================================================
// test/ai/attachment_payload_test.dart —— 附件 → 发给模型的内容
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 4 / 5 / 6 条
//       + 测试条目「data URL 生成、文本分段、_buildBody 无图时请求体不变、
//         有图时的数组结构、仅最后一条 user 消息带图」。
//
// 【方法】
//   · 读取器：在系统临时目录里现写小文件（几个字节的假 JPEG / 纯文本），
//     **不依赖真实图片解码**，也不碰真实缓存目录；
//   · 请求体：照 test/ai/dio_llm_client_test.dart 的写法，用**假 HttpClientAdapter**
//     截下 dio 的 `RequestOptions.data`（不联网）。`_buildBody` 是私有方法，
//     所以一律经 `chat()` 发一次请求再检查请求体。
// ============================================================================

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cc_helper_app/ai/dio_llm_client.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/attachment.dart';
import 'package:cc_helper_app/chat/attachment_payload.dart';
import 'package:cc_helper_app/chat/attachment_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Timeout;
import 'package:image/image.dart' as img;

/// 假适配器：只记录请求体，回一段只有 `[DONE]` 的 SSE。
class _FakeAdapter implements HttpClientAdapter {
  RequestOptions? lastOptions;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    return ResponseBody.fromBytes(utf8.encode('data: [DONE]\n\n'), 200);
  }

  @override
  void close({bool force = false}) {}
}

DioLlmClient _client(_FakeAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  return DioLlmClient(keyProvider: () => 'sk-test', dio: dio);
}

/// 发一次请求并返回请求体（解码后的 Map）。
Future<Map<String, Object?>> _bodyOf(
  _FakeAdapter adapter,
  List<ChatMessage> messages, {
  List<ToolSchema> tools = const <ToolSchema>[],
}) async {
  await _client(adapter)
      .chat(
        LlmRequest(
          model: 'MiniMax-M3.1-Flash',
          messages: messages,
          tools: tools,
        ),
      )
      .toList();
  return adapter.lastOptions!.data! as Map<String, Object?>;
}

List<Map<String, Object?>> _messagesOf(Map<String, Object?> body) {
  return (body['messages']! as List<Object?>).cast<Map<String, Object?>>();
}

const List<String> _twoImages = <String>[
  'data:image/jpeg;base64,AAA',
  'data:image/jpeg;base64,BBB',
];

/// 生成一张真实 JPEG（随机像素保证体积足够大，用来验证整包压缩）。
Uint8List _jpegBytes({int width = 320, int height = 240, int seed = 1}) {
  final random = Random(seed);
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y += 1) {
    for (var x = 0; x < width; x += 1) {
      image.setPixelRgb(
        x,
        y,
        (x + random.nextInt(96)) & 0xff,
        (y + random.nextInt(96)) & 0xff,
        ((x ^ y) + random.nextInt(96)) & 0xff,
      );
    }
  }
  return img.encodeJpg(image, quality: 92);
}

void main() {
  // ==========================================================================
  // 读取器：附件 → data URL / 文本
  // ==========================================================================
  group('AttachmentPayloadLoader', () {
    late Directory dir;
    const loader = AttachmentPayloadLoader();

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('attachment_payload_test');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<String> writeFile(String name, List<int> bytes) async {
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    }

    ChatAttachment imageOf(String path, {String name = '拍照.jpg'}) {
      return ChatAttachment(
        kind: AttachmentKind.image,
        name: name,
        bytes: 2048,
        path: path,
        width: 1568,
        height: 1176,
      );
    }

    ChatAttachment pdfOf(List<String> paths, {int? totalPages}) {
      return ChatAttachment(
        kind: AttachmentKind.pdf,
        name: '报告.pdf',
        bytes: 4096,
        pages: <AttachmentPage>[
          for (var index = 0; index < paths.length; index += 1)
            AttachmentPage(path: paths[index], width: 904, height: 1280),
        ],
        totalPages: totalPages ?? paths.length,
      );
    }

    test(
      'data URL：图片文件 → data:image/jpeg;base64,…（与 base64Encode 逐字一致）',
      () async {
        final bytes = <int>[
          0xFF,
          0xD8,
          0xFF,
          0xE0,
          0x00,
          0x10,
          0x4A,
          0x46,
          0x49,
          0x46,
        ];
        final path = await writeFile('photo.jpg', bytes);

        final result = await loader.load(imageOf(path));

        expect(result.isFailed(), isFalse);
        final payload = result.payload!;
        expect(payload.images, hasLength(1));
        expect(
          payload.images.single,
          'data:image/jpeg;base64,${base64Encode(bytes)}',
        );
        expect(payload.text, isEmpty);
        expect(payload.notes, isEmpty);
        expect(payload.isEmpty(), isFalse);
      },
    );

    test('PDF：逐页一个 data URL，按页序', () async {
      final first = await writeFile('p1.jpg', <int>[1, 2, 3]);
      final second = await writeFile('p2.jpg', <int>[4, 5]);

      final payload = (await loader.load(pdfOf(<String>[first, second])))
          .payload!;

      expect(payload.images, <String>[
        'data:image/jpeg;base64,${base64Encode(<int>[1, 2, 3])}',
        'data:image/jpeg;base64,${base64Encode(<int>[4, 5])}',
      ]);
      expect(payload.text, isEmpty);
    });

    test('PDF：超过 8 页只附前 8 页并注明（页数上限）', () async {
      final paths = <String>[];
      for (var index = 0; index < 10; index += 1) {
        paths.add(await writeFile('p$index.jpg', <int>[index]));
      }

      final payload = (await loader.load(pdfOf(paths, totalPages: 12)))
          .payload!;

      expect(payload.images, hasLength(8));
      expect(
        payload.images.last,
        'data:image/jpeg;base64,${base64Encode(<int>[7])}',
      );
      expect(payload.notes, <String>['（这份 PDF 共 12 页，只附上了前 8 页。）']);
    });

    test('PDF：整包超预算时压缩每一页，页数不丢、不写丢页说明', () async {
      final paths = <String>[];
      for (var index = 0; index < 4; index += 1) {
        paths.add(
          await writeFile('page$index.jpg', _jpegBytes(seed: index + 1)),
        );
      }
      final originals = <int>[
        for (final path in paths) File(path).lengthSync(),
      ];
      final originalTotal = originals.fold<int>(
        0,
        (sum, bytes) => sum + attachmentDataUrlLength(bytes),
      );
      final budget = originalTotal ~/ 2;
      const compressing = AttachmentPayloadLoader(useIsolate: false);

      final result = await compressing.load(
        pdfOf(paths),
        imageBudgetBytes: budget,
      );

      expect(result.isFailed(), isFalse);
      final payload = result.payload!;
      expect(payload.images, hasLength(4));
      expect(payload.notes, isEmpty);
      final compressedTotal = payload.images.fold<int>(
        0,
        (sum, url) => sum + url.length,
      );
      expect(compressedTotal, lessThanOrEqualTo(budget));
    });

    test('PDF：恰好等于预算 → 一页不丢', () async {
      // 两页各 27 → 合计 54，恰好等于预算（判定是「超过」才丢，不是「达到」）。
      final paths = <String>[];
      for (var index = 0; index < 2; index += 1) {
        paths.add(await writeFile('p$index.jpg', <int>[1, 2, 3]));
      }

      final payload = (await loader.load(
        pdfOf(paths),
        imageBudgetBytes: 54,
      )).payload!;

      expect(payload.images, hasLength(2));
      expect(payload.notes, isEmpty);
    });

    test('单张图片超预算 → 压缩后照常发送（不丢图）', () async {
      final bytes = _jpegBytes(width: 360, height: 260, seed: 7);
      final path = await writeFile('big.jpg', bytes);
      final budget = attachmentDataUrlLength(bytes.length) ~/ 2;
      const compressing = AttachmentPayloadLoader(useIsolate: false);

      final result = await compressing.load(
        imageOf(path),
        imageBudgetBytes: budget,
      );

      expect(result.isFailed(), isFalse);
      final payload = result.payload!;
      expect(payload.images, hasLength(1));
      expect(payload.images.single.length, lessThanOrEqualTo(budget));
      expect(payload.notes, isEmpty);
      expect(payload.isEmpty(), isFalse);
    });

    test('压到最小档仍放不进预算 → 整条失败并给明确文案', () async {
      final path = await writeFile('huge.jpg', _jpegBytes(seed: 3));
      const compressing = AttachmentPayloadLoader(useIsolate: false);

      final result = await compressing.load(
        imageOf(path, name: 'huge.jpg'),
        imageBudgetBytes: 200,
      );

      expect(result.isFailed(), isTrue);
      expect(result.payload, isNull);
      expect(result.failure!.code, AttachmentErrorCode.imageBudgetExceeded);
      expect(result.failure!.message, ChatCopy.attachmentImageBudgetExceeded);
      expect(result.failure!.name, isNull);
    });

    test('超预算且图片损坏 → decode_failed 并标出附件名', () async {
      final good = await writeFile('good.jpg', _jpegBytes(seed: 2));
      final broken = await writeFile('broken.jpg', List<int>.filled(64, 7));
      const compressing = AttachmentPayloadLoader(useIsolate: false);

      final result = await compressing.loadAll(<ChatAttachment>[
        imageOf(good, name: 'good.jpg'),
        imageOf(broken, name: 'broken.jpg'),
      ], imageBudgetBytes: 400);

      expect(result.isFailed(), isTrue);
      expect(result.failure!.code, AttachmentErrorCode.decodeFailed);
      expect(result.failure!.name, 'broken.jpg');
    });

    test('文本：payload.text 只包含正文，不含文件名', () async {
      final path = await writeFile('a.txt', utf8.encode('第一行\n第二行：预算 ¥35'));

      final result = await loader.load(
        ChatAttachment(
          kind: AttachmentKind.text,
          name: '备注.txt',
          bytes: 60,
          path: path,
        ),
      );

      expect(result.isFailed(), isFalse);
      expect(result.payload!.text, '第一行\n第二行：预算 ¥35');
      expect(result.payload!.images, isEmpty);
    });

    test('超限整条失败，不将残缺的正文或半个字符作为资料', () async {
      final bytes = utf8.encode('abc🙂${'字' * 100000}');
      final path = await writeFile('long.txt', bytes);
      final result = await loader.load(
        ChatAttachment(
          kind: AttachmentKind.text,
          name: 'long.txt',
          bytes: bytes.length,
          path: path,
        ),
        textLimit: 4,
      );
      expect(result.payload, isNull);
      expect(result.failure!.message, contains('只读附件'));
    });

    test('显式选段按码点计，指定末段不会发送前面的内容', () async {
      final first = 'a' * 799 + '😀';
      final bytes = utf8.encode('$first尾部');
      final path = await writeFile('long.txt', bytes);
      final file = ChatAttachment(
        kind: AttachmentKind.text,
        name: 'long.txt',
        bytes: bytes.length,
        path: path,
      );
      expect((await loader.loadSection([file], 1)).payload!.text, first);
      expect((await loader.loadSection([file], 2)).payload!.text, '尾部');
      final last = (await loader.loadSection([file], 0)).payload!;
      expect(last.text, '尾部');
      expect(last.notes.single, contains('共 2 段'));
      expect((await loader.loadSection([file], 3)).failure, isNotNull);
      expect((await loader.loadSection([file, file], 1)).failure, isNotNull);
    });

    test('文本超过 12000 字符完整保留', () async {
      final data = 'a' * 12050 + '末尾';
      final bytes = utf8.encode(data);
      final path = await writeFile('long.txt', bytes);
      final result = await loader.load(
        ChatAttachment(
          kind: AttachmentKind.text,
          name: 'long.txt',
          bytes: bytes.length,
          path: path,
        ),
      );
      expect(result.payload!.text, data);
    });

    test('docx：与文本同一条路径（读提取出的 UTF-8 文本）', () async {
      final path = await writeFile('doc.txt', utf8.encode('正文'));

      final payload = (await loader.load(
        ChatAttachment(
          kind: AttachmentKind.docx,
          name: '说明.docx',
          bytes: 4096,
          path: path,
        ),
      )).payload!;

      expect(payload.text, '正文');
    });

    test('文件里没有文字 → 如实失败，不是空载荷', () async {
      final path = await writeFile('empty.txt', utf8.encode('  \n\t'));

      final result = await loader.load(
        ChatAttachment(
          kind: AttachmentKind.text,
          name: 'empty.txt',
          bytes: 4,
          path: path,
        ),
      );

      expect(result.isFailed(), isTrue);
      expect(result.payload, isNull);
      expect(result.failure!.message, ChatCopy.attachmentTextEmpty);
    });

    test('缓存文件已丢失 → 失败，不静默丢附件', () async {
      final missing = '${dir.path}/gone.jpg';

      final image = await loader.load(imageOf(missing));
      expect(image.isFailed(), isTrue);
      expect(image.failure!.code, AttachmentErrorCode.ioFailed);
      expect(image.failure!.message, ChatCopy.attachmentFileMissing);

      final pdf = await loader.load(pdfOf(<String>[missing]));
      expect(pdf.isFailed(), isTrue);
      expect(pdf.failure!.message, ChatCopy.attachmentFileMissing);

      final text = await loader.load(
        ChatAttachment(
          kind: AttachmentKind.docx,
          name: 'a.docx',
          bytes: 1,
          path: missing,
        ),
      );
      expect(text.isFailed(), isTrue);
      expect(text.failure!.message, ChatCopy.attachmentFileMissing);
    });

    test('PDF 没有页面 → 失败', () async {
      final result = await loader.load(pdfOf(const <String>[], totalPages: 0));

      expect(result.isFailed(), isTrue);
      expect(result.failure!.message, ChatCopy.attachmentPdfNoPages);
    });

    test('复核不通过（扩展名与 kind 不符 / 超过 20MB）→ 失败', () async {
      final mismatch = await loader.load(
        imageOf('/cache/x.jpg', name: 'a.pdf'),
      );
      expect(mismatch.failure!.code, AttachmentErrorCode.unsupportedType);
      expect(mismatch.failure!.message, ChatCopy.attachmentUnsupportedType);

      final huge = await loader.load(
        imageOf('/cache/x.jpg').copyWith(bytes: kAttachmentMaxSourceBytes + 1),
      );
      expect(huge.failure!.code, AttachmentErrorCode.tooLarge);
      expect(huge.failure!.message, ChatCopy.attachmentTooLarge);
    });

    test('单张图片读取失败时补上附件名，便于整条消息指出失败项', () async {
      final result = await loader.load(
        imageOf('${dir.path}/gone.jpg', name: '丢失的照片.jpg'),
      );

      expect(result.isFailed(), isTrue);
      expect(result.failure!.name, '丢失的照片.jpg');
      expect(result.failure!.message, ChatCopy.attachmentFileMissing);
    });

    test('loadAll：空列表返回空载荷', () async {
      final result = await loader.loadAll(const <ChatAttachment>[]);

      expect(result.isFailed(), isFalse);
      expect(result.payload!.text, isEmpty);
      expect(result.payload!.images, isEmpty);
      expect(result.payload!.notes, isEmpty);
    });

    test('loadAll：整条消息图片共享 8 MiB 预算，超限时全部压缩且一张不丢', () async {
      const compressing = AttachmentPayloadLoader(useIsolate: false);
      final paths = <String>[];
      final originals = <int>[];
      for (var index = 0; index < 3; index += 1) {
        final bytes = _jpegBytes(seed: index + 11);
        originals.add(bytes.length);
        paths.add(await writeFile('shared$index.jpg', bytes));
      }
      final originalTotal = originals.fold<int>(
        0,
        (sum, bytes) => sum + attachmentDataUrlLength(bytes),
      );
      final budget = originalTotal * 2 ~/ 3;
      expect(originalTotal, greaterThan(budget));

      final result = await compressing.loadAll(<ChatAttachment>[
        for (var index = 0; index < 3; index += 1)
          imageOf(paths[index], name: 'shared$index.jpg'),
      ], imageBudgetBytes: budget);

      expect(result.isFailed(), isFalse);
      final payload = result.payload!;
      expect(payload.images, hasLength(3));
      expect(payload.notes, isEmpty);
      expect(
        payload.images.fold<int>(0, (sum, url) => sum + url.length),
        lessThanOrEqualTo(budget),
      );
      // 每一张都仍是有效 JPEG，且不是把同一张图重复三遍。
      expect(payload.images.toSet().length, 3);
      final widths = <int>[];
      for (final url in payload.images) {
        final bytes = base64Decode(
          url.substring(kAttachmentJpegDataUrlPrefix.length),
        );
        final decoded = img.decodeJpg(bytes);
        expect(decoded, isNotNull);
        widths.add(decoded!.width);
      }
      expect(widths.any((width) => width < 320), isTrue);
    });

    test('loadAll：PDF 页、图片、文本混合超预算 → 全部图片压缩、正文保留', () async {
      const compressing = AttachmentPayloadLoader(useIsolate: false);
      final textPath = await writeFile('note.txt', utf8.encode('第一段正文'));
      final photoPath = await writeFile('photo.jpg', _jpegBytes(seed: 21));
      final pagePath = await writeFile('page.jpg', _jpegBytes(seed: 22));
      final originals = <int>[
        File(photoPath).lengthSync(),
        File(pagePath).lengthSync(),
      ];
      final originalTotal = originals.fold<int>(
        0,
        (sum, bytes) => sum + attachmentDataUrlLength(bytes),
      );
      final budget = originalTotal ~/ 2;

      final result = await compressing.loadAll(<ChatAttachment>[
        ChatAttachment(
          kind: AttachmentKind.text,
          name: 'note.txt',
          bytes: 12,
          path: textPath,
        ),
        imageOf(photoPath, name: 'photo.jpg'),
        pdfOf(<String>[pagePath]),
      ], imageBudgetBytes: budget);

      expect(result.isFailed(), isFalse);
      final payload = result.payload!;
      expect(payload.text, '第一段正文');
      expect(payload.images, hasLength(2));
      expect(payload.notes, isEmpty);
      expect(
        payload.images.fold<int>(0, (sum, url) => sum + url.length),
        lessThanOrEqualTo(budget),
      );
    });

    test('loadAll：文本、文档、图片混合时按选择顺序合并，不丢任何一项', () async {
      final textPath = await writeFile('a.txt', utf8.encode('第一段'));
      final docPath = await writeFile('b.txt', utf8.encode('第二段'));
      final imagePath = await writeFile('c.jpg', <int>[1, 2, 3]);

      final result = await loader.loadAll(<ChatAttachment>[
        ChatAttachment(
          kind: AttachmentKind.text,
          name: 'a.txt',
          bytes: 9,
          path: textPath,
        ),
        ChatAttachment(
          kind: AttachmentKind.docx,
          name: 'b.docx',
          bytes: 9,
          path: docPath,
        ),
        imageOf(imagePath, name: 'c.jpg'),
      ]);

      expect(result.isFailed(), isFalse);
      final payload = result.payload!;
      expect(payload.text, '第一段\n\n第二段');
      expect(payload.images, <String>[
        'data:image/jpeg;base64,${base64Encode(<int>[1, 2, 3])}',
      ]);
      expect(payload.notes, isEmpty);
    });

    test('loadAll：多个 PDF 的说明按顺序汇总', () async {
      final first = await writeFile('first.jpg', <int>[1]);
      final second = await writeFile('second.jpg', <int>[2]);
      final firstPdf = pdfOf(<String>[first], totalPages: 2);
      final secondPdf = pdfOf(<String>[second], totalPages: 3);

      final result = await loader.loadAll(<ChatAttachment>[
        firstPdf,
        secondPdf,
      ]);

      expect(result.isFailed(), isFalse);
      expect(result.payload!.images, hasLength(2));
      expect(result.payload!.notes, <String>[
        '（这份 PDF 共 2 页，只附上了前 1 页。）',
        '（这份 PDF 共 3 页，只附上了前 1 页。）',
      ]);
    });

    test('loadAll：任一附件失败 → 整条失败，不返回半份载荷', () async {
      final good = await writeFile('good.txt', utf8.encode('可用正文'));
      final missing = '${dir.path}/missing.jpg';

      final result = await loader.loadAll(<ChatAttachment>[
        ChatAttachment(
          kind: AttachmentKind.text,
          name: 'good.txt',
          bytes: 12,
          path: good,
        ),
        imageOf(missing, name: '丢了.jpg'),
      ]);

      expect(result.isFailed(), isTrue);
      expect(result.payload, isNull);
      expect(result.failure!.code, AttachmentErrorCode.ioFailed);
      expect(result.failure!.message, ChatCopy.attachmentFileMissing);
      expect(result.failure!.name, '丢了.jpg');
    });

    test('attachmentPayloadProvider 默认给出 AttachmentPayloadLoader', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        container.read(attachmentPayloadProvider),
        isA<AttachmentPayloadLoader>(),
      );
    });
  });

  // ==========================================================================
  // 请求体：DioLlmClient._buildBody（经 chat() 检查 RequestOptions.data）
  // ==========================================================================
  group('DioLlmClient · 请求体与附件图片', () {
    test('没有任何图片：保留文本和工具消息结构，并请求思考分离（逐键、逐字）', () async {
      final adapter = _FakeAdapter();
      final body = await _bodyOf(
        adapter,
        <ChatMessage>[
          const ChatMessage(role: 'system', content: 's'),
          const ChatMessage(role: 'user', content: 'u1'),
          const ChatMessage(
            role: 'assistant',
            content: 'a',
            toolCalls: <ChatToolCall>[
              ChatToolCall(id: 'c1', name: 'ledger.add', arguments: '{}'),
            ],
          ),
          const ChatMessage(
            role: 'tool',
            content: 'ok',
            toolCallId: 'c1',
            name: 'ledger.add',
          ),
          const ChatMessage(role: 'user', content: ''),
        ],
        tools: const <ToolSchema>[
          ToolSchema(
            id: 'ledger.add',
            description: '记一笔',
            jsonSchema: <String, Object>{'type': 'object'},
          ),
        ],
      );

      // 增补前的形状：content 恒为字符串、没有 images 键。
      expect(body, <String, Object?>{
        'model': 'MiniMax-M3.1-Flash',
        'messages': <Object?>[
          <String, Object?>{'role': 'system', 'content': 's'},
          <String, Object?>{'role': 'user', 'content': 'u1'},
          <String, Object?>{
            'role': 'assistant',
            'content': 'a',
            'tool_calls': <Object?>[
              <String, Object?>{
                'id': 'c1',
                'type': 'function',
                'function': <String, Object?>{
                  'name': 'ledger.add',
                  'arguments': '{}',
                },
              },
            ],
          },
          <String, Object?>{
            'role': 'tool',
            'content': 'ok',
            'tool_call_id': 'c1',
            'name': 'ledger.add',
          },
          <String, Object?>{'role': 'user', 'content': ''},
        ],
        'stream': true,
        'reasoning_split': true,
        'tools': <Object?>[
          <String, Object?>{
            'type': 'function',
            'function': <String, Object?>{
              'name': 'ledger.add',
              'description': '记一笔',
              'parameters': <String, Object>{'type': 'object'},
            },
          },
        ],
      });
      // 序列化后的字节也与增补前一致（键序、无多余键）。
      expect(
        jsonEncode(body),
        jsonEncode(<String, Object?>{
          'model': 'MiniMax-M3.1-Flash',
          'messages': <Object?>[
            {'role': 'system', 'content': 's'},
            {'role': 'user', 'content': 'u1'},
            {
              'role': 'assistant',
              'content': 'a',
              'tool_calls': <Object?>[
                {
                  'id': 'c1',
                  'type': 'function',
                  'function': {'name': 'ledger.add', 'arguments': '{}'},
                },
              ],
            },
            {
              'role': 'tool',
              'content': 'ok',
              'tool_call_id': 'c1',
              'name': 'ledger.add',
            },
            {'role': 'user', 'content': ''},
          ],
          'stream': true,
          'reasoning_split': true,
          'tools': <Object?>[
            {
              'type': 'function',
              'function': {
                'name': 'ledger.add',
                'description': '记一笔',
                'parameters': {'type': 'object'},
              },
            },
          ],
        }),
      );
      for (final message in _messagesOf(body)) {
        expect(message['content'], isA<String>());
        expect(message.containsKey('images'), isFalse);
      }
    });

    test('最后一条 user 消息带图：content 是数组，text 在前，随后每张图一个 image_url', () async {
      final adapter = _FakeAdapter();
      final body = await _bodyOf(adapter, <ChatMessage>[
        const ChatMessage(role: 'system', content: 's'),
        const ChatMessage(role: 'user', content: '看这张图', images: _twoImages),
      ]);
      final messages = _messagesOf(body);

      expect(messages[0]['content'], 's', reason: 'system 不受影响');
      expect(
        jsonEncode(messages[1]['content']),
        '['
        '{"type":"text","text":"看这张图"},'
        '{"type":"image_url","image_url":{"url":"data:image/jpeg;base64,AAA"}},'
        '{"type":"image_url","image_url":{"url":"data:image/jpeg;base64,BBB"}}'
        ']',
      );
      expect(body.keys.toSet(), <String>{
        'model',
        'messages',
        'stream',
        'reasoning_split',
      }, reason: '图片进 content，不新增顶层键');
    });

    test('仅最后一条 user 消息带图：更早的 user 消息即使带 images 也只发文本', () async {
      final adapter = _FakeAdapter();
      final body = await _bodyOf(adapter, <ChatMessage>[
        const ChatMessage(role: 'user', content: '第一张', images: _twoImages),
        const ChatMessage(role: 'assistant', content: '看到了'),
        const ChatMessage(role: 'user', content: '第二张', images: _twoImages),
      ]);
      final messages = _messagesOf(body);

      expect(messages[0]['content'], '第一张', reason: '更早的 user 只发文本');
      expect(messages[1]['content'], '看到了');
      expect(messages[2]['content'], isA<List<Object?>>());
      expect(_imagesOf(messages[2]), hasLength(2));
    });

    test('最后一条 user 消息没有图 → 整个请求不带图（更早的 user 带图也不发）', () async {
      final adapter = _FakeAdapter();
      final body = await _bodyOf(adapter, <ChatMessage>[
        const ChatMessage(role: 'user', content: '带图的旧消息', images: _twoImages),
        const ChatMessage(role: 'assistant', content: '好'),
        const ChatMessage(role: 'user', content: '不带图的新消息'),
      ]);

      for (final message in _messagesOf(body)) {
        expect(message['content'], isA<String>());
      }
    });

    test('非 user 消息即使带 images 也忽略（content 仍是字符串）', () async {
      final adapter = _FakeAdapter();
      final body = await _bodyOf(adapter, <ChatMessage>[
        const ChatMessage(role: 'system', content: 's', images: _twoImages),
        const ChatMessage(role: 'assistant', content: 'a', images: _twoImages),
        const ChatMessage(
          role: 'tool',
          content: 'ok',
          toolCallId: 'c1',
          name: 'ledger.add',
          images: _twoImages,
        ),
      ]);

      final messages = _messagesOf(body);
      expect(messages[0]['content'], 's');
      expect(messages[1]['content'], 'a');
      expect(messages[2]['content'], 'ok');
      expect(messages[2]['tool_call_id'], 'c1');
      expect(messages[2]['name'], 'ledger.add');
    });

    test('工具回合续发：带图的 user 仍是最后一条 user 消息 → 照常带图，其后消息不变', () async {
      final adapter = _FakeAdapter();
      final body = await _bodyOf(adapter, <ChatMessage>[
        const ChatMessage(role: 'user', content: '看图', images: _twoImages),
        const ChatMessage(
          role: 'assistant',
          content: '',
          toolCalls: <ChatToolCall>[
            ChatToolCall(id: 'c1', name: 'expiry.add', arguments: '{}'),
          ],
        ),
        const ChatMessage(
          role: 'tool',
          content: 'ok',
          toolCallId: 'c1',
          name: 'expiry.add',
        ),
      ]);
      final messages = _messagesOf(body);

      expect(messages[0]['content'], isA<List<Object?>>());
      expect(_imagesOf(messages[0]), _twoImages);
      expect(messages[1]['content'], '');
      final toolCalls = messages[1]['tool_calls']! as List<Object?>;
      expect(toolCalls.single, isA<Map<Object?, Object?>>());
      expect(messages[2]['content'], 'ok');
    });

    test('ChatMessage.images 缺省为空，既有构造方式不受影响', () {
      const message = ChatMessage(role: 'user', content: 'u');
      expect(message.images, isEmpty);
      expect(message.images, isA<List<String>>());
    });
  });
}

/// 取出 content 数组里所有 image_url 的 url。
List<String> _imagesOf(Map<String, Object?> message) {
  final parts = (message['content']! as List<Object?>)
      .cast<Map<String, Object?>>();
  return <String>[
    for (final part in parts)
      if (part['type'] == 'image_url')
        ((part['image_url']! as Map<Object?, Object?>)['url']! as String),
  ];
}
