import 'model_pool.dart';
import 'secure_secret_store.dart';

/// 编辑模型时只保留仍可用且发送目标未变的分配。删除后再启用也需重新选择。
ModelPoolConfig editModelProvider(
  ModelPoolConfig pool, {
  required PoolProvider? previous,
  required PoolProvider? next,
}) {
  final updated = pool.copyWith(
    providers: [
      for (final item in pool.providers)
        if (item.id != previous?.id) item else ?next,
      if (previous == null) ?next,
    ],
  );
  bool keep(AiCapability cap, String target) {
    if (!updated.supports(cap, target)) return false;
    if (previous == null || pool.providerFor(cap)?.id != previous.id) {
      return true;
    }
    return next != null &&
        next.id == previous.id &&
        next.baseUrl == previous.baseUrl &&
        next.protocol == previous.protocol &&
        (cap != AiCapability.asr || next.asrAdapter == previous.asrAdapter);
  }

  return updated.copyWith(
    assignments: {
      for (final cap in AiCapability.values)
        if (pool.assignmentFor(cap) case final String target
            when keep(cap, target))
          cap: target,
    },
  );
}

/// 切换密钥时先写新槽，再切换模型池，最后清除旧槽，避免旧请求用到新密钥。
/// 返回 false 仅表示配置已保存但旧密钥清理失败；保存失败则抛出异常。
Future<bool> saveProviderEdit({
  required SecureSecretStore store,
  required PoolProvider? previous,
  required PoolProvider? next,
  required String? newKey,
  required Future<bool> Function() savePool,
  required Future<bool> Function() clearLegacy,
}) async {
  final fresh = next != null && next.id != previous?.id;
  if (fresh) {
    if (newKey == null || newKey.isEmpty || next.id == 'legacy') {
      throw StateError('缺少独立密钥');
    }
    await store.write('$kModelPoolSecretPrefix${next.id}', newKey);
  }
  try {
    if (!await savePool()) throw StateError('设置未保存');
  } on Object {
    if (fresh) await store.delete('$kModelPoolSecretPrefix${next.id}');
    rethrow;
  }
  if (previous == null || previous.id == next?.id) return true;
  try {
    if (previous.id == 'legacy') return await clearLegacy();
    await store.delete('$kModelPoolSecretPrefix${previous.id}');
    return true;
  } on Object {
    return false;
  }
}
