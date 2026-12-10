// ============================================================================
// test/settings/key_store_secure_migration_test.dart —— P0-1 密钥 Keystore 加密
// ----------------------------------------------------------------------------
// 覆盖：
//   · 新密钥只写加密存储，不写明文文件；
//   · 旧明文文件（新名 / 旧名）首次读取后一次性迁移进加密存储，旧文件删除；
//   · 迁移失败不丢密钥（明文文件保留，下次可再迁）；
//   · 加密存储已有值时优先采用，不被旧文件覆盖；
//   · 加密存储读失败不缓存成「未配置」，可重试；
//   · 清除删加密槽与明文残留，删失败不假报成功；
//   · 清空 undo journal 里的 aiKey 槽被清掉，其余槽原样保留；
//   · 备份排除：两份 Android XML 都排除加密存储与旧明文文件。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 定位包根（向上找含 `lib/settings/key_store.dart` 的目录）。
Directory _findPackageRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (File('${dir.path}/lib/settings/key_store.dart').existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位包根（找不到 lib/settings/key_store.dart）');
}

/// 造一份 v3 清空 journal（8 槽；aiKey 槽按 [keyPresent] 构造）。
Map<String, dynamic> _journal({
  required bool keyPresent,
  Object? keyValue,
  Object? mainValue,
}) {
  final entries = <Map<String, dynamic>>[];
  for (final slot in <String>[
    'main',
    'prefs',
    'aiKey',
    'todo',
    'corrupted',
    'notes',
    'habits',
    'personalMemory',
  ]) {
    if (slot == 'aiKey') {
      entries.add(
        keyPresent
            ? <String, dynamic>{
                'slot': slot,
                'present': true,
                'value': keyValue,
              }
            : <String, dynamic>{'slot': slot, 'present': false},
      );
    } else if (slot == 'main' && mainValue != null) {
      entries.add(<String, dynamic>{
        'slot': slot,
        'present': true,
        'value': mainValue,
      });
    } else {
      entries.add(<String, dynamic>{'slot': slot, 'present': false});
    }
  }
  return <String, dynamic>{
    'version': 3,
    'kind': 'clearAllUndo',
    'operationId': 'clear-1-abc',
    'createdAt': 123,
    'entries': entries,
  };
}

