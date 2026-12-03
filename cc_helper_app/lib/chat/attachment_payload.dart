// ============================================================================
// chat/attachment_payload.dart —— 把附件变成**发给模型的内容**
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 4 条。
//
// 【输入】[ChatAttachment]（原生产物都在 cacheDir/attachments/ 下）。
// 【输出】[AttachmentPayload]
//   · image：本身一张图 → `images` 一项；
//   · pdf：逐页 → `images`（最多 8 页；data URL 总量超 8MiB 时从末尾丢页并注明）；
//   · text / docx：读 UTF-8 文本 → `text`（以「【附件：文件名】」开头，
//     截断到 12000 字符并注明已截断）。
//   `images` 一律是 `data:image/jpeg;base64,…` 形式的 data URL。
//
// 【口径】
//   · 发送前先过一遍 attachment_rules 的复核（白名单 / 大小）；
//   · 缓存文件已丢失（系统清过缓存）→ **如实失败**，不静默丢附件；
//   · 文件里没有文字 / PDF 没有页面 → 如实失败；
//   · 正文与图片只在**发送当轮**现读现拼，不进历史（契约）。
// ============================================================================

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'attachment.dart';
import 'attachment_rules.dart';
import 'prompts.dart';

/// 一个附件变成的、可直接拼进 user 消息的内容。
class AttachmentPayload {
  /// 构造载荷。
  const AttachmentPayload({
    required this.text,
    required this.images,
    required this.notes,
  });

  /// 文本类附件的正文（以「【附件：文件名】」开头，已截断并注明）；图片 / PDF 为空串。
  final String text;

  /// 图片 data URL：图片本身，或 PDF 的各页。
  final List<String> images;

  /// 说明（如丢页）；由发送链路接在 user 内容末尾。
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
  /// 构造读取器。
  const AttachmentPayloadLoader();

  /// 把一个附件读成发给模型的内容。
  ///
  /// [textLimit] / [imageBudgetBytes] 是限幅（缺省即契约值；测试可调小）。
  Future<AttachmentLoadResult> load(
    ChatAttachment attachment, {
    int textLimit = kAttachmentTextLimit,
    int imageBudgetBytes = kAttachmentImageBudgetBytes,
  }) async {
    final rejection = reviewAttachment(attachment);
    if (rejection != null) return AttachmentLoadResult.failed(rejection);
    if (attachment.isImage()) return _loadImage(attachment, imageBudgetBytes);
    if (attachment.isPdf()) return _loadPdf(attachment, imageBudgetBytes);
    return _loadText(attachment, textLimit);
  }

  Future<AttachmentLoadResult> _loadImage(
    ChatAttachment attachment,
    int budgetBytes,
  ) async {
    final file = _fileOf(attachment.path);
    if (file == null) return _fileMissing();
    final length = await _lengthOf(file);
    if (length == null) return _fileMissing();
    // 超出总量上限：从末尾丢页（图片只有这一张）并注明，不读进内存。
    if (attachmentDataUrlLength(length) > budgetBytes) {
      return AttachmentLoadResult.loaded(
        AttachmentPayload(
          text: '',
          images: const <String>[],
          notes: <String>[attachmentImagesDroppedNote(0, 1)],
        ),
      );
    }
    final bytes = await _read(file);
    if (bytes == null) return _fileMissing();
    return AttachmentLoadResult.loaded(
      AttachmentPayload(
        text: '',
        images: <String>[_jpegDataUrl(bytes)],
        notes: const <String>[],
      ),
    );
  }

  Future<AttachmentLoadResult> _loadPdf(
    ChatAttachment attachment,
    int budgetBytes,
  ) async {
    final pages = capAttachmentPages(attachment.pages);
    if (pages.isEmpty) return _failed(ChatCopy.attachmentPdfNoPages);
    final total = attachmentPdfTotalPages(attachment);
    final notes = <String>[];
    if (total > pages.length) {
      notes.add(attachmentPagesDroppedNote(total, pages.length));
    }
    final images = <String>[];
    var used = 0;
    for (final page in pages) {
      final file = File(page.path);
      final length = await _lengthOf(file);
      if (length == null) return _fileMissing();
      // 总量超限 → 从这一页起（含）全部丢掉。
      if (used + attachmentDataUrlLength(length) > budgetBytes) break;
      final bytes = await _read(file);
      if (bytes == null) return _fileMissing();
      used += attachmentDataUrlLength(bytes.length);
      images.add(_jpegDataUrl(bytes));
    }
    if (images.length < pages.length) {
      notes.add(
        attachmentImagesDroppedNote(
          images.length,
          pages.length - images.length,
        ),
      );
    }
    return AttachmentLoadResult.loaded(
      AttachmentPayload(text: '', images: images, notes: notes),
    );
  }

  Future<AttachmentLoadResult> _loadText(
    ChatAttachment attachment,
    int textLimit,
  ) async {
    final file = _fileOf(attachment.path);
    if (file == null) return _fileMissing();
    final length = await _lengthOf(file);
    if (length == null) return _fileMissing();
    // 原生已按 20MB 截住源文件；产物比这还大只可能是缓存被替换 → 不读。
    if (length > kAttachmentMaxSourceBytes) {
      return _failed(ChatCopy.attachmentTooLarge, AttachmentErrorCode.tooLarge);
    }
    final bytes = await _read(file);
    if (bytes == null) return _fileMissing();
    final clip = clipAttachmentText(
      utf8.decode(bytes, allowMalformed: true),
      limit: textLimit,
    );
    if (clip.text.trim().isEmpty) return _failed(ChatCopy.attachmentTextEmpty);
    final body = StringBuffer()
      ..write(attachmentTextHeader(attachment.name))
      ..write('\n')
      ..write(clip.text);
    if (clip.isTruncated()) {
      body
        ..write('\n')
        ..write(attachmentTextTruncatedNote(clip));
    }
    return AttachmentLoadResult.loaded(
      AttachmentPayload(
        text: body.toString(),
        images: const <String>[],
        notes: const <String>[],
      ),
    );
  }

  File? _fileOf(String? path) =>
      path == null || path.isEmpty ? null : File(path);

  Future<int?> _lengthOf(File file) async {
    try {
      return await file.length();
    } on FileSystemException {
      return null;
    }
  }

  Future<Uint8List?> _read(File file) async {
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  String _jpegDataUrl(Uint8List bytes) {
    return '$kAttachmentJpegDataUrlPrefix${base64.encode(bytes)}';
  }

  AttachmentLoadResult _fileMissing() {
    return _failed(
      ChatCopy.attachmentFileMissing,
      AttachmentErrorCode.ioFailed,
    );
  }

  AttachmentLoadResult _failed(String message, [String? code]) {
    return AttachmentLoadResult.failed(
      AttachmentFailure(
        code: code ?? AttachmentErrorCode.failed,
        message: message,
      ),
    );
  }
}

/// 附件读取器（默认 = [AttachmentPayloadLoader]；测试可 override）。
final attachmentPayloadProvider = Provider<AttachmentPayloadLoader>((ref) {
  return const AttachmentPayloadLoader();
});
