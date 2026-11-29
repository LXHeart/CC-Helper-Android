// ============================================================================
// agent/commands/notes_commands.dart —— 笔记域权威写入口（批 9 · §2.4）
// ----------------------------------------------------------------------------
// 【命令集】add / append（正文追加）/ update / delete
//
// 【校验（唯一一份；两入口同因失败 AUX-AC-31）】
//   · **显式标题**：可空；非空时 ≤ 50 Unicode 码点（NOTE-AC-16 候选口径）；
//   · **正文**：非全空白；≤ 5000 Unicode 码点（换行按 1 码点计，不按字节）；
//   · **超限不静默裁剪**（校验失败整次拒绝、保留输入，NOTE-AC-16）；
//   · **派生标题不落库**：title 为空 / null → 列表与卡片按正文首行现算
//     （§2.1；派生首行不套显式标题 50 字拒绝规则，其呈现归读侧）；
//   · source：写侧产生 manual / voice / chat（agent-tools §8 经 AD-039①
//     修订：chat = 对话轮打字创建；表单 / 数据中心录入仍 manual）。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../storage/envelope.dart';
import '../../storage/storage_service.dart';
import 'command_outcome.dart';

/// 显式标题的码点上限（NOTE-AC-16 候选）。
const int kNoteTitleMaxCodePoints = 50;

/// 正文的码点上限（NOTE-AC-16 候选）。
const int kNoteBodyMaxCodePoints = 5000;

/// Unicode 码点数（**不按 UTF-16 代码单元**：非 BMP 字符算 1 个码点）。
int noteCodePoints(String text) => text.runes.length;

/// 文本是否**全空白**（null / 空串 / 只含空白字符）。
bool noteIsBlank(String? text) => text == null || text.trim().isEmpty;

/// 笔记域命令层（唯一落库入口；经 [NotesStore] 的串行写队列）。
class NotesCommands {
  /// 构造笔记命令层。
  NotesCommands(this.store);

  /// 笔记存储层。
  final NotesStore store;

