// ============================================================================
// test/chat/chat_deeplink_s01_s05_test.dart —— S05-1 / S01-2 行为断言
// ----------------------------------------------------------------------------
// 依据：QA 批 10 复核——两处「改了实现但零断言」的补钉。
//
//   · **S05-1**（chat_page.dart `_moduleOf`）：notes / habits 卡的「查看」
//     必须**直达该条详情**（ModuleDetailPage，module + id 正确），不是落
//     数据中心首页。批 9 前 `_moduleOf` 只认四模块 → 两个新域一律回首页。
//   · **S01-2**（chat_page.dart `_buildAppBar`）：品牌字走衬线
//     （`fontFamily:'serif'` + `fontFamilyFallback: AppFontScale.serifStack`），
//     顶栏补下缘 1dp `--line`（design-spec §2.1）——与 SettingsPageTitle /
//     DataCenterAppBar 同写法。
//
// 【口径】只断言可观察事实（落哪个页面 / 哪个条 id / 文本样式），
//        不锁私有方法名。
// ============================================================================

import 'package:cc_helper_app/agent/commands/habit_commands.dart';
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart'
    show DataCenterModule;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 发一条用户消息并等工具流跑完。
Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('chat-input')), text);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('chat-send-button')));
  await tester.pumpAndSettle();
}

/// 当前栈顶的 ModuleDetailPage（无 → null）。
ModuleDetailPage? _detailOnTop(WidgetTester tester) {
  final found = find.byType(ModuleDetailPage);
  if (found.evaluate().isEmpty) return null;
  return tester.widget<ModuleDetailPage>(found.last);
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  /// notes 域：笔记写库后由 mock LLM 出 notes.add 结果卡 → 点「查看」。
  testWidgets('S05-1：notes 卡「查看」→ 直达该条 ModuleDetailPage（非首页）', (tester) async {
    // ⚠️ 只让**工具路径**建这条笔记（不预播种）：卡片 id 与库内唯一那条一一对应，
    //   否则「查看」落到哪一条不确定，断言就失去意义。
    final notesCommands = NotesCommands(NotesStore(rawStore: FakeRawStore()));

    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('c1', 'notes.add', <String, Object>{
          'title': '购物清单',
          'body': '牛奶、鸡蛋',
        }),
        <LlmEvent>[const TextDelta('记好了'), const Done()],
      ],
    );
    final services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: InMemoryExpiryRepository(),
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
      notesCommands: notesCommands,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          toolServicesProvider.overrideWithValue(services),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();
    await _send(tester, '记一条笔记：购物清单 牛奶鸡蛋');

    // 库内唯一那条（工具路径落的）——「查看」必须指向它。
    final listed = await notesCommands.store.loadState();
    expect(listed.notes, hasLength(1), reason: '前提：工具路径只落一条笔记');
    final expectedId = listed.notes.single.id;

    // 结果卡在 → 点「查看」。
    final viewAction = find.byKey(const Key('card-action-view'));
    expect(viewAction, findsOneWidget, reason: 'notes 卡应有「查看」动作');
    await tester.tap(viewAction);
    await tester.pumpAndSettle();

    final detail = _detailOnTop(tester);
    expect(
      detail,
      isNotNull,
      reason: 'S05-1：**必须落 ModuleDetailPage**，不是数据中心首页',
    );
    expect(
      detail!.module,
      DataCenterModule.notes,
      reason: '模块 = notes（不是首页 / 其它域）',
    );
    expect(
      detail.id,
      expectedId,
      reason: 'S05-1：深链直达**该条**（id 与库内唯一笔记一致，不是首页也不是别的条）',
    );
  });

  /// habits 域：同路径。
  testWidgets('S05-1：habits 卡「查看」→ 直达该条 ModuleDetailPage（非首页）', (tester) async {
    final habitsCommands = HabitsCommands(
      HabitsStore(rawStore: FakeRawStore()),
    );
    final llm = ScriptedLlmClient(
      responses: <List<LlmEvent>>[
        toolCallEvents('c1', 'habit.add', <String, Object>{'name': '跑步'}),
        <LlmEvent>[const TextDelta('加好了'), const Done()],
      ],
    );
    final services = ToolServices(
      ledger: InMemoryLedgerRepository(),
      expiry: InMemoryExpiryRepository(),
      todo: InMemoryTodoRepository(),
      weight: InMemoryWeightRepository(),
      kit: const TransitionalKitService(),
      habitsCommands: habitsCommands,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          llmClientProvider.overrideWithValue(llm),
          keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          toolServicesProvider.overrideWithValue(services),
        ],
        child: const CcHelperApp(),
      ),
    );
    await tester.pumpAndSettle();
    await _send(tester, '我要养成跑步的习惯');

    final viewAction = find.byKey(const Key('card-action-view'));
    expect(viewAction, findsOneWidget, reason: 'habits 卡应有「查看」动作');
    await tester.tap(viewAction);
    await tester.pumpAndSettle();

    final detail = _detailOnTop(tester);
    expect(
      detail,
      isNotNull,
      reason: 'S05-1：**必须落 ModuleDetailPage**，不是数据中心首页',
    );
    expect(detail!.module, DataCenterModule.habits, reason: '模块 = habits');
    expect(detail.id, isNotEmpty, reason: 'S05-1：深链带业务 id（直达该条，非首页）');
  });

  /// S01-2：品牌字衬线 + 顶栏下缘线。
  testWidgets(
    'S01-2：AppBar 品牌字 fontFamily=serif（含 serifStack 兜底）+ 下缘 1dp line',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: const CcHelperApp(),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 120));
      }

      // ① 品牌字样式：fontFamily 非 null（serif）+ fallback = AppFontScale.serifStack。
      final brand = tester.widget<Text>(find.text('CC Helper'));
      expect(
        brand.style?.fontFamily,
        'serif',
        reason: 'S01-2：品牌字必须走衬线（与 SettingsPageTitle/DataCenterAppBar 同写法）',
      );
      expect(
        brand.style?.fontFamilyFallback,
        AppFontScale.serifStack,
        reason: 'S01-2：serifStack 兜底（跨平台衬线族）',
      );

      // ② 顶栏下缘线：AppBar.bottom 存在且高 1dp。
      final appBar = tester.widget<AppBar>(find.byType(AppBar).first);
      expect(
        appBar.bottom,
        isNotNull,
        reason: 'S01-2：顶栏补下缘 1dp --line（design-spec §2.1）',
      );
      expect(appBar.bottom!.preferredSize.height, 1, reason: '下缘线高 1dp');
    },
  );
}
