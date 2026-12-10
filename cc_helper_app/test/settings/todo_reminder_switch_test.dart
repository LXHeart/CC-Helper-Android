// ============================================================================
// test/settings/todo_reminder_switch_test.dart —— 批 10 S10-6 · AD-030
// 「待办到期提醒」总开关 + 「待办默认提醒时机」行
// ----------------------------------------------------------------------------
// 依据：decisions.md **AD-030**（AUX-AC-19 二选一裁定=补实现）+ AD-018
//       （有时刻默认提前 1 天 / 仅日期 D−1 07:00；提前量闭集 10m/1h/1d/7d）
//       + design-spec §3.2（物品到期提醒与待办到期提醒**分开标名**）
//       + OV-2（写入以落盘成功为成功）。
//
// 【覆盖】
//   · 偏好键集中表：两键都在 SettingsPrefKeys；
//   · 控制器：总开关默认开、写入落轻偏好、读回核对；
//   · 默认时机：默认 `1d`、闭集归一（集外 → 1d）、写入回落轻偏好；
//   · 行 UI：「物品到期提醒」「待办到期提醒」「待办默认提醒时机」三行都在
//     通知组内；旧文案「到期提醒」（未限定的）**不再单独出现**；
//   · planner 同源：全局默认时机落偏好后，`buildTodoReminderSettings` 读到它；
//     偏好缺失 / 非法 → 回落 `1d`（AD-018 产品默认）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/notify/todo_alarm_bridge.dart'
    show buildTodoReminderSettings;
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart'
    show SettingsGroup;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';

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