  /// 新建一条笔记（`title` 传 null / 空 = 派生标题路径）。
  Future<CommandOutcome> add({
    String? title,
    required String body,
    String source = 'manual',
  }) async {
    final failure = _validateNote(title: title, body: body);
    if (failure != null) return CommandOutcome.failOf(failure);
    final now = coreNow().millisecondsSinceEpoch;
    final result = await store.mutate((List<Note> notes) {
      final note = Note(
        id: 'n$now-n${_noteSeq++}',
        title: noteIsBlank(title) ? null : title,
        body: body,
        createdAt: now,
        updatedAt: now,
        source: _normSource(source),
      );
      return <Note>[...notes, note];
    });
    if (result['ok'] != true) {
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    final created = (result['notes']! as List<Note>).last;
    return CommandOutcome.okOf(<String, dynamic>{'note': created.toMap()});
  }

  /// 正文追加（**对话 2000 输入受限时的续写路径**；更新时间推进）。
  ///
  /// ⚠️ 追加后整篇仍受 5000 码点上限（超限整次拒绝、原文不动）。
  Future<CommandOutcome> append(String noteId, {required String text}) async {
    if (noteId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (noteIsBlank(text)) return CommandOutcome.failOf(errNoteBodyEmpty);
    final result = await store.mutate((List<Note> notes) {
      final idx = notes.indexWhere((Note n) => n.id == noteId);
      if (idx < 0) return null;
      final before = notes[idx];
      final merged = '${before.body}$text';
      if (noteCodePoints(merged) > kNoteBodyMaxCodePoints) {
        return null;
      }
      final next = Note(
        id: before.id,
        title: before.title,
        body: merged,
        createdAt: before.createdAt,
        updatedAt: coreNow().millisecondsSinceEpoch,
        source: before.source,
      );
      return <Note>[...notes.sublist(0, idx), next, ...notes.sublist(idx + 1)];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        // ⚠️ fn 的 null 覆盖「不存在」与「合并超限」→ 用一次**纯读**区分
        //   （同因失败：超限在 add / append 给同一码）。
        final state = await store.loadState();
        if (NotesStore.isReadError(state.state)) {
          return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
        }
        final exists = state.notes.any((Note n) => n.id == noteId);
        return CommandOutcome.failOf(
          exists ? errNoteBodyTooLong : CommandOutcome.reasonNotFound,
        );
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['notes']! as List<Note>).firstWhere(
      (Note n) => n.id == noteId,
      orElse: () => _emptyNote,
    );
    return CommandOutcome.okOf(<String, dynamic>{'note': updated.toMap()});
  }

  /// 更新（显式标题 / 正文；未提及字段保持；更新时间推进）。
  ///
  /// ⚠️ `title: ''` / null = **清空显式标题**（回到派生标题路径，U3）。
  Future<CommandOutcome> update(
    String noteId, {
    String? title,
    String? body,
  }) async {
    if (noteId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final wantsBody = body != null;
    final wantsTitle = title != null;
    if (!wantsBody && !wantsTitle) {
      return CommandOutcome.failOf(CommandOutcome.reasonInvalidInput);
    }
    final failure = _validateNote(title: wantsTitle ? title : null, body: body);
    if (failure != null && !(failure == errNoteBodyEmpty && !wantsBody)) {
      // ⚠️ 未提及正文时「正文空」校验不适用（正文保持原样）。
      return CommandOutcome.failOf(failure);
    }
    final result = await store.mutate((List<Note> notes) {
      final idx = notes.indexWhere((Note n) => n.id == noteId);
      if (idx < 0) return null;
      final before = notes[idx];
      final next = Note(
        id: before.id,
        title: wantsTitle ? (noteIsBlank(title) ? null : title) : before.title,
        body: wantsBody ? body : before.body,
        createdAt: before.createdAt,
        updatedAt: coreNow().millisecondsSinceEpoch,
        source: before.source,
      );
      return <Note>[...notes.sublist(0, idx), next, ...notes.sublist(idx + 1)];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    final updated = (result['notes']! as List<Note>).firstWhere(
      (Note n) => n.id == noteId,
      orElse: () => _emptyNote,
    );
    return CommandOutcome.okOf(<String, dynamic>{'note': updated.toMap()});
  }

  /// 删除一条（**强确认在入口层**；命令只执行已确认的删除）。
  Future<CommandOutcome> delete(String noteId) async {
    if (noteId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final result = await store.mutate((List<Note> notes) {
      final idx = notes.indexWhere((Note n) => n.id == noteId);
      if (idx < 0) return null;
      return <Note>[...notes.sublist(0, idx), ...notes.sublist(idx + 1)];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'deletedId': noteId});
  }

  /// 笔记输入校验（add / update 共用一份 → 两入口同因失败）。
  String? _validateNote({String? title, String? body}) {
    if (body != null) {
      if (noteIsBlank(body)) return errNoteBodyEmpty;
      if (noteCodePoints(body) > kNoteBodyMaxCodePoints) {
        return errNoteBodyTooLong;
      }
    }
    if (title != null && !noteIsBlank(title)) {
      if (noteCodePoints(title) > kNoteTitleMaxCodePoints) {
        return errNoteTitleTooLong;
      }
    }
    return null;
  }
}

/// 同毫秒内建多条也不撞号的自增序号（只影响 id）。
int _noteSeq = 0;

/// 空笔记（`firstWhere` 的兜底形状；不参与任何业务语义）。
const Note _emptyNote = Note(
  id: '',
  body: '',
  createdAt: 0,
  updatedAt: 0,
  source: 'manual',
);

/// 来源归一化（**写侧只产生 manual / voice / chat**；`chat` = AD-039①
/// 对话轮来源；集外收敛 manual）。
String _normSource(Object? source) => source == 'voice'
    ? 'voice'
    : source == 'chat'
    ? 'chat'
    : 'manual';

/// 原因码：正文全空白（NOTE-AC-16）。
const String errNoteBodyEmpty = 'note_body_empty';

/// 原因码：正文超 5000 码点（NOTE-AC-16）。
const String errNoteBodyTooLong = 'note_body_too_long';

/// 原因码：显式标题超 50 码点（NOTE-AC-16）。
const String errNoteTitleTooLong = 'note_title_too_long';

/// 存储层 reason → 命令层原因码（稳定码表）。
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
