// ============================================================================
// chat/attachment_rules.dart —— 附件的**复核与限幅规则**（纯函数）
// ----------------------------------------------------------------------------
// 依据：契约「多附件（9 图 + 3 文件）」Dart 设计第 2 条。
//
// 【职责】原生已经判过类型与大小，这里是 Dart 侧的**复核**（防原生 / 缓存产物
//   被替换后的不一致），以及发给模型前的**限幅**：
//   ① 白名单复核（按 kind 与显示名扩展名）+ 源文件大小上限 20MB；
//   ② 文本截断到 12000 字符并注明已截断；
//   ③ PDF 页数上限 8；
//   ④ 图片 data URL 总量上限 8MiB，超出时整包压缩，仍超限则提示失败。
//
// 【口径】
//   · 扩展名取显示名最后一个小数点之后（转小写）。显示名**没有**扩展名时，原生
//     是按 MIME 前缀判的类型 → Dart 侧无从复核扩展名，只认 kind 合法；
//   · 「字符」按 UTF-16 码元计（中文 1 字 = 1 码元），截断处不切断代理对；
//   · 「8MiB」按 data URL **字符串**的长度计（base64 之后实际传输的量；
//     data URL 是 ASCII，1 字符 = 1 字节）。
//
// 【说明文字】模板在 `ChatCopy`，本文件只做占位符替换（纯函数，可直接单测）。
// ============================================================================

import 'attachment.dart';
import 'attachment_channel.dart';
import 'prompts.dart';

/// 源文件大小上限（20MB；与原生 `MAX_SOURCE_BYTES` 一致）。
const int kAttachmentMaxSourceBytes = 20 * 1024 * 1024;

/// 文本类附件送给模型的最大长度（UTF-16 码元）。
const int kAttachmentTextLimit = 12000;

/// PDF 最多附带的页数（与原生 `MAX_PDF_PAGES` 一致）。
const int kAttachmentPdfPageLimit = 8;

/// 图片 data URL 的总量上限（8MiB，按 data URL 字符串长度计）。
const int kAttachmentImageBudgetBytes = 8 * 1024 * 1024;

/// JPEG data URL 的固定前缀。
const String kAttachmentJpegDataUrlPrefix = 'data:image/jpeg;base64,';

/// 图片白名单扩展名（转小写后）。
const Set<String> kAttachmentImageExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'webp',
  'heic',
  'heif',
  'gif',
  'bmp',
};

/// 文本白名单扩展名（转小写后）。
const Set<String> kAttachmentTextExtensions = <String>{
  'txt',
  'md',
  'csv',
  'json',
};

/// PDF 白名单扩展名（转小写后）。
const Set<String> kAttachmentPdfExtensions = <String>{'pdf'};

/// docx 白名单扩展名（转小写后）。
const Set<String> kAttachmentDocxExtensions = <String>{'docx'};

/// 某个 kind 允许的扩展名；kind 不在四类之内返回 null。
Set<String>? attachmentExtensionsForKind(String kind) {
  return switch (kind) {
    AttachmentKind.image => kAttachmentImageExtensions,
    AttachmentKind.pdf => kAttachmentPdfExtensions,
    AttachmentKind.text => kAttachmentTextExtensions,
    AttachmentKind.docx => kAttachmentDocxExtensions,
    _ => null,
  };
}

/// 显示名里的扩展名（转小写）。没有扩展名返回 null。
String? attachmentExtensionOf(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return null;
  return name.substring(dot + 1).toLowerCase();
}

/// 复核一个附件：通过返回 null，否则返回失败原因。
///
/// 依次检查：kind 在四类之内 → 源文件不超过 20MB → 扩展名在该 kind 的白名单里
/// （显示名没有扩展名时跳过这一步）。
AttachmentFailure? reviewAttachment(ChatAttachment attachment) {
  final allowed = attachmentExtensionsForKind(attachment.kind);
  if (allowed == null) {
    return attachmentFailureOf(AttachmentErrorCode.unsupportedType);
  }
  if (attachment.bytes > kAttachmentMaxSourceBytes) {
    return attachmentFailureOf(AttachmentErrorCode.tooLarge);
  }
  final extension = attachmentExtensionOf(attachment.name);
  if (extension != null && !allowed.contains(extension)) {
    return attachmentFailureOf(AttachmentErrorCode.unsupportedType);
  }
  return null;
}

/// 文本截断的结果：保留的正文 + 原文长度。
class AttachmentTextClip {
  /// 构造截断结果。
  const AttachmentTextClip({required this.text, required this.originalLength});

  /// 保留的正文（不超过上限）。
  final String text;

