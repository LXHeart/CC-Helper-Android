// ============================================================================
// test/settings/note_tag_limit_test.dart —— PA-0B-gap · Q2 每条笔记标签上限
// ----------------------------------------------------------------------------
// 依据：workorders/PA-0B-gap.md §3 步骤 3（Q2·模型层）+ 步骤 5（Q2·键、
//       控制器与信号源）+ 步骤 6（Q2·设置页）+ 步骤 8（Q2·注入链）
//       + §4.1 测试计划
//       + personal-agent-design-2026-12-10.md 第七章 2.3.2（kNoteMaxTags
//         默认 3，每条标签数用户在设置里自选）与 2.10 Q2 拍板行。
//
// 【覆盖】（本文件随批次步骤递增补写；当前对应步骤 3 + 5 + 6 + 8）
//   · resolveNoteMaxTags：**字符串闭集口径**——'3' / '5' / '10' 原样解析；
//     '4' 闭集外、null 未设置、'abc' 解析失败、非字符串输入 → 默认 3（不猜；
//     钉住「仿 resolveTodoDefaultTiming 的字符串口径，不是
//     resolveExpiryThreshold 的 num 口径」）；
//   · SettingsState：noteMaxTags 默认 3（loading 是必填参数）；
//     copyWith(noteMaxTags:) 生效且不影响其他字段。
//   · noteMaxTagsProvider（步骤 5 · 轻量信号源本体）：未设置 / 轻偏好未就绪
//     → 默认 3；持久值 '5' → 5；闭集外 '4' → 默认 3（不猜）。
//   · setNoteMaxTags（步骤 5 · 控制器）：持久化往返（落偏好 '5' + 状态 5 +
//     重载 _load → _withPrefs 读回仍 5）；闭集外 7 被拒（状态与持久化值
//     不变、不误报保存失败）；重复设置幂等（OV-5）；写成功后 invalidate
//     → noteMaxTagsProvider 读到新值（钉住 invalidate 信号）。
//   · 信号源传播（步骤 8 · 注入链）：setNoteMaxTags(5) invalidate
//     noteMaxTagsProvider → toolServicesProvider（watch 它）连带重建，
//     services.noteMaxTags 由默认 3 变 5（钉住工单风险 2 的 watch 源选型：
//     不 watch settingsPrefsProvider——FutureProvider 只解析一次不重建，
//     不 watch settings Notifier——import 成环 + busy 翻转重建全部仓储）；
//     闭集外 7 被拒 → 不 invalidate → services 实例不变（拒绝不触发重建）。
//   · 设置页（步骤 6）：**既有「数据」组内**渲染「每条笔记标签上限」行——
//     不新建组（settings_widget_gallery_entry_test 钉死组数与组名全列表；P1-8
//     并入「对话」组后为 12 组）、
//     值如实显示当前设置、副文案注明「此上限不随备份迁移，未设置时为
//     3 个」（总则「文案不写做不到的承诺」）；选 5 后行值更新为「5 个」+
//     成功文案就地反馈（D-B3-05 锚定触发行）+ 落盘轻偏好键。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider, toolServicesProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/settings/secure_secret_store.dart'
    show secureSecretStoreProvider;
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart' show buildTheme;
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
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

