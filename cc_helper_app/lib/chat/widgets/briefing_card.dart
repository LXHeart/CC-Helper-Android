import 'package:material_ui/material_ui.dart';

import '../../agent/cards.dart';
import '../../island/island_preferences.dart';
import '../../tokens/app_tokens.dart';

/// 早晚报和设置页预览共用的彩色拼图。
class BriefingCard extends StatelessWidget {
  /// 预览时关闭跳转，标题右侧显示预览标识。
  const BriefingCard({super.key, required this.card, this.preview = false});

  /// 播报时的静态数据。
  final CardPayload card;

  /// 是否为设置预览。
  final bool preview;

  List<CardRow> get _visibleRows => preview
      ? card.rows
      : card.rows.where((row) {
          final value = row.value ?? '';
          if (value.startsWith('暂无') ||
              value == '0 项日程' ||
              row.desc == '暂无收支记录') {
            return false;
          }
          return value != '0 项完成' || row.desc != '还有 0 项待办';
        }).toList();

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final rows = _visibleRows;
    final singleColumn =
        rows.length == 1 || MediaQuery.textScalerOf(context).scale(16) > 21;
    final stamp = preview
        ? '${card.statusLabel.split(' · ').first} · 预览'
        : card.statusLabel;
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: tokens.color('line')),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 2, 2, 10),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  card.summary,
                  style: TextStyle(
                    fontSize: 19,
                    height: 1.55,
                    fontWeight: FontWeight.w700,
                    color: tokens.color('text'),
                  ),
                ),
                Text(
                  stamp,
                  style: TextStyle(fontSize: 12, color: tokens.color('sub')),
                ),
              ],
            ),
          ),
          if (preview)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('播报时会略过没有记录的模块。全部为空时，会提示暂无内容。'),
            ),
          if (rows.isEmpty && card.fields.isEmpty) const Text('所选模块暂无内容'),
          for (final extra in card.fields.where((field) => field.pinned))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '${extra.label} · ${extra.value}',
                style: TextStyle(fontSize: 14, color: tokens.color('danger')),
              ),
            ),
          for (var i = 0; i < rows.length; i += singleColumn ? 1 : 2) ...[
            if (i > 0) const SizedBox(height: 7),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 117, child: _tile(context, i, rows[i])),
                  if (!singleColumn) ...[
                    const SizedBox(width: 7),
                    Expanded(
                      flex: 100,
                      child: i + 1 < rows.length
                          ? _tile(context, i + 1, rows[i + 1])
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
          for (final extra in card.fields.where((field) => !field.pinned))
            if (!preview && extra.route == 'ledger')
              TextButton.icon(
                onPressed: () => Navigator.of(context).pushNamed('/budget'),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: Text('${extra.label} · ${extra.value}'),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Text(
                  '${extra.label} · ${extra.value}',
                  style: TextStyle(fontSize: 12, color: tokens.color('text')),
                ),
              ),
          if (!preview)
            TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .pushNamed(IslandDestination.today.route),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('text'),
                padding: const EdgeInsets.fromLTRB(3, 4, 3, 0),
                minimumSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      '查看日常安排',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFamilyFallback: AppFontScale.sansStack,
                      ),
                    ),
                  ),
                  Icon(Icons.arrow_forward, size: 16),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, int index, CardRow row) {
    final (bg, ink) = BriefingColors.tile(row.tag);
    final route = switch (row.tag) {
      'items' => IslandDestination.expiry,
      'reminders' => IslandDestination.today,
      _ => IslandDestination.parse(row.tag),
    };
    return Material(
      key: ValueKey('briefing-${row.tag}'),
      color: bg,
      borderRadius: BorderRadius.circular(15),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: preview || route == null
            ? null
            : () => Navigator.of(context).pushNamed(route.route),
        child: CustomPaint(
          painter: _TileAccent(row.tag),
          child: Container(
            constraints: BoxConstraints(minHeight: index < 2 ? 102 : 84),
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(
                    row.title,
                    style: TextStyle(
                      color: ink,
                      fontSize: 12,
                      height: 1.55,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      row.value ?? '',
                      style: TextStyle(
                        color: ink,
                        fontSize: row.tag == 'todo' ? 24 : 16,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (row.desc case final detail? when detail.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        detail,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TileAccent extends CustomPainter {
  const _TileAccent(this.kind);
  final String? kind;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (kind == 'todo') {
      canvas.drawPath(
        Path()
          ..moveTo(w - 23, 0)
          ..lineTo(w, 0)
          ..lineTo(w, 23)
          ..close(),
        Paint()..color = BriefingColors.fold,
      );
    } else if (kind == 'sleep') {
      canvas.drawPath(
        Path()
          ..moveTo(0, h)
          ..lineTo(w, h * .42)
          ..lineTo(w, h)
          ..close(),
        Paint()..color = BriefingColors.night,
      );
      canvas.drawCircle(
        Offset(w * .86, h * .25),
        4.5,
        Paint()..color = BriefingColors.moon,
      );
    }
  }

  @override
  bool shouldRepaint(_TileAccent oldDelegate) => oldDelegate.kind != kind;
}
