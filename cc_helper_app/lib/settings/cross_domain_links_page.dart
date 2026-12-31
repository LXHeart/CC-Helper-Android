// ============================================================================
// settings/cross_domain_links_page.dart —— 联动记录（P1-5：联动记录可查）
// ----------------------------------------------------------------------------
// 依据：research_notes/cc-helper-review-20261209/report.md P1-5 验收
// 「联动记录可查」+ 任务派发（记录落持久处、不进内存态 ExecutionLedger）。
//
//
// · 按时间倒序展示主信封 `crossDomainLinks` 键的全部保留记录。
//   200 条仅限制已决记录。超过时移除最旧的已决记录，待确认记录全部保留。
// · 每条含规则 / 来源 / 事实描述 / 状态 / 归属日；
// · 「已确认」的物品 → 待办联动可在此**一键撤销**（删除确认时生成的待办，
// 走命令层；待办已被用户删掉时同样记撤销，不算失败）。
//
//
// · 本页**读取记录，调用共享的确认、忽略和撤销操作**，不直接碰存储与网络；
// · 撤销失败如实弹 SnackBar，不假装已撤销。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/cross_domain.dart';
import '../agent/domain_models.dart' show TodoRecord;
import '../chat/chat_controller.dart';
import '../data_center/data_center_models.dart' show DataCenterModule;
import '../data_center/module_detail_page.dart' show ModuleDetailPage;
import '../island/island_page.dart';
import 'settings_widgets.dart' show confirmChangedTodoUndo;

/// 一条联动记录 + 它指向的待办此刻的真实状态。
class _LinkRow {
  const _LinkRow({
    required this.link,
    this.targetTitle,
    this.targetDone = false,
    this.targetMissing = false,
    this.targetUnreadable = false,
  });

  final CrossDomainLink link;
  final String? targetTitle;
  final bool targetDone;
  final bool targetMissing;
  final bool targetUnreadable;
}

String _two(int value) => value.toString().padLeft(2, '0');

String _dateTimeText(int milliseconds) {
  final time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  return '${time.year}-${_two(time.month)}-${_two(time.day)} '
      '${_two(time.hour)}:${_two(time.minute)}';
}

/// 联动记录页（设置页「跨域联动」组 → 「联动记录」行进入）。
class CrossDomainLinksPage extends ConsumerStatefulWidget {
  /// 构造联动记录页。
  const CrossDomainLinksPage({super.key});

  @override
  ConsumerState<CrossDomainLinksPage> createState() =>
      _CrossDomainLinksPageState();
}

