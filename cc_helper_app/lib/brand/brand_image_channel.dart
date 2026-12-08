import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'brand_models.dart';

/// Imports and discards images through the platform-owned private directory.
abstract class BrandImageChannel {
  /// Creates a platform image importer.
  const BrandImageChannel();

  /// Opens the system picker; cancel returns null, import failures throw.
  Future<BrandImageSource?> pickImage();

  /// Removes only a generated, no-longer-referenced image. Failure is explicit.
  Future<bool> discardImage(String path);
}

/// Android SAF picker with durable image normalization in private files.
class MethodBrandImageChannel extends BrandImageChannel {
  /// Creates the production channel, or injects a test channel.
  const MethodBrandImageChannel({
    this.channel = const MethodChannel('cc_helper/brand_image'),
  });

  /// Native method channel.
  final MethodChannel channel;

  @override
  Future<BrandImageSource?> pickImage() async {
    final result = await channel.invokeMapMethod<String, Object?>('pickImage');
    if (result == null) return null;
    final path = result['path'];
    if (path is! String || !BrandImageSource.isOwnedPath(path)) {
      throw const FormatException('选中的图片没有保存到应用目录');
    }
    return BrandImageSource(BrandImageKind.photo, path: path);
  }

  @override
  Future<bool> discardImage(String path) async {
    if (!BrandImageSource.isOwnedPath(path)) return false;
    try {
      return await channel.invokeMethod<bool>('discardImage', <String, Object>{
            'path': path,
          }) ??
          false;
    } on Object {
      return false;
    }
  }
}

/// Shared importer; tests may provide a picker without opening native UI.
final brandImageChannelProvider = Provider<BrandImageChannel>(
  (ref) => const MethodBrandImageChannel(),
);
