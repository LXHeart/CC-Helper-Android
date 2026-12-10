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
// · 本页**只读记录 + 调引擎撤销**，不直接碰存储与网络；
// · 撤销失败如实弹 SnackBar，不假装已撤销。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/cross_domain.dart';
import '../chat/chat_controller.dart';
import 'settings_store.dart';

/// 联动记录页（设置页「跨域联动」组 → 「联动记录」行进入）。
class CrossDomainLinksPage extends ConsumerStatefulWidget {
  /// 构造联动记录页。
  const CrossDomainLinksPage({super.key});

  @override
  ConsumerState<CrossDomainLinksPage> createState() =>
      _CrossDomainLinksPageState();
}

class _CrossDomainLinksPageState extends ConsumerState<CrossDomainLinksPage> {
  Future<List<CrossDomainLink>>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<CrossDomainLink>> _load() async {
    final session = ref.read(storageSessionProvider);
    final repo = PersistedCrossDomainLinkRepository(session: session);
    return repo.list();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _undo(CrossDomainLink link) async {
    final session = ref.read(storageSessionProvider);
    final repo = PersistedCrossDomainLinkRepository(session: session);
    final prefs = await ref.read(settingsPrefsProvider.future);
    final engine = CrossDomainEngine(
      services: ref.read(toolServicesProvider),
      links: repo,
      settings: CrossDomainSettings.fromPrefs(prefs),
    );
    final result = await engine.undo(link.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(result.message)));
    if (result.ok) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('联动记录')),
      body: FutureBuilder<List<CrossDomainLink>>(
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
          final links = snapshot.data ?? const <CrossDomainLink>[];
          if (links.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('暂无联动记录。物品快到期、待办逾期或习惯中断时，这里会留下记录。'),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: links.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final link = links[index];
              final canUndo =
                  link.rule == CrossDomainRule.expiryTodo &&
                  link.status == CrossDomainLinkStatus.confirmed;
              return Card(
                child: ListTile(
                  title: Text(link.detail),
                  subtitle: Text(
                    '${link.rule.label} · ${link.status.label} · ${link.dateKey}',
                  ),
                  trailing: canUndo
                      ? TextButton(
                          onPressed: () => _undo(link),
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
