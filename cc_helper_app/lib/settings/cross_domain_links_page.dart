// ============================================================================
// settings/cross_domain_links_page.dart —— 联动记录（P1-5：联动记录可查）
// ----------------------------------------------------------------------------
// 依据：research_notes/cc-helper-review-20261209/report.md P1-5 验收
// 「联动记录可查」+ 任务派发（记录落持久处、不进内存态 ExecutionLedger）。
//
//
// · 主信封 `crossDomainLinks` 键的全部记录（新在前；最多 200 条，超限时
// 只丢最旧的已决记录，待确认的永不被挤掉）；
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
import '../chat/chat_controller.dart';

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
    final rows = <_LinkRow>[];
    for (final link in links) {
      final targetId = link.targetTodoId;
      if (targetId == null || targetId.isEmpty) {
        rows.add(_LinkRow(link: link));
        continue;
      }
      try {
        final todo = await todos.find(targetId);
        rows.add(
          todo == null
              ? _LinkRow(link: link, targetMissing: true)
              : _LinkRow(
                  link: link,
                  targetTitle: todo.title,
                  targetDone: todo.completedAt != null,
                ),
        );
      } on Object {
        rows.add(_LinkRow(link: link, targetUnreadable: true));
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
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('联动记录读不出来，请重试。'),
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
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final row = rows[index];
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
