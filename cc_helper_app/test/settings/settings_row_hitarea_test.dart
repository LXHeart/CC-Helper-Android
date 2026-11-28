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
//   ⑤ **视觉不变**：行高（≥48dp）、水平 padding（sp4）、垂直 padding（sp3）
//      与令牌一致（本次不改任何令牌 / 间距）。
//
// 【实测结论（2026-11-23 · client-storage-b5）】
//   设置行的 `InkWell` **本就包住整行** → 整行命中域成立（用例把它钉死，
//   防后续重构把热区缩回文字区）；
//   批 4 走查「行上段点击无响应」的两个**结构性**成因已定位在
//   `lib/settings/settings_widgets.dart`（**不在本席可写范围**）：
//     · 组卡 `Container(clipBehavior: Clip.antiAlias)`（:64）→ 分组卡
//       **圆角外**的一小条（首/末行四角）不参与命中（卡形状，非行的问题）；
//     · 行间 **1dp 分隔线**（:51）是独立 widget → 不属于任何一行的热区
//       → 「瞄准行上沿」的点击可能落在分隔线上（**最可能的机械成因**）。
//   另实测：AppBar **不覆盖** body（AppBar 0..56，ListView 自 56 起）→
//   批 4 裁定 F「坐标伪象」的结论成立。
// ============================================================================

