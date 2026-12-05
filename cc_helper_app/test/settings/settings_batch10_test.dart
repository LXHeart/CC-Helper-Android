// ============================================================================
// test/settings/settings_batch10_test.dart —— 批 10 S10-6 设置批回归
// ----------------------------------------------------------------------------
// 覆盖（每条一个 group，编号对应梳理报告发现）：
//   · **B07-2** 身高 / 目标体重走共享闭集校验（与 `weight.settings` 同源同错）：
//     设置页拒绝 300 厘米 / 123.4 厘米 / 0.5 公斤 / 600 公斤，文案与工具同句；
//   · **B07-3** 隐私与关于组补齐语音 / 笔记 / 桌面小组件披露；本机数据声明
//     点名笔记与习惯；
//   · **B07-4 / S05-8** 清空全部确认框写明「设置与偏好」保留（AD-014）；
//   · **S04-6** 导出说明补「不含对话历史」（行描述 + 通道 sheet）；
//   · **C09-1** 读取失败态可达（存储降级 → 「设置读取失败」+ 重试）；
//   · **S01-1** 强确认对话框按 B 排版（标题 h3 字号 / 700、正文 bodySmall、不可逆行 --danger）。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart'
    show storageSessionProvider;
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/core_logic/weight/weight_settings_rules.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart'
    show SettingsRow, showStrongConfirm;
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/raw_store.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

