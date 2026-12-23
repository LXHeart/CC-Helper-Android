// ============================================================================
// test/chat/attachment_image_fit_test.dart —— 整条消息图片 8 MiB 自适应预算
// ============================================================================

import 'dart:math';
import 'dart:typed_data';

import 'package:cc_helper_app/chat/attachment_image_fit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _jpeg({int width = 280, int height = 200, int seed = 1}) {
  final random = Random(seed);
  final image = img.Image(width: width, height: height);
  for (var y = 0; y < height; y += 1) {
    for (var x = 0; x < width; x += 1) {
      image.setPixelRgb(
        x,
        y,
        (x + random.nextInt(128)) & 0xff,
        (y + random.nextInt(128)) & 0xff,
        ((x + y) + random.nextInt(128)) & 0xff,
      );
    }
  }
  return img.encodeJpg(image, quality: 92);
}

int _dataUrlTotal(List<Uint8List> images) {
  return images.fold<int>(
    0,
    (sum, bytes) =>
        sum + kAttachmentJpegDataUrlPrefixLength + 4 * ((bytes.length + 2) ~/ 3),
  );
}

void main() {
  test('预算内原样返回（不重新编码）', () {
    final first = _jpeg(seed: 1);
    final second = _jpeg(seed: 2);
    const budget = 8 * 1024 * 1024;

    final result = fitAttachmentImagesSync(
      sources: <Uint8List>[first, second],
      budgetBytes: budget,
    );

    expect(result.isFitted, isTrue);
    expect(result.images![0], same(first));
    expect(result.images![1], same(second));
  });

  test('超预算时所有图片一起压缩，整包不超过预算、数量不变', () {
    final sources = <Uint8List>[
      for (var index = 0; index < 3; index += 1) _jpeg(seed: index + 1),
    ];
    final original = _dataUrlTotal(sources);
    final budget = original ~/ 2;

    final result = fitAttachmentImagesSync(
      sources: sources,
      budgetBytes: budget,
    );

    expect(result.isFitted, isTrue);
    expect(result.images, hasLength(3));
    expect(_dataUrlTotal(result.images!), lessThanOrEqualTo(budget));
  });

  test('整包压缩保持图片之间的差异（不是复用同一张图）', () {
    final sources = <Uint8List>[
      for (var index = 0; index < 3; index += 1) _jpeg(seed: index + 31),
    ];
    final budget = _dataUrlTotal(sources) ~/ 2;

    final result = fitAttachmentImagesSync(
      sources: sources,
      budgetBytes: budget,
    );

    expect(result.isFitted, isTrue);
    expect(
      result.images!.map((bytes) => bytes.length).toList().toSet().length,
      greaterThanOrEqualTo(2),
    );
  });

  test('预算连 data URL 前缀都放不下 → budgetExceeded', () {
    final result = fitAttachmentImagesSync(
      sources: <Uint8List>[_jpeg()],
      budgetBytes: 10,
    );
    expect(result.failure, AttachmentImageFitFailure.budgetExceeded);
    expect(result.images, isNull);
  });

  test('压缩到最小档仍放不下 → budgetExceeded（不返回半份）', () {
    final result = fitAttachmentImagesSync(
      sources: <Uint8List>[_jpeg(width: 400, height: 300), _jpeg(seed: 2)],
      budgetBytes: 500,
    );
    expect(result.failure, AttachmentImageFitFailure.budgetExceeded);
    expect(result.images, isNull);
  });

  test('超预算时第 N 张无法解码 → 返回 undecodable(N)', () {
    final result = fitAttachmentImagesSync(
      sources: <Uint8List>[
        _jpeg(seed: 4),
        Uint8List.fromList(<int>[1, 2, 3, 4]),
      ],
      budgetBytes: 1000,
    );
    expect(result.failure, AttachmentImageFitFailure.undecodable);
    expect(result.failedIndex, 1);
  });

  test('attachmentDataUrlsFitBudget 与前缀 + base64 长度一致', () {
    expect(
      attachmentDataUrlsFitBudget(<int>[3, 3], budgetBytes: 54),
      isTrue,
    );
    expect(
      attachmentDataUrlsFitBudget(<int>[3, 3], budgetBytes: 53),
      isFalse,
    );
    expect(attachmentDataUrlsFitBudget(const <int>[], budgetBytes: 0), isTrue);
  });
}
