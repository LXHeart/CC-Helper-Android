// ============================================================================
// chat/attachment_album.dart —— 本机相册（照片网格）的模型与原生通道
// ----------------------------------------------------------------------------
// 原型「附件面板 → 照片 / 全部」由 APP 自己查询本机照片并展示网格：
//   · 首次进入相册页请求媒体读取权限（Android 13+ READ_MEDIA_IMAGES，
//     低版本 READ_EXTERNAL_STORAGE）；
//   · 权限被拒后仍可用系统照片选择器（pickImages），不强迫开放整个相册；
//   · 缩略图是原生写到 `cacheDir/attachments/album/` 的小 JPEG，只作瞬态 UI
//     数据，不进入 ChatEntry / 历史 / Riverpod 长期状态。
// ============================================================================

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'attachment.dart';
import 'attachment_channel.dart';
import 'prompts.dart';

/// 读取本机照片的授权状态。
enum PhotoAccessStatus {
  /// 已授权，可查询本机相册。
  granted,

  /// 尚未申请过，可以弹系统授权框。
  prompt,

  /// 拒绝过一次，仍可再次申请。
  denied,

  /// 永久拒绝（不再弹框），只能去系统设置开启。
  permanentlyDenied,

  /// 当前环境读不到状态。
  unknown,
}

/// 把原生字符串映射成授权状态。
PhotoAccessStatus parsePhotoAccessStatus(String? raw) {
  return switch (raw) {
    'granted' => PhotoAccessStatus.granted,
    'prompt' => PhotoAccessStatus.prompt,
    'denied' => PhotoAccessStatus.denied,
    'permanently_denied' => PhotoAccessStatus.permanentlyDenied,
    _ => PhotoAccessStatus.unknown,
  };
}

/// 一张本机照片的元数据（缩略图路径为缓存产物，只用于网格显示）。
class DevicePhoto {
  /// 构造照片元数据。
  const DevicePhoto({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.dateTaken,
    this.thumbPath,
  });

  /// 从原生通道解析（严格：字段缺失 / 类型不对即抛 [FormatException]）。
  factory DevicePhoto.fromNative(Map<Object?, Object?> raw) {
    final id = readAttachmentInt(raw['id']);
    final name = readAttachmentString(raw['name']);
    final width = readAttachmentInt(raw['width']);
    final height = readAttachmentInt(raw['height']);
    final dateTaken = readAttachmentInt(raw['dateTaken']);
    if (id == null ||
        name == null ||
        width == null ||
        height == null ||
        dateTaken == null) {
      throw const FormatException('album: photo fields missing');
    }
    return DevicePhoto(
      id: id,
      name: name.isEmpty ? 'IMG_$id.jpg' : name,
      width: width,
      height: height,
      dateTaken: DateTime.fromMillisecondsSinceEpoch(dateTaken),
      thumbPath: readAttachmentString(raw['thumbPath']),
    );
  }

  /// MediaStore `_ID`。
  final int id;

  /// 显示名。
  final String name;

  /// 像素宽高。
  final int width;

  /// 像素高。
  final int height;

  /// 拍摄 / 添加时间（本地时区）。
  final DateTime dateTaken;

  /// 缩略图 JPEG 路径（可能为空）。
  final String? thumbPath;
}

/// MediaStore 的排序键。添加时间为秒，可能为空，不能用拍摄时间代替。
typedef AlbumCursor = ({int? added, int id});

/// 一页照片查询结果。
class DevicePhotoPage {
  /// 构造一页结果。
  const DevicePhotoPage({
    required this.photos,
    required this.hasMore,
    required this.nextOffset,
    this.nextCursor,
  });

  /// 空页。
  const DevicePhotoPage.empty()
    : photos = const <DevicePhoto>[],
      hasMore = false,
      nextOffset = 0,
      nextCursor = null;

  /// 本页照片（按时间倒序）。
  final List<DevicePhoto> photos;

  /// 是否还有下一页。
  final bool hasMore;

  /// 下一页偏移量。
  final int nextOffset;

  /// 新版原生端返回的稳定分页起点，旧版仍使用偏移量。
  final AlbumCursor? nextCursor;
}

/// 相册页一次性返回给输入区的结果。
class AttachmentAlbumResult {
  /// 用户在 APP 相册网格里选中的照片（按勾选顺序）。
  const AttachmentAlbumResult.photos(this.photoIds)
    : useSystemPicker = false;

  /// 用户改用系统照片选择器。
  const AttachmentAlbumResult.systemPicker()
    : photoIds = const <int>[],
      useSystemPicker = true;

  /// 选中的照片 ID。
  final List<int> photoIds;

  /// 是否改用系统照片选择器。
  final bool useSystemPicker;
}

/// 相册读取失败（权限、查询或结构错误）。
class AttachmentAlbumException implements Exception {
  /// 构造异常。
  const AttachmentAlbumException(this.code, this.message);

  /// 错误码。
  final String code;

  /// 面向用户的中文文案。
  final String message;

  @override
  String toString() => 'AttachmentAlbumException($code: $message)';
}

/// 本机相册通道（可注入；相册页与输入区只认这个抽象）。
abstract class AttachmentAlbumChannel {
  /// 当前授权状态（不弹框）。
  Future<PhotoAccessStatus> photoAccess();

  /// 申请媒体读取权限（系统弹框）；返回申请后的状态。
  Future<PhotoAccessStatus> requestPhotoAccess();

  /// 分页查询本机照片（需要已授权）。
  Future<DevicePhotoPage> queryPhotos({
    int offset = 0,
    int limit = 60,
    AlbumCursor? before,
  });

