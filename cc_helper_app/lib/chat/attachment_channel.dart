// ============================================================================
// chat/attachment_channel.dart —— 拍照、相册与文件多选的原生通道封装
// ----------------------------------------------------------------------------
// 批量方法按选择顺序返回逐项成功或失败；用户取消返回 null。任何单项错误
// 不吞掉同批成功项，整体通道错误仍以 failure 如实返回，不向界面抛异常。
// ============================================================================

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'attachment.dart';
import 'prompts.dart';

/// 通道名（与 Kotlin 侧 `AttachmentNative.CHANNEL` 同名）。
const String kAttachmentChannelName = 'cc_helper/attachment';

/// 方法名：拍照（无参数，返回一个附件 Map）。
const String kAttachmentTakePhotoMethod = 'takePhoto';

/// 方法名：系统相册多选（参数 `{limit: int}`）。
const String kAttachmentPickImagesMethod = 'pickImages';

/// 方法名：系统文件多选（参数 `{imageLimit: int, fileLimit: int}`）。
const String kAttachmentPickFilesMethod = 'pickFiles';

/// 整体超时（契约：Dart 侧 2 分钟兜底）。
const Duration kAttachmentTimeout = Duration(minutes: 2);

/// 批量结果里的一项，保持系统选择时的原顺序。
class AttachmentPickItem {
  /// 成功项。
  const AttachmentPickItem.attached(ChatAttachment this.attachment)
    : failure = null;

  /// 失败项。
  const AttachmentPickItem.failed(AttachmentFailure this.failure)
    : attachment = null;

  /// 成功的附件。
  final ChatAttachment? attachment;

  /// 该项失败原因。
  final AttachmentFailure? failure;
}

/// 一次拍照、相册或文件选择的结果。
class AttachmentPickResult {
  /// 拍照成功：一个附件。
  AttachmentPickResult.attached(ChatAttachment attachment)
    : items = <AttachmentPickItem>[AttachmentPickItem.attached(attachment)],
      failure = null;

  /// 批量结果：成功与失败按选择顺序排列。
  AttachmentPickResult.batch(List<AttachmentPickItem> items)
    : items = List<AttachmentPickItem>.unmodifiable(items),
      failure = null;

  /// 用户取消：既没有附件，也不是失败。
  const AttachmentPickResult.cancelled()
    : items = const <AttachmentPickItem>[],
      failure = null;

  /// 整体失败：通道不可用、超时、结构错误或配额入口不可用。
  const AttachmentPickResult.failed(AttachmentFailure this.failure)
    : items = const <AttachmentPickItem>[];

  /// 成功与逐项失败。
  final List<AttachmentPickItem> items;

  /// 整体失败原因。
  final AttachmentFailure? failure;

  /// 本批成功附件，保持原顺序。
  List<ChatAttachment> get attachments => <ChatAttachment>[
    for (final item in items)
      if (item.attachment != null) item.attachment!,
  ];

  /// 本批逐项失败，保持原顺序。
  List<AttachmentFailure> get itemFailures => <AttachmentFailure>[
    for (final item in items)
      if (item.failure != null) item.failure!,
  ];

  /// 用户取消（原生返回 null）：既没有附件，也不是失败。
  bool isCancelled() => items.isEmpty && failure == null;

  /// 是否发生了整体或逐项失败。
  bool isFailed() => failure != null || itemFailures.isNotEmpty;

  /// 同批里既有成功项又有失败项。
  bool hasPartialFailure() =>
      failure == null && attachments.isNotEmpty && itemFailures.isNotEmpty;

  @override
  String toString() {
    final problem = failure;
    if (items.isNotEmpty) return 'AttachmentPickResult($items)';
    if (problem != null) return 'AttachmentPickResult.failed($problem)';
    return 'AttachmentPickResult.cancelled()';
  }
}

/// 拍照与选文件的附件通道（可注入；界面与控制器只认这个抽象）。
abstract class AttachmentChannel {
  /// 调起系统相机拍一张。
  Future<AttachmentPickResult> takePhoto();

  /// 调起相册或系统照片选择器，最多选 [limit] 张图片。
  Future<AttachmentPickResult> pickImages(int limit);

