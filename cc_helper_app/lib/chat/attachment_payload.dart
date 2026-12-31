// ============================================================================
// chat/attachment_payload.dart —— 把一条消息的附件变成发给模型的内容
// ----------------------------------------------------------------------------
// 依据：计划「批 5 · 附件界面与模型载荷」§5.5。
//
// 【输入】[ChatAttachment] 列表（原生产物都在 cacheDir/attachments/ 下）。
// 【输出】[AttachmentPayload]
//   · image：压缩后的 JPEG data URL，参与整条消息的 8 MiB 预算；
//   · pdf：逐页（最多 8 页，截页有说明）→ images，同样参与整条消息预算；
//   · text / docx：读 UTF-8 文本 → `text`（默认完整读取，超限时提示分段；
//     文件正文的定界与指令隔离由发送层统一处理）。
//   `images` 一律是 `data:image/jpeg;base64,…` 形式的 data URL。
//
// 【整条消息预算】
//   · 全部图片（含 PDF 页）共用 8 MiB data URL 预算；
//   · 放不下时所有图片一起等比缩小、降低 JPEG 质量，直到整包放得下；
//   · 压到最小档仍放不下 / 有图片无法解码 → **整条失败**并给明确文案，
//     不丢后面的图片、不提交半份载荷；
//   · 文件正文与 base64 只在发送当轮现读现拼，不进历史。
// ============================================================================

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'attachment.dart';
import 'attachment_image_fit.dart';
import 'attachment_rules.dart';
import 'prompts.dart';

/// 一个附件变成的、供发送层作为不可信资料定界后拼入 user 消息的内容。
class AttachmentPayload {
  /// 构造载荷。
  const AttachmentPayload({
    required this.text,
    required this.images,
    required this.notes,
  });

  /// 文本类附件的正文（不含文件名 header）；图片 / PDF 为空串。
  final String text;

  /// 图片 data URL：图片本身，或 PDF 的各页。
  final List<String> images;

  /// 说明（如 PDF 截页）；由发送链路接在 user 内容末尾。
  final List<String> notes;

  /// 既没有文字也没有图片。
  bool isEmpty() => text.isEmpty && images.isEmpty;
}

/// 读附件的结果：成功带载荷，失败带原因（不抛异常）。
class AttachmentLoadResult {
  /// 成功：带载荷。
  const AttachmentLoadResult.loaded(AttachmentPayload this.payload)
    : failure = null;

  /// 失败：带原因。
  const AttachmentLoadResult.failed(AttachmentFailure this.failure)
    : payload = null;

  /// 载荷（成功时非空）。
  final AttachmentPayload? payload;

  /// 失败原因（失败时非空）。
  final AttachmentFailure? failure;

  /// 是否失败。
  bool isFailed() => failure != null;
}

/// 附件 → 模型内容的读取器（发送链路用；文件读不到时如实失败）。
class AttachmentPayloadLoader {
  /// 构造读取器；[useIsolate] 为 false 时在当前 isolate 压缩（测试用）。
  const AttachmentPayloadLoader({this.useIsolate = true});

  /// 是否在后台 Isolate 做图片压缩。
  final bool useIsolate;

  /// 整条消息的图片预算（data URL 字符串长度）。
  int get imageBudgetBytes => kAttachmentImageBudgetBytes;

  /// 把一个附件读成发给模型的内容。
  ///
  /// [textLimit] / [imageBudgetBytes] 是限幅（缺省即契约值；测试可调小）。
  Future<AttachmentLoadResult> load(
    ChatAttachment attachment, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) {
    return loadAll(
      <ChatAttachment>[attachment],
      textLimit: textLimit,
      imageBudgetBytes: imageBudgetBytes,
    );
  }