Future<StorageSession> _buildSession(RawStore store) async {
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

/// 让整页八分组一次全渲染（默认 600 高只露头两组；批 10 新增五行后需更高）。
void _bigViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 3600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _pumpSettings(WidgetTester tester, StorageSession session) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: const MaterialApp(home: SettingsPage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  // =========================================================================
  group('B07-2 · 身高走共享闭集校验（与 weight.settings 同源同错）', () {
    test('共享函数边界（全项目唯一判据）：50–250 整数厘米', () {
      expect(weightValidateHeightCm(50)['ok'], isTrue);
      expect(weightValidateHeightCm(250)['ok'], isTrue);
      expect(weightValidateHeightCm(170)['ok'], isTrue);
      // ⚠️ 元素含 null → 列表类型必须是 `Object?`（共享函数收 `Object?`，
      //   测的正是「null 也要被拒」这一契约）。
      for (final bad in <Object?>[49, 251, 0.5, 123.4, 300, null]) {
        final check = weightValidateHeightCm(bad);
        expect(check['ok'], isFalse, reason: '$bad 应被拒');
        expect(check['error'], weightSettingsHeightError, reason: '失败文案与工具同句');
      }
    });

    testWidgets('设置页：300 厘米被拒，提示文案与工具同源；合法值落库', (tester) async {
      _bigViewport(tester);
      final store = FakeRawStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);

      Future<void> enterHeight(String text) async {
        // ⚠️ 行标题与对话框标题同为「身高」→ 先点**行**（SettingsRow 祖先），
        //   再从对话框范围内的「保存」提交（避免 find.text 命中多处）。
        await tester.tap(
          find.ancestor(
            of: find.text('身高'),
            matching: find.byType(SettingsRow),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), text);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('保存'),
          ),
        );
        await tester.pumpAndSettle();
      }

      await enterHeight('300');
      expect(
        find.text(weightSettingsHeightError),
        findsOneWidget,
        reason: '越界拒绝且文案与 weight.settings 同句',
      );
      // 未落库：weightSettings 里没有身高。
      final envelope = store.disk[StorageKeys.main];
      expect(
        envelope is String ? envelope.contains('"heightCm"') : false,
        isFalse,
        reason: '被拒绝的值不落库',
      );

      await enterHeight('170');
      final saved = store.disk[StorageKeys.main]! as String;
      expect(saved.contains('"heightCm":170'), isTrue, reason: '合法身高落库');
    });

    testWidgets('设置页：123.4 厘米（非整数）被拒', (tester) async {
      _bigViewport(tester);
      final session = await _buildSession(FakeRawStore());
      await _pumpSettings(tester, session);

      await tester.tap(
        find.ancestor(of: find.text('身高'), matching: find.byType(SettingsRow)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '123.4');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('保存'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(weightSettingsHeightError), findsOneWidget);
    });
  });

  group('B07-2 · 目标体重走共享闭集校验', () {
    test('共享函数边界：10.0–500.0 公斤闭集', () {
      expect(weightValidateTargetKg(10)['ok'], isTrue);
      expect(weightValidateTargetKg(500)['ok'], isTrue);
      // ⚠️ 同上：含 null → `<Object?>`（共享函数收 `Object?`）。
      for (final bad in <Object?>[9.9, 500.1, 0.5, 600, null]) {
        final check = weightValidateTargetKg(bad);
        expect(check['ok'], isFalse, reason: '$bad 应被拒');
        expect(check['error'], weightSettingsTargetWeightError);
      }
    });

    testWidgets('设置页：600 公斤被拒（提示与工具同句）；67.5 落库', (tester) async {
      _bigViewport(tester);
      final store = FakeRawStore();
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);

      Future<void> enterTarget(String text) async {
        // ⚠️ 行标题与对话框标题同为「目标体重」→ 点行 + 对话框内「保存」。
        await tester.tap(
          find.ancestor(
            of: find.text('目标体重'),
            matching: find.byType(SettingsRow),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), text);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('保存'),
          ),
        );
        await tester.pumpAndSettle();
      }

      await enterTarget('600');
      expect(find.text(weightSettingsTargetWeightError), findsOneWidget);

      await enterTarget('67.5');
      final saved = store.disk[StorageKeys.main]! as String;
      expect(
        saved.contains('"targetWeightG":67500'),
        isTrue,
        reason: '67.5 公斤 → 67500 克（沿既有 0.1kg 粒度存储口径）',
      );
    });
  });

  // =========================================================================
  group('B07-3 · 隐私与关于组补语音 / 笔记 / 小组件披露', () {
    testWidgets('四类出网口径行都在；本机数据声明点名笔记与习惯', (tester) async {
      _bigViewport(tester);
      final session = await _buildSession(FakeRawStore());
      await _pumpSettings(tester, session);

      // 语音（音频出网）。
      expect(find.text('语音出网口径'), findsOneWidget);
      expect(find.textContaining('录音会上传到你配置的语音识别服务'), findsOneWidget);
      expect(find.textContaining('不承诺离线识别'), findsOneWidget);

      // 笔记（AD-024：默认本地、明确请求才出网、首次说明）。
      expect(find.text('笔记出网口径'), findsOneWidget);
      expect(find.textContaining('已存笔记默认只在本机'), findsOneWidget);
      expect(find.textContaining('明确要求「按笔记回答」'), findsOneWidget);

      // 附件图片、PDF 页图与文档正文也会随当次问题发往服务商。
      expect(find.text('对话出网口径'), findsOneWidget);
      expect(
        find.textContaining('当次附上的照片、PDF 页面图和文档正文也会随问题发送'),
        findsOneWidget,
      );

      // 桌面小组件 / 通知可见性（本机投影、不含密钥与笔记正文）。
      expect(find.text('桌面小组件与通知可见性'), findsOneWidget);
      expect(find.textContaining('锁屏与桌面上别人可能看到'), findsOneWidget);
      expect(find.textContaining('不含模型密钥与笔记正文'), findsOneWidget);

      // 本机数据声明点名六类（笔记 / 习惯不再漏）。
      expect(
        find.textContaining('物品、记账、待办、体重、笔记、习惯等业务数据只存在这台设备上'),
        findsOneWidget,
      );
      // ⚠️ 批 10 安全审查 §3：文案必须**如实**说明系统备份可能包含业务数据
      //   （原来写死的「不自动上传、不做云同步」与 allowBackup=true 矛盾）。
      expect(
        find.textContaining('系统的自动备份（云备份 / 设备迁移）可能包含这些业务数据'),
        findsOneWidget,
        reason: '不得再用「不做云同步」掩盖系统备份带走的可能',
      );
      expect(
        find.textContaining('取决于你的系统备份设置'),
        findsOneWidget,
        reason: '交由用户的系统备份设置决定，并给关闭路径',
      );
      expect(
        find.textContaining('系统设置 → 系统 → 备份'),
        findsOneWidget,
        reason: '给可执行的关闭路径',
      );
      // 反向断言：旧的绝对化口径不得再出现（不实披露回归门）。
      expect(
        find.textContaining('不自动上传、不做云同步'),
        findsNothing,
        reason: '原句与 allowBackup 实况矛盾（OV-3/OV-6）',
      );
      expect(find.textContaining('模型密钥不在备份范围内'), findsOneWidget);
    });
  });

  // =========================================================================
  group('B07-4 / S05-8 · 清空全部确认写明保留用户偏好（AD-014）', () {
    testWidgets('强确认含「设置与偏好」保留行', (tester) async {
      _bigViewport(tester);
      final session = await _buildSession(FakeRawStore());
      await _pumpSettings(tester, session);

      await tester.tap(find.text('清空全部数据'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('不会被清掉：设置与偏好（显示单位、临期阈值、免打扰、各开关）'),
        findsOneWidget,
        reason: 'AD-014：清数据但保留偏好，范围必须写明',
      );
      // 原有两条「不会清掉」仍在（应用本身 + 对话历史），且保留指路句
      //（对话历史不随清空全部清除 → 写明去本页「数据」组单独清）。
      expect(
        find.textContaining('应用本身与对话历史（对话历史要单独在本页「数据」组的「清空对话历史」里清）'),
        findsOneWidget,
      );
      expect(find.textContaining('此操作不可撤销'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
    });
  });

  // =========================================================================
  group('S04-6 · 导出说明补「不含对话历史」', () {
    testWidgets('行描述与通道 sheet 都写明不含密钥与对话历史', (tester) async {
      _bigViewport(tester);
      final session = await _buildSession(FakeRawStore());
      await _pumpSettings(tester, session);

      expect(
        find.textContaining('不含密钥与对话历史'),
        findsOneWidget,
        reason: '设计规格 §3.2：App 备份不含 key / 对话历史',
      );

      await tester.tap(find.text('导出 App 备份'));
      await tester.pumpAndSettle();
      expect(find.text('备份要放到哪儿？'), findsOneWidget);
      expect(
        find.textContaining('备份是 JSON 文本，含六类业务数据、个人记忆与偏好；不含密钥与对话历史'),
        findsOneWidget,
        reason: '通道 sheet 说明同口径',
      );
      // 收尾：关掉 sheet（取消通道 = 什么都不做）。
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    });
  });

  // =========================================================================
  group('C09-1 · 读取失败态可达（不再伪装默认值）', () {
    testWidgets('存储读不出来 → 「设置读取失败」+ 重试可见，八分组不渲染', (tester) async {
      _bigViewport(tester);
      // 主键读抛 ioError → session.load 落非 ok/empty → weightProfile 读失败
      //（_load 全链任一失败即 catch → loadError）。
      final store = FakeRawStore();
      store.failReadKeys.add(StorageKeys.main);
      final session = await _buildSession(store);
      await _pumpSettings(tester, session);

      expect(
        find.text('设置读取失败，请重试'),
        findsOneWidget,
        reason: 'C09-1：loadError 非空 → 失败态（OV-3 读不出来就说读不出来）',
      );
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('智能助手'), findsNothing, reason: '不渲染八分组的默认值假象');
      expect(find.text('AI 服务'), findsNothing);
    });
  });

  // =========================================================================
  group('S01-1 · 强确认按 §2.5 排版', () {
    testWidgets('标题 h3/700；范围 bodySmall；「不可撤销」行 --danger', (tester) async {
      _bigViewport(tester);
      late bool confirmed;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () async {
                confirmed = await showStrongConfirm(
                  context,
                  title: '要清空记账吗？',
                  scopeLines: const <String>[
                    '会被清掉：全部记账记录。',
                    '不会被清掉：物品、待办与密钥。',
                    '此操作不可撤销。',
                  ],
                  confirmLabel: '清空记账',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      // 对话框标题采用 h3 字号与 700 标题字重。
      final titleWidget = tester.widget<Text>(find.text('要清空记账吗？'));
      final titleStyle = titleWidget.style!;
      expect(titleStyle.fontSize, AppFontScale.h3.size);
      expect(titleStyle.fontWeight, FontWeight.w700);

      final tokens = AppTokens.of(
        Theme.of(tester.element(find.text('要清空记账吗？'))).brightness,
      );

      // 范围正文 bodySmall；普通范围行 `text-sub`。
      final normal = tester.widget<Text>(find.text('会被清掉：全部记账记录。'));
      expect(normal.style!.fontSize, AppFontScale.bodySmall.size);
      expect(normal.style!.color, tokens.color('text-sub'));

      // 不可逆行 --danger（默认按关键字识别，调用方无需改）。
      final irreversible = tester.widget<Text>(find.text('此操作不可撤销。'));
      expect(
        irreversible.style!.color,
        tokens.color('danger'),
        reason: '§2.5「此操作不可撤销」行内 --danger',
      );
      expect(irreversible.style!.fontWeight, FontWeight.w600);

      // 危险钮保持 OutlinedButton 类型与 B 色调填充，最小高 50；取消热区 ≥44。
      final dangerButton = find.widgetWithText(OutlinedButton, '清空记账');
      expect(dangerButton, findsOneWidget);
      final dangerStyle = tester.widget<OutlinedButton>(dangerButton).style!;
      expect(
        dangerStyle.backgroundColor?.resolve(const <WidgetState>{}),
        tokens.color('danger-bg'),
        reason: '方向 B 危险钮使用 danger-bg 色调填充',
      );
      expect(
        dangerStyle.side?.resolve(const <WidgetState>{}),
        BorderSide.none,
        reason: '危险钮无描边，同时保留 OutlinedButton 类型',
      );
      expect(tester.getSize(dangerButton).height, greaterThanOrEqualTo(50));
      expect(
        tester.getSize(find.widgetWithText(TextButton, '取消')).height,
        greaterThanOrEqualTo(44),
      );

      // 取消 → 不执行。
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(confirmed, isFalse);
    });

    testWidgets('显式 irreversibleLines 优先（可标任意行）', (tester) async {
      _bigViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => showStrongConfirm(
                context,
                title: '自定义',
                scopeLines: const <String>['第一行（不可撤销）', '第二行'],
                confirmLabel: '执行',
                irreversibleLines: const <int>{1},
              ),
              child: const Text('open2'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open2'));
      await tester.pumpAndSettle();

      final tokens = AppTokens.of(
        Theme.of(tester.element(find.text('自定义'))).brightness,
      );
      expect(
        tester.widget<Text>(find.text('第一行（不可撤销）')).style!.color,
        tokens.color('text-sub'),
        reason: '显式给了行号 → 关键字自动识别不覆盖调用方意图',
      );
      expect(
        tester.widget<Text>(find.text('第二行')).style!.color,
        tokens.color('danger'),
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
    });
  });
}
