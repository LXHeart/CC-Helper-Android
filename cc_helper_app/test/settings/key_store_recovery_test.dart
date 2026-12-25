import 'dart:async';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

class _DelayedKeyRead extends FakeRawStore {
  final entered = Completer<void>();
  final release = Completer<void>();

  @override
  Future<RawRead> read(String key) async {
    final snapshot = await super.read(key);
    if (key == StorageKeys.aiKey && !entered.isCompleted) {
      entered.complete();
      await release.future;
    }
    return snapshot;
  }
}

Future<ProviderContainer> _container(FakeRawStore raw) async {
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: raw,
    todoStore: TodoStore(rawStore: raw, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  return ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      settingsPrefsProvider.overrideWith(
        (ref) async => MemorySettingsPrefs({
          SettingsPrefKeys.briefingEnabled: false,
          SettingsPrefKeys.todoReminderEnabled: false,
          SettingsPrefKeys.todayConflictBufferMinutes: '15',
          SettingsPrefKeys.dndStart: '21:30',
          SettingsPrefKeys.dndEnd: '09:00',
        }),
      ),
    ],
  );
}

void main() {
  setUp(() => setDB(null));

  test('密钥读取暂时失败后可以重试，不永久缓存成未配置', () async {
    final raw = FakeRawStore()..seed(StorageKeys.aiKey, 'test-existing-key');
    final keys = FileKeyStore(
      rawStore: raw,
      secureStore: FakeSecureSecretStore(),
    );
    raw.failReadKeys.add(StorageKeys.aiKey);
    expect(await keys.load(), isFalse);
    raw.failReadKeys.clear();
    expect(await keys.load(), isTrue);
    expect(keys.currentKey, 'test-existing-key');
  });

  for (final clear in <bool>[false, true]) {
    test('迟到的初次读取不会覆盖${clear ? '清除' : '保存'}后的密钥缓存', () async {
      final raw = _DelayedKeyRead()..seed(StorageKeys.aiKey, 'test-old-key');
      final secure = FakeSecureSecretStore();
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);
      final loading = keys.load();
      await raw.entered.future;
      final writing = clear ? keys.clear() : keys.save('test-new-key');
      await Future<void>.delayed(Duration.zero);
      raw.release.complete();
      expect(await loading, isTrue);
      expect(await writing, isTrue);
      expect(keys.currentKey, clear ? null : 'test-new-key');
      expect(
        raw.disk[StorageKeys.aiKey],
        isNull,
        reason: 'P0-1：密钥只在加密存储，旧明文文件已在迁移中删除',
      );
      expect(secure.vault[kSecureApiKey], clear ? null : 'test-new-key');
    });
  }

  test('设置读取密钥失败显示错误，重试后读取真实已保存配置', () async {
    final raw = FakeRawStore()..seed(StorageKeys.aiKey, 'test-existing-key');
    final container = await _container(raw);
    addTearDown(container.dispose);
    raw.failReadKeys.add(StorageKeys.aiKey);
    final initial = await container.read(settingsProvider.future);
    expect(initial.loadError, isNotNull);
    raw.failReadKeys.clear();
    await container.read(settingsProvider.notifier).reload();
    expect(container.read(settingsProvider).value!.loadError, isNull);
    expect(container.read(settingsProvider).value!.keyConfigured, isTrue);
  });

  test('设置重读和清空后的静默刷新保留轻偏好显示', () async {
    final container = await _container(FakeRawStore());
    addTearDown(container.dispose);
    await container.read(settingsPrefsProvider.future);
    await container.read(settingsProvider.future);
    for (final silent in <bool>[false, true]) {
      if (silent) {
        await container.read(settingsProvider.notifier).refreshSilently();
      } else {
        await container.read(settingsProvider.notifier).reload();
      }
      final current = container.read(settingsProvider).value!;
      expect(current.briefingEnabled, isFalse);
      expect(current.todoReminderEnabled, isFalse);
      expect(current.todayConflictBufferMinutes, 15);
      expect(current.dndStart, '21:30');
      expect(current.dndEnd, '09:00');
    }
  });

  test('设置重试重新读取发生过 IO 错误的主信封', () async {
    final raw = FakeRawStore()..failReadKeys.add(StorageKeys.main);
    final container = await _container(raw);
    addTearDown(container.dispose);
    expect(
      (await container.read(settingsProvider.future)).loadError,
      isNotNull,
    );
    raw.failReadKeys.clear();
    await container.read(settingsProvider.notifier).reload();
    expect(container.read(settingsProvider).value!.loadError, isNull);
    expect(container.read(storageSessionProvider).service.canWrite, isTrue);
  });
}
