// ============================================================================
// test/settings/settings_row_hitarea_test.dart —— OBS-B4-01 **设置行全行热区**
// ----------------------------------------------------------------------------
// 依据：docs/testing/cycles/2026-11-23-batch4/README.md §二 OBS-B4-01
//       （设置行「上半非热区 / 热区偏下」观察项：主题行 / 界面语言行 /
//        显示单位行多次复现「行上段点击无响应、值行区响应」）
//       + 批 5 派发简报 §三 任务 2（命中域**全行化**：整行含 padding 区可点；
//         不改变视觉；回归测试断言整行区域命中）。
//
// 【本用例钉的契约（行为级，不是镜像实现）】
//   ① **整行是一个点击目标**：行的**上沿**、**上下 padding 带**、
//      **左右 padding 带**、**下沿**都能触发该行的回调（tap 行上沿 → 回调触发）；
//   ② 命中域 = **行的整块矩形**（Material 标准 ListTile 式全行热区），
//      不是只有文字区；
//   ③ **展示行保持惰性**（没有 onTap 的行不许变成误触区）；
//   ④ **D-B3-05 不回归**：锚点提示仍渲染在触发行**下方**，且提示出现后
//      该行**仍是全行可点**；
//   ⑤ **方向 C 视觉契约**：行最小高 58dp、24dp 线性 leading 图标后接标题、
//      行内分隔线取 `line-2` 令牌并入下方行热区（有图标时从图标后起线）；
//      行标题 rowTitle 17/500、组标题弱化为卡内首行 bodySmall 14/600 `text-sub`。
//
// 【历史结论（2026-11-23 · client-storage-b5）】
//   旧版的独立中缝已在本轮改为归属下方行，分组圆角外残余仍由卡片 clip 保留；
//   行热区、反馈锚点和展示行惰性继续由本组行为测试锁定。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/secure_secret_store.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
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

/// 该点是否命中了目标行的 RenderBox（= 热区覆盖到这一行）。
bool _hits(RenderBox target, WidgetTester tester, Offset p) {
  final result = tester.hitTestOnBinding(p);
  var found = false;
  for (final entry in result.path) {
    if (entry.target == target) found = true;
  }
  return found;
}

/// Whether a point belongs to the card's visible rounded-rectangle surface.
bool _insideRoundedRect(Rect rect, Offset point, double radius) {
  final dx = point.dx < rect.left + radius
      ? rect.left + radius - point.dx
      : point.dx > rect.right - radius
      ? point.dx - (rect.right - radius)
      : 0.0;
  final dy = point.dy < rect.top + radius
      ? rect.top + radius - point.dy
      : point.dy > rect.bottom - radius
      ? point.dy - (rect.bottom - radius)
      : 0.0;
  return dx * dx + dy * dy < radius * radius;
}

/// 某一行（含它的热区）。
class _RowProbe {
  /// 构造探针。
  _RowProbe(this.finder, this.rect, this.renderBox);

  /// 行控件查找器。
  final Finder finder;

  /// 行的矩形（视觉行 = 热区）。
  final Rect rect;

  /// 行的 RenderBox（命中判定的锚）。
  final RenderBox renderBox;
}

/// 取某标题所在设置行的矩形与渲染对象。
_RowProbe _rowOf(WidgetTester tester, String title) {
  final text = find.text(title);
  expect(text.evaluate().isNotEmpty, isTrue, reason: '找得到「$title」');
  final row = find.ancestor(of: text, matching: find.byType(SettingsRow));
  expect(row.evaluate().length, 1, reason: '「$title」恰好属于一个设置行');
  return _RowProbe(
    row,
    tester.getRect(row),
    tester.renderObject<RenderBox>(row),
  );
}

