// ============================================================================
// test/settings/settings_memory_preference_options_test.dart —— 设置页「对话」组
//   偏好可信度阈值 / 候选提议过期时长 / 不记模式说明三行（PA-1B 步骤 13）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/personal-agent-design-2026-12-10.md
//   1.3.3（可信度分档与阈值：0.3 / 0.5 / 0.7，默认 0.5；Q1 / Q7 已定）、
//   1.3.5（设置页「对话」组如实写明不记模式的范围）、1.3.2 表 / 1.6
//   （候选提议 0.5、默认 90 天过期）、裁决 10（候选可信度固定 0.5、不随阈值）；
//   docs/development/personal-agent-2026-12-10/workorders/PA-1B.md
//   §2 裁决 6（落点「对话」组、两轻偏好键、W1 连带 5→8）、§4 步骤 13、
//   §5 步骤 13（测试计划 ①–⑦）。
//
// 【覆盖】
//   ① 三行在「对话」组既有五行之后（八行按序）；默认值 0.5 / 90 天；
//   ④ 说明行是纯说明行（不可点、无 chevron），文案含「不存记忆」「不进历史」
//      「不进备份」与「业务操作…照常生效…计入周摘要」；
//   ② 阈值三档 0.3 / 0.5 / 0.7：弹层三档俱全、默认 0.5、改动经
//      `SettingsPrefKeys.prefConfidenceThreshold` 持久化并重建读回；
//   ③ 过期时长三档 30 / 90 / 180 天：同上（`prefCandidateTtlDays` 存 int）；
//   ⑤ 两新键脏值（手改）回退默认档、不崩（页面行 + 解析函数两层）；
//   ⑦ 档位**真实生效**（评审 P3③，防「设置只写不读、硬编码 90 天 / 0.5」）：
//      · 经设置控制器写 30 / 180 天档 → 对话检测路生成的提议
//        `expiresAt ≈ now + N 天`；
//      · 阈值写到 0.7 档后，`confidence = 0.5` 的已生效偏好从发送上下文消失，
//        回 0.3 档又出现在上下文里（过滤线随档移动）。
//   ⑥ W1 组「对话」组行数断言 5 → 8 由 `test/chat/chat_multi_session_test.dart`
//      承担（工单 §3.2 连带责任）。
//
// ⚠️ 本批不运行测试（流程串行执行）。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/memory/preference_controller.dart';
import 'package:cc_helper_app/memory/preference_store.dart';
import 'package:cc_helper_app/memory/user_preference.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_controller.dart';
import 'package:cc_helper_app/settings/settings_models.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart' show SettingsRow;
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/storage/storage_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/fake_secure_secret_store.dart';
import '../support/mocks.dart';

/// 内存后端的存储会话（候选提议落盘 / 设置装载都走真实写通道）。
Future<StorageSession> _storageSession(FakeRawStore raw) async {
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      rawStore: raw,
      todoStore: TodoStore(rawStore: raw, queue: queue),
      queue: queue,
    ),
  );
  await session.load();
  return session;
}

/// 控制器级容器（存储会话 + 假 LLM + 已配 key + 内存密钥槽）。
ProviderContainer _container(StorageSession session, LlmClient llm) {
  return ProviderContainer(
    overrides: <Override>[
      storageSessionProvider.overrideWithValue(session),
      llmClientProvider.overrideWithValue(llm),
      keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
      secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
    ],
  );
}

/// 让控制器内部 `unawaited` 的异步链（发送队列 / 历史写 / 检测）跑完。
Future<void> _settle() => pumpEventQueue(times: 60);

