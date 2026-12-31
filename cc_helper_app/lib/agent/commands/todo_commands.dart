// ============================================================================
// agent/commands/todo_commands.dart —— todo 域权威写入口（批 9 · §2.4）
// ----------------------------------------------------------------------------
// 【命令集】add / edit（含时刻、提醒配置）/ complete /
//           uncomplete（取消完成：只回退本条 + 15 秒硬窗口，AD-032 立规、
//           AD-034 修订数值——批 10 收口后**唯一撤销语义**，undoComplete 已删）/
//           delete
//           （数据中心手动删除，Android 增量）/ setReminder /
//           resolveReminderAmbiguity（DST 消歧）
//
// 【校验（唯一一份；两入口同因失败 AUX-AC-31）】
//   · 标题 / 到期日 / 重复规则沿 L1 `todoValidateTask`（错误码逐字沿用）；
//   · `dueTime`：'HH:mm' 严格两段两位；`reminder`：闭集校验
//     （[todoNormalizeReminder] 同一套收敛）；
//   · **`estimatedMinutes`（PA-1A）**：5–480 分钟、步进 5（B6）——非法**整次
//     拒绝**并给范围提示（[errEstimatedMinutesInvalid] /
//     [kTodoEstimatedMinutesRangeText]），**不截断、不钳制**；缺省 `null` =
//     未填（不伪装默认值）。读侧历史脏值收敛 `null` 是另一条路径
//     （[todoNormalizeEstimatedMinutes]，不判损坏、不丢条目）；
//   · **deadlineRevision**：仅当本次编辑**显式修改** `dueDate` 或 `dueTime` 时 +1；
//     仅改提醒配置 / 完成撤销 / 重算**不得** +1（§2.2 / PRO-AC-42）。
//   · **postponeCount**（PA-2A）：patch **不许直改**；`dueISO` **落库值严格变晚**
//     时 +1（不变 / 变早 / 只改时刻 → 保持），`complete` 成功时清零（设计
//     第二章 §3.4 / §9 A8）。
//
// 【提醒计划（§3.3 前两步）】
//   · 注入 [ReminderPlanning]（S4 接线真实 gateway）→ 成功落库的写入会附带
//     `plan`（基础点资格 / [S,E) 窗 / DND 顺延目标）；
//   · 未注入 → `plan = null`（业务写入照常成功；排程资格判定是 S4 的门）。
//   · ⚠️ 本层**不排程、不写账**：`generation` / `ledger` 的生命周期归 S4。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../core_logic/todo/todo.dart';
import '../../notify/reminder_planner.dart';
import '../../storage/storage_service.dart';
import '../../core_logic/record_image_names.dart';
import 'command_outcome.dart';

/// 提醒规划的**注入口**（S4 接真实设置 / 时区；单测注入受控值）。
abstract class ReminderPlanning {
  /// 当前全局提醒设置。
  ReminderGlobalSettings settings();

  /// 当前时区（墙钟解析的唯一出口）。
  ReminderZone zone();
}

/// todo 域命令层（唯一落库入口；经 [TodoStore] 的串行写队列）。
class TodoCommands {
  /// 构造 todo 命令层。
  TodoCommands(this.store, {this.reminderPlanning});

  /// 待办存储层。
  final TodoStore store;

  /// 提醒规划注入（null = 不算计划；S4 接线）。
  final ReminderPlanning? reminderPlanning;

  /// 计划一条待办的提醒（**纯读取**；不含业务写入）。
  ///
  /// ⚠️ `reminder == null`（迁移 / 未配置）→ 计划态 `none`（零追发，AD-029②）。
  ReminderPlan planOf(TodoTask task) {
    final planning = reminderPlanning;
    if (planning == null) {
      return const ReminderPlan(state: 'none', mode: 'none');
    }
    final reminderRaw = task['reminder'];
    return planTodoReminder(
      task: ReminderTaskSpec(
        dueDate: task['dueISO'] as String?,
        dueTime: task['dueTime'] as String?,
        reminder: _configSpecOf(reminderRaw),
        occurrence: _occurrenceOf(reminderRaw),
      ),
      settings: planning.settings(),
      zone: planning.zone(),
      nowMs: coreNow().millisecondsSinceEpoch,
    );
  }

