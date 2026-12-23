// ============================================================================
// chat/attachment_image_fit.dart —— 整条消息图片适配 8 MiB 模型预算
// ----------------------------------------------------------------------------
// 把一条消息里的全部图片（含 PDF 页）放进同一份 data URL 预算：
//   · 合计没超预算 → 原样返回，不解码；
//   · 超预算 → 所有图片按同一比例缩小并降低 JPEG 质量，直到整包放得下；
//   · 预算内放不下 / 有图片无法解码 → 返回失败，不悄悄丢掉后面的图片。
//
// 解码与重编码放进 Isolate（由调用方选 `useIsolate`），输入区不会卡住。
// ============================================================================

import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// JPEG data URL 的固定前缀长度（`data:image/jpeg;base64,`）。
const int kAttachmentJpegDataUrlPrefixLength = 23;

/// 压缩时的最小缩放比例与最低 JPEG 质量（再低就判定为预算放不下）。
const double kAttachmentImageMinScale = 0.06;

/// 压缩时的最低 JPEG 质量。
const int kAttachmentImageMinQuality = 30;

/// 第一轮压缩的 JPEG 质量。
const int kAttachmentImageStartQuality = 80;

/// 适配失败原因。
enum AttachmentImageFitFailure {
  /// 没有失败。
  none,

  /// 第 [AttachmentImageFitResult.failedIndex] 张图片无法解码。
  undecodable,

  /// 压缩到最小档仍放不进预算。
  budgetExceeded,
}

/// 适配结果：全部图片的 JPEG 字节，或明确失败原因。
class AttachmentImageFitResult {
  const AttachmentImageFitResult._({
    required this.images,
    required this.failure,
    this.failedIndex,
  });

  /// 成功：与输入等长、同顺序的图片字节（可能已压缩）。
  const AttachmentImageFitResult.fitted(List<Uint8List> images)
    : this._(
        images: images,
        failure: AttachmentImageFitFailure.none,
      );

  /// 第 [failedIndex] 张图片无法解码。
  const AttachmentImageFitResult.undecodable(int failedIndex)
    : this._(
        images: null,
        failure: AttachmentImageFitFailure.undecodable,
        failedIndex: failedIndex,
      );

  /// 压缩到最小档仍放不进预算。
  const AttachmentImageFitResult.budgetExceeded()
    : this._(
        images: null,
        failure: AttachmentImageFitFailure.budgetExceeded,
      );

  /// 成功时的图片字节；失败为 null。
  final List<Uint8List>? images;

  /// 失败原因。
  final AttachmentImageFitFailure failure;

  /// 解码失败的下标。
  final int? failedIndex;

  /// 是否成功。
  bool get isFitted => failure == AttachmentImageFitFailure.none;
}

/// 在后台 Isolate 里把图片适配到预算；[useIsolate] 为 false 时同步执行（测试用）。
Future<AttachmentImageFitResult> fitAttachmentImages({
  required List<Uint8List> sources,
  required int budgetBytes,
  int prefixLength = kAttachmentJpegDataUrlPrefixLength,
  bool useIsolate = true,
}) {
  if (!useIsolate) {
    return Future<AttachmentImageFitResult>.value(
      fitAttachmentImagesSync(
        sources: sources,
        budgetBytes: budgetBytes,
        prefixLength: prefixLength,
      ),
    );
  }
  return Isolate.run(
    () => fitAttachmentImagesSync(
      sources: sources,
      budgetBytes: budgetBytes,
      prefixLength: prefixLength,
    ),
  );
}

/// 同步适配：可在 Isolate 内直接调用。
AttachmentImageFitResult fitAttachmentImagesSync({
  required List<Uint8List> sources,
  required int budgetBytes,
  int prefixLength = kAttachmentJpegDataUrlPrefixLength,
}) {
  if (sources.isEmpty) {
    return const AttachmentImageFitResult.fitted(<Uint8List>[]);
  }
  final prefixTotal = prefixLength * sources.length;
  if (budgetBytes - prefixTotal < 4) {
    return const AttachmentImageFitResult.budgetExceeded();
  }
  if (_totalDataUrlLength(sources, prefixLength) <= budgetBytes) {
    return AttachmentImageFitResult.fitted(sources);
  }

  final decoded = <img.Image>[];
  for (var index = 0; index < sources.length; index += 1) {
    img.Image? image;
    try {
      image = img.decodeImage(sources[index]);
    } on Object {
      image = null;
    }
    if (image == null) {
      return AttachmentImageFitResult.undecodable(index);
    }
    if (image.exif.imageIfd.hasOrientation &&
        image.exif.imageIfd.orientation != 1) {
      image = img.bakeOrientation(image);
    }
    decoded.add(image);
  }

  final usedChars = _rawTotalChars(sources);
  final availableChars = budgetBytes - prefixTotal;
  var scale = math
      .sqrt(availableChars / math.max(1, usedChars))
      .clamp(kAttachmentImageMinScale, 1.0);
  var quality = kAttachmentImageStartQuality;

  for (var round = 0; round < 8; round += 1) {
    final encoded = <Uint8List>[];
    for (final image in decoded) {
      final width = math.max(1, (image.width * scale).round());
      final height = math.max(1, (image.height * scale).round());
      final resized = width >= image.width && height >= image.height
          ? image
          : img.copyResize(
              image,
              width: width,
              height: height,
              interpolation: img.Interpolation.average,
            );
      encoded.add(img.encodeJpg(resized, quality: quality));
    }
    if (_totalDataUrlLength(encoded, prefixLength) <= budgetBytes) {
      return AttachmentImageFitResult.fitted(encoded);
    }
    if (scale <= kAttachmentImageMinScale + 0.0001 &&
        quality <= kAttachmentImageMinQuality) {
      break;
    }
    final encodedChars = _rawTotalChars(encoded);
    final ratio = math.sqrt(availableChars / math.max(1, encodedChars)) * 0.96;
    scale = math.max(
      kAttachmentImageMinScale,
      math.min(scale * ratio, scale * 0.9),
    );
    if (round >= 1) {
      quality = math.max(kAttachmentImageMinQuality, quality - 8);
    }
  }
  return const AttachmentImageFitResult.budgetExceeded();
}

/// 若按 [dataUrlLength]（前缀 + 无换行 base64）计，总长度是否在预算内。
bool attachmentDataUrlsFitBudget(
  Iterable<int> rawByteLengths, {
  required int budgetBytes,
  int prefixLength = kAttachmentJpegDataUrlPrefixLength,
}) {
  var total = 0;
  for (final bytes in rawByteLengths) {
    total += prefixLength + 4 * ((bytes + 2) ~/ 3);
    if (total > budgetBytes) return false;
  }
  return true;
}

int _totalDataUrlLength(List<Uint8List> images, int prefixLength) {
  var total = 0;
  for (final bytes in images) {
    total += prefixLength + 4 * ((bytes.length + 2) ~/ 3);
  }
  return total;
}

int _rawTotalChars(List<Uint8List> images) {
  var total = 0;
  for (final bytes in images) {
    total += 4 * ((bytes.length + 2) ~/ 3);
  }
  return total;
}