/// 等到条件成立再继续（有上界；条件永不成立时交给后续断言如实报错）。
Future<void> _settleUntil(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 异步条件的版本（要读存储 / 走真实写事务时用）。
Future<void> _settleUntilAsync(Future<bool> Function() condition) async {
  for (var i = 0; i < 200; i++) {
    if (await condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
}

/// 断言候选提议按档位 N 天过期（±60s 容差；生成链取 `DateTime.now()`）。
void _expectExpiresInDays(int? expiresAt, int days) {
  expect(expiresAt, isNotNull);
  final expected = DateTime.now()
      .add(Duration(days: days))
      .millisecondsSinceEpoch;
  expect(
    (expiresAt! - expected).abs(),
    lessThan(60000),
    reason: '候选提议过期时刻 = now + $days 天（PA-1B 裁决 6）',
  );
}

/// 高视口（设置页 12 组全量渲染；「对话」组在页尾附近）。
void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 5400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// 推进若干帧（不等待全局静默：聊天链可能有长生命周期定时器，本文件只做
/// 定长推进）。
Future<void> _pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 直接挂载设置页（真实 settingsProvider；轻偏好可注入替身）。
Future<void> _pumpSettings(
  WidgetTester tester,
  StorageSession session, {
  SettingsPrefs? prefs,
}) async {
  _useTallViewport(tester);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: <Override>[
        storageSessionProvider.overrideWithValue(session),
        secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
        if (prefs != null)
          settingsPrefsProvider.overrideWith((_) async => prefs),
      ],
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  // 等设置装载完成（`SettingsState` 就绪后「对话」组才渲染出新增的两行档位）。
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (find.text('偏好可信度阈值').evaluate().isNotEmpty) break;
  }
  await _pumpFrames(tester);
}

/// 设置页「对话」组内的全部行（按渲染顺序）。
List<SettingsRow> _chatRows(WidgetTester tester) {
  return tester
      .widgetList<SettingsRow>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('settings-group-card-对话')),
          matching: find.byType(SettingsRow, skipOffstage: false),
        ),
      )
      .toList();
}

/// 「对话」组内按标题取唯一一行。
SettingsRow _chatRow(WidgetTester tester, String title) {
  final rows = _chatRows(tester).where((row) => row.title == title).toList();
  expect(rows, hasLength(1), reason: '「对话」组内应恰有一行「$title」');
  return rows.single;
}

/// 请求里个人记忆段的正文（多段拼接；没有则空串）。
String _memorySection(LlmRequest request) => request.messages
    .where((message) => message.personalMemoryContext)
    .map((message) => message.content)
    .join('\n');