  ReminderConfigSpec? _configSpecOf(Object? raw) {
    final normalized = todoNormalizeReminder(raw);
    if (normalized == null) return null;
    final customAt = normalized['customAt'];
    return ReminderConfigSpec(
      mode: normalized['mode']! as String,
      ringing: normalized['channel'] == 'alarm',
      offset: normalized['offset'] as String?,
      customDateKey: customAt is Map ? customAt['dateKey'] as String? : null,
      customTime: customAt is Map ? customAt['time'] as String? : null,
      sound: normalized['sound']! as String,
    );
  }

  int? _occurrenceOf(Object? raw) {
    final normalized = todoNormalizeReminder(raw);
    if (normalized == null) return null;
    final occurrence = normalized['occurrence'];
    return occurrence is num ? occurrence.toInt() : null;
  }

  /// 新增一条待办（**校验在先，落库在后**；不假报成功）。
  ///
  /// [estimatedMinutes] = 预估时长（分钟；`null` = 未填，**不伪装默认值**）。
  /// 5–480、步进 5，非法 → 整次拒绝（[errEstimatedMinutesInvalid]），
  /// **不截断、不钳制**（PA-1A · B6）。与 `dueTime` 无耦合：无截止时刻时
  /// 它只作为空闲计算的输入（B7）。
  ///
  /// ⚠️ **AD-018 新任务默认提醒**：未显式指定 `reminder` 时写入
  ///   [kTodoNewTaskDefaultReminder]（明确的提前 10 分钟 + 静默 + 通知栏，
  ///   不再有全局默认可跟随）。迁移存量 null 的零追发语义不受影响
  ///   （AD-029② 只约束**存量**，不约束新建）。
  Future<CommandOutcome> add({
    required String title,
    String dueISO = '',
    bool reuseMatching = false,
    String? expiryLinkId,
    String repeat = '',
    String note = '',
    String source = todoSourceManual,
    String? dueTime,
    Map<String, dynamic>? reminder,
    int? estimatedMinutes,
    List<String> images = const <String>[],
  }) async {
    if (!recordImagesWritable(images)) {
      return CommandOutcome.failOf(_errImagesInvalid);
    }
    final input = <String, dynamic>{
      'title': title,
      'dueISO': dueISO,
      'repeat': repeat,
      'note': note,
      'source': source,
    };
    final validation = todoValidateTask(input);
    if (validation['ok'] != true) {
      return CommandOutcome.failOf(validation['err']! as String);
    }
    final normalizedDueTime = todoNormalizeDueTime(dueTime);
    if (dueTime != null && normalizedDueTime == null) {
      return CommandOutcome.failOf(_errDueTimeInvalid);
    }
    // ⚠️ PA-1A · B6：预估时长**写侧整次拒绝**——超 5–480 或非 5 步进都不写入
    //   （读侧 `todoNormalizeEstimatedMinutes` 会把它收敛成 null，那是给盘上
    //   历史脏值的；写侧若照收敛就变成「静默丢值」，故先拒绝）。
    if (!_estimatedMinutesWritable(estimatedMinutes)) {
      return CommandOutcome.failOf(errEstimatedMinutesInvalid);
    }
    final normalizedEstimated = todoNormalizeEstimatedMinutes(estimatedMinutes);
    // ⚠️ B04-1（AD-018）：新建未显式给提醒 → 落默认配置（不是 null）。
    final effectiveReminder = reminder ?? kTodoNewTaskDefaultReminder;
    final normalizedReminder = todoNormalizeReminder(effectiveReminder);
    if (normalizedReminder == null) {
      return CommandOutcome.failOf(_errReminderInvalid);
    }
    // 联动和待办分开保存。按联动 ID 重试时只认这次生成的待办，不能借用同名手动记录。
    final linkedId = expiryLinkId == null ? null : 't-$expiryLinkId';
    TodoTask? match;
    final result = await store.mutate((List<TodoTask> tasks) {
      if (linkedId != null) {
        match = tasks.where((t) => t['id'] == linkedId).firstOrNull;
        if (match != null) return tasks;
      } else if (reuseMatching) {
        for (final task in tasks) {
          if (task['done'] != true &&
              task['title'] == title.trim() &&
              task['dueISO'] == dueISO &&
              task['dueTime'] == normalizedDueTime) {
            match = task;
            return tasks;
          }
        }
      }
      final task = todoMakeTaskV2(<String, dynamic>{
        ...input,
        'id': ?linkedId,
        'now': coreNow(),
      });
      task['dueTime'] = normalizedDueTime;
      task['reminder'] = normalizedReminder;
      // ⚠️ PA-1A · v3：显式落键（null 也写 = 未填）；`todoMakeTaskV2` 只补
      //   v2 四字段，v3 字段由本层写入（见 `todo.dart` 的迁移注释）。
      task['estimatedMinutes'] = normalizedEstimated;
      if (images.isNotEmpty) task['images'] = List<String>.of(images);
      return <TodoTask>[...tasks, task];
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    final created = match ?? (result['tasks']! as List<TodoTask>).last;
    return CommandOutcome.okOf(<String, dynamic>{
      'task': created,
      'plan': planOf(created),
    });
  }

  /// 编辑一条待办（**id / createdAt 不变**；未提及字段保持原样）。
  ///
  /// ⚠️ **deadlineRevision 只在显式改期时 +1**（§2.2）：patch 提到 `dueISO`
  ///   或 `dueTime` 且**值真的变了** → +1；仅改提醒配置 / 标题等 → 不变。
  /// ⚠️ patch 的 `reminder` 传 Map（闭集校验，不合法 → 整次拒绝）。
  /// ⚠️ patch 的 `estimatedMinutes`（PA-1A）：`int` 或在场 `null`（= 清空为
  ///   未填）；超 5–480 / 非 5 步进 / 非 int → 整次拒绝
  ///   （[errEstimatedMinutesInvalid]），**不截断、不钳制**。只改时长**不**
  ///   动 `deadlineRevision`（不是改期）。
  /// ⚠️ **PA-2A 顺延计数**：patch 的 `postponeCount` 一律**剔除**（不许直改，
  ///   与 `deadlineRevision` 同款）；只看**编辑前后 `dueISO` 落库值** —— 严格
  ///   变晚 → +1，不变 / 变早 / 只改 `dueTime` → 保持（设计第二章 §3.4）。
  /// ⚠️ **B03-1**：对「patch 合并后的**写入意图**」补 [todoValidateTask] 同款
  ///   校验（标题非空 / 重复需到期日 / 日期真实）——空标题落库会在下次读取
  ///   时被迁移丢条目 → 整库判 corrupted；「重复 + 清空到期日」与新增路径
  ///   同因拒绝（`repeat_need_due`），不再静默改不重复（AUX-AC-31 两入口同因）。
  Future<CommandOutcome> edit(String taskId, Map<String, dynamic> patch) async {
    if (taskId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final normalizedDueTime = patch.containsKey('dueTime')
        ? todoNormalizeDueTime(patch['dueTime'])
        : null;
    if (patch.containsKey('dueTime') &&
        patch['dueTime'] != null &&
        normalizedDueTime == null) {
      return CommandOutcome.failOf(_errDueTimeInvalid);
    }
    // ⚠️ PA-1A · B6：预估时长同 add 口径（写侧整次拒绝）；patch 显式 null =
    //   清空为未填。非 int 也拒绝——若照读侧收敛会**静默清掉已填时长**。
    if (patch.containsKey('estimatedMinutes') &&
        !_estimatedMinutesWritable(patch['estimatedMinutes'])) {
      return CommandOutcome.failOf(errEstimatedMinutesInvalid);
    }
    if (patch.containsKey('images') && !recordImagesWritable(patch['images'])) {
      return CommandOutcome.failOf(_errImagesInvalid);
    }
    final normalizedReminder = todoNormalizeReminder(patch['reminder']);
    if (patch.containsKey('reminder') &&
        patch['reminder'] != null &&
        normalizedReminder == null) {
      return CommandOutcome.failOf(_errReminderInvalid);
    }
    String? validationErr;
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) return null;
      final before = tasks[idx];
      // ⚠️ 完成的任务**不可编辑**（工具层既有口径；完成 / 撤销走各自命令）。
      if (before['done'] == true) return null;
      // ⚠️ PA-2A：`postponeCount` 不许经 patch 直改（仿 `deadlineRevision`）——
      //   只由本层按「`dueISO` 落库值严格变晚 +1 / 完成清零」算好写回。
      final sanitized = Map<String, dynamic>.of(patch)
        ..remove('id')
        ..remove('createdAt')
        ..remove('source')
        ..remove('deadlineRevision') // ⚠️ 版本号不许直改（只能随改期 +1）
        ..remove('ledger') // ⚠️ 提醒账归 S4 的排程生命周期
        ..remove('postponeCount');
      // ⚠️ B03-1：先在「合并意图」上校验（`todoEditTask` 会把「重复 + 无到期」
      //   静默清成不重复、非法日期清成空——校验合并结果会漏掉这两类）。
      //   与 add 用同一份 [todoValidateTask]（错误码逐字沿用，AUX-AC-31）。
      final intent = <String, dynamic>{
        'title': sanitized.containsKey('title')
            ? sanitized['title']
            : before['title'],
        'dueISO': sanitized.containsKey('dueISO')
            ? sanitized['dueISO']
            : before['dueISO'],
        'repeat': sanitized.containsKey('repeat')
            ? sanitized['repeat']
            : before['repeat'],
      };
      final intentValidation = todoValidateTask(intent);
      if (intentValidation['ok'] != true) {
        validationErr = intentValidation['err'] as String?;
        return null;
      }
      final next = todoEditTask(before, sanitized);
      // ⚠️ 再校验**合并结果**本身（B03-1：patch 合并结果可落空标题 → 整库
      //   判损坏；任何形状异常都在落库前整次拒绝）。
      final mergedValidation = todoValidateTask(next);
      if (mergedValidation['ok'] != true) {
        validationErr = mergedValidation['err'] as String?;
        return null;
      }
      // ⚠️ 比较「**编辑前** vs **编辑后**」的落库值（不是 patch 原始值 ——
      //   patch 未提到的字段在 next 里保持原值 → 恒不 bump；PRO-AC-49 尾句：
      //   「相同截止的普通编辑不新增次数」）。
      final dueChanged = (before['dueISO'] ?? '') != (next['dueISO'] ?? '');
      if (patch.containsKey('dueTime')) next['dueTime'] = normalizedDueTime;
      final timeChanged =
          todoNormalizeDueTime(before['dueTime']) !=
          todoNormalizeDueTime(next['dueTime']);
      if (patch.containsKey('reminder')) next['reminder'] = normalizedReminder;
      if (dueChanged || timeChanged) {
        next['deadlineRevision'] =
            todoNormalizeDeadlineRevision(before['deadlineRevision']) + 1;
        // 终局只属于旧截止版本。保留技术代，下一次排程由指挥器递增。
        final ledger = todoNormalizeLedger(before['ledger']);
        if (ledger != null &&
            const {
              'consumed',
              'skipped',
              'canceled',
            }.contains(ledger['state'])) {
          next['ledger'] = <String, dynamic>{
            'generation': ledger['generation'],
            'state': 'unplanned',
          };
        }
      } else {
        next['deadlineRevision'] = todoNormalizeDeadlineRevision(
          before['deadlineRevision'],
        );
      }
      // ⚠️ PA-2A · 顺延计数（设计第二章 §3.4 / §9 A8）：与 `deadlineRevision`
      //   同款 —— **只由本层按「编辑前后落库值」算好写入**（patch 直给的已在
      //   sanitized 里剔除）。
      //   · `dueISO` **严格变晚** → +1（含对话里「把 X 挪到明天」；工单 §8-4）；
      //   · 不变 / 变早 / 只改时刻 → 保持（不是顺延；只改时刻只动 revision）。
      //   ⚠️ 旧值过 [todoNormalizePostponeCount]（缺键 / 脏值 → 0，不猜）。
      final postponeBase = todoNormalizePostponeCount(before['postponeCount']);
      if (_dueStrictlyLater(before['dueISO'], next['dueISO'])) {
        next['postponeCount'] = postponeBase + 1;
      } else {
        next['postponeCount'] = postponeBase;
      }
      final nextList = List<TodoTask>.of(tasks);
      nextList[idx] = next;
      return nextList;
    });
    if (result['ok'] != true) {
      // ⚠️ B03-1：校验拒绝（fn 返回 null 且带 L1 错误码）优先如实回码
      //   （与 add 同码表；「notFound」覆盖不存在与已完成两种 fn 拒绝）。
      if (validationErr != null) return CommandOutcome.failOf(validationErr!);
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['tasks']! as List<TodoTask>).firstWhere(
      (TodoTask t) => t['id'] == taskId,
      orElse: () => <String, dynamic>{},
    );
    return CommandOutcome.okOf(<String, dynamic>{
      'task': updated,
      'plan': planOf(updated),
    });
  }

