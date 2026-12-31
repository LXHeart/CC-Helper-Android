import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/model_pool_edits.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_secure_secret_store.dart';

void main() {
  PoolProvider provider({
    String id = 'a',
    String name = '原服务',
    String baseUrl = 'https://example.invalid',
    AsrAdapter adapter = AsrAdapter.transcriptions,
    AiProtocol protocol = AiProtocol.chatCompletions,
    bool enabled = true,
  }) => PoolProvider(
    id: id,
    name: name,
    baseUrl: baseUrl,
    protocol: protocol,
    asrAdapter: adapter,
    models: [
      PoolModel(
        id: 'm',
        enabled: enabled,
        features: const {ModelFeature.text, ModelFeature.asr},
      ),
    ],
  );
  final old = provider();
  const other = {
    AiCapability.polish: 'b::m',
    AiCapability.semantic: 'local::bge',
  };
  final pool = ModelPoolConfig(
    providers: [
      old,
      provider(id: 'b'),
    ],
    assignments: const {
      AiCapability.text: 'a::m',
      AiCapability.asr: 'a::m',
      ...other,
    },
  );
  ModelPoolConfig edit(PoolProvider? next) =>
      editModelProvider(pool, previous: old, next: next);
  test('改显示名不影响模型选择，修改语音路径只清理转写分配', () {
    expect(edit(provider(name: 'MiniMax')).assignments, pool.assignments);
    expect(edit(provider(adapter: AsrAdapter.minimax)).assignments, {
      AiCapability.text: 'a::m',
      ...other,
    });
  });
  test('切换账户、地址或协议、删除和停用后重新启用都不能复用原分配', () {
    for (final next in [
      provider(id: 'new'),
      provider(baseUrl: 'https://other.invalid'),
      provider(protocol: AiProtocol.responses),
      null,
      provider(enabled: false),
    ]) {
      final updated = edit(next);
      expect(updated.assignments, other);
      expect(
        editModelProvider(updated, previous: next, next: old).assignments,
        other,
      );
    }
  });

  test('切换密钥时两个槽互不覆盖，模型池保存失败只回滚新槽', () async {
    const a = '${kModelPoolSecretPrefix}a';
    const b = '${kModelPoolSecretPrefix}new';
    final vault = FakeSecureSecretStore({a: 'first'});
    Future<bool> rotate(bool save) => saveProviderEdit(
      store: vault,
      previous: old,
      next: provider(id: 'new'),
      newKey: 'second',
      savePool: () async {
        expect(vault.vault, {a: 'first', b: 'second'});
        return save;
      },
      clearLegacy: () => throw StateError('不应读取旧版密钥'),
    );
    await expectLater(rotate(false), throwsStateError);
    expect(vault.vault, {a: 'first'});
    expect(await rotate(true), isTrue);
    expect(vault.vault, {b: 'second'});
  });
}