  /// 调起支持多选的系统文档选择器，分别遵守图片与文件剩余配额。
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  });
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
      AttachmentErrorCode.pdfRenderFailed => ChatCopy.attachmentPdfRenderFailed,
      AttachmentErrorCode.pdfSaveFailed => ChatCopy.attachmentPdfSaveFailed,
      AttachmentErrorCode.ioFailed => ChatCopy.attachmentIoFailed,
      AttachmentErrorCode.timeout => ChatCopy.attachmentTimeout,
      AttachmentErrorCode.imageQuotaExceeded =>
        ChatCopy.attachmentImageQuotaExceeded,
      AttachmentErrorCode.fileQuotaExceeded =>
        ChatCopy.attachmentFileQuotaExceeded,
      AttachmentErrorCode.imageBudgetExceeded =>
        ChatCopy.attachmentImageBudgetExceeded,
      AttachmentErrorCode.permissionDenied =>
        ChatCopy.attachmentAlbumPermissionDenied,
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
    return _invokeSingle(
      kAttachmentTakePhotoMethod,
      ChatCopy.cameraNotAvailable,
    );
  }

  @override
  Future<AttachmentPickResult> pickImages(int limit) {
    if (limit <= 0) {
      return Future<AttachmentPickResult>.value(
        AttachmentPickResult.failed(
          attachmentFailureOf(AttachmentErrorCode.imageQuotaExceeded),
        ),
      );
    }
    return _invokeBatch(
      kAttachmentPickImagesMethod,
      <String, Object?>{'limit': limit},
      ChatCopy.attachNotAvailable,
    );
  }

  @override
  Future<AttachmentPickResult> pickFiles(
    int limit, {
    int imageLimit = kMaxChatImages,
  }) {
    if (limit <= 0 && imageLimit <= 0) {
      return Future<AttachmentPickResult>.value(
        AttachmentPickResult.failed(
          attachmentFailureOf(AttachmentErrorCode.fileQuotaExceeded),
        ),
      );
    }
    return _invokeBatch(
      kAttachmentPickFilesMethod,
      <String, Object?>{'imageLimit': imageLimit, 'fileLimit': limit},
      ChatCopy.attachNotAvailable,
    );
  }

  Future<AttachmentPickResult> _invokeSingle(
    String method,
    String unavailableCopy,
  ) {
    return _guard(
      () async {
        final raw = await _methodChannel
            .invokeMethod<Object?>(method)
            .timeout(timeout);
        if (raw == null) return const AttachmentPickResult.cancelled();
        if (raw is! Map<Object?, Object?>) {
          return _failedResult(_failure(AttachmentErrorCode.malformed));
        }
        return AttachmentPickResult.attached(ChatAttachment.fromNative(raw));
      },
      unavailableCopy: unavailableCopy,
    );
  }

  Future<AttachmentPickResult> _invokeBatch(
    String method,
    Map<String, Object?> arguments,
    String unavailableCopy,
  ) {
    return _guard(
      () async {
        final raw = await _methodChannel
            .invokeMethod<Object?>(method, arguments)
            .timeout(timeout);
        if (raw == null) return const AttachmentPickResult.cancelled();
        return parseAttachmentBatchResponse(raw);
      },
      unavailableCopy: unavailableCopy,
    );
  }

  Future<AttachmentPickResult> _guard(
    Future<AttachmentPickResult> Function() invoke, {
    required String unavailableCopy,
  }) async {
    try {
      return await invoke();
    } on TimeoutException {
      return _failedResult(attachmentFailureOf(AttachmentErrorCode.timeout));
    } on PlatformException catch (error) {
      return _failedResult(
        error.code == 'error'
            ? _failure(AttachmentErrorCode.failed)
            : attachmentFailureOf(error.code),
      );
    } on MissingPluginException {
      return _failedResult(
        AttachmentFailure(
          code: AttachmentErrorCode.unavailable,
          message: unavailableCopy,
        ),
      );
    } on FormatException {
      return _failedResult(_failure(AttachmentErrorCode.malformed));
    } on Object {
      return _failedResult(_failure(AttachmentErrorCode.failed));
    }
  }

  static AttachmentFailure _failure(String code) =>
      AttachmentFailure(code: code, message: ChatCopy.attachmentFailed);

  static AttachmentPickResult _failedResult(AttachmentFailure failure) =>
      AttachmentPickResult.failed(failure);
}

/// 解析批量结果 `{items: [{attachment}|{error}]}`（保持顺序）。
///
/// 结构不符合契约时抛 [FormatException]，由调用方映射成整体失败。
AttachmentPickResult parseAttachmentBatchResponse(Object? raw) {
  if (raw is! Map<Object?, Object?> || raw['items'] is! List<Object?>) {
    throw const FormatException('attachment: malformed batch');
  }
  final items = <AttachmentPickItem>[];
  for (final rawItem in raw['items'] as List<Object?>) {
    if (rawItem is! Map<Object?, Object?>) {
      throw const FormatException('attachment: malformed item');
    }
    final attachment = rawItem['attachment'];
    if (attachment is Map<Object?, Object?>) {
      items.add(
        AttachmentPickItem.attached(ChatAttachment.fromNative(attachment)),
      );
      continue;
    }
    final error = rawItem['error'];
    if (error is! Map<Object?, Object?>) {
      throw const FormatException('attachment: malformed item');
    }
    final code = readAttachmentString(error['code']);
    if (code == null || code.isEmpty) {
      throw const FormatException('attachment: malformed error');
    }
    final base = attachmentFailureOf(code);
    items.add(
      AttachmentPickItem.failed(
        AttachmentFailure(
          code: base.code,
          message: base.message,
          name: readAttachmentString(error['name']),
        ),
      ),
    );
  }
  return AttachmentPickResult.batch(items);
}

/// 附件通道（默认 = [MethodChannelAttachmentChannel]；测试用 override 注入假通道）。
final attachmentChannelProvider = Provider<AttachmentChannel>((ref) {
  return const MethodChannelAttachmentChannel();
});