  /// 完成（**1 步**；重复任务生成唯一一条下一期，沿 todo F-05 / PRO-AC-57）。
  ///
  /// ⚠️ 下一期 = **新 task、新 revision**（初始 1、独立账；PRO-AC-28）。
  /// ⚠️ 已完成 → 幂等失败（`already_done`），不重写、不再生（PRO-AC-53/55）。
  /// ⚠️ **AD-031 下一期提醒继承父代**：spawn 原样继承父代 `reminder` 配置
  ///   （显式配置原样继承、同版本资格规则不变；父代 null / 迁移存量 → 子代
  ///   同样不提醒且文案如实；**不按新任务默认另配**——与 AD-029②「迁移不
  ///   赋予新提醒资格」一致）。core_logic 的 spawn 不复制该字段，继承在
  ///   命令层落库点补齐（经本命令生成下一期的唯一落库路径）。
  /// ⚠️ **AD-035 下一期继承截止时刻**：`dueTime` 由 core_logic 的 spawn
  ///   （`todoCompleteTask` → `todoSpawnRepeatTask`）同推——父代有时刻则
  ///   下一期保留时刻，仅日期父代维持仅日期；本层不经手（与 AD-031 的
  ///   reminder 继承分层：时刻在 core、提醒配置在命令层）。
  /// ⚠️ **PA-2A 完成清零**：被完成的这一条 `postponeCount` 落 `0`（设计
  ///   第二章 §3.4 / §9 A8）；生成 / 复用的下一期是另一条任务，计数归它
  ///   自己（新一期从 0 起、已顺延过的下一期不被父代完成清掉），本层不动。
  Future<CommandOutcome> complete(String taskId) async {
    String? l1Err;
    String? generatedId;
    final result = await store.mutate((List<TodoTask> tasks) {
      final r = todoCompleteTask(
        tasks,
        taskId,
        todoTodayIso(coreNow()),
        coreNow(),
      );
      if (r['ok'] != true) {
        l1Err = r['err'] as String?;
        return null;
      }
      final generated = r['generated'];
      final list = List<TodoTask>.of(r['tasks']! as List<TodoTask>);
      // ⚠️ PA-2A：完成清零顺延计数（设计第二章 §3.4 / §9 A8）。L1
      //   `todoCompleteTask` → `todoEditTask` 只做「保留旧值」，清零在本层；
      //   只清**被完成的这一条**（`taskId`）——下一期是另一条任务，计数归它
      //   自己（生成的新一期缺键 = 0；复用的既有下一期若已顺延过则保持）。
      // ⚠️ 取消完成（`uncomplete`）**不恢复**旧计数（设计未规定恢复；评审
      //   C11 / T7）。要不要保留旧值待产品拍板——若拍板恢复，需要在完成时
      //   暂存旧计数（新增字段或旁路存储），不能靠现有字段重建。
      //   ⚠️ 2026-12-14 产品裁决：本批**不恢复**；`commands_test.dart` 的
      //   C11 用例已把「撤销不恢复」钉成显式验收口径。
      final completedIdx = list.indexWhere((TodoTask t) => t['id'] == taskId);
      if (completedIdx >= 0) {
        list[completedIdx]['postponeCount'] = 0;
      }
      if (generated is Map) {
        final gid = generated['id'] as String?;
        final idx = gid == null
            ? -1
            : list.indexWhere((TodoTask t) => t['id'] == gid);
        if (idx >= 0) {
          list[idx] = todoMigrateTaskToV2(list[idx])!;
          // Series identity belongs to the v2 persistence boundary; the core
          // spawn remains v1-shaped for the L1 golden contract.
          final parent = list.firstWhere((t) => t['id'] == taskId);
          final series = parent['seriesId'];
          list[idx]['seriesId'] = series is String && series.isNotEmpty
              ? series
              : taskId;
          list[idx]['occurrenceId'] = list[idx]['dueISO'];
          // ⚠️ AD-031：原样继承父代提醒配置（null 仍 null = 不提醒，不另配默认）。
          final parentIdx = list.indexWhere((TodoTask t) => t['id'] == taskId);
          if (parentIdx >= 0) {
            list[idx]['reminder'] = todoNormalizeReminder(
              list[parentIdx]['reminder'],
            );
          }
          generatedId = list[idx]['id'] as String?;
        }
      }
      return list;
    });
    if (result['ok'] != true) {
      // ⚠️ mutate 的 `notFound` 覆盖「不存在」与「已完成」两种 fn 拒绝 →
      //   用闭包捕获的 L1 错误码区分（幂等态如实区分，PRO-AC-53/55）。
      if (l1Err == 'already_done') return CommandOutcome.failOf(errAlreadyDone);
      if (l1Err == 'not_found') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    return CommandOutcome.okOf(<String, dynamic>{
      'completedId': taskId,
      'generatedId': generatedId,
      'tasks': result['tasks'],
    });
  }

  /// 取消完成（**AD-032 配套，C02-1**）：只把本条回退为未完成。
  ///
  /// ⚠️ **唯一撤销语义**（批 10 收口）：原 `undoComplete`（整体回滚含下一期）
  ///   已删——数据中心与聊天撤销统一走本命令，**只回退本条**——不动已生成
  ///   的下一期、不增提醒额度（PRO-AC-42 不追历史额度；下一期若需撤走删除
  ///   入口，不借撤销）。L1 `todoUndoComplete` 保留 core_logic（金样本钉住）。
  /// ⚠️ **15 秒硬窗口（B08-3 / AD-032 立规、AD-034 修订数值）**：完成时刻起
  ///   `todoUndoMs`（15 秒）内才可撤销（`0 ≤ now − doneAt < 15000`；恰
  ///   15 秒整 = 已超窗）。超窗如实
  ///   拒绝（[errUndoWindowExpired]），**只回退本条的语义不变**。完成时刻以
  ///   落库 `doneAt` 为准（**ISO 时间戳串**，`todoCompleteTask` 经
  ///   `todoToTimestamp` 写入；读取统一走 L1 `todoToMillis`，与
  ///   `PersistedTodoRepository` 同源）；缺 / 坏 `doneAt`
  ///   的历史完成条无法证明窗口 → 同样拒绝（不猜）。
  Future<CommandOutcome> uncomplete(
    String taskId, {
    DateTime Function()? clock,
  }) async {
    final atMs = ((clock ?? coreNow)()).millisecondsSinceEpoch;
    String? err;
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) {
        err = 'not_found';
        return null;
      }
      if (tasks[idx]['done'] != true) {
        err = _errNotDone;
        return null;
      }
      final doneAt = tasks[idx]['doneAt'];
      // ⚠️ **落库形态 = ISO 时间戳串**（`todoCompleteTask` 经 `todoToTimestamp`
      //   写入；`todoNormTask` 亦归一化为同一形态）→ 统一走 L1 `todoToMillis`
      //   解析（num / ISO 串都吃；无法解析 → 0 = 无法证明窗口）。
      final ts = todoToMillis(doneAt);
      // ⚠️ 窗口判定：`0 ≤ elapsed < 15s`；负值（时钟回拨）/ 恰 15 秒整 / 缺
      //   doneAt → 一律按超窗拒绝（不猜、不放宽）。
      if (ts <= 0 || atMs < ts || atMs - ts >= todoUndoMs) {
        err = errUndoWindowExpired;
        return null;
      }
      final r = todoUncompleteTask(tasks, taskId);
      if (r['ok'] != true) {
        err = r['err'] as String?;
        return null;
      }
      return List<TodoTask>.of(r['tasks']! as List<TodoTask>);
    });
    if (result['ok'] != true) {
      if (err == 'not_found') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      if (err != null) return CommandOutcome.failOf(err!);
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final reverted = (result['tasks']! as List<TodoTask>).firstWhere(
      (TodoTask t) => t['id'] == taskId,
      orElse: () => <String, dynamic>{},
    );
    return CommandOutcome.okOf(<String, dynamic>{
      'task': reverted,
      'tasks': result['tasks'],
    });
  }

  /// 删除一条（**数据中心手动删除**，Android 增量；PRO-AC-41）。
  ///
  /// ⚠️ 取消排程 / 滤旧回调归 S4（写成功后钩子）；本层只删数据。
  Future<CommandOutcome> delete(
    String taskId, {
    bool Function(TodoTask)? matches,
  }) async {
    var changed = false;
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) return null;
      if (matches != null && !matches(tasks[idx])) {
        changed = true;
        return null;
      }
      return <TodoTask>[...tasks.sublist(0, idx), ...tasks.sublist(idx + 1)];
    });
    if (changed) return CommandOutcome.failOf('todo_changed');
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'tasks': result['tasks']});
  }

  /// 设置提醒配置（**不改截止** → revision 不变，PRO-AC-42）。
  ///
  /// `reminder` 传 null = **未配置**（迁移语义）；传 Map = 显式配置
  /// （`mode:'off'` = 用户显式关闭 —— 两者区分保存，U16）。
  Future<CommandOutcome> setReminder(
    String taskId,
    Map<String, dynamic>? reminder,
  ) async {
    final normalized = reminder == null
        ? null
        : todoNormalizeReminder(reminder);
    if (reminder != null && normalized == null) {
      return CommandOutcome.failOf(_errReminderInvalid);
    }
    return _patchReminderFields(taskId, <String, dynamic>{
      'reminder': normalized,
    });
  }

  /// DST overlap 消歧（选第一次 / 第二次；PRO-AC-68/70 的持久化面）。
  ///
  /// ⚠️ 只写 `occurrence`；重过资格门 / 窗 / DND / 版本门归 S4（§3.7）。
  /// ⚠️ 仅对 `reminder != null` 的任务有意义：未配置 → `reminder_not_configured`。
  Future<CommandOutcome> resolveReminderAmbiguity(
    String taskId,
    int occurrence,
  ) async {
    if (occurrence != 1 && occurrence != 2) {
      return CommandOutcome.failOf(_errOccurrenceInvalid);
    }
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) return null;
      final before = tasks[idx];
      final reminder = todoNormalizeReminder(before['reminder']);
      if (reminder == null) return null;
      final next = Map<String, dynamic>.of(before);
      next['reminder'] = <String, dynamic>{
        ...reminder,
        'occurrence': occurrence,
      };
      return <TodoTask>[
        ...tasks.sublist(0, idx),
        next,
        ...tasks.sublist(idx + 1),
      ];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        // ⚠️ 「任务不存在」与「任务存在但未配置提醒」在 fn 里返回同一种 null
        //   → 读一次以区分（读失败如实失败）。
        final state = await store.loadState();
        if (TodoStore.isReadError(state.state)) {
          return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
        }
        final exists = state.tasks.any((TodoTask t) => t['id'] == taskId);
        return CommandOutcome.failOf(
          exists ? _errReminderNotConfigured : CommandOutcome.reasonNotFound,
        );
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['tasks']! as List<TodoTask>).firstWhere(
      (TodoTask t) => t['id'] == taskId,
      orElse: () => <String, dynamic>{},
    );
    return CommandOutcome.okOf(<String, dynamic>{
      'task': updated,
      'plan': planOf(updated),
    });
  }

  /// 只动提醒两字段（不改截止 / 不 bump revision 的公共路径）。
  Future<CommandOutcome> _patchReminderFields(
    String taskId,
    Map<String, dynamic> fields,
  ) async {
    final result = await store.mutate((List<TodoTask> tasks) {
      final idx = tasks.indexWhere((TodoTask t) => t['id'] == taskId);
      if (idx < 0) return null;
      final before = tasks[idx];
      final sanitized = Map<String, dynamic>.of(fields)
        ..remove('deadlineRevision')
        ..remove('ledger');
      final next = todoEditTask(before, sanitized);
      next['deadlineRevision'] = todoNormalizeDeadlineRevision(
        before['deadlineRevision'],
      );
      final nextList = List<TodoTask>.of(tasks);
      nextList[idx] = next;
      return nextList;
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['tasks']! as List<TodoTask>).firstWhere(
      (TodoTask t) => t['id'] == taskId,
      orElse: () => <String, dynamic>{},
    );
    return CommandOutcome.okOf(<String, dynamic>{
      'task': updated,
      'plan': planOf(updated),
    });
  }
}

