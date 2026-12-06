import 'dart:io';

import 'attachment.dart';
import 'prompts.dart';

/// Whether attachment actions are available in the composer.
///
/// 拍照与选文件的原生通道已接入（第二层契约「拍照与单文件附件」，2026-12-04）
/// → 打开。通道缺失时仍由 `ChatCopy.cameraNotAvailable` /
/// `ChatCopy.attachNotAvailable` 兜底提示。
const bool kAttachmentsEnabled = true;

/// The attachment source represented by a composer action.
enum AttachmentSource {
  /// Capture a new photo with the camera.
  camera,

  /// Select an existing photo from the gallery.
  gallery,

  /// Select a supported local file.
  file,
}

/// The action displayed in the capsule's right-hand slot.
enum CapsuleRightSlot {
  /// Show the attachment action while the draft is empty.
  attach,

  /// Show the send action once the draft contains text.
  send,
}

/// Resolves the capsule's right-hand action from whether its draft has text
/// or a pending attachment.
///
/// 文本非空**或**已带附件 → 发送钮（契约：有附件时即使文本为空也显示发送钮
/// 并可发送）；两者都没有 → 添加文件。
CapsuleRightSlot resolveRightSlot({
  required bool hasText,
  bool hasAttachment = false,
}) {
  return hasText || hasAttachment
      ? CapsuleRightSlot.send
      : CapsuleRightSlot.attach;
}

/// 附件缩略图的文件路径（图片本身 / PDF 首页）；文本类没有缩略图 → null。
///
/// ⚠️ 只给路径，**不保证文件还在**（缓存可能被系统清掉）→ 显示方用
///   [attachmentThumbFileExists] 判断，文件不在就退回类型图标 / 只显示文件名。
String? attachmentThumbPath(ChatAttachment attachment) {
  if (attachment.isImage()) return attachment.path;
  if (attachment.isPdf()) {
    return attachment.pages.isEmpty ? null : attachment.pages.first.path;
  }
  return null;
}

/// 缩略图文件是否还在（没有缩略图路径的附件 → false）。
bool attachmentThumbFileExists(ChatAttachment attachment) {
  final path = attachmentThumbPath(attachment);
  return path != null && File(path).existsSync();
}

/// 附件条副标题（方向 C 原型）：
/// `{类型计数} · {大小或页数} · 随问题发送给你配置的 AI 服务`。
String attachmentSubtitle(ChatAttachment attachment) {
  final size = attachmentSizeLabel(attachment.bytes);
  final pages = attachment.totalPages;
  final detail = attachment.isPdf() && pages != null && pages > 0
      ? '${ChatCopy.attachmentPagesLabel(pages)} · $size'
      : size;
  return '${attachmentTypeCountLabel(attachment)} · $detail · '
      '${ChatCopy.attachmentEgressNote}';
}

/// 附件的类型计数读法（单附件）：`1 张图片` / `1 份 PDF` / `1 个文本` / `1 个文档`。
String attachmentTypeCountLabel(ChatAttachment attachment) {
  if (attachment.isImage()) return '1 张图片';
  if (attachment.isPdf()) return '1 份 PDF';
  return attachment.kind == AttachmentKind.docx ? '1 个文档' : '1 个文本';
}

/// 文件大小的读法：`512 B` / `12.3 KB` / `1.2 MB`（不进位到 GB）。
String attachmentSizeLabel(int bytes) {
  const kb = 1024;
  const mb = kb * 1024;
  if (bytes >= mb) return '${_oneDecimal(bytes / mb)} MB';
  if (bytes >= kb) return '${_oneDecimal(bytes / kb)} KB';
  return '$bytes B';
}

/// 一位小数，整数值不带 `.0`（`1.0` → `1`，`12.3` → `12.3`）。
String _oneDecimal(double value) {
  final text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}