import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/settings/settings_page.dart';
import 'package:cc_helper_app/settings/settings_widgets.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/theme_preferences.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_raw_store.dart';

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
    Size size = const Size(900, 3400),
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
    testWidgets('tap 行上沿 → 触发该行回调（整行是一个点击目标）', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '主题');

      // ⚠️ **命中行上沿**（含水平 padding 带：x = 行左沿 + 4，在文字区之外）。
      await tester.tapAt(Offset(row.rect.left + 4, row.rect.top + 1));
      await tester.pumpAndSettle();

      expect(
        find.text('深色'),
        findsOneWidget,
        reason: '点行上沿即触发「主题」行的回调（三档单选已开）',
      );
      expect(find.text('浅色'), findsOneWidget);
    });

    testWidgets('整行矩形都在热区内（含上下左右 padding 带）', (tester) async {
      await pumpSettings(tester);
      // ⚠️ 用**组中间的**行（「显示单位」）做全盒扫描 → 不受分组卡圆角影响。
      final row = _rowOf(tester, '显示单位');

      final misses = <String>[];
      for (var dy = 0.0; dy <= row.rect.height; dy += 4) {
        for (var dx = 0.0; dx <= row.rect.width; dx += 16) {
          final p = Offset(row.rect.left + dx, row.rect.top + dy);
          if (!_hits(row.renderBox, tester, p)) {
            misses.add('(${dx.toStringAsFixed(0)}, ${dy.toStringAsFixed(0)})');
          }
        }
      }
      expect(misses, isEmpty, reason: '整行矩形（含四角）都应命中；未命中点：$misses');
    });

    testWidgets('行下沿与左右 padding 带同样可点', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '显示单位');

      // ⚠️ **下沿**（行底 - 1）。
      await tester.tapAt(Offset(row.rect.left + 200, row.rect.bottom - 1));
      await tester.pumpAndSettle();
      expect(find.text('斤'), findsOneWidget, reason: '点行下沿触发「显示单位」行');
      await tester.tapAt(const Offset(1, 1));
      await tester.pumpAndSettle();

      // ⚠️ **右侧 padding 带**（右沿 - 4，在值文字之外）。
      await tester.tapAt(Offset(row.rect.right - 4, row.rect.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('斤'), findsOneWidget, reason: '点行右侧 padding 带同样触发该行');
    });

    testWidgets('界面语言行：上沿可点（跨组行同款）', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '界面语言');

      await tester.tapAt(Offset(row.rect.left + 4, row.rect.top + 1));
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
      await tester.tapAt(Offset(row.rect.left + 4, row.rect.top + 1));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing, reason: '展示行不该弹出任何对话框');
      expect(find.text('深色'), findsNothing);
      expect(find.text('斤'), findsNothing);
    });

    testWidgets('D-B3-05 不回归：锚点提示仍在触发行下方，且该行仍全行可点', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '显示单位');

      await tester.tapAt(Offset(row.rect.left + 4, row.rect.top + 1));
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
      for (var dy = 0.0; dy <= rowAfter.rect.height; dy += 4) {
        for (var dx = 0.0; dx <= rowAfter.rect.width; dx += 16) {
          final p = Offset(rowAfter.rect.left + dx, rowAfter.rect.top + dy);
          if (!_hits(rowAfter.renderBox, tester, p)) {
            misses.add('(${dx.toStringAsFixed(0)}, ${dy.toStringAsFixed(0)})');
          }
        }
      }
      expect(misses, isEmpty, reason: '带锚点提示时整行仍命中；未命中：$misses');
    });

    testWidgets('视觉不变：分隔线仍 1dp、水平/垂直 padding 仍按令牌', (tester) async {
      await pumpSettings(tester);
      final row = _rowOf(tester, '显示单位');
      final title = tester.getRect(find.text('显示单位'));

      expect(
        row.rect.height,
        greaterThanOrEqualTo(48),
        reason: '行高 ≥ 48dp（热区 ≥44dp 的视觉口径不变）',
      );
      expect(
        title.left - row.rect.left,
        AppSpacing.sp4,
        reason: '水平 padding = sp4（令牌不动）',
      );
      // ⚠️ **分隔线画在行盒顶部 1dp**（并入本行热区）→ 内容距分隔线底边
      //   仍是 sp3（垂直 padding 不动）。
      final dividerBottom = row.rect.top + 1;
      expect(
        title.top - dividerBottom,
        AppSpacing.sp3,
        reason: '垂直 padding = sp3（令牌不动）',
      );

      // ⚠️ **分隔线搬家不挪内容**：组标题下的那条分隔线换成「首行顶部分隔线」→
      //   首行标题的**绝对 y** = 组顶 + 标题内边距 + 标题文字高 + sp3
      //   + 分隔线 1dp + sp3（与改前逐像素一致）。
      final group = find
          .ancestor(of: row.finder, matching: find.byType(SettingsGroup))
          .first;
      final groupRect = tester.getRect(group);
      final groupTitleRect = tester.getRect(find.text('瘦了么'));
      final expectedTop =
          groupRect.top +
          AppSpacing.sp4 +
          groupTitleRect.height +
          AppSpacing.sp3 +
          1 +
          AppSpacing.sp3;
      expect(title.top, expectedTop, reason: '分隔线从「组兄弟节点」搬进「行盒顶部」→ 行内容绝对 y 不变');
    });

    testWidgets('中缝（行间细线）：点它 → 触发**下方那一行**（不触发上一行）', (tester) async {
      await pumpSettings(tester);
      // ⚠️ **中缝坐标由「上行底边」推出**（**不从单行矩形自引用取点**）→
      //   还原旧结构（分隔线 = 组内独立 widget，落在两行**之间**的缝隙里）
      //   时，中缝带不在任何一行的热区内 → 点了没反应 → **本例会红**。
      final upper = _rowOf(tester, '显示单位'); // 瘦了么组第 1 行
      final lower = _rowOf(tester, '身高'); // 瘦了么组第 2 行
      final seam = upper.rect.bottom;

      // ⚠️ **结构断言**：分隔线必须并入**下方那一行**的盒子
      //   （上行底边 == 下行顶边）→ 旧结构下两者之间还隔着 1dp 的缝。
      expect(seam, lower.rect.top, reason: '分隔线必须并入**下方那一行**的热区（上行底 == 下行顶）');

      // ⚠️ **逐点扫描中缝这条 1dp 带**（坐标来自上下两行的边界）。
      final misses = <double>[];
      for (var dx = 0.0; dx <= lower.rect.width; dx += 8) {
        final p = Offset(lower.rect.left + dx, seam + 0.5);
        if (!_hits(lower.renderBox, tester, p)) misses.add(dx);
      }
      expect(misses, isEmpty, reason: '中缝带必须命中**下方那一行**（旧结构下命中的是那条独立分隔线）');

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

    testWidgets('圆角带：未命中的点**恰好**是分组卡圆角外那一小条（已知残余）', (tester) async {
      await pumpSettings(tester);
      // ⚠️ 「主题」行是「显示」组的**唯一一行** → 其**底角**贴分组卡的圆角。
      final row = _rowOf(tester, '主题');
      final group = find
          .ancestor(of: row.finder, matching: find.byType(SettingsGroup))
          .first;
      // ⚠️ `SettingsGroup` 的第一个 RenderBox 是**带下外边距的 Padding** →
      //   它的矩形比**卡片本体**多出下外边距（sp4）→ 这里扣掉，
      //   拿到**卡片本体**的矩形（圆角形状就在它身上）。
      final groupRect = tester.getRect(group);
      final cardRect = Rect.fromLTRB(
        groupRect.left,
        groupRect.top,
        groupRect.right,
        groupRect.bottom - AppSpacing.sp4,
      );
      final radius = AppTokens.of(Brightness.light).radius('r-xl').x;

      final mismatches = <String>[];
      var dead = 0;
      for (var dy = 0.0; dy <= row.rect.height; dy += 2) {
        for (var dx = 0.0; dx <= row.rect.width; dx += 8) {
          final p = Offset(row.rect.left + dx, row.rect.top + dy);
          final hit = _hits(row.renderBox, tester, p);
          final inside = _insideRoundedRect(p, cardRect, radius);
          if (hit != inside) {
            mismatches.add(
              '(${dx.toStringAsFixed(0)}, ${dy.toStringAsFixed(0)}) '
              'hit=$hit inside=$inside',
            );
          }
          if (!hit) dead++;
        }
      }
      expect(
        mismatches,
        isEmpty,
        reason:
            '命中域必须**恰好**等于「分组卡圆角矩形」内的部分'
            '（圆角外那一小条是**已知残余**：组卡 clip 决定的卡形状，非行本身）',
      );
      expect(
        dead,
        greaterThan(0),
        reason:
            '记录残余规模：圆角外那一小条目前确实不命中'
            '（如后续修掉，这条断言需同步更新）',
      );
    });
  });
}

/// 该点是否落在**圆角矩形**内（组卡的可见形状）。
bool _insideRoundedRect(Offset p, Rect rect, double r) {
  if (!rect.contains(p)) return false;
  final cx = p.dx < rect.left + r
      ? rect.left + r
      : (p.dx > rect.right - r ? rect.right - r : p.dx);
  final cy = p.dy < rect.top + r
      ? rect.top + r
      : (p.dy > rect.bottom - r ? rect.bottom - r : p.dy);
  final dx = p.dx - cx;
  final dy = p.dy - cy;
  return dx * dx + dy * dy <= r * r;
}
