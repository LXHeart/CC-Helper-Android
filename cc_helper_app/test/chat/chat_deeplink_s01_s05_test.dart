// ============================================================================
// test/chat/chat_deeplink_s01_s05_test.dart —— S05-1 / S01-2 行为断言
// ----------------------------------------------------------------------------
// 依据：QA 批 10 复核——两处「改了实现但零断言」的补钉。
//
//   · **S05-1**（chat_page.dart `_moduleOf`）：notes / habits 卡的「查看」
//     必须**直达该条详情**（ModuleDetailPage，module + id 正确），不是落
//     数据中心首页。批 9 前 `_moduleOf` 只认四模块 → 两个新域一律回首页。
//   · **S01-2**（chat_page.dart 页面外壳）：对话页**不再有顶栏**（品牌字与
//     数据中心 / 设置 / 「更多」入口整体移除）——原来由 AppBar 写入的状态栏
//     样式改由包住 Scaffold 的 `AnnotatedRegion<SystemUiOverlayStyle>` 接管
//     （浅色主题暗字 / 深色主题亮字、背景透明、不碰系统导航栏颜色）。
//
// 【口径】只断言可观察事实（落哪个页面 / 哪个条 id / 文本样式 / 状态栏样式），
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
import 'package:cc_helper_app/chat/chat_page.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart'
    show DataCenterModule;
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';
import '../support/mocks.dart';
import '../support/scripted_chat_models.dart';

/// 发一条用户消息并等工具流跑完。
Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('chat-input')), text);
  await tester.pumpAndSettle();
  await tester.testTextInput.receiveAction(TextInputAction.send);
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
          scriptedChatModels,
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
          scriptedChatModels,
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
    final input = find.byKey(const Key('chat-input'));
    await tester.enterText(input, '明天继续');
    await tester.pumpAndSettle();
    // 在 Android 上收起键盘仍可能保留编辑焦点。
    tester.testTextInput.hide();
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    expect(
      tester.getTopLeft(find.text('目标')).dy,
      tester.getTopLeft(find.text('创建日')).dy,
    );
    expect(find.text('名称'), findsNothing);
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
    expect(find.byTooltip('返回'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, '明天继续');
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(input);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
  });

  /// S01-2（页面外壳改版）：对话页无顶栏 + 状态栏样式由对话页自己接管。
  ///
  /// 顶栏移除后，原来由 AppBar 内 `AnnotatedRegion` 写入的状态栏样式没有着落
  /// （全应用此前只有 AppBar 在写）→ 必须由包住 Scaffold 的
  /// `AnnotatedRegion<SystemUiOverlayStyle>` 接管，且**只复刻状态栏四字段**：
  /// 整份套用 `SystemUiOverlayStyle.light / dark` 会带上
  /// `systemNavigationBarColor`，改动系统导航栏颜色。
  testWidgets('S01-2：对话页无 AppBar；状态栏样式随主题且不改系统导航栏', (tester) async {
    const cases = <(AppTokenSet, Brightness)>[
      (AppTokens.light, Brightness.dark),
      (AppTokens.dark, Brightness.light),
    ];
    for (final (AppTokenSet tokens, Brightness iconBrightness) in cases) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            llmClientProvider.overrideWithValue(ScriptedLlmClient()),
            scriptedChatModels,
            keyStoreProvider.overrideWithValue(FakeKeyStore('sk-test')),
          ],
          child: MaterialApp(theme: buildTheme(tokens), home: const ChatPage()),
        ),
      );
      await tester.pumpAndSettle();

      // ① 无顶栏：品牌字与数据中心 / 设置 / 「更多」三个入口都不在了。
      expect(find.byType(AppBar), findsNothing, reason: '对话页不再有 AppBar');
      expect(find.text('CC'), findsNothing, reason: '品牌字随顶栏移除');
      for (final tooltip in <String>['数据中心', '设置', '更多']) {
        expect(find.byTooltip(tooltip), findsNothing);
      }
      expect(find.byIcon(Icons.more_vert), findsNothing);

      // ② 状态栏样式：取对话页 build 出来的那一层 AnnotatedRegion（后代，不是祖先）。
      final regionFinder = find
          .descendant(
            of: find.byType(ChatPage),
            matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
          )
          .first;
      final style = tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(regionFinder)
          .value;
      expect(style.statusBarColor, Colors.transparent, reason: 'bg 铺到状态栏后面');
      expect(
        style.statusBarIconBrightness,
        iconBrightness,
        reason: 'Android：浅色主题暗字 / 深色主题亮字',
      );
      expect(
        style.statusBarBrightness,
        iconBrightness == Brightness.dark ? Brightness.light : Brightness.dark,
        reason: 'iOS 口径相反（浅色主题 = 亮的状态栏）',
      );
      expect(
        style.systemNavigationBarColor,
        isNull,
        reason: '不套用 .light / .dark 常量（它们带导航栏颜色）',
      );
      expect(style.systemNavigationBarIconBrightness, isNull);
      expect(style.systemNavigationBarDividerColor, isNull);
    }
  });
}