void main() {
  group('P0-1 保存：只写加密存储', () {
    test('保存新密钥 → 加密槽有值，明文文件不存在', () async {
      final raw = FakeRawStore();
      final secure = FakeSecureSecretStore();
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.save('sk-new-key-1234'), isTrue);
      expect(keys.currentKey, 'sk-new-key-1234');
      expect(secure.vault[kSecureApiKey], 'sk-new-key-1234');
      expect(raw.disk.containsKey(StorageKeys.aiKey), isFalse);
      expect(raw.disk.containsKey(StorageKeys.aiKeyLegacy), isFalse);
      expect(
        raw.writeLog,
        isNot(contains(StorageKeys.aiKey)),
        reason: '新密钥永不写回明文文件',
      );
    });

    test('保存失败不假报成功、缓存不动', () async {
      final raw = FakeRawStore();
      final secure = FakeSecureSecretStore({kSecureApiKey: 'sk-old-key'});
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);
      expect(await keys.load(), isTrue);
      expect(keys.currentKey, 'sk-old-key');

      secure.failWrite = true;
      expect(await keys.save('sk-new-key'), isFalse);
      expect(keys.currentKey, 'sk-old-key');
      expect(secure.vault[kSecureApiKey], 'sk-old-key');
    });

    test('空串保存 = 清除（删加密槽）', () async {
      final raw = FakeRawStore();
      final secure = FakeSecureSecretStore({kSecureApiKey: 'sk-old-key'});
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);
      expect(await keys.load(), isTrue);

      expect(await keys.save('   '), isTrue);
      expect(keys.currentKey, isNull);
      expect(secure.vault.containsKey(kSecureApiKey), isFalse);
    });
  });

  group('P0-1 迁移：旧明文文件一次性进加密存储', () {
    test('新名明文文件 → 迁移后加密存储有值、旧文件删除', () async {
      final raw = FakeRawStore()..seed(StorageKeys.aiKey, 'test-old-key');
      final secure = FakeSecureSecretStore();
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isTrue);
      expect(keys.currentKey, 'test-old-key');
      expect(secure.vault[kSecureApiKey], 'test-old-key');
      expect(raw.disk.containsKey(StorageKeys.aiKey), isFalse);
    });

    test('旧名明文文件 → 同样迁移并删除（新名 + 旧名都不留）', () async {
      final raw = FakeRawStore()..seed(StorageKeys.aiKeyLegacy, 'test-legacy');
      final secure = FakeSecureSecretStore();
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isTrue);
      expect(keys.currentKey, 'test-legacy');
      expect(secure.vault[kSecureApiKey], 'test-legacy');
      expect(raw.disk.containsKey(StorageKeys.aiKeyLegacy), isFalse);
      expect(raw.disk.containsKey(StorageKeys.aiKey), isFalse);
    });

    test('JSON 字符串落法的旧文件同样迁移', () async {
      final raw = FakeRawStore()
        ..seed(StorageKeys.aiKey, jsonEncode('sk-json-old-key'));
      final secure = FakeSecureSecretStore();
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isTrue);
      expect(keys.currentKey, 'sk-json-old-key');
      expect(secure.vault[kSecureApiKey], 'sk-json-old-key');
      expect(raw.disk.containsKey(StorageKeys.aiKey), isFalse);
    });

    test('迁移时加密存储写失败：密钥不丢、明文文件保留、下次可再迁', () async {
      final raw = FakeRawStore()..seed(StorageKeys.aiKey, 'test-old-key');
      final secure = FakeSecureSecretStore()..failWrite = true;
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isTrue);
      expect(keys.currentKey, 'test-old-key');
      expect(secure.vault.containsKey(kSecureApiKey), isFalse);
      expect(
        raw.disk[StorageKeys.aiKey],
        'test-old-key',
        reason: '加密存储写失败 → 明文文件原样保留（不丢密钥）',
      );

      // 下次装载（新实例，未缓存）再试迁移。
      secure.failWrite = false;
      final retry = FileKeyStore(rawStore: raw, secureStore: secure);
      expect(await retry.load(), isTrue);
      expect(retry.currentKey, 'test-old-key');
      expect(secure.vault[kSecureApiKey], 'test-old-key');
      expect(raw.disk.containsKey(StorageKeys.aiKey), isFalse);
    });

    test('加密存储已有值时优先采用，旧明文残留只删除不覆盖', () async {
      final raw = FakeRawStore()..seed(StorageKeys.aiKey, 'file-key');
      final secure = FakeSecureSecretStore({kSecureApiKey: 'secure-key'});
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isTrue);
      expect(keys.currentKey, 'secure-key');
      expect(secure.vault[kSecureApiKey], 'secure-key');
      expect(raw.disk.containsKey(StorageKeys.aiKey), isFalse);
    });

    test('加密存储读失败：装载失败、不缓存成未配置、可重试', () async {
      final raw = FakeRawStore();
      final secure = FakeSecureSecretStore({kSecureApiKey: 'sk-keep-me'})
        ..failRead = true;
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isFalse);
      expect(keys.currentKey, isNull);
      secure.failRead = false;
      expect(await keys.load(), isTrue);
      expect(keys.currentKey, 'sk-keep-me');
    });
  });

  group('P0-1 清除：加密槽与明文残留一起删', () {
    test('清除 → 加密槽空、明文残留删、缓存清', () async {
      final raw = FakeRawStore()..seed(StorageKeys.aiKey, 'stale-plaintext');
      final secure = FakeSecureSecretStore({kSecureApiKey: 'sk-old-key'});
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);
      expect(await keys.load(), isTrue);
      expect(keys.currentKey, 'sk-old-key');

      // 装载后又出现一份明文残留（模拟升级设备上的残留文件）。
      raw.seed(StorageKeys.aiKeyLegacy, 'stale-legacy');
      expect(await keys.clear(), isTrue);
      expect(keys.currentKey, isNull);
      expect(secure.vault.containsKey(kSecureApiKey), isFalse);
      expect(raw.disk.containsKey(StorageKeys.aiKey), isFalse);
      expect(raw.disk.containsKey(StorageKeys.aiKeyLegacy), isFalse);
    });

    test('清除时加密槽删失败：报失败、缓存保留', () async {
      final raw = FakeRawStore();
      final secure = FakeSecureSecretStore({kSecureApiKey: 'sk-old-key'})
        ..failDelete = true;
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);
      expect(await keys.load(), isTrue);

      expect(await keys.clear(), isFalse);
      expect(keys.currentKey, 'sk-old-key');
      expect(secure.vault[kSecureApiKey], 'sk-old-key');
    });

    test('清除时明文残留删失败：报失败、加密槽与缓存不动', () async {
      final raw = FakeRawStore();
      final secure = FakeSecureSecretStore({kSecureApiKey: 'sk-old-key'});
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);
      expect(await keys.load(), isTrue);

      raw.seed(StorageKeys.aiKey, 'stale-plaintext');
      raw.failRemoveKeys.add(StorageKeys.aiKey);
      expect(await keys.clear(), isFalse);
      expect(keys.currentKey, 'sk-old-key');
      expect(
        secure.vault[kSecureApiKey],
        'sk-old-key',
        reason: '明文删失败 → 加密槽不动（否则重启会从明文文件迁回来）',
      );
    });
  });

  group('P0-1 journal：清空 undo 里的 aiKey 槽被清掉', () {
    test('迁移时 journal 的 aiKey 槽改为不存在，其余槽原样保留', () async {
      final raw = FakeRawStore()..seed(StorageKeys.aiKey, 'sk-old-key');
      raw.seed(
        StorageKeys.clearUndo,
        jsonEncode(
          _journal(
            keyPresent: true,
            keyValue: 'sk-old-key',
            mainValue: <String, dynamic>{'schemaVersion': 5},
          ),
        ),
      );
      final secure = FakeSecureSecretStore();
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isTrue);
      expect(secure.vault[kSecureApiKey], 'sk-old-key');

      final log = await raw.read(StorageKeys.clearUndo);
      final journal = StorageService.decodeClearJournal(log.value);
      expect(journal, isNotNull, reason: '改完的 journal 仍是合法 journal');
      final entries = journal!['entries'] as List<dynamic>;
      final keyEntry = entries[2] as Map<String, dynamic>;
      expect(keyEntry['slot'], 'aiKey');
      expect(keyEntry['present'], isFalse);
      expect(keyEntry.containsKey('value'), isFalse);
      final mainEntry = entries[0] as Map<String, dynamic>;
      expect(mainEntry['present'], isTrue);
      expect(mainEntry['value'], <String, dynamic>{'schemaVersion': 5});
    });

    test('journal 的 aiKey 槽已干净时不重写 journal', () async {
      final raw = FakeRawStore();
      raw.seed(StorageKeys.clearUndo, jsonEncode(_journal(keyPresent: false)));
      final secure = FakeSecureSecretStore({kSecureApiKey: 'sk-keep-me'});
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isTrue);
      expect(
        raw.writeLog,
        isNot(contains(StorageKeys.clearUndo)),
        reason: '无槽可清 → 不动 journal',
      );
    });

    test('journal 不合格时不动它（由启动恢复按 journalInvalid 处理）', () async {
      final raw = FakeRawStore()..seed(StorageKeys.aiKey, 'sk-old-key');
      raw.seed(StorageKeys.clearUndo, '{"version":99,"kind":"clearAllUndo"}');
      final secure = FakeSecureSecretStore();
      final keys = FileKeyStore(rawStore: raw, secureStore: secure);

      expect(await keys.load(), isTrue);
      expect(secure.vault[kSecureApiKey], 'sk-old-key');
      expect(
        raw.disk[StorageKeys.clearUndo],
        '{"version":99,"kind":"clearAllUndo"}',
        reason: '不合格 journal 原样保留',
      );
    });
  });

  group('P0-1 备份排除：两份 Android XML 同口径', () {
    test('backup_rules 与 data_extraction_rules 都排除加密存储与旧明文', () {
      final root = _findPackageRoot();
      final backup = File(
        '${root.path}/android/app/src/main/res/xml/backup_rules.xml',
      ).readAsStringSync();
      final extraction = File(
        '${root.path}/android/app/src/main/res/xml/data_extraction_rules.xml',
      ).readAsStringSync();
      for (final xml in <String>[backup, extraction]) {
        expect(
          xml,
          contains('FlutterSecureStorage.xml'),
          reason: '加密存储的 SharedPreferences 必须排除（防恢复后 Keystore 对不上）',
        );
        expect(xml, contains('shelf-life-manager-v1_aikey.json'));
        expect(xml, contains('shelf-life-manager-v1_ai_key.json'));
        expect(xml, contains('shelf-life-manager-v1_clear_undo.json'));
      }
    });
  });
}
