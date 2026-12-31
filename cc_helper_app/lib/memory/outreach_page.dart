import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../outreach/controls.dart';
import '../settings/settings_widgets.dart';
import '../storage/outreach_state.dart';

/// 各用途的许可分开管理。
class OutreachPage extends ConsumerWidget {
  /// 从我的记忆进入。
  const OutreachPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(outreachControlsProvider);
    final control = ref.read(outreachControlsProvider.notifier);
    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } on Object {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('操作未完成，请重新查看当前设置。')));
        }
      }
    }

    return Scaffold(
      appBar: const SettingsTopBar(title: '主动建议与临时记忆'),
      body: SafeArea(
        child: data.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(outreachControlsProvider),
              child: const Text('读取失败，重试'),
            ),
          ),
          data: (value) {
            final box = value.box;
            final attempts = box['noticeAttempts'];
            final recent = attempts is List ? attempts.lastOrNull : null;
            final at = switch (recent) {
              {'at': final int ms} when ms >= 0 && ms < 8640000000000000 =>
                DateTime.fromMillisecondsSinceEpoch(ms)
                    .toString()
                    .substring(0, 16),
              _ => null,
            };
            final result = switch (recent) {
              {'status': 'claimed'} => '已登记，尚未收到系统回执，不重复提交。',
              {'status': 'submitted'} => '已提交给系统，实际显示取决于系统通知设置。',
              {'status': 'failed'} => '本次未提交，后续检查时可重试。',
              {'status': 'unknown'} => '无法确认系统是否收到，为避免重复提醒，不再提交本次通知。',
              _ => null,
            };
            final destination = ref.watch(reviewDestinationProvider).value;
            Widget grant(String key, String label) {
              final saved = (box['reviewGrants'] as Map?)?[key];
              final allowed = destination != null && destination.id == saved;
              final ready =
                  box['enabled'] != false &&
                  box['progressChat'] == true &&
                  (key == 'reviewSummary' || box[key] == true);
              if (saved != null && (!ready || !allowed)) {
                return ListTile(
                  key: Key('clear-$key'),
                  title: Text('$label的外发授权已失效'),
                  trailing: TextButton(
                    onPressed: () =>
                        run(() => control.setReviewGrant(key, null)),
                    child: const Text('清除旧授权'),
                  ),
                );
              }
              return SwitchListTile(
                key: Key('grant-$key'),
                title: Text('允许后台模型使用$label片段'),
                subtitle: Text(
                  !ready
                      ? '请先开启进展问候和对应的本机查阅许可。'
                      : destination == null
                      ? '请先在「AI 能力」选择后台思考模型，并在预算页确认和开启回顾。'
                      : '${destination.label}。只发送核对进展所需的普通片段。',
                ),
                value: ready && allowed,
                onChanged: !ready || destination == null
                    ? null
                    : (v) async {
                        if (v &&
                            await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: Text('允许发送$label片段？'),
                                    content: Text(
                                      '为判断是否适合问候，CC 可将必要的普通$label片段发给${destination.label}。不发送标题、整段历史、私密或机密信息。即使没有来信也可能计费。可随时在这里关闭，已发出的请求无法收回。',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(c),
                                        child: const Text('取消'),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.pop(c, true),
                                        child: const Text('允许发送'),
                                      ),
                                    ],
                                  ),
                                ) !=
                                true) {
                          return;
                        }
                        if (context.mounted) {
                          await run(
                            () => control.setReviewGrant(
                              key,
                              v ? destination.id : null,
                            ),
                          );
                        }
                      },
              );
            }

            Widget option(
              String key,
              String label,
              String help, {
              bool fallback = false,
              Map<String, dynamic>? task,
            }) {
              final source = task == null
                  ? box
                  : (box['items'] as Map?)?[task['id']] as Map?;
              return SwitchListTile(
                title: Text(label),
                subtitle: Text(help),
                value: source?[key] as bool? ?? fallback,
                onChanged: (v) async {
                  if (key == 'clues' && !v) {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('关闭并清除临时线索？'),
                        content: const Text('原对话和已经确认的待办会保留。'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('取消'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('关闭并清除'),
                          ),
                        ],
                      ),
                    );
                    if (confirm != true) return;
                  }
                  await run(() => control.set(key, v, task: task));
                },
              );
            }

            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                option(
                  'enabled',
                  '主动建议',
                  '关闭后停止主动聊天、事务建议和新线索提取。已经约好的提醒照常执行。',
                  fallback: true,
                ),
                option('calendar', '本机查阅日程', '核对实际冲突和空档。关闭后不判断忙闲，也不发送事务建议。'),
                option('todos', '本机查阅待办', '核对规划来源和截止时间。其他事项的用途可在下方逐项选择。'),
                option(
                  'notifications',
                  '事务建议通知',
                  '仅在通知权限、时机和来源均允许时发送。',
                  fallback: true,
                ),
                if (result != null && at != null)
                  ListTile(
                    title: const Text('最近一次事务通知'),
                    subtitle: Text('$at\n$result'),
                  ),
                option(
                  'autoExperiences',
                  '在本机记住重要经历',
                  '仅记录明确发生的本人经历。默认不允许对话模型或后台回顾读取。给独立手写的笔记加上「经历依据」标签，删聊天后可保留能核实的经历。',
                ),
                option(
                  'reviewExperiences',
                  '回顾时在本机补记重要经历',
                  '需开启本机记忆和对应的查阅许可。只从近两天的本人对话或标有「经历依据」的手工笔记补记普通经历。跳过私密细节，不通知。',
                ),
                option('history', '分析英语学习改期', '只记录开启后新建的英语规划原时段。关闭时清除原时段记录。'),
                if (box[OutreachState.historyCleanupPending] == true)
                  const ListTile(
                    title: Text('已停止分析英语改期'),
                    subtitle: Text('原时段记录尚未清理，存储恢复后会自动重试。'),
                  ),
                option('stopEnglish', '不再主动提英语改期', '仍可自己查看获准保留的经历。'),
                option(
                  'care',
                  '允许根据当天的忙碌情况问候',
                  '仅在已确认的后台预算内，可将当天忙过的概括发给模型，不发送原话。',
                ),
                option('dailyChat', '日程问候', '后台预算中也需允许核对忙闲。只向模型说明当天有已结束的安排。'),
                option(
                  'emotionChat',
                  '等反馈时的关心',
                  '优先使用近两天获准用于主动聊天和后台回顾的「近期心情」记忆。不会把心情或原话发给模型。',
                ),
                option(
                  'wishChat',
                  '偶尔聊聊心愿',
                  '可使用手工保存的普通心愿，需同时允许主动聊天和后台回顾。只向模型说明有一项心愿。',
                ),
                option(
                  'progressChat',
                  '允许根据近期进展问候',
                  '先看同时获准用于主动聊天和后台回顾的「近期进展」记忆，必要时才查另行允许的聊天或笔记。外发片段需另行授权。',
                ),
                option(
                  'reviewHistory',
                  '本机按需查阅近两天对话',
                  '核对近期进展，摘要足够时不查。根据对话变化问候还要单独开启。',
                ),
                option(
                  'reviewShifts',
                  '根据对话变化问候',
                  '需同时开启等反馈时的关心和本机对话查阅。只在本机比较近两天同一件事的前后说法。',
                ),
                option(
                  'reviewNotes',
                  '本机按需查阅近两天笔记',
                  '用于主动查询笔记，或在对话依据不足时核对进展。只查手工笔记，外发片段需另行授权。',
                ),
                grant('reviewSummary', '近期进展摘要'),
                grant('reviewHistory', '对话'),
                grant('reviewNotes', '手工笔记'),
                option(
                  'reviewRhythm',
                  '根据明确反馈调整开场时机',
                  '仅在本机记录作息反馈发生的日期，区分临时忙碌、工作日和周末。不改变免打扰或已约提醒。',
                ),
                TextButton(
                  onPressed: () => run(control.resetRhythm),
                  child: const Text('重置学到的作息'),
                ),
                option('noBusyChat', '忙时不闲聊', '约好的跟进照常执行。'),
                option(
                  'clues',
                  '聊天联想 · 暂时记着',
                  '只留在本机。有日期最多 30 天，没有日期最多 7 天。关闭会清除线索。',
                ),
                for (final name in ['trip', 'chair'])
                  if (box[name] case final Map<String, dynamic> clue)
                    ListTile(
                      title: Text(
                        name == 'trip'
                            ? '露营 · 帐篷可能在${clue['place']}家'
                            : '最近想换椅子',
                      ),
                      subtitle: Text(
                        '来自对话 · ${DateTime.fromMillisecondsSinceEpoch(clue['until'] as int).toString().substring(0, 16)} 前有效',
                      ),
                      trailing: TextButton(
                        onPressed: () => run(() => control.forget(name)),
                        child: const Text('忘记'),
                      ),
                    ),
                if (box['trip'] != null || box['chair'] != null)
                  TextButton(
                    onPressed: () async {
                      final clear = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('清空临时记忆？'),
                          content: const Text('原有对话和待办保留，聊天联想仍然开启。'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(c),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('清空'),
                            ),
                          ],
                        ),
                      );
                      if (clear == true) await run(control.clearClues);
                    },
                    child: const Text('清空临时记忆'),
                  ),
                if (value.tasksUnreadable)
                  ListTile(
                    title: const Text('待办用途 · 按事项授权'),
                    subtitle: const Text('暂时无法读取待办清单'),
                    trailing: TextButton(
                      onPressed: () => ref.invalidate(outreachControlsProvider),
                      child: const Text('重试'),
                    ),
                  ),
                if (value.tasks.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      '待办用途 · 按事项授权\n借用事项以使用日为待办日期。核实要求后，在备注独立一行写入借用说明，例如「借用说明：2027-01-08 16:00 前登记，逾期无法借用」。',
                    ),
                  ),
                for (final t in value.tasks)
                  ExpansionTile(
                    title: Text(t['title'] as String),
                    subtitle: Text(t['dueISO'] as String? ?? ''),
                    children: [
                      option('mention', '允许在对话里提及', '按需查看或拟草稿，不代发。', task: t),
                      if ((t['title'] as String).startsWith('借')) ...[
                        option('notify', '允许提醒新增登记期限', '仅限已核实的借用说明。', task: t),
                        option(
                          'ordinary',
                          '确认整条内容普通且可以预览',
                          '含其他内容或无法判断时仍只提示有新提醒。',
                          task: t,
                        ),
                        option(
                          'critical',
                          '错过会有重要影响',
                          '仅在说明中也注明本人必须到场协调时考虑额外提醒。',
                          task: t,
                        ),
                      ],
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