ProviderContainer _container(StorageSession session, SettingsPrefs prefs) {
  return ProviderContainer(
    overrides: [
      storageSessionProvider.overrideWithValue(session),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
      settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
    ],
  );
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('偏好键 · 集中表（两键都在 SettingsPrefKeys）', () {
    test('键名稳定且互不相同（与信封 db["notify"] 分键）', () {
      expect(
        SettingsPrefKeys.todoReminderEnabled,
        'cc_helper.todo_reminder_enabled',
      );
      expect(
        SettingsPrefKeys.todoDefaultTiming,
        'cc_helper.todo_default_timing',
      );
      expect(
        SettingsPrefKeys.todoReminderEnabled ==
            SettingsPrefKeys.todoDefaultTiming,
        isFalse,
        reason: '开关与时机必须是两个键',
      );
      // 与物品链的信封键（db['notify']）分道：待办开关不落信封。
      expect(
        SettingsPrefKeys.todoReminderEnabled.contains('notify'),
        isFalse,
        reason: '不叫 notify*，避免与 db[notify]（物品链）混淆',
      );
    });

    test('默认时机闭集解析：四项原样、集外/空/非字符串 → 1d', () {
      for (final lead in kTodoDefaultTimingOptions) {
        expect(resolveTodoDefaultTiming(lead), lead);
      }
      expect(resolveTodoDefaultTiming(null), '1d');
      expect(resolveTodoDefaultTiming(''), '1d');
      expect(resolveTodoDefaultTiming('2d'), '1d', reason: '集外不猜');
      expect(resolveTodoDefaultTiming(7), '1d', reason: '非字符串不猜');
      // 全局行**不含**「自定义 / 截止时 / 关闭」（那是单条选项集）。
      expect(kTodoDefaultTimingOptions, <String>['10m', '1h', '1d', '7d']);
    });

    test('显示名：四项 + 集外回落「提前 1 天」', () {
      expect(todoTimingLabel('10m'), '提前 10 分钟');
      expect(todoTimingLabel('1h'), '提前 1 小时');
      expect(todoTimingLabel('1d'), '提前 1 天');
      expect(todoTimingLabel('7d'), '提前 7 天');
      expect(todoTimingLabel('bogus'), '提前 1 天');
    });
  });

  group('控制器 · 总开关（AD-030）', () {
    test('默认开；写入落轻偏好（读回核对）+ 状态联动', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      expect(
        container.read(settingsProvider).value!.todoReminderEnabled,
        isTrue,
        reason: '总开关默认开（AUX-AC-19 候选口径）',
      );

      await container
          .read(settingsProvider.notifier)
          .setTodoReminderEnabled(false);
      expect(
        container.read(settingsProvider).value!.todoReminderEnabled,
        isFalse,
      );
      expect(
        prefs.getBool(SettingsPrefKeys.todoReminderEnabled),
        isFalse,
        reason: '落轻偏好（不是信封 db[notify]）',
      );

      await container
          .read(settingsProvider.notifier)
          .setTodoReminderEnabled(true);
      expect(prefs.getBool(SettingsPrefKeys.todoReminderEnabled), isTrue);
    });

    test('预置关闭 → 装载读到关闭（默认开不是硬编码）', () async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.todoReminderEnabled: false,
      });
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      // 轻偏好由 _mergePrefs 异步合并 → 等一拍。
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(settingsProvider).value!.todoReminderEnabled,
        isFalse,
      );
    });
  });

  group('控制器 · 全局默认提醒时机（AD-030 / AD-018）', () {
    test('默认 1d；写入四项均落偏好；集外归 1d', () async {
      final prefs = MemorySettingsPrefs();
      final container = _container(await _buildSession(FakeRawStore()), prefs);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(container.read(settingsProvider).value!.todoDefaultTiming, '1d');

      for (final lead in <String>['10m', '1h', '7d']) {
        await container
            .read(settingsProvider.notifier)
            .setTodoDefaultTiming(lead);
        expect(container.read(settingsProvider).value!.todoDefaultTiming, lead);
        expect(prefs.getString(SettingsPrefKeys.todoDefaultTiming), lead);
      }

      await container
          .read(settingsProvider.notifier)
          .setTodoDefaultTiming('3d');
      expect(
        container.read(settingsProvider).value!.todoDefaultTiming,
        '1d',
        reason: '集外 → 产品默认（不猜）',
      );
      expect(prefs.getString(SettingsPrefKeys.todoDefaultTiming), '1d');
    });
  });

  group('planner 同源 · buildTodoReminderSettings 读全局时机', () {
    test('偏好=7d → 桥用 7d（新建任务据此排基础点）', () {
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.todoDefaultTiming: '7d',
      });
      expect(buildTodoReminderSettings(prefs).defaultLead, '7d');
    });

    test('偏好缺失 / 非法 → 回落 1d（AD-018 产品默认）', () {
      expect(
        buildTodoReminderSettings(MemorySettingsPrefs()).defaultLead,
        '1d',
      );
      expect(
        buildTodoReminderSettings(
          MemorySettingsPrefs(<String, Object>{
            SettingsPrefKeys.todoDefaultTiming: 'nonsense',
          }),
        ).defaultLead,
        '1d',
      );
      expect(
        buildTodoReminderSettings(null).defaultLead,
        '1d',
        reason: '偏好整体读不出来也不炸',
      );
    });
  });

  group('行 UI · 三行都在通知组内（分开标名）', () {
    testWidgets('物品到期提醒 / 待办到期提醒 / 待办默认提醒时机', (tester) async {
      tester.view.physicalSize = const Size(900, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.todoDefaultTiming: '1h',
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            storageSessionProvider.overrideWithValue(
              await _buildSession(FakeRawStore()),
            ),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();

      final notifyGroup = find.ancestor(
        of: find.text('物品到期提醒'),
        matching: find.byType(SettingsGroup),
      );
      expect(notifyGroup, findsOneWidget, reason: '通知组存在');

      for (final title in <String>['待办到期提醒', '待办默认提醒时机']) {
        expect(
          find.descendant(of: notifyGroup, matching: find.text(title)),
          findsOneWidget,
          reason: '行在通知组内：$title',
        );
      }
      // 旧文案「到期提醒」（未限定对象）不再作为独立行标题出现。
      expect(
        find.text('到期提醒'),
        findsNothing,
        reason: 'AD-030：改标「物品到期提醒」，不留无对象名的旧标题',
      );
      // 默认时机的值文本随偏好联动。
      expect(
        find.descendant(of: notifyGroup, matching: find.text('提前 1 小时')),
        findsOneWidget,
      );
      // 灰字说明：单条可在表单选更细时机（收窄口径的如实交代）。
      expect(find.textContaining('单条任务可在待办表单里选更细的时机'), findsOneWidget);
    });
  });
}