/// 一条 `confidence = 0.5` 的**已生效**偏好（防御性状态：正常路径 0.5 只来自
/// 未确认的候选；这里直接落盘，专测过滤线本身，裁决 8 同口径）。
Future<void> _seedActivePreferenceAtHalfConfidence(FakeRawStore raw) async {
  await raw.write(
    StorageKeys.preferences,
    jsonEncode(
      const PreferenceRead(
        'ok',
        items: <UserPreference>[
          UserPreference(
            id: 'p_threshold',
            category: PreferenceCategory.other,
            title: '空调温度',
            content: '空调温度一般设在 26 度',
            status: PreferenceStatus.active,
            source: 'manual',
            sourceDetail: '',
            createdAt: 1000,
            updatedAt: 1000,
            confirmedAt: 1000,
            confidence: 0.5,
          ),
        ],
        updatedAt: 1,
      ).toJson(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // 轻偏好走 SharedPreferences mock（等价「未设置」）；需要脏值的用例
    // 用 MemorySettingsPrefs 覆盖 settingsPrefsProvider。
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // ── 档位常量 / 解析 / 读写封装（唯一口径）─────────────────────────────
  group('档位常量与解析（settings 层唯一口径）', () {
    test('两个轻偏好键名固定（不进信封 / 备份 / 清空槽）', () {
      expect(
        SettingsPrefKeys.prefConfidenceThreshold,
        'cc_helper.pref_confidence_threshold',
      );
      expect(
        SettingsPrefKeys.prefCandidateTtlDays,
        'cc_helper.pref_candidate_ttl_days',
      );
    });

    test('阈值三档 0.3 / 0.5 / 0.7，默认 0.5；脏值一律回默认', () {
      expect(kPreferenceConfidenceThresholdOptions, <double>[0.3, 0.5, 0.7]);
      expect(kDefaultPreferenceConfidenceThreshold, 0.5);
      expect(kDefaultPreferenceConfidenceThresholdCode, '0.5');
      for (final option in kPreferenceConfidenceThresholdOptions) {
        expect(preferenceConfidenceThresholdCode(option), isNotEmpty);
        expect(
          resolvePreferenceConfidenceThreshold(
            preferenceConfidenceThresholdCode(option),
          ),
          option,
          reason: '存盘字符串 $option 应原样解析',
        );
        expect(
          resolvePreferenceConfidenceThreshold(option),
          option,
          reason: '同值 num 应原样解析',
        );
        expect(isPreferenceConfidenceThresholdOption(option), isTrue);
      }
      for (final dirty in <Object?>[
        null,
        '',
        'abc',
        '0.42',
        ' 0.3 ',
        0.42,
        42,
        true,
      ]) {
        // ' 0.3 ' 是合法档位（trim 后命中），其余回默认。
        final expected = dirty == ' 0.3 '
            ? 0.3
            : kDefaultPreferenceConfidenceThreshold;
        expect(
          resolvePreferenceConfidenceThreshold(dirty),
          expected,
          reason: '脏值 $dirty 的安全结果',
        );
      }
      expect(isPreferenceConfidenceThresholdOption(0.42), isFalse);
    });

    test('过期时长三档 30 / 90 / 180 天，默认 90；脏值一律回默认', () {
      expect(kPreferenceCandidateTtlDayOptions, <int>[30, 90, 180]);
      expect(kDefaultPreferenceCandidateTtlDays, 90);
      for (final days in kPreferenceCandidateTtlDayOptions) {
        expect(resolvePreferenceCandidateTtlDays(days), days);
      }
      for (final dirty in <int?>[null, 0, -30, 45, 1800]) {
        expect(
          resolvePreferenceCandidateTtlDays(dirty),
          kDefaultPreferenceCandidateTtlDays,
          reason: '脏值 $dirty 回退默认 90 天',
        );
      }
    });

    test('读写封装：缺省 / 脏值回退默认；只接受闭集；底层失败返回 false', () async {
      expect(readPreferenceConfidenceThreshold(null), 0.5);
      expect(readPreferenceCandidateTtlDays(null), 90);

      final prefs = MemorySettingsPrefs();
      expect(await writePreferenceConfidenceThreshold(prefs, 0.7), isTrue);
      expect(readPreferenceConfidenceThreshold(prefs), 0.7);
      expect(
        await writePreferenceConfidenceThreshold(prefs, 0.42),
        isFalse,
        reason: '闭集外拒绝，不猜',
      );
      expect(readPreferenceConfidenceThreshold(prefs), 0.7);

      expect(await writePreferenceCandidateTtlDays(prefs, 30), isTrue);
      expect(readPreferenceCandidateTtlDays(prefs), 30);
      expect(
        await writePreferenceCandidateTtlDays(prefs, 45),
        isFalse,
        reason: '闭集外拒绝，不猜',
      );
      expect(readPreferenceCandidateTtlDays(prefs), 30);

      // 手改脏值（不经写封装）→ 读侧回退默认，不崩。
      final dirty = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.prefConfidenceThreshold: 'abc',
        SettingsPrefKeys.prefCandidateTtlDays: 45,
      });
      expect(readPreferenceConfidenceThreshold(dirty), 0.5);
      expect(readPreferenceCandidateTtlDays(dirty), 90);

      // 底层写失败 → false（OV-2：不假报成功），读侧保持默认。
      final failing = _ThrowingSettingsPrefs();
      expect(await writePreferenceConfidenceThreshold(failing, 0.3), isFalse);
      expect(await writePreferenceCandidateTtlDays(failing, 180), isFalse);
      expect(readPreferenceConfidenceThreshold(failing), 0.5);
      expect(readPreferenceCandidateTtlDays(failing), 90);
    });
  });

  // ── 设置页三行（工单 §5 步骤 13 ①②③④⑤）────────────────────────────
  group('设置页「对话」组三行', () {
    testWidgets('①④ 三行在既有五行之后（八行按序）；默认 0.5 / 90 天；说明行不可点且写明范围', (tester) async {
      final session = await _storageSession(FakeRawStore());
      await _pumpSettings(tester, session);

      expect(_chatRows(tester).map((row) => row.title).toList(), <String>[
        '新开话题',
        '已归档的话题',
        '上下文窗口',
        '对话历史',
        '最近一次发送',
        '偏好可信度阈值',
        '候选提议过期时长',
        '不记模式说明',
      ], reason: 'PA-1B 在「对话」组既有五行后追加三行（组内 5 → 8 行）');

      expect(
        _chatRow(tester, '偏好可信度阈值').valueText,
        '0.5',
        reason: '阈值默认档 0.5（Q1 / Q7）',
      );
      expect(
        _chatRow(tester, '偏好可信度阈值').onTap,
        isNotNull,
        reason: '阈值行可点开三档弹层',
      );
      expect(
        _chatRow(tester, '候选提议过期时长').valueText,
        '90 天',
        reason: '过期时长默认 90 天（裁决 6）',
      );
      expect(
        _chatRow(tester, '候选提议过期时长').onTap,
        isNotNull,
        reason: '过期时长行可点开三档弹层',
      );

      final noteRow = _chatRow(tester, '不记模式说明');
      expect(noteRow.onTap, isNull, reason: '说明行是纯只读行（不设开关）');
      expect(noteRow.showChevron, isFalse, reason: '说明行无 chevron');
      final description = noteRow.description ?? '';
      for (final keyword in <String>[
        '不存记忆',
        '不进历史',
        '不进备份',
        '业务操作',
        '照常生效',
        '计入周摘要',
      ]) {
        expect(
          description,
          contains(keyword),
          reason: '说明行如实写明不记模式的范围（设计 1.3.5）：$keyword',
        );
      }
    });

    testWidgets('② 阈值三档：弹层三档俱全、默认 0.5；改 0.3 经轻偏好键持久化并重建读回', (tester) async {
      final session = await _storageSession(FakeRawStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('偏好可信度阈值'));
      await _pumpFrames(tester);
      for (final label in <String>['0.3', '0.5', '0.7']) {
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(label),
          ),
          findsOneWidget,
          reason: '弹层应列出档位 $label',
        );
      }

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('0.3'),
        ),
      );
      await _pumpFrames(tester);

      expect(find.textContaining('偏好可信度阈值已改为 0.3'), findsOneWidget);
      expect(_chatRow(tester, '偏好可信度阈值').valueText, '0.3');
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString(SettingsPrefKeys.prefConfidenceThreshold),
        '0.3',
        reason: '经 SettingsPrefKeys 键持久化（闭集字符串）',
      );

      // 模拟重启（全新 ProviderScope）→ 从 SharedPreferences 读回 0.3。
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await _pumpSettings(tester, session);
      expect(
        _chatRow(tester, '偏好可信度阈值').valueText,
        '0.3',
        reason: '重建容器后从轻偏好读回 0.3',
      );
    });

    testWidgets('③ 过期时长三档：弹层 30 / 90 / 180 天、默认 90；改 180 持久化并重建读回', (
      tester,
    ) async {
      final session = await _storageSession(FakeRawStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('候选提议过期时长'));
      await _pumpFrames(tester);
      for (final label in <String>['30 天', '90 天', '180 天']) {
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(label),
          ),
          findsOneWidget,
          reason: '弹层应列出档位 $label',
        );
      }

      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('180 天'),
        ),
      );
      await _pumpFrames(tester);

      expect(find.textContaining('候选提议过期时长已改为 180 天'), findsOneWidget);
      expect(_chatRow(tester, '候选提议过期时长').valueText, '180 天');
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getInt(SettingsPrefKeys.prefCandidateTtlDays),
        180,
        reason: '经 SettingsPrefKeys 键持久化（int）',
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await _pumpSettings(tester, session);
      expect(
        _chatRow(tester, '候选提议过期时长').valueText,
        '180 天',
        reason: '重建容器后从轻偏好读回 180',
      );
    });

    testWidgets('②③ 选中当前档 / 取消弹层 → 不写轻偏好、无反馈（幂等）', (tester) async {
      final session = await _storageSession(FakeRawStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('偏好可信度阈值'));
      await _pumpFrames(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('0.5'),
        ),
      );
      await _pumpFrames(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.textContaining('偏好可信度阈值已改为'),
        findsNothing,
        reason: '选中当前档不重复写、不提示',
      );

      await tester.tap(find.text('候选提议过期时长'));
      await _pumpFrames(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('取消'),
        ),
      );
      await _pumpFrames(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('候选提议过期时长已改为'), findsNothing);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(SettingsPrefKeys.prefConfidenceThreshold), isNull);
      expect(prefs.getInt(SettingsPrefKeys.prefCandidateTtlDays), isNull);
      expect(_chatRow(tester, '偏好可信度阈值').valueText, '0.5');
      expect(_chatRow(tester, '候选提议过期时长').valueText, '90 天');
    });

    testWidgets('⑤ 两新键脏值（手改）时页面回退默认档、不崩（不显示读取失败）', (tester) async {
      final dirty = MemorySettingsPrefs(<String, Object>{
        SettingsPrefKeys.prefConfidenceThreshold: '0.42',
        SettingsPrefKeys.prefCandidateTtlDays: 45,
      });
      final session = await _storageSession(FakeRawStore());
      await _pumpSettings(tester, session, prefs: dirty);

      expect(find.textContaining('设置读取失败'), findsNothing, reason: '脏值轻偏好不拖垮整页');
      expect(
        _chatRow(tester, '偏好可信度阈值').valueText,
        '0.5',
        reason: '脏值 0.42 → 回默认 0.5',
      );
      expect(
        _chatRow(tester, '候选提议过期时长').valueText,
        '90 天',
        reason: '脏值 45 → 回默认 90 天',
      );
    });
  });

  // ── 档位真实生效（工单 §5 步骤 13 ⑦，评审 P3③）───────────────────────
  group('档位真实生效（设置写入 → 对话链）', () {
    test(
      '⑦ 过期时长：写 30 天档 → 规则路提议 now + 30 天；改 180 天档 → 新提议 now + 180 天',
      () async {
        final raw = FakeRawStore();
        final session = await _storageSession(raw);
        final llm = ScriptedLlmClient(
          responses: <List<LlmEvent>>[
            <LlmEvent>[const TextDelta('好的。'), const Done()],
            <LlmEvent>[const TextDelta('好的。'), const Done()],
          ],
        );
        final container = _container(session, llm);
        addTearDown(container.dispose);
        await container.read(settingsProvider.future);
        expect(
          container.read(settingsProvider).value?.candidateTtlDays,
          90,
          reason: '未设置时默认档 90 天',
        );

        // 经设置控制器写 30 天档（= 设置页「候选提议过期时长」行的写通道）。
        await container.read(settingsProvider.notifier).setCandidateTtlDays(30);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(SettingsPrefKeys.prefCandidateTtlDays), 30);
        expect(container.read(settingsProvider).value?.candidateTtlDays, 30);

        final chat = container.read(chatControllerProvider.notifier);
        chat.send('我不吃香菜');
        await _settleUntilAsync(
          () async => (await session.service.preferenceStore.loadState())
              .items
              .isNotEmpty,
        );
        await _settle();
        final first =
            (await session.service.preferenceStore.loadState()).items.single;
        expect(first.source, 'correction');
        expect(first.confidence, 0.5, reason: '候选可信度固定 0.5（裁决 10②）');
        _expectExpiresInDays(first.expiresAt, 30);

        // 确认第一条（腾出 pending 位）→ 改 180 天档 → 新提议按新档过期。
        await container.read(preferenceControllerProvider).confirm(first);
        await container
            .read(settingsProvider.notifier)
            .setCandidateTtlDays(180);
        chat.send('以后别在我睡觉时打电话');
        await _settleUntilAsync(
          () async =>
              (await session.service.preferenceStore.loadState())
                  .items
                  .length ==
              2,
        );
        await _settle();
        final second = (await session.service.preferenceStore.loadState()).items
            .firstWhere((item) => item.id != first.id);
        _expectExpiresInDays(second.expiresAt, 180);
      },
    );

    test('⑦ 阈值：0.5 档放行 conf=0.5 的已生效偏好；切 0.7 档后不进发送上下文，回 0.3 档又进', () async {
      final raw = FakeRawStore();
      final session = await _storageSession(raw);
      await _seedActivePreferenceAtHalfConfidence(raw);
      final llm = ScriptedLlmClient(
        responses: <List<LlmEvent>>[
          <LlmEvent>[const TextDelta('好的。'), const Done()],
          <LlmEvent>[const TextDelta('好的。'), const Done()],
          <LlmEvent>[const TextDelta('好的。'), const Done()],
        ],
      );
      final container = _container(session, llm);
      addTearDown(container.dispose);
      await container.read(settingsProvider.future);
      expect(
        container.read(settingsProvider).value?.prefConfidenceThreshold,
        '0.5',
        reason: '未设置时默认档 0.5',
      );

      final chat = container.read(chatControllerProvider.notifier);
      const question = '空调温度一般设多少合适';

      // 默认档 0.5：conf 恰在阈值（≥ 通过）→ 进上下文。
      chat.send(question);
      await _settleUntil(() => llm.requests.isNotEmpty);
      await _settle();
      expect(
        _memorySection(llm.requests[0]),
        contains('空调温度'),
        reason: 'conf=0.5 在 0.5 档通过过滤并命中主题 → 进上下文',
      );

      // 切 0.7 档：conf=0.5 < 0.7 → 同一偏好不再进上下文。
      await container
          .read(settingsProvider.notifier)
          .setPrefConfidenceThreshold(0.7);
      expect(
        (await SharedPreferences.getInstance()).getString(
          SettingsPrefKeys.prefConfidenceThreshold,
        ),
        '0.7',
      );
      chat.send(question);
      await _settleUntil(() => llm.requests.length >= 2);
      await _settle();
      expect(
        _memorySection(llm.requests[1]),
        isNot(contains('空调温度')),
        reason: '0.7 档下 conf=0.5 的偏好被过滤（过滤线随档移动）',
      );

      // 切回 0.3 档：过滤线降到 0.3 → 又进上下文。
      await container
          .read(settingsProvider.notifier)
          .setPrefConfidenceThreshold(0.3);
      chat.send(question);
      await _settleUntil(() => llm.requests.length >= 3);
      await _settle();
      expect(
        _memorySection(llm.requests[2]),
        contains('空调温度'),
        reason: '0.3 档下同一条偏好重新进上下文',
      );
    });
  });
}

/// 写操作一律抛错的轻偏好替身（OV-2：写失败返回 false，不假报成功）。
class _ThrowingSettingsPrefs extends SettingsPrefs {
  @override
  String? getString(String key) => null;

  @override
  bool? getBool(String key) => null;

  @override
  int? getInt(String key) => null;

  @override
  Future<void> setString(String key, String value) async {
    throw StateError('模拟轻偏好写失败');
  }

  @override
  Future<void> setBool(String key, bool value) async {
    throw StateError('模拟轻偏好写失败');
  }

  @override
  Future<void> setInt(String key, int value) async {
    throw StateError('模拟轻偏好写失败');
  }
}