/// 泵起整页设置页（镜像 `settings_widget_gallery_entry_test` 的整页测试口径：
/// 500×800 视口、FakeRawStore 会话、内存轻偏好与主题偏好替身）。
Future<void> _pumpSettingsPage(
  WidgetTester tester,
  MemorySettingsPrefs prefs,
) async {
  tester.view.physicalSize = const Size(500, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = await _buildSession(FakeRawStore());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        themePrefsProvider.overrideWith((Ref ref) async => MemoryThemePrefs()),
        settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
      ],
      child: MaterialApp(
        theme: buildTheme(AppTokens.light),
        home: const SettingsPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 从 ListView 子委托取全部「设置分组」（不经滚动、不受视口懒加载影响；
/// 与 settings_widget_gallery_entry_test 同口径）。
List<SettingsGroup> _settingsGroups(WidgetTester tester) {
  final delegate =
      tester.widget<ListView>(find.byType(ListView).first).childrenDelegate
          as SliverChildListDelegate;
  return delegate.children.whereType<SettingsGroup>().toList();
}

/// 在组内按标题找行（D-B3-05 反馈锚定期该行会被包进反馈 Column，故下钻一层）。
SettingsRow _rowByTitle(SettingsGroup group, String title) {
  for (final child in group.children) {
    if (child is SettingsRow && child.title == title) return child;
    if (child is Column) {
      for (final inner in child.children) {
        if (inner is SettingsRow && inner.title == title) return inner;
      }
    }
  }
  fail('「${group.title}」组内找不到行「$title」');
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('PA-0B-gap Q2 · resolveNoteMaxTags 字符串闭集解析', () {
    test('闭集内字符串原样解析（3 / 5 / 10）', () {
      expect(resolveNoteMaxTags('3'), 3);
      expect(resolveNoteMaxTags('5'), 5);
      expect(resolveNoteMaxTags('10'), 10);
    });

    test('闭集外 / 解析失败 / 非字符串 / 未设置 → 默认 3（不猜）', () {
      expect(resolveNoteMaxTags('4'), 3, reason: '闭集外不猜');
      expect(resolveNoteMaxTags(null), 3, reason: '未设置回默认');
      expect(resolveNoteMaxTags('abc'), 3, reason: '解析失败回默认');
      expect(resolveNoteMaxTags(''), 3, reason: '空串解析失败回默认');
      // 只认字符串：num 直读是 resolveExpiryThreshold 的口径，本函数不许
      // 照抄——非字符串输入必须回默认（钉住工单 §3 步骤 3 的口径选择）。
      expect(resolveNoteMaxTags(5), 3, reason: '非字符串输入不猜');
      expect(resolveNoteMaxTags(3.0), 3, reason: '非字符串输入不猜');
    });
  });

  group('PA-0B-gap Q2 · SettingsState.noteMaxTags', () {
    test('默认 3（loading 必填）', () {
      expect(const SettingsState(loading: false).noteMaxTags, 3);
    });

    test('copyWith(noteMaxTags:) 生效且不影响其他字段', () {
      const base = SettingsState(loading: false);
      final updated = base.copyWith(noteMaxTags: 5);
      expect(updated.noteMaxTags, 5);
      // 其他字段不受影响（各域抽查代表字段）。
      expect(updated.loading, base.loading);
      expect(updated.threshold, base.threshold);
      expect(updated.briefingEnabled, base.briefingEnabled);
      expect(updated.todoSoundDefault, base.todoSoundDefault);
      expect(updated.todoDefaultTiming, base.todoDefaultTiming);
      expect(updated.weightUnit, base.weightUnit);
      expect(updated.language, base.language);
      expect(updated.devToolsHidden, base.devToolsHidden);
      expect(updated.busy, base.busy);
      expect(updated.actionError, base.actionError);
    });
  });

  group('PA-0B-gap Q2 · noteMaxTagsProvider 轻量信号源（步骤 5）', () {
    test('未设置 → 默认 3；轻偏好未就绪（Future 挂起）→ 同样默认 3，不阻塞', () {
      final container = ProviderContainer(
        overrides: [
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(noteMaxTagsProvider), 3, reason: '未设置回默认');

      final pending = ProviderContainer(
        overrides: [
          settingsPrefsProvider.overrideWith(
            (Ref ref) => Completer<SettingsPrefs>().future,
          ),
        ],
      );
      addTearDown(pending.dispose);
      expect(pending.read(noteMaxTagsProvider), 3, reason: '未就绪不阻塞');
    });

    test('持久值「5」→ 5；闭集外「4」→ 默认 3（不猜）', () async {
      final set5 = ProviderContainer(
        overrides: [
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(<String, Object>{
              SettingsPrefKeys.noteMaxTags: '5',
            }),
          ),
        ],
      );
      addTearDown(set5.dispose);
      // noteMaxTagsProvider 读的是轻偏好**快照**（settings_store.dart 取
      // `settingsPrefsProvider` 的 `.value`，未就绪 → 回默认 3，工单 PA-0B-gap
      // §3 步骤 5 口径）。同步 read 时 FutureProvider 尚未解析、快照为 null，
      // 只会测到「未就绪」分支（未就绪→3 已由上一用例覆盖）；本用例测的是
      // 「就绪后的持久值解析」，故先等轻偏好解析完成再读。
      await set5.read(settingsPrefsProvider.future);
      expect(set5.read(noteMaxTagsProvider), 5);

      final set4 = ProviderContainer(
        overrides: [
          settingsPrefsProvider.overrideWith(
            (Ref ref) async => MemorySettingsPrefs(<String, Object>{
              SettingsPrefKeys.noteMaxTags: '4',
            }),
          ),
        ],
      );
      addTearDown(set4.dispose);
      await set4.read(settingsPrefsProvider.future);
      expect(set4.read(noteMaxTagsProvider), 3, reason: '闭集外不猜');
    });
  });

  group('PA-0B-gap Q2 · setNoteMaxTags 持久化往返与闭集拒绝（步骤 5）', () {
    test(
      'setNoteMaxTags(5) → 持久化「5」+ 状态 5；重载（_load → _withPrefs）后仍 5',
      () async {
        final prefs = MemorySettingsPrefs();
        final container = ProviderContainer(
          overrides: [
            storageSessionProvider.overrideWithValue(
              await _buildSession(FakeRawStore()),
            ),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
        );
        addTearDown(container.dispose);
        await container.read(settingsProvider.future);
        expect(
          container.read(settingsProvider).value!.noteMaxTags,
          3,
          reason: '默认 3',
        );

        await container.read(settingsProvider.notifier).setNoteMaxTags(5);
        expect(container.read(settingsProvider).value!.noteMaxTags, 5);
        expect(prefs.getString(SettingsPrefKeys.noteMaxTags), '5');

        // 重载走 _load → _withPrefs：从轻偏好重读（OV-2 落盘成功才算成功）。
        container.invalidate(settingsProvider);
        await container.read(settingsProvider.future);
        expect(container.read(settingsProvider).value!.noteMaxTags, 5);
      },
    );

    test('预置持久值「10」→ 冷启动装载读入 10（_withPrefs 路径）', () async {
      final prefs = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.noteMaxTags: '10',
      });
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(
            await _buildSession(FakeRawStore()),
          ),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(container.read(settingsProvider).value!.noteMaxTags, 10);
    });

    test('setNoteMaxTags(7)（闭集外）被拒：状态与持久化值不变、不误报失败', () async {
      final prefs = MemorySettingsPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(
            await _buildSession(FakeRawStore()),
          ),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      await container.read(settingsProvider.notifier).setNoteMaxTags(7);
      final state = container.read(settingsProvider).value!;
      expect(state.noteMaxTags, 3, reason: '闭集外不改状态（不猜）');
      expect(
        prefs.getString(SettingsPrefKeys.noteMaxTags),
        isNull,
        reason: '闭集外不落盘',
      );
      expect(state.actionError, isNull, reason: '拒绝 ≠ 保存失败（不假报也不误报）');
      expect(state.busy, isFalse, reason: '闭集外拒绝不进写入通道');
    });

    test('重复设置同一值幂等无害（OV-5）', () async {
      final prefs = MemorySettingsPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(
            await _buildSession(FakeRawStore()),
          ),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      final notifier = container.read(settingsProvider.notifier);
      await notifier.setNoteMaxTags(5);
      await notifier.setNoteMaxTags(5);
      expect(container.read(settingsProvider).value!.noteMaxTags, 5);
      expect(prefs.getString(SettingsPrefKeys.noteMaxTags), '5');
      expect(container.read(settingsProvider).value!.actionError, isNull);
    });

    test(
      'setNoteMaxTags(5) 成功后 invalidate → noteMaxTagsProvider 读到 5（信号源）',
      () async {
        final prefs = MemorySettingsPrefs();
        final container = ProviderContainer(
          overrides: [
            storageSessionProvider.overrideWithValue(
              await _buildSession(FakeRawStore()),
            ),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
        );
        addTearDown(container.dispose);
        await container.read(settingsProvider.future);
        expect(container.read(noteMaxTagsProvider), 3, reason: '未设置默认 3');

        await container.read(settingsProvider.notifier).setNoteMaxTags(5);
        // 控制器写成功后 invalidate noteMaxTagsProvider → 下次读到新值。
        // （钉住步骤 5 的 invalidate 信号；→ toolServicesProvider 的连带
        // 重建断言见「步骤 8」组。）
        expect(container.read(noteMaxTagsProvider), 5);
      },
    );
  });

  group('PA-0B-gap Q2 · 信号源传播：setNoteMaxTags → toolServicesProvider（步骤 8）', () {
    test(
      '未设置经 toolServicesProvider 读默认 3；setNoteMaxTags(5) 后连带重建读到 5',
      () async {
        final prefs = MemorySettingsPrefs();
        final container = ProviderContainer(
          overrides: [
            storageSessionProvider.overrideWithValue(
              await _buildSession(FakeRawStore()),
            ),
            secureSecretStoreProvider.overrideWithValue(
              FakeSecureSecretStore(),
            ),
            settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
          ],
        );
        addTearDown(container.dispose);
        await container.read(settingsProvider.future);

        // 未设置 → 默认 3（对话链与界面链同一口径，设计 2.4）。
        expect(
          container.read(toolServicesProvider).noteMaxTags,
          3,
          reason: '未设置 → 默认 kNoteMaxTags 3',
        );

        // setNoteMaxTags(5) 写成功 → invalidate noteMaxTagsProvider →
        // toolServicesProvider watch 它 → 连带重建读到 5。若本 Provider 误用
        // ref.read（如 watch settingsPrefsProvider——FutureProvider 只解析一次
        // 不重建），此处仍读到旧值 3，断言即红（钉住工单风险 2 的选型）。
        await container.read(settingsProvider.notifier).setNoteMaxTags(5);
        expect(
          container.read(toolServicesProvider).noteMaxTags,
          5,
          reason:
              'invalidate noteMaxTagsProvider → toolServicesProvider '
              '连带重建（对话链上限跟随设置）',
        );
      },
    );

    test('setNoteMaxTags(7)（闭集外被拒）后 services 实例不变（拒绝不触发重建）', () async {
      final prefs = MemorySettingsPrefs();
      final container = ProviderContainer(
        overrides: [
          storageSessionProvider.overrideWithValue(
            await _buildSession(FakeRawStore()),
          ),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          settingsPrefsProvider.overrideWith((Ref ref) async => prefs),
        ],
      );
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);

      final before = container.read(toolServicesProvider);
      expect(before.noteMaxTags, 3);

      await container.read(settingsProvider.notifier).setNoteMaxTags(7);
      final after = container.read(toolServicesProvider);
      expect(after.noteMaxTags, 3, reason: '闭集外不改值（不猜）');
      expect(
        identical(before, after),
        isTrue,
        reason:
            '闭集外拒绝提前 return，不 invalidate 信号源 → '
            '全部仓储不因拒绝而重建（OV-5：拒绝 ≠ 触发副作用）',
      );
    });
  });

  group('PA-0B-gap Q2 · 设置页「数据」组内行（步骤 6）', () {
    testWidgets('「数据」组内渲染「每条笔记标签上限」行（不新建组）；选 5 后行值更新为「5 个」', (tester) async {
      final prefs = MemorySettingsPrefs();
      await _pumpSettingsPage(tester, prefs);

      // 不新建组：settings_widget_gallery_entry_test 钉死组数与组名全列表
      // （工单 §3 步骤 6；该测试本身不改，入定向清单防回归）。P1-8 合并并入
      // 「对话」组、PA-2B（P1-C）在「智能助手」后并入「定时任务」组后整页为
      // 13 组——本用例只锁「标签上限行不新建组」：组数基线随其更新，行仍须
      // 落在既有「数据」组内。
      final groupsBefore = _settingsGroups(tester);
      expect(
        groupsBefore,
        hasLength(13),
        reason: '新行落在既有「数据」组内，组数维持 P1-C 后的 13',
      );
      final dataGroup = groupsBefore.singleWhere(
        (group) => group.title == '数据',
      );
      final row = _rowByTitle(dataGroup, '每条笔记标签上限');
      expect(row.valueText, '3 个', reason: '未设置时如实显示默认 3 个');
      expect(
        row.description,
        '此上限不随备份迁移，未设置时为 3 个',
        reason: '副文案如实：上限存轻偏好、不进备份信封（总则「文案不写做不到的承诺」）',
      );
      expect(row.onTap, isNotNull, reason: '行可点开选项弹层');

      // 打开选项弹层 → 点「5 个」（选中即生效，无「确定/取消」契约，
      // 与「临期阈值」选项弹层同一模式）。
      await tester.scrollUntilVisible(
        find.text('每条笔记标签上限'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('每条笔记标签上限'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('5 个'),
        ),
      );
      await tester.pumpAndSettle();

      // 成功文案就地反馈（D-B3-05：贴在触发行下方）+ 行值更新 + 落盘。
      expect(find.text('每条笔记标签上限已改为 5 个。'), findsOneWidget);
      final groupsAfter = _settingsGroups(tester);
      expect(
        groupsAfter,
        hasLength(13),
        reason:
            '选 5 不增删组（「对话」组为 P1-8 并入、「定时任务」组为 PA-2B 并入，'
            '均非本行所致）',
      );
      final dataAfter = groupsAfter.singleWhere((group) => group.title == '数据');
      expect(_rowByTitle(dataAfter, '每条笔记标签上限').valueText, '5 个');
      expect(
        prefs.getString(SettingsPrefKeys.noteMaxTags),
        '5',
        reason: '落盘轻偏好键（不进备份信封——副文案「不随备份迁移」的如实口径）',
      );
    });
  });
}
