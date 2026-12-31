// ============================================================================
// chat/chat_key_startup_test.dart —— 密钥冷启动接线回归（D-B3-03）
// ----------------------------------------------------------------------------
// 缺陷背景（批 3 设备走查 AUX-AC-01/02 衍生）：批 3 在 app.dart 用**嵌套
// ProviderScope** 覆盖密钥口，实测该覆盖对 `connectivityProvider` 的依赖解析
// 不可见 → 冷启动降级状态机读到默认「未配置」实现，已配 key 也误报横幅。
// 修复：密钥口覆盖上移到 main.dart **根层**（Riverpod 子容器继承根覆盖），
// 本测试按生产结构（根层只覆盖存储会话，密钥口走根层 overrideWith）复刻。
// ============================================================================
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/model_pool.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

void main() {
  Future<StorageSession> buildSession(FakeRawStore store) async {
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    );
    final session = StorageSession(service);
    await session.load();
    return session;
  }

  testWidgets('冷启动迁移旧密钥后仍要选择文字模型', (tester) async {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = FakeRawStore();
    await store.write(StorageKeys.aiKey, 'sk-persisted-restart-key');
    final session = await buildSession(store);

    // 与 main.dart 同构：根层覆盖存储会话 + 密钥口换文件实现。
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          keyStoreProvider.overrideWith(
            (ref) => ref.read(fileKeyStoreProvider),
          ),
        ],
        child: const CcHelperApp(),
      ),
    );
    // 有界推进（不用 pumpAndSettle：聊天页常驻动画会让它等不到静止）。
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ChatPage)),
    );
    expect(
      container.read(keyStoreProvider),
      isA<FileKeyStore>(),
      reason: '生产接线：密钥口必须解析到文件实现（D-B3-03 根因）',
    );
    expect(find.byKey(const Key('connect-ai-card')), findsOneWidget);
    expect(
      find.textContaining('本地规则模式（能力受限）'),
      findsNothing,
      reason: '已配 key 冷启动不应误报降级横幅（D-B3-03）',
    );
  });

  for (final item in [
    (title: '仅分配语音', cap: AiCapability.asr, key: true),
    (title: '文字模型缺少对应密钥', cap: AiCapability.text, key: false),
    (title: '文字模型和密钥均可用', cap: AiCapability.text, key: true),
  ]) {
    testWidgets('冷启动按文字分配判断：${item.title}', (tester) async {
      setDB(null);
      final pool = ModelPoolConfig(
        providers: const [
          PoolProvider(
            id: 'chosen',
            name: '测试服务',
            baseUrl: 'https://example.invalid',
            protocol: AiProtocol.chatCompletions,
            models: [
              PoolModel(
                id: 'm',
                features: {ModelFeature.text, ModelFeature.asr},
              ),
            ],
          ),
        ],
        assignments: {item.cap: 'chosen::m'},
      );
      SharedPreferences.setMockInitialValues({kModelPoolPref: pool.encode()});
      final session = await buildSession(FakeRawStore());
      const slot = '${kModelPoolSecretPrefix}chosen';
      final store = FakeSecureSecretStore({if (item.key) slot: 'fake'});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(session),
            secureSecretStoreProvider.overrideWithValue(store),
            keyStoreProvider.overrideWith(
              (ref) => ref.read(fileKeyStoreProvider),
            ),
          ],
          child: const CcHelperApp(),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }
      final ready = item.cap == AiCapability.text && item.key;
      expect(
        find.byKey(const Key('connect-ai-card')),
        ready ? findsNothing : findsOneWidget,
      );
      expect(
        find.byKey(const Key('chat-empty-title')),
        ready ? findsOneWidget : findsNothing,
      );
      if (item.cap == AiCapability.asr) {
        expect(store.readLog, isNot(contains(slot)));
      }
    });
  }

  testWidgets('未配 key 冷启动 → 首屏显示连接 AI 卡，不再显示降级横幅', (tester) async {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final store = FakeRawStore();
    final session = await buildSession(store);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          keyStoreProvider.overrideWith(
            (ref) => ref.read(fileKeyStoreProvider),
          ),
        ],
        child: const CcHelperApp(),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }

    expect(find.byKey(const Key('connect-ai-card')), findsOneWidget);
    expect(find.textContaining('本地规则模式（能力受限）'), findsNothing);
    expect(find.byKey(const Key('connect-ai-skip')), findsOneWidget);
  });
}
