// ============================================================================
// chat/attachment_channel.dart —— **拍照与选文件的原生通道封装**
// ----------------------------------------------------------------------------
// 依据：契约「拍照与单文件附件（用户 2026-12-04 选定方案 A）」Dart 设计第 3 条。
//
// 【职责】
//   · 把 `MethodChannel('cc_helper/attachment')` 的两个方法（`takePhoto` /
//     `pickFile`，均无参数）封装成**可注入的抽象接口** [AttachmentChannel]，
//     并提供 [attachmentChannelProvider]（测试用 override 注入假通道，
//     不依赖真实 MethodChannel）；
//   · 原生错误码 → `ChatCopy` 中文文案（`attachmentFailureOf`）；
//   · **整体超时 2 分钟**（`kAttachmentTimeout`）→ 回超时文案
//     （Activity 被系统回收导致结果丢失时的 Dart 侧兜底）。
//
// 【结果口径】（如实回报，不假报成功）
//   · 成功 → `attachment` 非空；
//   · **用户取消 → 原生返回 null → [AttachmentPickResult.cancelled]**（不是错误）；
//   · 失败 → `failure`（错误码 + 一句中文）：原生错误码 / 超时 / 通道缺失 /
//     返回结构不符合契约 / 其它异常，**一律不抛出**。
//
// 【超时后的迟到结果】`Future.timeout` 在超时后不再转发原 Future 的结果与错误，
//   所以原生迟到的回包被直接丢弃，不会产生未处理异常；原生侧自己会结掉在途状态。
// ============================================================================

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'attachment.dart';
import 'prompts.dart';

/// 通道名（与 Kotlin 侧 `AttachmentNative.CHANNEL` 同名）。
const String kAttachmentChannelName = 'cc_helper/attachment';

/// 方法名：拍照（无参数）。
const String kAttachmentTakePhotoMethod = 'takePhoto';

/// 方法名：选文件（无参数）。
const String kAttachmentPickFileMethod = 'pickFile';

/// 整体超时（契约：Dart 侧 2 分钟兜底）。
const Duration kAttachmentTimeout = Duration(minutes: 2);

/// 一次拍照 / 选文件的结果：成功带附件，用户取消两者皆空，失败带原因。
class AttachmentPickResult {
  /// 成功：带得到的附件。
  const AttachmentPickResult.attached(ChatAttachment this.attachment)
    : failure = null;

  /// 用户取消：既没有附件，也不是失败。
  const AttachmentPickResult.cancelled() : attachment = null, failure = null;

  /// 失败：带原因。
  const AttachmentPickResult.failed(AttachmentFailure this.failure)
    : attachment = null;

  /// 得到的附件（成功时非空）。
  final ChatAttachment? attachment;

  /// 失败原因（失败时非空）。
  final AttachmentFailure? failure;

  /// 用户取消（原生返回 null）：既没有附件，也不是失败。
  bool isCancelled() => attachment == null && failure == null;

  /// 是否失败。
  bool isFailed() => failure != null;

  @override
  String toString() {
    final value = attachment;
    final problem = failure;
    if (value != null) return 'AttachmentPickResult.attached($value)';
    if (problem != null) return 'AttachmentPickResult.failed($problem)';
    return 'AttachmentPickResult.cancelled()';
  }
}

/// 拍照与选文件的附件通道（可注入；界面与控制器只认这个抽象）。
abstract class AttachmentChannel {
  /// 调起系统相机拍一张。
  Future<AttachmentPickResult> takePhoto();

  /// 调起系统文件选择器选一个文件。
  Future<AttachmentPickResult> pickFile();
}

/// 把原生错误码映射成 `ChatCopy` 中文文案；未知的错误码保留原码、回通用失败文案。
AttachmentFailure attachmentFailureOf(String code) {
  return AttachmentFailure(
    code: code,
    message: switch (code) {
      AttachmentErrorCode.busy => ChatCopy.attachmentBusy,
      AttachmentErrorCode.noCamera => ChatCopy.attachmentNoCamera,
      AttachmentErrorCode.unsupportedType => ChatCopy.attachmentUnsupportedType,
      AttachmentErrorCode.tooLarge => ChatCopy.attachmentTooLarge,
      AttachmentErrorCode.decodeFailed => ChatCopy.attachmentDecodeFailed,
      AttachmentErrorCode.pdfEncrypted => ChatCopy.attachmentPdfEncrypted,
      AttachmentErrorCode.pdfDamaged => ChatCopy.attachmentPdfDamaged,
      AttachmentErrorCode.ioFailed => ChatCopy.attachmentIoFailed,
      AttachmentErrorCode.timeout => ChatCopy.attachmentTimeout,
      _ => ChatCopy.attachmentFailed,
    },
  );
}

/// `MethodChannel` 实装（默认；生产用）。
class MethodChannelAttachmentChannel implements AttachmentChannel {
  /// 构造实装；[methodChannel] 缺省为契约通道，[timeout] 缺省 2 分钟。
  const MethodChannelAttachmentChannel({
    MethodChannel? methodChannel,
    this.timeout = kAttachmentTimeout,
  }) : _methodChannel =
           methodChannel ?? const MethodChannel(kAttachmentChannelName);

  final MethodChannel _methodChannel;

  /// 整体超时。
  final Duration timeout;

  @override
  Future<AttachmentPickResult> takePhoto() {
    return _invoke(kAttachmentTakePhotoMethod, ChatCopy.cameraNotAvailable);
  }

  @override
  Future<AttachmentPickResult> pickFile() {
    return _invoke(kAttachmentPickFileMethod, ChatCopy.attachNotAvailable);
  }

  Future<AttachmentPickResult> _invoke(
    String method,
    String unavailableCopy,
  ) async {
    try {
      final raw = await _methodChannel
          .invokeMethod<Object?>(method)
          .timeout(timeout);
      if (raw == null) return const AttachmentPickResult.cancelled();
      if (raw is! Map<Object?, Object?>) {
        return _failed(AttachmentErrorCode.malformed);
      }
      return AttachmentPickResult.attached(ChatAttachment.fromNative(raw));
    } on TimeoutException {
      return AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.timeout),
      );
      } on PlatformException catch (error) {
      return error.code == 'error'
          ? _failed(AttachmentErrorCode.failed)
          : AttachmentPickResult.failed(attachmentFailureOf(error.code));
    } on MissingPluginException {
      return AttachmentPickResult.failed(
        AttachmentFailure(
          code: AttachmentErrorCode.unavailable,
          message: unavailableCopy,
        ),
      );
    } on FormatException {
      return _failed(AttachmentErrorCode.malformed);
    } on Object {
      return _failed(AttachmentErrorCode.failed);
    }
  }

  AttachmentPickResult _failed(String code) {
    return AttachmentPickResult.failed(
      AttachmentFailure(code: code, message: ChatCopy.attachmentFailed),
    );
  }
}

/// 附件通道（默认 = [MethodChannelAttachmentChannel]；测试用 override 注入假通道）。
final attachmentChannelProvider = Provider<AttachmentChannel>((ref) {
  return const MethodChannelAttachmentChannel();
});
