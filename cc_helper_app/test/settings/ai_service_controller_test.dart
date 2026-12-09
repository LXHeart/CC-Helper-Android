import 'dart:async';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/ai/service_check.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/ai_service_controller.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_ai_service_checker.dart';
import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

void main() {
  late FakeRawStore store;
  late FakeSecureSecretStore secure;
  late FakeAiServiceChecker checker;
  late ProviderContainer container;
  late AiServiceController controller;

  setUp(() async {
    setDB(null);
    store = FakeRawStore(<String, Object>{StorageKeys.aiKey: 'test-old-key'});
    secure = FakeSecureSecretStore();
    final queue = SerialWriteQueue();
    final session = StorageSession(
      StorageService(
        rawStore: store,
        todoStore: TodoStore(rawStore: store, queue: queue),
        queue: queue,
      ),
    );
    await session.load();
    checker = FakeAiServiceChecker();
    container = ProviderContainer(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        settingsPrefsProvider.overrideWith((_) async => MemorySettingsPrefs()),
        // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
        secureSecretStoreProvider.overrideWithValue(secure),
        keyStoreProvider.overrideWith((ref) => ref.read(fileKeyStoreProvider)),
        aiServiceCheckerProvider.overrideWithValue(checker),
      ],
    );
    await container.read(settingsProvider.future);
    controller = container.read(aiServiceProvider.notifier);
    container.read(connectivityProvider);
    store.writeLog.clear();
  });

  tearDown(() => container.dispose());

  test('已存密钥不代表验证通过；读取状态零请求', () {
    final state = container.read(aiServiceProvider);
    expect(state.statusLabel(true, AgentAvailability.normal), '待检查');
    expect(state.result, isNull);
    expect(checker.calls, 0);
    expect(store.writeLog, isEmpty);
  });

  test('成功检查当前密钥只改变验证状态，不产生存储写入', () async {
    await controller.checkCurrent();
    final state = container.read(aiServiceProvider);
    expect(state.result!.isSuccess, isTrue);
    expect(state.checkedAt, isNotNull);
    expect(store.writeLog, isEmpty);
    expect(state.statusLabel(true, AgentAvailability.offline), '网络连接异常');
    expect(state.statusLabel(true, AgentAvailability.llmDegraded), '服务暂不可用');
  });

  test('失败新密钥保留旧密钥、旧验证结果和可用性', () async {
    await controller.checkCurrent();
    final previous = container.read(aiServiceProvider);
    checker.result = const AiCheckResult.failure(AiCheckFailure.auth);
    expect(await controller.checkAndSave('test-new-key'), contains('原密钥仍保留'));
    // P0-1：密钥的家是加密存储（setUp 时旧明文文件已迁移进来并删除）。
    expect(secure.vault[kSecureApiKey], 'test-old-key');
    expect(store.disk.containsKey(StorageKeys.aiKey), isFalse);
    expect(container.read(fileKeyStoreProvider).currentKey, 'test-old-key');
    expect(container.read(aiServiceProvider), same(previous));
    expect(container.read(connectivityProvider), AgentAvailability.normal);
    expect(store.writeLog, isEmpty);
  });

  test('通过检查再写密钥，只写密钥槽，不写业务数据', () async {
    checker.pending = Completer<AiCheckResult>();
    final future = controller.checkAndSave('  test-new-key  ');
    // P0-1：密钥的家是加密存储（setUp 时旧明文文件已迁移进来并删除）。
    expect(secure.vault[kSecureApiKey], 'test-old-key');
    expect(store.disk.containsKey(StorageKeys.aiKey), isFalse);
    expect(store.writeLog, isEmpty);
    checker.pending!.complete(const AiCheckResult.success());
    expect(await future, isNull);
    expect(secure.vault[kSecureApiKey], 'test-new-key');
    expect(store.disk.containsKey(StorageKeys.aiKey), isFalse);
    expect(store.writeLog, isEmpty, reason: '密钥只进加密存储，不落明文文件');
    expect(container.read(settingsProvider).value!.keyMask, 'test••••-key');
    expect(container.read(aiServiceProvider).result!.isSuccess, isTrue);
  });

  test('存储失败不能假报成功或恢复旧配置的故障状态', () async {
    container.read(connectivityProvider.notifier).reportNetworkFailure();
    // P0-1：保存走加密存储 → 用加密槽口的故障注入模拟写失败。
    secure.failWrite = true;
    expect(await controller.checkAndSave('test-new-key'), contains('未能保存'));
    expect(secure.vault[kSecureApiKey], 'test-old-key');
    expect(container.read(fileKeyStoreProvider).currentKey, 'test-old-key');
    expect(container.read(connectivityProvider), AgentAvailability.offline);
    expect(container.read(aiServiceProvider).result, isNull);
    expect(container.read(aiServiceProvider).busy, isFalse);
  });

  test('取消检查后迟到成功不得保存候选密钥', () async {
    checker.pending = Completer<AiCheckResult>();
    final future = controller.checkAndSave('test-new-key');
    controller.cancel();
    checker.pending!.complete(const AiCheckResult.success());
    expect(await future, '检查已取消。');
    expect(checker.cancellations, 1);
    expect(store.writeLog, isEmpty);
    expect(container.read(aiServiceProvider).result, isNull);
  });

  test('新一轮检查不会被已取消检查的结果覆盖', () async {
    final old = Completer<AiCheckResult>();
    checker.pending = old;
    final first = controller.checkCurrent();
    controller.cancel();
    checker.pending = null;
    checker.result = const AiCheckResult.failure(AiCheckFailure.auth);
    await controller.checkCurrent();
    old.complete(const AiCheckResult.success());
    await first;
    expect(
      container.read(aiServiceProvider).result!.failure,
      AiCheckFailure.auth,
    );
  });

  test('重复点击不产生第二个请求；移除也不会插入在途检查', () async {
    checker.pending = Completer<AiCheckResult>();
    final first = controller.checkCurrent();
    await controller.checkCurrent();
    expect(await controller.checkAndSave('test-new-key'), isNotNull);
    expect(await controller.removeKey(), isFalse);
    expect(checker.calls, 1);
    checker.pending!.complete(const AiCheckResult.success());
    await first;
  });

  test('外部换成相同掩码的密钥也会取消旧检查', () async {
    checker.pending = Completer<AiCheckResult>();
    final first = controller.checkCurrent();
    await container.read(settingsProvider.notifier).saveKey('test-other-key');
    checker.pending!.complete(const AiCheckResult.success());
    await first;
    expect(container.read(aiServiceProvider).result, isNull);
    expect(container.read(aiServiceProvider).busy, isFalse);
    expect(checker.cancellations, 1);
  });

  test('invalidate 会取消请求，迟到结果不写回新 controller', () async {
    checker.pending = Completer<AiCheckResult>();
    final first = controller.checkCurrent();
    container.invalidate(aiServiceProvider);
    expect(checker.cancellations, 1);
    checker.pending!.complete(const AiCheckResult.success());
    await first;
    expect(container.read(aiServiceProvider).result, isNull);
  });

  test('移除失败保留状态，成功移除后清除验证并回到无密钥状态', () async {
    await controller.checkCurrent();
    // P0-1：清除先删明文残留 → 用文件删除失败模拟清除失败。
    store.failRemoveKeys.add(StorageKeys.aiKey);
    expect(await controller.removeKey(), isFalse);
    expect(container.read(aiServiceProvider).result!.isSuccess, isTrue);
    expect(
      secure.vault[kSecureApiKey],
      'test-old-key',
      reason: 'P0-1：移除失败 → 密钥仍保留在加密存储里',
    );
    store.failRemoveKeys.clear();
    expect(await controller.removeKey(), isTrue);
    expect(secure.vault.containsKey(kSecureApiKey), isFalse);
    expect(store.has(StorageKeys.aiKey), isFalse);
    expect(container.read(aiServiceProvider).result, isNull);
    expect(container.read(connectivityProvider), AgentAvailability.noKey);
  });

  test('空输入不调用检查服务，也不覆盖旧 key', () async {
    expect(await controller.checkAndSave('  '), contains('请先输入'));
    expect(checker.calls, 0);
    expect(store.writeLog, isEmpty);
  });
}
