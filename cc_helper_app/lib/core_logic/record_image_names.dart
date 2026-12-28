/// 业务记录（物品、记账、待办、日程）的图片引用规则。
///
/// 记录只保存应用自己生成的文件名，不保存选择器返回的临时路径，也不把
/// 图片字节写进业务 JSON。备份另行打包图片。
const int kMaxRecordImages = 3;

final RegExp _recordImageName = RegExp(
  r'^ri_[a-z0-9]+(?:_[a-z0-9]+)*\.(?:jpg|jpeg|png|webp)$',
);

/// 是否为应用生成且可安全放入记录图片目录的文件名。
bool isRecordImageName(Object? value) =>
    value is String && _recordImageName.hasMatch(value);

/// 宽容读取旧数据或备份中的图片引用。
///
/// 非法文件名、重复项与超出上限的部分不进入模型，不抛异常，也不影响
/// 同一记录的其他字段。写入口另用 [recordImagesWritable] 严格拒绝。
List<String> normalizeRecordImageNames(Object? raw) {
  if (raw is! List) return const <String>[];
  final result = <String>[];
  for (final value in raw) {
    if (!isRecordImageName(value)) continue;
    final name = value as String;
    if (result.contains(name)) continue;
    result.add(name);
    if (result.length == kMaxRecordImages) break;
  }
  return List<String>.unmodifiable(result);
}

/// 写入口是否接受这一组引用：最多三张、逐项为合法文件名、不能重复。
bool recordImagesWritable(Object? raw) {
  if (raw is! List || raw.length > kMaxRecordImages) return false;
  final seen = <String>{};
  for (final value in raw) {
    if (!isRecordImageName(value)) return false;
    if (!seen.add(value as String)) return false;
  }
  return true;
}