/// 原因码：`dueTime` 形状不合法（非 'HH:mm' 两段两位）。
const String _errDueTimeInvalid = 'due_time_invalid';

/// 原因码：提醒配置形状不合法（集外 mode / offset / customAt）。
const String _errReminderInvalid = 'reminder_invalid';

const String _errImagesInvalid = 'images_invalid';

/// 原因码：预估时长不合法（PA-1A · B6）——超出 5–480 分钟、非 5 分钟步进，
/// 或写侧收到非 `int`（整次拒绝；不截断、不钳制）。
const String errEstimatedMinutesInvalid = 'estimated_minutes_invalid';

/// 预估时长的**用户可读范围提示**（PA-1A · B6）。
///
/// 命令层只回稳定原因码 [errEstimatedMinutesInvalid]（不带中文，见
/// `command_outcome.dart` 的口径）；本常量是这条规则唯一的用户可读口径，
/// 供各入口（工具卡 / 数据中心表单）按同一码表渲染，避免各自另写一版范围。
/// 范围数字取自 core_logic 的同一组常量（不另写死，防规则漂移）。
const String kTodoEstimatedMinutesRangeText =
    '预估时长要填 $todoEstimatedMinutesMin–'
    '$todoEstimatedMinutesMax 分钟、'
    '步进 $todoEstimatedMinutesStep 分钟；这条没有写入。';

