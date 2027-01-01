// ============================================================================
// agent/commands/notes_commands.dart —— 笔记域权威写入口（批 9 · §2.4）
// ----------------------------------------------------------------------------
// 【命令集】add / append（正文追加）/ update / delete
//           + P1-6：renameTag / removeTag（标签管理）/
//             appendAttachmentSummary（附件文字回填追加为摘要）
//
// 【校验（唯一一份；两入口同因失败 AUX-AC-31）】
//   · **显式标题**：可空；非空时 ≤ 50 Unicode 码点（NOTE-AC-16 候选口径）；
//   · **正文**：非全空白；≤ 5000 Unicode 码点（换行按 1 码点计，不按字节）；
//   · **超限不静默裁剪**（校验失败整次拒绝、保留输入，NOTE-AC-16）；
//   · **派生标题不落库**：title 为空 / null → 列表与卡片按正文首行现算
//     （§2.1；派生首行不套显式标题 50 字拒绝规则，其呈现归读侧）；
//   · source：写侧产生 manual / voice / chat（agent-tools §8 经 AD-039①
//     修订：chat = 对话轮打字创建；表单 / 数据中心录入仍 manual）。
//   · **标签**（P1-6）：每条最多 maxTags 个（上限用户自选、默认 3，
//     Q2·PA-0B-gap）；每个 1–10 码点、不含换行、去重后校验（复用
//     物品分类 1–10 字口径）；非法 → 整次拒绝，不静默丢标签；
//   · **附件摘要**（P1-6）：追加后整篇 ≤ 2000 码点，超限整次拒绝、原文
//     不动（与正文追加同纪律）；摘要只追加，不改正文。
// ============================================================================