  /// 读取整条消息的全部附件，共享同一份图片预算。
  ///
  /// 任意一项失败都让整轮失败，不返回“只读了前几项”的半份结果；
  /// 图片总量超预算时先整体压缩，压不下来就整条失败，不丢后面的图片。
  Future<AttachmentLoadResult> loadAll(
    List<ChatAttachment> attachments, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async {
    if (attachments.isEmpty) {
      return const AttachmentLoadResult.loaded(
        AttachmentPayload(text: '', images: <String>[], notes: <String>[]),
      );
    }
    final texts = <String>[];
    final notes = <String>[];
    final imageSlots = <_ImageSlot>[];
    for (final attachment in attachments) {
      final rejection = reviewAttachment(attachment);
      if (rejection != null) {
        return AttachmentLoadResult.failed(_named(rejection, attachment.name));
      }
      if (attachment.isImage()) {
        final read = await _readArtifact(attachment.path, attachment.name);
        if (read.failure != null) {
          return AttachmentLoadResult.failed(read.failure!);
        }
        imageSlots.add(_ImageSlot(bytes: read.bytes!, owner: attachment.name));
        continue;
      }
      if (attachment.isPdf()) {
        final pages = capAttachmentPages(attachment.pages);
        if (pages.isEmpty) {
          return AttachmentLoadResult.failed(
            _named(
              const AttachmentFailure(
                code: AttachmentErrorCode.failed,
                message: ChatCopy.attachmentPdfNoPages,
              ),
              attachment.name,
            ),
          );
        }
        final total = attachmentPdfTotalPages(attachment);
        if (total > pages.length) {
          notes.add(attachmentPagesDroppedNote(total, pages.length));
        }
        for (final page in pages) {
          final read = await _readArtifact(page.path, attachment.name);
          if (read.failure != null) {
            return AttachmentLoadResult.failed(read.failure!);
          }
          imageSlots.add(
            _ImageSlot(bytes: read.bytes!, owner: attachment.name),
          );
        }
        continue;
      }
      final text = await _loadText(attachment, textLimit);
      if (text.failure != null) {
        return AttachmentLoadResult.failed(
          _named(text.failure!, attachment.name),
        );
      }
      if (text.text!.isNotEmpty) texts.add(text.text!);
    }

    var images = const <String>[];
    if (imageSlots.isNotEmpty) {
      final sources = <Uint8List>[for (final slot in imageSlots) slot.bytes];
      List<Uint8List> fittedBytes;
      if (attachmentDataUrlsFitBudget(<int>[
        for (final bytes in sources) bytes.length,
      ], budgetBytes: imageBudgetBytes)) {
        // 合计已在预算内：原样使用，不解码也不启 Isolate。
        fittedBytes = sources;
      } else {
        final fitted = await fitAttachmentImages(
          sources: sources,
          budgetBytes: imageBudgetBytes,
          useIsolate: useIsolate,
        );
        if (fitted.failure == AttachmentImageFitFailure.undecodable) {
          final owner = imageSlots[fitted.failedIndex ?? 0].owner;
          return AttachmentLoadResult.failed(
            _named(
              const AttachmentFailure(
                code: AttachmentErrorCode.decodeFailed,
                message: ChatCopy.attachmentDecodeFailed,
              ),
              owner,
            ),
          );
        }
        if (!fitted.isFitted) {
          return const AttachmentLoadResult.failed(
            AttachmentFailure(
              code: AttachmentErrorCode.imageBudgetExceeded,
              message: ChatCopy.attachmentImageBudgetExceeded,
            ),
          );
        }
        fittedBytes = fitted.images!;
      }
      images = <String>[for (final bytes in fittedBytes) _jpegDataUrl(bytes)];
    }

    return AttachmentLoadResult.loaded(
      AttachmentPayload(text: texts.join('\n\n'), images: images, notes: notes),
    );
  }

  /// 明确指定段落时，禁止把其他附件同时送出。
  Future<AttachmentLoadResult> loadSection(
    List<ChatAttachment> attachments,
    int section,
  ) async {
    if (attachments.length != 1 ||
        !const {
          AttachmentKind.text,
          AttachmentKind.docx,
        }.contains(attachments.single.kind)) {
      return const AttachmentLoadResult.failed(
        AttachmentFailure(
          code: AttachmentErrorCode.failed,
          message: '分段读取时请只附上一个文本文件或 DOCX。',
        ),
      );
    }
    final file = attachments.single;
    final rejection = reviewAttachment(file);
    if (rejection != null) return AttachmentLoadResult.failed(rejection);
    final result = await _loadText(
      file,
      kAttachmentTextLimit,
      section: section,
    );
    if (result.failure case final failure?) {
      return AttachmentLoadResult.failed(failure);
    }
    return AttachmentLoadResult.loaded(
      AttachmentPayload(
        text: result.text!,
        images: const [],
        notes: [result.range!],
      ),
    );
  }

  Future<_TextRead> _loadText(
    ChatAttachment attachment,
    int textLimit, {
    int? section,
  }) async {
    final path = attachment.path;
    final file = path == null || path.isEmpty ? null : File(path);
    if (file == null) return _missingText();
    final int length;
    try {
      length = await file.length();
    } on FileSystemException {
      return _missingText();
    }
    // 原生已按 20MB 截住源文件；产物比这还大只可能是缓存被替换 → 不读。
    if (length > kAttachmentMaxSourceBytes) {
      return const _TextRead.failure(
        AttachmentFailure(
          code: AttachmentErrorCode.tooLarge,
          message: ChatCopy.attachmentTooLarge,
        ),
      );
    }
    final buffer = StringBuffer();
    var total = 0;
    try {
      await for (final chunk in file.openRead().transform(
        const Utf8Decoder(allowMalformed: true),
      )) {
        if (section == null) {
          if (buffer.length + chunk.length > textLimit) {
            return const _TextRead.failure(
              AttachmentFailure(
                code: AttachmentErrorCode.tooLarge,
                message: '文件超过本次模型的上下文上限，未发送。$kAttachmentSectionHint',
              ),
            );
          }
          buffer.write(chunk);
          continue;
        }
        for (final rune in chunk.runes) {
          if (section == 0 && total % kAttachmentSectionSize == 0) {
            buffer.clear();
          }
          if (section == 0 || total ~/ kAttachmentSectionSize + 1 == section) {
            buffer.writeCharCode(rune);
          }
          total++;
        }
      }
    } on FileSystemException {
      return _missingText();
    }
    final count =
        (total + kAttachmentSectionSize - 1) ~/ kAttachmentSectionSize;
    if (section != null && section > count) {
      return _TextRead.failure(
        AttachmentFailure(
          code: AttachmentErrorCode.failed,
          message: '附件共 $count 段，未找到第 $section 段，未发送。',
        ),
      );
    }
    final text = buffer.toString();
    if (text.trim().isEmpty) {
      return const _TextRead.failure(
        AttachmentFailure(
          code: AttachmentErrorCode.failed,
          message: ChatCopy.attachmentTextEmpty,
        ),
      );
    }
    return _TextRead.text(
      text,
      section == null
          ? null
          : '仅附用户指定的第 ${section == 0 ? count : section} 段（共 $count 段，每段最多 $kAttachmentSectionSize 字），未提供其他段落。',
    );
  }

  Future<_BytesRead> _readArtifact(String? path, String owner) async {
    final file = path == null || path.isEmpty ? null : File(path);
    if (file == null) {
      return _BytesRead.failure(_missingFailure(owner));
    }
    final int length;
    try {
      length = await file.length();
    } on FileSystemException {
      return _BytesRead.failure(_missingFailure(owner));
    }
    if (length > kAttachmentMaxSourceBytes) {
      return _BytesRead.failure(
        _named(
          const AttachmentFailure(
            code: AttachmentErrorCode.tooLarge,
            message: ChatCopy.attachmentTooLarge,
          ),
          owner,
        ),
      );
    }
    final bytes = await _read(file);
    if (bytes == null) return _BytesRead.failure(_missingFailure(owner));
    return _BytesRead.bytes(bytes);
  }

  Future<Uint8List?> _read(File file) async {
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  AttachmentFailure _missingFailure(String owner) {
    return AttachmentFailure(
      code: AttachmentErrorCode.ioFailed,
      message: ChatCopy.attachmentFileMissing,
      name: owner,
    );
  }

  _TextRead _missingText() {
    return const _TextRead.failure(
      AttachmentFailure(
        code: AttachmentErrorCode.ioFailed,
        message: ChatCopy.attachmentFileMissing,
      ),
    );
  }

  AttachmentFailure _named(AttachmentFailure failure, String name) {
    return AttachmentFailure(
      code: failure.code,
      message: failure.message,
      name: name,
    );
  }

  String _jpegDataUrl(Uint8List bytes) {
    return '$kAttachmentJpegDataUrlPrefix${base64.encode(bytes)}';
  }
}

class _ImageSlot {
  const _ImageSlot({required this.bytes, required this.owner});

  final Uint8List bytes;
  final String owner;
}

class _TextRead {
  const _TextRead.text(String this.text, this.range) : failure = null;

  const _TextRead.failure(AttachmentFailure this.failure)
    : text = null,
      range = null;

  final String? range;

  final String? text;
  final AttachmentFailure? failure;
}

class _BytesRead {
  const _BytesRead.bytes(Uint8List this.bytes) : failure = null;

  const _BytesRead.failure(AttachmentFailure this.failure) : bytes = null;

  final Uint8List? bytes;
  final AttachmentFailure? failure;
}

/// 附件读取器（默认 = [AttachmentPayloadLoader]；测试可 override）。
final attachmentPayloadProvider = Provider<AttachmentPayloadLoader>((ref) {
  return const AttachmentPayloadLoader();
});
