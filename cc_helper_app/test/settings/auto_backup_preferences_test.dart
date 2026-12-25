import 'dart:convert';

import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('自动备份轻偏好', () {
    test('键名、闭集与默认值固定；缺省和脏值安全回退', () {
      expect(SettingsPrefKeys.autoBackupCycle, 'cc_helper.auto_backup_cycle');
      expect(
        SettingsPrefKeys.autoBackupRetentionCount,
        'cc_helper.auto_backup_retention_count',
      );
      expect(kAutoBackupCycleOptions, <String>['daily', 'weekly', 'monthly', 'manual']);
      expect(kDefaultAutoBackupCycle, 'weekly');
      expect(kAutoBackupRetentionCountOptions, <int>[2, 4, 8]);
      expect(kDefaultAutoBackupRetentionCount, 4);

      expect(readAutoBackupCycle(null), 'weekly');
      expect(readAutoBackupRetentionCount(null), 4);
      expect(readAutoBackupCycle(MemorySettingsPrefs()), 'weekly');
      expect(readAutoBackupRetentionCount(MemorySettingsPrefs()), 4);

      final dirty = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.autoBackupCycle: 'quarterly',
        SettingsPrefKeys.autoBackupRetentionCount: 6,
      });
      expect(readAutoBackupCycle(dirty), 'weekly');
      expect(readAutoBackupRetentionCount(dirty), 4);

      final wrongTypes = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.autoBackupCycle: true,
        SettingsPrefKeys.autoBackupRetentionCount: '8',
      });
      expect(readAutoBackupCycle(wrongTypes), 'weekly');
      expect(readAutoBackupRetentionCount(wrongTypes), 4);
    });

    test('只写入合法档位；闭集外值不落盘也不覆盖已有值', () async {
      final prefs = MemorySettingsPrefs();
      for (final cycle in kAutoBackupCycleOptions) {
        expect(await writeAutoBackupCycle(prefs, cycle), isTrue);
        expect(readAutoBackupCycle(prefs), cycle);
      }
      expect(await writeAutoBackupCycle(prefs, 'quarterly'), isFalse);
      expect(readAutoBackupCycle(prefs), 'manual');

      for (final count in kAutoBackupRetentionCountOptions) {
        expect(await writeAutoBackupRetentionCount(prefs, count), isTrue);
        expect(readAutoBackupRetentionCount(prefs), count);
      }
      expect(await writeAutoBackupRetentionCount(prefs, 6), isFalse);
      expect(readAutoBackupRetentionCount(prefs), 8);
    });

    test('SharedPreferences 实现可持久化并在重载后读回两项设置', () async {
      final shared = await SharedPreferences.getInstance();
      final prefs = SharedSettingsPrefs(shared);

      expect(await writeAutoBackupCycle(prefs, 'monthly'), isTrue);
      expect(await writeAutoBackupRetentionCount(prefs, 8), isTrue);
      expect(shared.getString(SettingsPrefKeys.autoBackupCycle), 'monthly');
      expect(shared.getInt(SettingsPrefKeys.autoBackupRetentionCount), 8);

      await shared.reload();
      final reopened = SharedSettingsPrefs(
        await SharedPreferences.getInstance(),
      );
      expect(readAutoBackupCycle(reopened), 'monthly');
      expect(readAutoBackupRetentionCount(reopened), 8);
    });

    test('轻偏好键不进入备份信封，也不占清空槽', () async {
      setDB(null);
      addTearDown(() => setDB(null));
      final raw = FakeRawStore();
      final queue = SerialWriteQueue();
      addTearDown(queue.drain);
      final service = StorageService(
        rawStore: raw,
        todoStore: TodoStore(rawStore: raw, queue: queue),
        queue: queue,
      );
      expect((await service.load()).writable, isTrue);

      final shared = await SharedPreferences.getInstance();
      final prefs = SharedSettingsPrefs(shared);
      expect(await writeAutoBackupCycle(prefs, 'daily'), isTrue);
      expect(await writeAutoBackupRetentionCount(prefs, 2), isTrue);

      final exported = await service.exportBackup();
      expect(exported.ok, isTrue, reason: exported.reason);
      final payload = jsonDecode(exported.json!) as Map<String, dynamic>;
      for (final key in <String>[
        SettingsPrefKeys.autoBackupCycle,
        SettingsPrefKeys.autoBackupRetentionCount,
      ]) {
        expect(payload, isNot(contains(key)));
        expect(exported.json, isNot(contains(key)));
        expect(clearSlots.any((slot) => slot.key == key), isFalse);
      }
    });
  });
}
