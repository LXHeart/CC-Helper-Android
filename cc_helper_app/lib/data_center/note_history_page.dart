// ============================================================================
// data_center/note_history_page.dart —— 笔记 · 操作记录（F2 · 只读）
// ----------------------------------------------------------------------------
// 依据：docs/development/plans/2026-12-21-obsidian-island-development-manual.md
//         §10.5（历史详情：发生时间、标题、可滚动全文、标签；关闭回原笔记）
//       + 原型 `notes-history`（`noteHistoryCard(false)`）
//
// 【纪律】
//   · **只读**：历史快照不提供编辑 / 删除入口，也不参与检索与出网；
//   · 条目按新到旧（读侧已排序）；正文可滚动查看全文，不截断；
//   · 读失败如实失败（不伪装「还没有修改记录」）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../storage/envelope.dart';
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'data_center_widgets.dart';

/// 笔记操作记录页（单篇；关闭后回到原笔记详情）。
class NoteHistoryPage extends ConsumerWidget {
  /// 构造操作记录页。
  const NoteHistoryPage({super.key, required this.noteId});

  /// 原笔记 id（只显示这一篇的记录）。
  final String noteId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: const DataCenterAppBar(title: '操作记录'),
      body: SafeArea(
        child: ref
            .watch(notesHistoryProvider)
            .when(
              data: (DataCenterRead<List<NoteHistoryEntry>> read) {
                if (read.failed) {
                  return DataCenterErrorState(
                    message: read.error ?? '修改记录读取失败',
                    onRetry: () => ref.invalidate(notesHistoryProvider),
                  );
                }
                final entries = (read.value ?? const <NoteHistoryEntry>[])
                    .where((NoteHistoryEntry e) => e.noteId == noteId)
                    .toList();
                if (entries.isEmpty) {
                  return const DataCenterEmptyState(
                    title: '还没有修改记录',
                    subtitle: '改动标题、正文或标签后，这里会留下修改前的内容。',
                  );
                }
                return _historyList(tokens, entries);
              },
              loading: () => const DataCenterSkeleton(rows: 4),
              error: (Object error, StackTrace stack) => DataCenterErrorState(
                message: '修改记录读取失败',
                onRetry: () => ref.invalidate(notesHistoryProvider),
              ),
            ),
      ),
    );
  }

  /// 记录列表（一条一张卡；点开看全文）。
  Widget _historyList(AppTokenSet tokens, List<NoteHistoryEntry> entries) {
    return ListView(
      key: const Key('note-history-list'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp8,
      ),
      children: <Widget>[
        Text(
          '${entries.length} 条记录',
          key: const Key('note-history-count'),
          style: TextStyle(
            fontSize: AppFontScale.bodySmall.size,
            color: tokens.color('sub'),
          ),
        ),
        const SizedBox(height: AppSpacing.sp2),
        DataCenterCard(
          margin: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < entries.length; i++) ...<Widget>[
                if (i > 0) Container(height: 1, color: tokens.color('line')),
                _HistoryTile(entry: entries[i], index: i),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 单条记录：收起时只有时间与提示，展开后是修改前的标题 / 全文 / 标签。
class _HistoryTile extends StatefulWidget {
  const _HistoryTile({required this.entry, required this.index});

  final NoteHistoryEntry entry;
  final int index;

  @override
  State<_HistoryTile> createState() => _HistoryTileState();
}

class _HistoryTileState extends State<_HistoryTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final entry = widget.entry;
    final tags = entry.tags.isEmpty ? '无标签' : entry.tags.join(' · ');
    return InkWell(
      key: Key('note-history-entry-${widget.index}'),
      onTap: () => setState(() => _open = !_open),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sp4,
          vertical: AppSpacing.sp3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    noteHistoryTimeLabel(entry.savedAt),
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      color: tokens.color('text'),
                    ),
                  ),
                ),
                Text(
                  _open ? '收起' : '查看全文',
                  style: TextStyle(
                    fontSize: AppFontScale.bodySmall.size,
                    color: tokens.color('blue-d'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sp1),
            Text(
              '修改前内容 · 点开查看全文',
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('sub'),
              ),
            ),
            if (_open) ...<Widget>[
              const SizedBox(height: AppSpacing.sp2),
              Text(
                entry.displayTitle,
                key: Key('note-history-title-${widget.index}'),
                style: TextStyle(
                  fontSize: AppFontScale.body.size,
                  fontWeight: AppFontScale.h3.weight,
                  color: tokens.color('text'),
                ),
              ),
              const SizedBox(height: AppSpacing.sp1),
              // ⚠️ 全文可滚动（长正文不截断、不撑爆卡片高度）。
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: SingleChildScrollView(
                  key: Key('note-history-body-${widget.index}'),
                  child: Text(
                    entry.body,
                    style: TextStyle(
                      fontSize: AppFontScale.body.size,
                      height: 1.55,
                      color: tokens.color('text'),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sp1),
              Text(
                tags,
                key: Key('note-history-tags-${widget.index}'),
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 毫秒 → `YYYY-MM-DD HH:mm:ss`（**带秒**：同一天多次改动也能按时间分开认）。
String noteHistoryTimeLabel(int millis) {
  final at = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${at.year.toString().padLeft(4, '0')}-'
      '${two(at.month)}-${two(at.day)} '
      '${two(at.hour)}:${two(at.minute)}:${two(at.second)}';
}