class _CrossDomainLinksPageState extends ConsumerState<CrossDomainLinksPage> {
  Future<List<_LinkRow>>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<_LinkRow>> _load() async {
    final repo = ref.read(crossDomainLinkStoreProvider);
    final todos = ref.read(toolServicesProvider).todo;
    final links = await repo.list();
    final targets = <String, TodoRecord>{};
    var failed = false;
    if (links.any((link) => link.targetTodoId?.isNotEmpty == true)) {
      try {
        for (final todo in await todos.list()) {
          targets.putIfAbsent(todo.id, () => todo);
        }
      } on Object {
        failed = true;
      }
    }
    final rows = <_LinkRow>[];
    for (final link in links) {
      final targetId = link.targetTodoId;
      if (targetId == null || targetId.isEmpty) {
        rows.add(_LinkRow(link: link));
        continue;
      }
      if (failed) {
        rows.add(_LinkRow(link: link, targetUnreadable: true));
      } else {
        final todo = targets[targetId];
        rows.add(
          todo == null
              ? _LinkRow(link: link, targetMissing: true)
              : _LinkRow(
                  link: link,
                  targetTitle: todo.title,
                  targetDone: todo.completedAt != null,
                ),
        );
      }
    }
    return rows;
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _decide(CrossDomainLink link, String action) async {
    final message = await ref
        .read(chatControllerProvider.notifier)
        .handleLinkAction(
          action,
          link.id,
          expectedName: link.sourceName,
          confirmChanged: (changes) => confirmChangedTodoUndo(context, changes),
          fromSettings: true,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('联动记录')),
      body: FutureBuilder<List<_LinkRow>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('联动记录读不出来，请重试。'),
                  TextButton(onPressed: _reload, child: const Text('重试')),
                ],
              ),
            );
          }
          final rows = snapshot.data ?? const <_LinkRow>[];
          if (rows.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('暂无联动记录。物品快到期、待办逾期或习惯中断时，这里会留下记录。'),
              ),
            );
          }
          final pending = rows
              .where(
                (row) => row.link.status == CrossDomainLinkStatus.suggested,
              )
              .length;
          final showNotice = rows.length > kCrossDomainLinkMaxRecords;
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length + (showNotice ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              if (showNotice && index == 0) {
                return Text(
                  '有 $pending 条建议待确认，已全部纳入备份范围。可以逐条确认或忽略，已处理记录保留最近 $kCrossDomainLinkMaxRecords 条。',
                );
              }
              final row = rows[showNotice ? index - 1 : index];
              final link = row.link;
              final canUndo =
                  link.rule == CrossDomainRule.expiryTodo &&
                  link.status == CrossDomainLinkStatus.confirmed;
              final decisionLabel = switch (link.status) {
                CrossDomainLinkStatus.confirmed => '确认时间',
                CrossDomainLinkStatus.dismissed => '忽略时间',
                CrossDomainLinkStatus.undone => '撤销时间',
                _ => null,
              };
              final decidedAt = link.decidedAtMs;
              return Card(
                child: ListTile(
                  title: Text(link.detail),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${link.rule.label} · ${link.status.label} · ${link.dateKey}',
                      ),
                      Text('来源：${link.sourceName}'),
                      if (decisionLabel != null && decidedAt != null)
                        Text('$decisionLabel：${_dateTimeText(decidedAt)}'),
                      if (_targetLineOf(row) case final String targetLine)
                        Text(targetLine),
                      if (row.targetUnreadable)
                        TextButton(onPressed: _reload, child: const Text('重试'))
                      else if (row.targetTitle != null)
                        TextButton(
                          onPressed: () async {
                            await Navigator.of(context).push(
                              IslandRoute<void>(
                                builder: (_) => ModuleDetailPage(
                                  module: DataCenterModule.todo,
                                  id: link.targetTodoId!,
                                ),
                              ),
                            );
                            if (mounted) _reload();
                          },
                          child: const Text('查看待办'),
                        ),
                      if (link.rule == CrossDomainRule.expiryTodo &&
                          link.status == CrossDomainLinkStatus.suggested)
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: () => _decide(link, 'link_confirm'),
                              child: const Text('确认生成待办'),
                            ),
                            TextButton(
                              onPressed: () => _decide(link, 'link_dismiss'),
                              child: const Text('忽略'),
                            ),
                          ],
                        ),
                    ],
                  ),
                  trailing: canUndo
                      ? TextButton(
                          onPressed: () => _decide(link, 'link_undo'),
                          child: const Text('撤销'),
                        )
                      : null,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// 目标待办此刻的状态行；没有可展示的信息时返回 null。
String? _targetLineOf(_LinkRow row) {
  final link = row.link;
  final targetId = link.targetTodoId;
  if (targetId == null || targetId.isEmpty) {
    return link.status == CrossDomainLinkStatus.confirmed ||
            link.status == CrossDomainLinkStatus.undone
        ? '未生成目标待办'
        : null;
  }
  if (row.targetUnreadable) return '目标待办读取失败';
  if (row.targetMissing) return '目标待办已删除';
  final title = row.targetTitle ?? '';
  final status = row.targetDone ? '已完成' : '未完成';
  return title == expiryTodoTitle(link.sourceName)
      ? '目标待办：$title（$status）'
      : '目标待办已修改：$title（$status）';
}