/// 原因码：overlap 消歧值不是 1 / 2。
const String _errOccurrenceInvalid = 'occurrence_invalid';

/// 原因码：任务存在但提醒未配置（消歧无处可写）。
const String _errReminderNotConfigured = 'reminder_not_configured';

/// 原因码：目标已完成（幂等拒绝：不重写、不再生，PRO-AC-53/55）。
const String errAlreadyDone = 'already_done';

/// 原因码：目标不在完成状态（取消完成无处可回退）。
const String _errNotDone = 'todo_not_done';

/// 原因码：超过 15 秒撤销硬窗口（AD-032 立规、AD-034 修订数值；只回退本条的语义不变）。
const String errUndoWindowExpired = 'undo_window_expired';

/// **新任务默认提醒配置**：明确的「提前 10 分钟 + 静默 + 通知栏」。
///
/// ⚠️ 不再有「跟随全局」：新建未显式给提醒时就落这份具体配置，编辑时看到
///   的也是同一份；迁移存量 null 仍保持不提醒（零追发，AD-029②）。
const Map<String, dynamic> kTodoNewTaskDefaultReminder = <String, dynamic>{
  'mode': 'offset',
  'offset': '10m',
  'sound': 'silent',
  'channel': 'notification',
};

/// 预估时长的**写侧形状**（PA-1A · B6）：`null` = 清空 / 未填（合法）；
/// 非空必须是 5–480、步进 5 的 `int`（非 `int` / 越界 / 非步进 → `false`，
/// 调用方**整次拒绝**，不截断、不钳制）。
bool _estimatedMinutesWritable(Object? raw) =>
    raw == null || todoNormalizeEstimatedMinutes(raw) != null;

/// `dueISO` 的**落库值**是否严格变晚（PA-2A 顺延判定；设计第二章 §3.4）。
///
/// ⚠️ 只比较**两个真实日历日**：编辑前没有到期日 → 设了到期日**不算顺延**
///   （「从某天变成有截止」没有先后可比；晚间卡「已顺延 N 天」只能是事实）；
///   反过来清空到期日也不算。变早 / 不变由调用方按「保持」处理。
/// ⚠️ 入参取**归一化后的落库值**（`todoNormTask` 输出：`YYYY-MM-DD` 或 `''`）。
bool _dueStrictlyLater(Object? before, Object? after) =>
    todoIsRealDate(before) &&
    todoIsRealDate(after) &&
    todoDayDiffIso(before, after) > 0;

/// 存储层 reason → 命令层原因码（稳定码表，两入口同因）。
String _saveReasonOf(String? reason) {
  switch (reason) {
    case 'readFailed':
      return CommandOutcome.reasonReadFailed;
    case 'saveFailed':
      return CommandOutcome.reasonSaveFailed;
    default:
      return CommandOutcome.reasonSaveFailed;
  }
}
