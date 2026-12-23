// ============================================================================
// test/settings/settings_test.dart —— 设置页的**读写与联动**测试
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2（设置页八分组）
//       + docs/android/architecture/development-plan.md §4 批 3
//       + requirements/overview.md OV-2 / OV-7
//
// 【覆盖】
//   · 设置读取 = **信封里的真值**（阈值 / 提醒开关 / 免打扰）；
//   · 设置写入 = **落回主信封**（读盘核对，不是只改内存）；
//   · **单位切换 = 显示换算不重算**（B1.2/B1.7 / AUX-AC-04）：
//     切单位后历史克数**一动不动**，展示值按新单位换算；
//   · **密钥**：只在本机、界面只给掩码、可一键清除（OV-7 / AUX-AC-01/02）；
//   · 临期阈值**只认合法闭集**（3/7/15/30）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/ai/llm_client.dart' show AgentAvailability;
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/weight/weight.dart';
import 'package:cc_helper_app/settings/key_store.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart'
    show SettingsGroup, SettingsRow;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

/// 构造一个**内存后端**的存储会话（不碰真实文件）。
Future<StorageSession> _buildSession(FakeRawStore store) async {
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

/// 读主信封（**读盘核对**：断言落在盘上，不只断言内存）。
Map<String, dynamic> _readMainEnvelope(FakeRawStore store) {
  final raw = store.disk[StorageKeys.main];
  return jsonDecode(raw! as String) as Map<String, dynamic>;
}

/// 设备本地今天（`YYYY-MM-DD`）。
String _todayIso() {
  final now = coreToday();
  return '${now.year.toString().padLeft(4, '0')}-'
      '${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
}

void main() {
  late FakeRawStore store;
  late StorageSession session;

  setUp(() async {
    // ⚠️ `core.getDB()` 是**模块级状态** → 每个用例重置（与金样本 runner 同纪律）。
    setDB(null);
    // ⚠️ 轻偏好走 `shared_preferences` → 测试里先装 mock（否则平台通道无处理
    //   器 → 偏好读不出来 → 设置页停在「读取中」）。
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = FakeRawStore();
    session = await _buildSession(store);
  });

  group('设置 ↔ 信封联动', () {
    test('读的是信封里的真值（阈值 / 提醒开关 / 免打扰）', () async {
      final settings = SettingsStore(session: session);
      expect(settings.threshold, kDefaultExpiryThresholdDays);
      expect(settings.notifyEnabled, isTrue);
      expect(settings.dndEnabled, isFalse);
    });

    test('写阈值 = 落回主信封（读盘核对）', () async {
      final settings = SettingsStore(session: session);
      expect(await settings.saveThreshold(15), isTrue);
      expect(settings.threshold, 15);
      expect(_readMainEnvelope(store)['threshold'], 15);
    });

    test('写到期提醒总开关 = 落回主信封', () async {
      final settings = SettingsStore(session: session);
      expect(await settings.saveNotifyEnabled(false), isTrue);
      expect(settings.notifyEnabled, isFalse);
      expect(_readMainEnvelope(store)['notify'], false);
    });

    test('临期阈值只认合法闭集（3/7/15/30；脏值不改）', () async {
      final settings = SettingsStore(session: session);
      expect(await settings.saveThreshold(5), isFalse, reason: '5 不在闭集里');
      expect(settings.threshold, kDefaultExpiryThresholdDays);
      expect(await settings.saveThreshold(30), isTrue);
      expect(settings.threshold, 30);
    });
  });

  group('单位切换 = 显示换算不重算（AUX-AC-04 / B1.2 / B1.7）', () {
    test('切单位后历史克数不动，展示值按新单位换算', () async {
      final repo = PersistedWeightRepository(session: session);
      await repo.add(
        WeightEntry(id: 'w1', grams: 67500, dateKey: _todayIso(), unit: 'kg'),
      );
      final profile = await repo.profile();
      expect(profile.unit, 'kg');

      final settings = SettingsStore(session: session);
      expect(
        await settings.saveWeightProfile(profile.copyWith(unit: 'jin')),
        isTrue,
      );

      // ⚠️ **历史记录一个字节都没动**（不重算）。
      final entries = await repo.list();
      expect(entries.length, 1);
      expect(entries.single.grams, 67500);
      expect(entries.single.unit, 'kg');

      // 展示值按新单位换算（67500 g = 135 斤）。
      expect(weightFromGrams(entries.single.grams, 'jin'), 135);
      expect(weightFromGrams(entries.single.grams, 'kg'), 67.5);

      // 信封里的显示单位改了。
      final envelope = _readMainEnvelope(store);
      final weightSettings = envelope['weightSettings'] as Map<String, dynamic>;
      expect(weightSettings['unit'], 'jin');
      final weights = envelope['weights'] as List<dynamic>;
      expect((weights.first as Map<String, dynamic>)['weightG'], 67500);
    });

    test('控制器切单位：状态与信封同步，历史仍不重算', () async {
      final repo = PersistedWeightRepository(session: session);
      await repo.add(
        WeightEntry(id: 'w1', grams: 67500, dateKey: _todayIso(), unit: 'kg'),
      );
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(),
          ),
          // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(container.read(settingsProvider).value!.weightUnit, 'kg');

      await container.read(settingsProvider.notifier).setWeightUnit('jin');
      expect(container.read(settingsProvider).value!.weightUnit, 'jin');

      final entries = await repo.list();
      expect(entries.single.grams, 67500, reason: '切显示单位不动历史数据');
      final weightSettings =
          _readMainEnvelope(store)['weightSettings'] as Map<String, dynamic>;
      expect(weightSettings['unit'], 'jin');
    });
  });

  group('密钥（OV-7 / AUX-AC-01 / AUX-AC-02）', () {
    test('掩码：前 4 + 点 + 后 4；短串整条打码', () {
      expect(maskSecret('sk-abcdef123456'), 'sk-a••••3456');
      expect(maskSecret('short'), '•••••');
      expect(maskSecret(''), '');
      expect(maskSecret(null), '');
    });

    test('保存 → 只在本机；界面只拿掩码；清除 → 抹掉', () async {
      final secure = FakeSecureSecretStore();
      final keyStore = FileKeyStore(rawStore: store, secureStore: secure);
      expect(keyStore.currentKey, isNull);
      expect(keyStore.hasKey, isFalse);

      expect(await keyStore.save('sk-abcdef123456'), isTrue);
      expect(keyStore.hasKey, isTrue);
      expect(maskSecret(keyStore.currentKey), 'sk-a••••3456');
      expect(
        secure.vault[kSecureApiKey],
        'sk-abcdef123456',
        reason: 'P0-1：密钥只进加密存储',
      );
      expect(
        store.disk.containsKey(StorageKeys.aiKey),
        isFalse,
        reason: 'P0-1：密钥不落明文文件',
      );

      expect(await keyStore.clear(), isTrue);
      expect(keyStore.currentKey, isNull);
      expect(
        secure.vault.containsKey(kSecureApiKey),
        isFalse,
        reason: '清除后不留痕',
      );
    });

    test('控制器：保存密钥后状态给掩码；清除后掩码清空', () async {
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(),
          ),
          // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(container.read(settingsProvider).value!.keyConfigured, isFalse);
      expect(container.read(settingsProvider).value!.keyMask, isNull);

      await container
          .read(settingsProvider.notifier)
          .saveKey('sk-abcdef123456');
      final afterSave = container.read(settingsProvider).value!;
      expect(afterSave.keyConfigured, isTrue);
      expect(afterSave.keyMask, 'sk-a••••3456');
      expect(
        afterSave.keyMask,
        isNot(contains('abcdef123456')),
        reason: '界面永不回显明文',
      );

      await container.read(settingsProvider.notifier).clearKey();
      final afterClear = container.read(settingsProvider).value!;
      expect(afterClear.keyConfigured, isFalse);
      expect(afterClear.keyMask, isNull);
    });
  });

  group('设置页（分组顺序 · 渲染与首屏行）', () {
    testWidgets('设有标题的分组按固定顺序出现；密钥未配置时显示「未配置」', (tester) async {
      // ⚠️ 用**高视口**让九分组一次全渲染（默认 600 高只露头两组）。
      // ⚠️ P1-5 加「跨域联动」分组后整页约 4200 高，3400 已盖不住末组。
      // ⚠️ PA-2A 通知组新增「每日规划仪式」三行 → 末组再下移约 370，
      //   4600 盖不住「隐私与关于」→ 提到 6000（每行含说明约 123 高）。
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      // ⚠️ **会话必须在用例体内构造**：`testWidgets` 跑在假时钟区，
      //   `setUp` 里造出来的 future 在这里 await 不到（会永远挂住）。
      final widgetSession = await _buildSession(FakeRawStore());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(widgetSession),
            // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      const groups = <String>[
        '智能助手',
        '我的 CC',
        '定时任务',
        '通知',
        '跨域联动',
        '瘦了么',
        '健康',
        '保质期',
        '显示',
        '语言',
        '数据',
        '对话',
        '隐私与关于',
      ];
      for (final group in groups) {
        expect(find.text(group), findsOneWidget, reason: '设置分组：$group');
      }
      final topOffsets = groups
          .map((group) => tester.getTopLeft(find.text(group)).dy)
          .toList();
      expect(topOffsets, orderedEquals(<double>[...topOffsets]..sort()));
      expect(find.text('桌面小组件'), findsOneWidget, reason: '无标题的独立卡也保留');
      expect(find.text('AI 服务'), findsOneWidget);
      expect(find.text('未配置'), findsOneWidget);
      // 备份排除说明移动到详情页的可展开区域，覆盖仍保留。
      await tester.tap(find.text('AI 服务'));
      await tester.pumpAndSettle();
      expect(find.text('API 密钥'), findsOneWidget);
      // ⚠️ 方向 C 状态走 statusLabel 六态闭集（ai_service_controller.dart:45）
      //   → 未配置密钥的如实文案 =「未配置」（旧「尚未配置」并入闭集）；
      //   详情页密钥行值与验证状态行都用同一闭集词 → 2 处。
      expect(find.text('未配置'), findsNWidgets(2));
      await tester.tap(find.text('隐私与备份'));
      await tester.pumpAndSettle();
      expect(find.textContaining('系统自动备份'), findsOneWidget);
    });
  });

  group('轻偏好（免打扰时段 / 今日简报）', () {
    test('默认值与写入', () async {
      final prefs = MemorySettingsPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      final state = container.read(settingsProvider).value!;
      expect(state.dndStart, kDefaultDndStart);
      expect(state.dndEnd, kDefaultDndEnd);
      expect(state.briefingEnabled, isTrue, reason: '今日简报默认开（AD-008）');

      await container
          .read(settingsProvider.notifier)
          .setDndWindow('23:30', '07:15');
      expect(container.read(settingsProvider).value!.dndStart, '23:30');
      expect(container.read(settingsProvider).value!.dndEnd, '07:15');

      await container.read(settingsProvider.notifier).setBriefingEnabled(false);
      expect(container.read(settingsProvider).value!.briefingEnabled, isFalse);
    });
  });

  group('保质期 · 到期巡检提醒设置项（PA-2B 步骤 9）', () {
    testWidgets('保质期组内出现「到期巡检提醒」行，默认 3 天；改 7 天后轻偏好写入', (tester) async {
      // 高视口让十三组一次全渲染（与上面的九分组用例同口径）。
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      // ⚠️ 会话必须在用例体内构造（`testWidgets` 跑在假时钟区）。
      final widgetSession = await _buildSession(FakeRawStore());
      // 轻偏好用内存实现：直接拿到写入句柄，断言落在 SettingsPrefs 抽象上。
      final prefs = MemorySettingsPrefs();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(widgetSession),
            // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // 设置组数不变：本步只在「保质期」组内加一行（既有钉子见
      // settings_widget_gallery_entry_test.dart，14 组不回归）。
      final delegate =
          tester.widget<ListView>(find.byType(ListView).first).childrenDelegate
              as SliverChildListDelegate;
      final groups = delegate.children.whereType<SettingsGroup>().toList();
      expect(groups, hasLength(14), reason: '不新建组：组数保持十四');
      final expiryGroup = groups.singleWhere(
        (SettingsGroup group) => group.title == '保质期',
      );
      final rows = expiryGroup.children.whereType<SettingsRow>().toList();
      expect(rows.map((SettingsRow row) => row.title).toList(), <String>[
        '临期阈值',
        '到期巡检提醒',
      ], reason: '「到期巡检提醒」在既有「保质期」组内、临期阈值行下方');

      final row = rows.singleWhere(
        (SettingsRow item) => item.title == '到期巡检提醒',
      );
      expect(row.valueText, '3 天', reason: '默认提前 3 天（设计 :617）');
      expect(row.description, contains('每天首次打开 APP 时检查一次'));
      expect(row.description, contains('各自独立'), reason: '如实说明与临期阈值是两套');
      expect(row.description, contains('不随备份迁移'), reason: '轻偏好口径如实写明');

      // 改成「7 天」。
      await tester.scrollUntilVisible(
        find.text('到期巡检提醒'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('到期巡检提醒'));
      await tester.pumpAndSettle();
      // 选项弹层里选 7 天（临期阈值行默认也是「7 天」→ 必须限定在弹层内）。
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('7 天'),
        ),
      );
      await tester.pumpAndSettle();

      final written = prefs.getString(SettingsPrefKeys.expiryCheckAheadDays);
      expect(written, '7', reason: '轻偏好键写字符串闭集值（不进信封 / 备份）');
      expect(find.text('到期巡检提醒已改为提前 7 天。'), findsOneWidget);
      final updated = tester.widget<SettingsRow>(
        find.ancestor(
          of: find.text('到期巡检提醒'),
          matching: find.byType(SettingsRow),
        ),
      );
      expect(updated.valueText, '7 天', reason: '状态更新且行值随设置变');
    });

    testWidgets('冷加载：轻偏好预设 7 天 → 行值直接是「7 天」（不是默认 3）', (tester) async {
      tester.view.physicalSize = const Size(900, 6000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final widgetSession = await _buildSession(FakeRawStore());
      // 模拟「上次改成 7 天后重启」：冷启动只靠轻偏好读出 7。
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.expiryCheckAheadDays: '7',
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(widgetSession),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      final row = tester.widget<SettingsRow>(
        find.ancestor(
          of: find.text('到期巡检提醒'),
          matching: find.byType(SettingsRow),
        ),
      );
      expect(row.valueText, '7 天', reason: '冷加载按轻偏好读出 7（评审 T9：预置值重启后仍显示）');
    });

    test('提前天数闭集外不写盘、不猜；写完可读回；频控日往返', () async {
      final prefs = MemorySettingsPrefs();
      expect(readExpiryCheckAheadDays(prefs), kDefaultExpiryCheckAheadDays);
      expect(
        await writeExpiryCheckAheadDays(prefs, 5),
        isFalse,
        reason: '5 不在 1/3/7/14/30 闭集',
      );
      expect(
        prefs.getString(SettingsPrefKeys.expiryCheckAheadDays),
        isNull,
        reason: '闭集外不落盘',
      );
      expect(readExpiryCheckAheadDays(prefs), kDefaultExpiryCheckAheadDays);

      expect(await writeExpiryCheckAheadDays(prefs, 7), isTrue);
      expect(
        prefs.getString(SettingsPrefKeys.expiryCheckAheadDays),
        '7',
        reason: '轻偏好落字符串（不进信封 / 备份）',
      );
      expect(readExpiryCheckAheadDays(prefs), 7);

      // 脏值（闭集外字符串 / 非字符串）一律回默认 3，不猜。
      expect(resolveExpiryCheckAheadDays('5'), kDefaultExpiryCheckAheadDays);
      expect(resolveExpiryCheckAheadDays(7), kDefaultExpiryCheckAheadDays);

      expect(readExpiryCheckSentDate(prefs), isNull);
      expect(await writeExpiryCheckSentDate(prefs, '2026-12-14'), isTrue);
      expect(readExpiryCheckSentDate(prefs), '2026-12-14');
    });

    test('控制器：写入后重载仍读回；闭集外不写也不改可见状态', () async {
      final prefs = MemorySettingsPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(
        container.read(settingsProvider).value!.expiryCheckAheadDays,
        kDefaultExpiryCheckAheadDays,
      );

      await container
          .read(settingsProvider.notifier)
          .setExpiryCheckAheadDays(7);
      expect(container.read(settingsProvider).value!.expiryCheckAheadDays, 7);
      expect(prefs.getString(SettingsPrefKeys.expiryCheckAheadDays), '7');

      // 重载（重开设置页 / 换机后再挂载）→ 仍从轻偏好读出 7。
      container.invalidate(settingsProvider);
      await container.read(settingsProvider.future);
      expect(
        container.read(settingsProvider).value!.expiryCheckAheadDays,
        7,
        reason: '重载后按轻偏好读回，不回到默认 3',
      );

      // 闭集外：不写盘、不改可见状态。
      await container
          .read(settingsProvider.notifier)
          .setExpiryCheckAheadDays(5);
      expect(prefs.getString(SettingsPrefKeys.expiryCheckAheadDays), '7');
      expect(container.read(settingsProvider).value!.expiryCheckAheadDays, 7);
    });
  });

  group('密钥 ↔ 降级状态机（D-B3-03 回归）', () {
    ProviderContainer containerWithFileKey(
      FakeRawStore store,
      StorageSession session,
    ) {
      return ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(),
          ),
          // P0-1：密钥口经 fileKeyStoreProvider 读加密槽口 → 单测用内存替身。
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          // 对齐生产接线（app.dart）：密钥口 = 文件实现。
          keyStoreProvider.overrideWith(
            (Ref ref) => ref.read(fileKeyStoreProvider),
          ),
        ],
      );
    }

    test('保存密钥 → 状态机即时 normal；清除 → 即时 noKey（不等下一条消息）', () async {
      setDB(null);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = FakeRawStore();
      final session = await _buildSession(store);
      final container = containerWithFileKey(store, session);
      addTearDown(container.dispose);

      await container.read(settingsProvider.future);
      expect(container.read(connectivityProvider), AgentAvailability.noKey);

      await container
          .read(settingsProvider.notifier)
          .saveKey('sk-abcdef123456');
      expect(
        container.read(connectivityProvider),
        AgentAvailability.normal,
        reason: '保存成功后横幅应立即消失（D-B3-03）',
      );

      await container.read(settingsProvider.notifier).clearKey();
      expect(
        container.read(connectivityProvider),
        AgentAvailability.noKey,
        reason: '清除后横幅应立即回来（D-B3-03）',
      );
    });

    test('启动未预载密钥文件 → 装载完成后状态机自动修正（不误报无 key）', () async {
      setDB(null);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = FakeRawStore();
      // 预置密钥文件（模拟「已配置后重启」；密钥口尚未 load）。
      await store.write(StorageKeys.aiKey, '"sk-persisted-restart-key"');
      final session = await _buildSession(store);
      final container = containerWithFileKey(store, session);
      addTearDown(container.dispose);

      // 首帧：文件口未装载 → 按无 key 给初值。
      expect(container.read(connectivityProvider), AgentAvailability.noKey);
      // 等异步补载完成 → 修正为 normal。
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(connectivityProvider),
        AgentAvailability.normal,
        reason: '重启后横幅不应误报无 key（D-B3-03）',
      );
    });
  });
}