  /// 原文长度（UTF-16 码元）。
  final int originalLength;

  /// 是否发生了截断。
  bool isTruncated() => text.length < originalLength;
}

/// 把文本截断到 [limit] 个字符（UTF-16 码元）；截断处不切断代理对。
AttachmentTextClip clipAttachmentText(
  String text, {
  int limit = kAttachmentTextLimit,
}) {
  if (text.length <= limit) {
    return AttachmentTextClip(text: text, originalLength: text.length);
  }
  var end = limit;
  // 第 limit 个码元若是高位代理（emoji 等），把它让出去，别切成半个字符。
  final last = text.codeUnitAt(end - 1);
  if (last >= 0xD800 && last <= 0xDBFF) end -= 1;
  return AttachmentTextClip(
    text: text.substring(0, end),
    originalLength: text.length,
  );
}

/// 截断说明（接在正文末尾；模板见 `ChatCopy.attachmentTextTruncatedNote`）。
String attachmentTextTruncatedNote(AttachmentTextClip clip) {
  return ChatCopy.attachmentTextTruncatedNote
      .replaceAll('{total}', '${clip.originalLength}')
      .replaceAll('{kept}', '${clip.text.length}');
}

/// Display-only attachment name header (not used for model context).
String attachmentTextHeader(String name) {
  return ChatCopy.attachmentTextHeader.replaceAll('{name}', name);
}

/// 一组附件的数量摘要，例如「2 张图片、1 个文件」。
String attachmentSummaryLabel(Iterable<ChatAttachment> attachments) {
  var images = 0;
  var files = 0;
  for (final attachment in attachments) {
    if (attachment.isImage()) {
      images += 1;
    } else {
      files += 1;
    }
  }
  return <String>[
    if (images > 0) '$images 张图片',
    if (files > 0) '$files 个文件',
  ].join('、');
}

/// 纯附件消息在本地历史里保存的摘要占位。
///
/// 单个附件继续使用原文件名，保持旧历史与新记录同形；多个附件使用数量摘要。
String attachmentMessagePlaceholder(List<ChatAttachment> attachments) {
  if (attachments.length == 1) {
    return ChatCopy.attachmentPlaceholder(attachments.single.name);
  }
  return ChatCopy.attachmentPlaceholder(attachmentSummaryLabel(attachments));
}

/// PDF 最多附带的页：超过 [limit] 页时只留前面的页。
List<AttachmentPage> capAttachmentPages(
  List<AttachmentPage> pages, {
  int limit = kAttachmentPdfPageLimit,
}) {
  return pages.length <= limit ? pages : pages.sublist(0, limit);
}

/// PDF 的总页数：原生报的总页数与实际返回的页数取大者。
int attachmentPdfTotalPages(ChatAttachment attachment) {
  final reported = attachment.totalPages ?? 0;
  return reported > attachment.pages.length
      ? reported
      : attachment.pages.length;
}

/// PDF 丢页说明（模板见 `ChatCopy.attachmentPagesDroppedNote`）。
String attachmentPagesDroppedNote(int total, int kept) {
  return ChatCopy.attachmentPagesDroppedNote
      .replaceAll('{total}', '$total')
      .replaceAll('{kept}', '$kept');
}

/// 图片总量超限的丢页说明（模板见 `ChatCopy.attachmentImagesDroppedNote`）。
String attachmentImagesDroppedNote(int kept, int dropped) {
  return ChatCopy.attachmentImagesDroppedNote
      .replaceAll('{kept}', '$kept')
      .replaceAll('{dropped}', '$dropped');
}

/// [byteLength] 字节的 JPEG 转成 data URL 之后的字符串长度
/// （前缀 + 无换行的 base64，长度 = 4 × ⌈字节数 / 3⌉）。
int attachmentDataUrlLength(int byteLength) {
  return kAttachmentJpegDataUrlPrefix.length + 4 * ((byteLength + 2) ~/ 3);
}

/// 按总量上限从前往后能留下几张：返回保留的张数（超出部分从末尾丢）。
///
/// [dataUrlLengths] 是各张图 data URL 的字符串长度（见 [attachmentDataUrlLength]）；
/// 累计一旦超过 [budgetBytes] 就停，后面的全部丢掉（第一张就超限 → 返回 0）。
int attachmentDataUrlKeepCount(
  List<int> dataUrlLengths, {
  int budgetBytes = kAttachmentImageBudgetBytes,
}) {
  var used = 0;
  for (var index = 0; index < dataUrlLengths.length; index += 1) {
    final length = dataUrlLengths[index];
    if (used + length > budgetBytes) return index;
    used += length;
  }
  return dataUrlLengths.length;
}