  /// 处理用户在 APP 相册里选中的照片（按给定顺序，逐项成功 / 失败）。
  Future<AttachmentPickResult> processPhotos(
    List<int> ids, {
    int limit = kMaxChatImages,
  });
}

/// 相册通道名（与 AttachmentNative 同通道）。
const String kAlbumChannelName = 'cc_helper/attachment';

/// 方法名：查询当前授权状态。
const String kAlbumPhotoAccessMethod = 'photoAccess';

/// 方法名：申请相册读取权限。
const String kAlbumRequestPhotoAccessMethod = 'requestPhotoAccess';

/// 方法名：分页查询本机照片。
const String kAlbumQueryPhotosMethod = 'queryPhotos';

/// 方法名：处理选中的本机照片。
const String kAlbumProcessPhotosMethod = 'processPhotos';

/// 默认的 MethodChannel 实装（与 AttachmentNative 同通道）。
class MethodChannelAttachmentAlbumChannel implements AttachmentAlbumChannel {
  /// 构造实装。
  const MethodChannelAttachmentAlbumChannel({
    MethodChannel? methodChannel,
    this.timeout = kAttachmentTimeout,
  }) : _methodChannel =
           methodChannel ?? const MethodChannel(kAttachmentChannelName);

  final MethodChannel _methodChannel;

  /// 整体超时。
  final Duration timeout;

  @override
  Future<PhotoAccessStatus> photoAccess() async {
    try {
      final raw = await _methodChannel
          .invokeMethod<String>(kAlbumPhotoAccessMethod)
          .timeout(timeout);
      return parsePhotoAccessStatus(raw);
    } on Object {
      return PhotoAccessStatus.unknown;
    }
  }

  @override
  Future<PhotoAccessStatus> requestPhotoAccess() async {
    try {
      final raw = await _methodChannel
          .invokeMethod<String>(kAlbumRequestPhotoAccessMethod)
          .timeout(timeout);
      return parsePhotoAccessStatus(raw);
    } on Object {
      return PhotoAccessStatus.unknown;
    }
  }

  @override
  Future<DevicePhotoPage> queryPhotos({
    int offset = 0,
    int limit = 60,
    AlbumCursor? before,
  }) async {
    try {
      final raw = await _methodChannel
          .invokeMethod<Object?>(kAlbumQueryPhotosMethod, <String, Object?>{
            'offset': offset,
            if (before != null) ...{
              'beforeId': before.id,
              'beforeAdded': before.added,
            },
            'limit': limit,
          })
          .timeout(timeout);
      if (raw is! Map<Object?, Object?> || raw['items'] is! List<Object?>) {
        throw const AttachmentAlbumException(
          'malformed',
          ChatCopy.attachmentAlbumUnavailable,
        );
      }
      final photos = <DevicePhoto>[];
      for (final item in raw['items']! as List<Object?>) {
        if (item is! Map<Object?, Object?>) {
          throw const AttachmentAlbumException(
            'malformed',
            ChatCopy.attachmentAlbumUnavailable,
          );
        }
        photos.add(DevicePhoto.fromNative(item));
      }
      final hasMore = raw['hasMore'] == true;
      final cursor = raw['cursor'];
      final next = readAttachmentInt(raw['nextOffset']) ?? offset + photos.length;
      return DevicePhotoPage(
        photos: photos,
        hasMore: hasMore,
        nextOffset: next,
        nextCursor: photos.isNotEmpty && cursor is Map
            ? (added: readAttachmentInt(cursor['added']), id: photos.last.id)
            : null,
      );
    } on AttachmentAlbumException {
      rethrow;
    } on TimeoutException {
      throw const AttachmentAlbumException(
        AttachmentErrorCode.timeout,
        ChatCopy.attachmentTimeout,
      );
    } on PlatformException catch (error) {
      throw AttachmentAlbumException(
        error.code,
        error.code == AttachmentErrorCode.permissionDenied
            ? ChatCopy.attachmentAlbumPermissionDenied
            : ChatCopy.attachmentAlbumUnavailable,
      );
    } on FormatException {
      throw const AttachmentAlbumException(
        'malformed',
        ChatCopy.attachmentAlbumUnavailable,
      );
    } on Object {
      throw const AttachmentAlbumException(
        'failed',
        ChatCopy.attachmentAlbumUnavailable,
      );
    }
  }

  @override
  Future<AttachmentPickResult> processPhotos(
    List<int> ids, {
    int limit = kMaxChatImages,
  }) async {
    if (ids.isEmpty) return const AttachmentPickResult.cancelled();
    if (limit <= 0) {
      return AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.imageQuotaExceeded),
      );
    }
    try {
      final raw = await _methodChannel
          .invokeMethod<Object?>(
            kAlbumProcessPhotosMethod,
            <String, Object?>{'ids': ids, 'limit': limit},
          )
          .timeout(timeout);
      if (raw == null) return const AttachmentPickResult.cancelled();
      return parseAttachmentBatchResponse(raw);
    } on TimeoutException {
      return AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.timeout),
      );
    } on MissingPluginException {
      return const AttachmentPickResult.failed(
        AttachmentFailure(
          code: AttachmentErrorCode.unavailable,
          message: ChatCopy.attachNotAvailable,
        ),
      );
    } on PlatformException catch (error) {
      return AttachmentPickResult.failed(
        attachmentFailureOf(
          error.code == 'error' ? AttachmentErrorCode.failed : error.code,
        ),
      );
    } on FormatException {
      return AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.malformed),
      );
    } on Object {
      return AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.failed),
      );
    }
  }
}

/// 相册通道（默认 = [MethodChannelAttachmentAlbumChannel]；测试可 override）。
final attachmentAlbumProvider = Provider<AttachmentAlbumChannel>((ref) {
  return const MethodChannelAttachmentAlbumChannel();
});