import '../../core_logic/core/core.dart';
import '../../storage/envelope.dart';
import '../../storage/raw_store.dart' show sameRaw;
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
  ///
  /// `historyLimit`：每篇修改记录保留条数（默认 [kNoteHistoryDefaultLimit]；
  /// 生产绑定由 `notesCommandsProvider` / `buildPersistedToolServices` 注入
  /// 设置值，写侧按它裁剪历史）。
  NotesCommands(this.store, {this.historyLimit = kNoteHistoryDefaultLimit});

  /// 笔记存储层。
  final NotesStore store;

  /// 每篇修改记录保留条数（1–1000；写侧裁剪口径，与设置页同一值）。
  final int historyLimit;

  /// 新建一条笔记（`title` 传 null / 空 = 派生标题路径）。
  ///
  /// `maxTags`：本条标签个数上限（默认 [kNoteMaxTags]；运行时由调用方传
  /// 用户设置值——Q2 拍板「上限由用户在设置里自选」，PA-0B-gap）。
  Future<CommandOutcome> add({
    String? title,
    required String body,
    List<String>? tags,
    String source = 'manual',
    int maxTags = kNoteMaxTags,
  }) async {
    final failure = validateNote(
      title: title,
      body: body,
      tags: tags,
      maxTags: maxTags,
    );
    if (failure != null) return CommandOutcome.failOf(failure);
    final now = coreNow().millisecondsSinceEpoch;
    final result = await _mutate((List<Note> notes) {
      final note = Note(
        id: 'n$now-n${_noteSeq++}',
        title: noteIsBlank(title) ? null : title,
        body: body,
        createdAt: now,
        updatedAt: now,
        source: _normSource(source),
        tags: _cleanTags(tags),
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
  Future<CommandOutcome> append(
    String noteId, {
    required String text,
    Note? expected,
  }) async {
    if (noteId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    if (noteIsBlank(text)) return CommandOutcome.failOf(errNoteBodyEmpty);
    var changed = false;
    final result = await _mutate((List<Note> notes) {
      final idx = notes.indexWhere((Note n) => n.id == noteId);
      if (idx < 0) return null;
      final before = notes[idx];
      if (expected != null && !sameRaw(before.toMap(), expected.toMap())) {
        changed = true;
        return null;
      }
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
        tags: before.tags,
        attachmentSummary: before.attachmentSummary,
      );
      return <Note>[...notes.sublist(0, idx), next, ...notes.sublist(idx + 1)];
    });
    if (changed) return CommandOutcome.failOf('note_conflict');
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

  /// 更新（显式标题 / 正文 / 标签；未提及字段保持；更新时间推进）。
  ///
  /// ⚠️ `title: ''` / null = **清空显式标题**（回到派生标题路径，U3）。
  /// ⚠️ `tags: null` = 保持；`tags: []` = 清空全部标签；其余 = 整组替换。
  ///
  /// `maxTags`：本条标签个数上限（默认 [kNoteMaxTags]；运行时由调用方传
  /// 用户设置值——Q2 拍板「上限由用户在设置里自选」，PA-0B-gap）。
  Future<CommandOutcome> update(
    String noteId, {
    Note? expected,
    String? title,
    String? body,
    List<String>? tags,
    int maxTags = kNoteMaxTags,
  }) async {
    if (noteId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final wantsBody = body != null;
    final wantsTitle = title != null;
    final wantsTags = tags != null;
    if (!wantsBody && !wantsTitle && !wantsTags) {
      return CommandOutcome.failOf(CommandOutcome.reasonInvalidInput);
    }
    final failure = validateNote(
      title: wantsTitle ? title : null,
      body: body,
      tags: tags,
      maxTags: maxTags,
    );
    if (failure != null && !(failure == errNoteBodyEmpty && !wantsBody)) {
      // ⚠️ 未提及正文时「正文空」校验不适用（正文保持原样）。
      return CommandOutcome.failOf(failure);
    }
    var changed = false;
    final result = await _mutate((List<Note> notes) {
      final idx = notes.indexWhere((Note n) => n.id == noteId);
      if (idx < 0) return null;
      final before = notes[idx];
      if (expected != null && !sameRaw(before.toMap(), expected.toMap())) {
        changed = true;
        return null;
      }
      final next = Note(
        id: before.id,
        title: wantsTitle ? (noteIsBlank(title) ? null : title) : before.title,
        body: wantsBody ? body : before.body,
        createdAt: before.createdAt,
        updatedAt: coreNow().millisecondsSinceEpoch,
        source: before.source,
        tags: wantsTags ? _cleanTags(tags) : before.tags,
        attachmentSummary: before.attachmentSummary,
      );
      return <Note>[...notes.sublist(0, idx), next, ...notes.sublist(idx + 1)];
    });
    if (changed) return CommandOutcome.failOf('note_conflict');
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
    final result = await _mutate((List<Note> notes) {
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

  /// 标签改名（P1-6：复用物品分类的管理模式——改名作用于全部带该标签的笔记；
  /// 笔记保留，只换标签名；新名已存在 → 拒绝重名，不静默合并）。
  ///
  /// 返回 `{'count': 改动的笔记条数}`；没有任何笔记带该标签 → notFound。
  Future<CommandOutcome> renameTag(String oldTag, String newTag) async {
    final oldName = oldTag.trim();
    final newName = newTag.trim();
    final failure = _validateTags(<String>[newName]);
    if (oldName.isEmpty || failure != null) {
      return CommandOutcome.failOf(failure ?? errNoteTagInvalid);
    }
    if (oldName == newName) {
      return CommandOutcome.okOf(<String, dynamic>{'count': 0});
    }
    var count = 0;
    var duplicate = false;
    final result = await _mutate((notes) {
      count = notes.where((n) => n.tags.contains(oldName)).length;
      if (count == 0) return null;
      duplicate = notes.any((n) => n.tags.contains(newName));
      if (duplicate) return null;
      return [
        for (final note in notes)
          if (note.tags.contains(oldName))
            _withNote(
              note,
              tags: [
                for (final tag in note.tags) tag == oldName ? newName : tag,
              ],
            )
          else
            note,
      ];
    });
    if (result['ok'] != true) {
      if (duplicate) return CommandOutcome.failOf(errNoteTagDuplicate);
      if (result['reason'] == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(result['reason'] as String?));
    }
    return CommandOutcome.okOf(<String, dynamic>{'count': count});
  }

  /// 标签删除（P1-6：从全部带该标签的笔记上摘掉它；笔记保留，只去标签）。
  ///
  /// 返回 `{'count': 改动的笔记条数}`；没有任何笔记带该标签 → notFound。
  Future<CommandOutcome> removeTag(String tag) async {
    final name = tag.trim();
    if (name.isEmpty) {
      return CommandOutcome.failOf(errNoteTagInvalid);
    }
    final state = await store.loadState();
    if (NotesStore.isReadError(state.state)) {
      return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
    }
    final count = state.notes.where((Note n) => n.tags.contains(name)).length;
    if (count == 0) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final result = await _mutate((List<Note> notes) {
      var changed = false;
      final next = <Note>[];
      for (final note in notes) {
        if (!note.tags.contains(name)) {
          next.add(note);
          continue;
        }
        changed = true;
        next.add(
          _withNote(
            note,
            tags: note.tags.where((String t) => t != name).toList(),
          ),
        );
      }
      return changed ? next : null;
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
      }
      return CommandOutcome.failOf(_saveReasonOf(reason));
    }
    return CommandOutcome.okOf(<String, dynamic>{'count': count});
  }

  /// 附件摘要追加（P1-6：附件图片 / PDF 的文字回填后追加为笔记附件摘要）。
  ///
  /// 口径：摘要只追加、不改正文；已有摘要时换行接续；追加后整篇仍受
  /// 2000 码点上限（超限整次拒绝、原文不动，与正文追加同纪律）。
  /// 出网口径不变：摘要是本机字段，随笔记出网仍受 [OutboundGuard] 约束。
  Future<CommandOutcome> appendAttachmentSummary(
    String noteId, {
    required String summary,
  }) async {
    if (noteId.isEmpty) {
      return CommandOutcome.failOf(CommandOutcome.reasonNotFound);
    }
    final text = summary.trim();
    if (text.isEmpty) {
      return CommandOutcome.failOf(errNoteSummaryEmpty);
    }
    final result = await _mutate((List<Note> notes) {
      final idx = notes.indexWhere((Note n) => n.id == noteId);
      if (idx < 0) return null;
      final before = notes[idx];
      final existing = before.attachmentSummary;
      final merged = (existing == null || existing.isEmpty)
          ? text
          : '$existing\n$text';
      if (merged.runes.length > kNoteAttachmentSummaryMaxCodePoints) {
        return null;
      }
      final next = _withNote(before, attachmentSummary: merged);
      return <Note>[...notes.sublist(0, idx), next, ...notes.sublist(idx + 1)];
    });
    if (result['ok'] != true) {
      final reason = result['reason'] as String?;
      if (reason == 'notFound') {
        // ⚠️ fn 的 null 覆盖「不存在」与「合并超限」→ 用一次**纯读**区分
        //   （与 append 正文同一口径）。
        final state = await store.loadState();
        if (NotesStore.isReadError(state.state)) {
          return CommandOutcome.failOf(CommandOutcome.reasonReadFailed);
        }
        final exists = state.notes.any((Note n) => n.id == noteId);
        return CommandOutcome.failOf(
          exists ? errNoteSummaryTooLong : CommandOutcome.reasonNotFound,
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

  /// 一次事务写：走 [NotesStore.mutate] 并带上本命令层的 [historyLimit]
  /// （修改历史在存储层自动记，命令层只负责把设置值带过去）。
  Future<Map<String, dynamic>> _mutate(
    List<Note>? Function(List<Note> notes) fn,
  ) => store.mutate(fn, historyLimit: historyLimit);

  /// 笔记输入校验（add / update 共用一份 → 两入口同因失败）。
  ///
  /// `maxTags` 必须经这里穿参给 [_validateTags]：add / update 是共用校验
  /// 入口，只改 `_validateTags` 签名而不穿这里，调用方传的上限会被默认值
  /// 静默吞掉（PA-0B-gap Q2 步骤 7）。
  static String? validateNote({
    String? title,
    String? body,
    List<String>? tags,
    int maxTags = kNoteMaxTags,
  }) {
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
    return _validateTags(tags, maxTags: maxTags);
  }

  /// 标签校验（null = 不改；其余逐条 trim 后校验：1–10 码点、不含换行、
  /// 不重名；总数 ≤ [maxTags]（默认 [kNoteMaxTags]，运行时应传用户设置
  /// 值），按原始传入个数计；非法 → 整次拒绝，不静默丢标签）。
  static String? _validateTags(
    List<String>? tags, {
    int maxTags = kNoteMaxTags,
  }) {
    if (tags == null) return null;
    if (tags.length > maxTags) return errNoteTooManyTags;
    final seen = <String>{};
    for (final tag in tags) {
      final cleaned = tag.trim();
      if (cleaned.isEmpty ||
          cleaned.runes.length > kNoteTagMaxCodePoints ||
          cleaned.contains('\n') ||
          cleaned.contains('\r')) {
        return errNoteTagInvalid;
      }
      if (!seen.add(cleaned)) return errNoteTagInvalid;
    }
    return null;
  }
}

/// 标签去空白（校验通过后落库用；null → 空列表）。
List<String> _cleanTags(List<String>? tags) {
  if (tags == null) return const <String>[];
  return tags.map((String tag) => tag.trim()).toList();
}

/// 只换标签 / 附件摘要的笔记拷贝（其余字段原样保留；更新时间推进）。
Note _withNote(Note note, {List<String>? tags, String? attachmentSummary}) {
  return Note(
    id: note.id,
    title: note.title,
    body: note.body,
    createdAt: note.createdAt,
    updatedAt: coreNow().millisecondsSinceEpoch,
    source: note.source,
    tags: tags ?? note.tags,
    attachmentSummary: attachmentSummary ?? note.attachmentSummary,
  );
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

/// 批量改名时目标名称已存在。
const String errNoteTagDuplicate = 'note_tag_duplicate';

/// 原因码：标签非法（空 / 超 10 字 / 含换行 / 重名；P1-6）。
const String errNoteTagInvalid = 'note_tag_invalid';

/// 原因码：标签超过上限（P1-6；上限为用户设置，默认 3）。
const String errNoteTooManyTags = 'note_too_many_tags';

/// 原因码：附件摘要全空白（P1-6）。
const String errNoteSummaryEmpty = 'note_summary_empty';

/// 原因码：附件摘要追加后超 2000 码点（P1-6）。
const String errNoteSummaryTooLong = 'note_summary_too_long';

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