void main() {
  /// 每次用例都重建设置页（`setDB` 是模块级状态 → 必须重置）。
  Future<void> pumpSettings(
    WidgetTester tester, {
    // ⚠️ P1-5 加「跨域联动」分组后整页约 4200 高，3400 已盖不住末组。
    // ⚠️ PA-2A 通知组新增「每日规划仪式」三行 → 末组再下移约 370，
    //   4600 盖不住「版本」行 → 提到 6000。
    Size size = const Size(900, 6000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    setDB(null);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final session = await _buildSession(FakeRawStore());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageSessionProvider.overrideWithValue(session),
          secureSecretStoreProvider.overrideWithValue(FakeSecureSecretStore()),
          themePrefsProvider.overrideWith((ref) async => MemoryThemePrefs()),
        ],
        child: const MaterialApp(home: SettingsPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }

  group('OBS-B4-01 设置行全行热区', () {
    testWidgets('窄屏两倍字号：图标保持 24dp，不覆盖文字且整行可点', (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: SettingsRow(
                title: '日常安排分组',
                description: '日常安排页使用此分组方式',
                valueText: '按模块分组',
                icon: 'calendar',
                onTap: () => taps++,
              ),
            ),
          ),
        ),
      );
      final row = _rowOf(tester, '日常安排分组');
      final leading = tester.getRect(
        find.byWidgetPredicate(
          (widget) => widget is LineIcon && widget.name == 'calendar',
        ),
      );
      expect(
        leading.size,
        const Size.square(24),
        reason: '图标画布不能被纵向布局的整行紧宽约束拉大',
      );
      final title = tester.getRect(find.text('日常安排分组'));
      final description = tester.getRect(find.text('日常安排页使用此分组方式'));
      final value = tester.getRect(find.text('按模块分组'));
      expect(leading.bottom, lessThanOrEqualTo(title.top));
      expect(title.bottom, lessThanOrEqualTo(description.top));
      expect(description.bottom, lessThanOrEqualTo(value.top));
      for (final rect in [leading, title, description, value]) {
        expect(rect.left, greaterThanOrEqualTo(row.rect.left));
        expect(rect.right, lessThanOrEqualTo(row.rect.right));
        expect(rect.bottom, lessThanOrEqualTo(row.rect.bottom));
      }
      await tester.tapAt(Offset(row.rect.center.dx, row.rect.top + 1));
      expect(taps, 1, reason: '纵向布局仍保留全行热区');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tap 行上沿 → 触发该行回调（整行是一个点击目标）', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '主题');
      final cardRect = tester.getRect(
        find.byKey(const ValueKey<String>('settings-group-card-显示')),
      );
      final radius = AppTokens.of(Brightness.light).radius('r-xl').x;

      // 行上沿的左侧 padding 带位于卡片真实圆角内部，避免点到 clip 外。
      var x = row.rect.left + 4;
      while (x < row.rect.right - 4 &&
          !_insideRoundedRect(cardRect, Offset(x, row.rect.top + 1), radius)) {
        x += 1;
      }
      expect(x, lessThan(row.rect.left + 60), reason: '点击点仍在左侧 padding 带');
      await tester.tapAt(Offset(x, row.rect.top + 1));
      await tester.pumpAndSettle();

      expect(
        find.byType(AlertDialog),
        findsOneWidget,
        reason: '点行上沿即触发「主题」行的回调（三档单选已开）',
      );
      expect(find.text('深色'), findsOneWidget);
      expect(find.text('浅色'), findsOneWidget);
    });

    testWidgets('整行可见热区都能命中（含上下左右 padding 带）', (tester) async {
      await pumpSettings(tester);
      // 「主题」是显示组首行；按整张卡片的 r-xl 圆角排除实际裁去的区域。
      final row = _rowOf(tester, '主题');
      final card = tester.getRect(
        find.byKey(const ValueKey<String>('settings-group-card-显示')),
      );
      final radius = AppTokens.of(Brightness.light).radius('r-xl').x;

      final misses = <String>[];
      for (var dy = 0.0; dy <= row.rect.height; dy += 4) {
        for (var dx = 0.0; dx <= row.rect.width; dx += 16) {
          final p = Offset(row.rect.left + dx, row.rect.top + dy);
          if (_insideRoundedRect(card, p, radius) &&
              !_hits(row.renderBox, tester, p)) {
            misses.add('(${dx.toStringAsFixed(0)}, ${dy.toStringAsFixed(0)})');
          }
        }
      }
      expect(
        misses,
        isEmpty,
        reason: '卡片可见行矩形（含边缘 padding 带）都应命中；未命中点：$misses',
      );
    });

    testWidgets('行下沿与左右 padding 带同样可点', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '身高');

      // 下沿、左右 padding 的点击点均在组内行的真实热区中。
      await tester.tapAt(Offset(row.rect.left + 200, row.rect.bottom - 1));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget, reason: '点行下沿触发「身高」行');
      await tester.tapAt(const Offset(1, 1));
      await tester.pumpAndSettle();

      await tester.tapAt(Offset(row.rect.left + 4, row.rect.center.dy));
      await tester.pumpAndSettle();
      expect(
        find.byType(AlertDialog),
        findsOneWidget,
        reason: '点行左侧 padding 带同样触发该行',
      );
      await tester.tapAt(const Offset(1, 1));
      await tester.pumpAndSettle();

      await tester.tapAt(Offset(row.rect.right - 4, row.rect.center.dy));
      await tester.pumpAndSettle();
      expect(
        find.byType(AlertDialog),
        findsOneWidget,
        reason: '点行右侧 padding 带同样触发该行',
      );
    });

    testWidgets('界面语言行：上沿可点（跨组行同款）', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '界面语言');

      await tester.tapAt(Offset(row.rect.left + 25, row.rect.top + 1));
      await tester.pumpAndSettle();

      expect(
        find.byType(AlertDialog),
        findsOneWidget,
        reason: '点「界面语言」行上沿即触发单选',
      );
    });

    testWidgets('展示行保持惰性（没有 onTap 的行不是误触区）', (tester) async {
      await pumpSettings(tester);
      // ⚠️ 「版本」行是**展示行**（无 onTap）→ 点它不该有任何反应。
      final row = _rowOf(tester, '版本');
      await tester.tapAt(Offset(row.rect.left + 25, row.rect.top + 1));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing, reason: '展示行不该弹出任何对话框');
      expect(find.text('深色'), findsNothing);
      expect(find.text('斤'), findsNothing);
    });

    testWidgets('D-B3-05 不回归：锚点提示仍在触发行下方，且该行仍全行可点', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '显示单位');

      await tester.tapAt(Offset(row.rect.left + 25, row.rect.top + 1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('斤'));
      await tester.pumpAndSettle();

      const note = '显示单位已切换为斤（历史记录未重算）。';
      expect(find.text(note), findsOneWidget, reason: '操作后有事实提示');
      final noteRect = tester.getRect(find.text(note));
      expect(
        noteRect.top,
        greaterThanOrEqualTo(row.rect.bottom - 1),
        reason: '提示紧跟操作行下方（D-B3-05）',
      );

      // ⚠️ **提示出现后，该行仍是全行可点**（提示插在行下面 → 行盒高度不变）。
      final rowAfter = _rowOf(tester, '显示单位');
      final misses = <String>[];
      final cardAfter = tester.getRect(
        find.byKey(const ValueKey<String>('settings-group-card-瘦了么')),
      );
      final radius = AppTokens.of(Brightness.light).radius('r-xl').x;
      for (var dy = 0.0; dy <= rowAfter.rect.height; dy += 4) {
        for (var dx = 0.0; dx <= rowAfter.rect.width; dx += 16) {
          final p = Offset(rowAfter.rect.left + dx, rowAfter.rect.top + dy);
          if (_insideRoundedRect(cardAfter, p, radius) &&
              !_hits(rowAfter.renderBox, tester, p)) {
            misses.add('(${dx.toStringAsFixed(0)}, ${dy.toStringAsFixed(0)})');
          }
        }
      }
      expect(misses, isEmpty, reason: '带锚点提示时整行仍命中；未命中：$misses');
    });

    testWidgets('成功操作出现锚点反馈后，非首行仍保留 line-2 分隔线', (tester) async {
      await pumpSettings(tester);
      await tester.tap(
        find.ancestor(of: find.text('身高'), matching: find.byType(SettingsRow)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '170');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('保存'),
        ),
      );
      await tester.pumpAndSettle();

      const note = '身高已保存。';
      expect(find.text(note), findsOneWidget, reason: '成功操作应显示锚点反馈');
      final anchoredRow = find.ancestor(
        of: find.text('身高'),
        matching: find.byType(SettingsRow),
      );
      expect(
        tester.widget<SettingsRow>(anchoredRow).topDivider,
        isTrue,
        reason: '锚点行是组内非首行，必须保留顶部装饰标记',
      );
      expect(
        find.descendant(
          of: find
              .ancestor(of: find.text(note), matching: find.byType(Column))
              .first,
          matching: find.byWidgetPredicate(
            (Widget widget) =>
                widget is Container &&
                widget.color == AppTokens.of(Brightness.light).color('line'),
          ),
        ),
        findsOneWidget,
        reason: '锚点反馈出现后，操作行上方仍实际绘制 line-2 分隔线',
      );
    });

    testWidgets('方向 C 视觉契约：行高 58dp，24dp 图标后接标题，组标题卡内首行，分隔线取 line-2', (
      tester,
    ) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '身高');
      final title = tester.getRect(find.text('身高'));
      final groupTitle = tester.widget<Text>(find.text('瘦了么'));
      final rowTitle = tester.widget<Text>(find.text('身高'));
      final groupCard = find.byKey(
        const ValueKey<String>('settings-group-card-瘦了么'),
      );

      expect(row.rect.height, greaterThanOrEqualTo(58), reason: '设置行最小高为 58dp');
      // 24dp 线性图标 + sp3 间距 → 标题左沿 = sp4 + 24 + sp3（原型行内 54px 同口径）。
      expect(title.left - row.rect.left, AppSpacing.sp4 + 24 + AppSpacing.sp3);
      expect(groupTitle.style!.fontSize, AppFontScale.bodySmall.size);
      expect(groupTitle.style!.fontWeight, FontWeight.w600);
      expect(
        groupTitle.style!.color,
        AppTokens.of(Brightness.light).color('sub'),
      );
      expect(
        groupTitle.style!.height,
        AppFontScale.bodySmall.lineHeight,
        reason: '组标题行高取 bodySmall 字阶',
      );
      expect(groupTitle.style!.fontFamilyFallback, AppFontScale.sansStack);
      expect(rowTitle.style!.fontSize, AppFontScale.rowTitle.size);
      expect(rowTitle.style!.fontWeight, FontWeight.w500);
      expect(
        rowTitle.style!.color,
        AppTokens.of(Brightness.light).color('text'),
      );
      expect(
        find.descendant(of: groupCard, matching: find.text('瘦了么')),
        findsOneWidget,
        reason: '方向 C 组标题弱化为卡内首行（原型 .grp 无外置标题）',
      );
      expect(title.left, greaterThanOrEqualTo(row.rect.left));
      expect(title.right, lessThanOrEqualTo(row.rect.right));
      expect(tester.getRect(find.text('瘦了么')).bottom, lessThan(title.top));

      final divider = find.descendant(
        of: groupCard,
        matching: find.byWidgetPredicate(
          (Widget widget) =>
              widget is Container &&
              widget.color == AppTokens.of(Brightness.light).color('line'),
        ),
      );
      expect(divider, findsWidgets, reason: '组内行间分隔线必须存在且使用 line-2');
    });

    testWidgets('中缝（行间细线）：点它 → 触发**下方那一行**（不触发上一行）', (tester) async {
      await pumpSettings(tester);
      // 中缝坐标从上行底边推出，验证分隔线热区仍归属下方行。
      final upper = _rowOf(tester, '显示单位'); // 瘦了么组第 1 行
      final lower = _rowOf(tester, '身高'); // 瘦了么组第 2 行
      final seam = upper.rect.bottom;

      // 上行底边应紧接下行顶边；分隔线并入下行热区，不留中缝空档。
      expect(seam, lower.rect.top, reason: '下方行紧接上行底，分隔线无独立空隙');

      // ⚠️ **逐点扫描中缝这条 1dp 带**（坐标来自上下两行的边界）。
      final misses = <double>[];
      for (var dx = 0.0; dx <= lower.rect.width; dx += 8) {
        final p = Offset(lower.rect.left + dx, seam + 0.5);
        if (!_hits(lower.renderBox, tester, p)) misses.add(dx);
      }
      expect(misses, isEmpty, reason: '中缝带必须命中**下方那一行**');

      // ⚠️ **真点击**中缝 → 触发**下方那一行**（身高输入框），**不**触发上一行。
      await tester.tapAt(Offset(lower.rect.left + 40, seam + 0.5));
      await tester.pumpAndSettle();
      expect(
        find.byType(AlertDialog),
        findsOneWidget,
        reason: '点中缝 → 触发**下方那一行**（身高）的回调',
      );
      expect(find.text('斤'), findsNothing, reason: '**不**触发上一行（显示单位）的回调');
    });

    testWidgets('嵌套分组设置行：中缝仍归下行且只绘一条线', (tester) async {
      await pumpSettings(tester);
      final upper = _rowOf(tester, '主题');
      final lower = _rowOf(tester, '日常安排分组');
      final seam = upper.rect.bottom;
      expect(seam, lower.rect.top, reason: '嵌套控件没有在两行之间插入空档');

      final divider = find.descendant(
        of: lower.finder,
        matching: find.byWidgetPredicate(
          (Widget widget) =>
              widget is Container &&
              widget.color == AppTokens.of(Brightness.light).color('line'),
        ),
      );
      expect(divider, findsOneWidget, reason: '嵌套行显式承接分隔线，不漏画或重复画');
      final dividerRect = tester.getRect(
        find.descendant(
          of: divider,
          matching: find.byWidgetPredicate(
            (Widget widget) =>
                widget is ColoredBox &&
                widget.color == AppTokens.of(Brightness.light).color('line'),
          ),
        ),
      );
      expect(dividerRect.top, lower.rect.top);
      expect(dividerRect.height, 1);
      expect(
        dividerRect.left - lower.rect.left,
        AppSpacing.sp4 + 24 + AppSpacing.sp3,
        reason: '沿用 SettingsRow 图标后的线条起点',
      );

      for (var dx = 1.0; dx < lower.rect.width; dx += 8) {
        final point = Offset(lower.rect.left + dx, seam + 0.5);
        expect(_hits(lower.renderBox, tester, point), isTrue);
        expect(_hits(upper.renderBox, tester, point), isFalse);
      }
      await tester.tapAt(Offset(dividerRect.center.dx, seam + 0.5));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing, reason: '没有误开上一行主题选项');
      expect(
        find.byKey(const ValueKey<String>('schedule-grouping-option-date')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('schedule-grouping-option-module')),
        findsOneWidget,
      );
    });

    testWidgets('圆角卡片：末行外沿与 r-xl 色阶卡边界一致', (tester) async {
      await pumpSettings(tester);
      // 显示组末行为「日常安排分组」，验证其行盒与卡片底角相接。
      final row = _rowOf(tester, '日常安排分组');
      final radius = AppTokens.of(Brightness.light).radius('r-xl').x;
      final groupCard = find.byKey(
        const ValueKey<String>('settings-group-card-显示'),
      );
      final cardRenderBox = tester.renderObject<RenderBox>(groupCard);
      final cardRect =
          cardRenderBox.localToGlobal(Offset.zero) & cardRenderBox.size;

      expect(row.rect.left, cardRect.left, reason: '设置行与无外框色阶卡左边界对齐');
      expect(row.rect.right, cardRect.right);
      // ⚠️ 方向 C：组标题弱化为**卡内首行**（SettingsGroup，原型 .sec-title）
      //   → 卡顶属于标题行，末行顶边不再贴卡顶；末行仍贴卡底角（bottom 断言）。
      final titleTop = tester
          .getTopLeft(find.descendant(of: groupCard, matching: find.text('显示')))
          .dy;
      expect(titleTop, greaterThan(cardRect.top), reason: '组标题为卡内首行（在卡内）');
      expect(row.rect.top, greaterThan(titleTop), reason: '组标题在末行之上');
      expect(row.rect.bottom, cardRect.bottom);
      expect(radius, AppTokens.of(Brightness.light).radius('r-xl').x);

      final outsideCorner = Offset(cardRect.left + 1, cardRect.bottom - 1);
      final visibleCorner = Offset(
        cardRect.left + radius + 1,
        cardRect.bottom - 1,
      );
      expect(
        _insideRoundedRect(cardRect, outsideCorner, radius),
        isFalse,
        reason: '矩形边界内但圆角裁剪外的点不属于可见热区',
      );
      expect(
        _hits(row.renderBox, tester, outsideCorner),
        isFalse,
        reason: '圆角卡片裁剪外沿不能命中隐藏行',
      );
      expect(
        _insideRoundedRect(cardRect, visibleCorner, radius),
        isTrue,
        reason: '紧邻圆角的卡片可见区域用于验证实际命中',
      );
      expect(
        _hits(row.renderBox, tester, visibleCorner),
        isTrue,
        reason: '圆角内可见热区应命中整行',
      );
    });
  });
}
