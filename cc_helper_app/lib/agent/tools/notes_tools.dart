// ============================================================================
// agent/tools/notes_tools.dart —— 笔记工具族（批 9 新域 · 需求稿 §6.4 工具表）
// ----------------------------------------------------------------------------
// 依据：需求稿 §6（U3 单一列表 / 纯文本 / 标题可空取正文首行）
//       + 工程设计 §2.1（独立信封）§2.4（命令层唯一写入口）§6（AD-024 出网）
//       + NOTE-AC-01~08（落库 / 失败 / 确认删除 / 多候选 / 损坏态 / 本地检索）
//       + P1-6（笔记升级：全文检索 + 标签 + 附件摘要；审阅报告 §五 P1-6）
//
// 【口径要点】
//   · **写路径只经 [NotesCommands]**（S1 冻结签名；本层不另开第二条落库路径）；
//   · 命令层稳定原因码 → 本层统一渲染为可读文案（两入口同因 AUX-AC-31）；
//   · `notes.query` = **本机检索**：卡片展示命中条目（标题 / 正文首行），回填
//     `outboundPolicy = countOnly`（回填只带 `{status, matchedCount}`，
//     不带任何已存标题 / 正文 —— U8 默认私有；最终出站守卫归 S7）；
//   · 删除 / 追问走既有歧义阶梯（确认门 OV-6；多关键词命中 → 候选卡）。
//   · P1-6：检索口径与列表页**同一份**（`Note.matchesQuery`：多词分词 AND，
//     标题 / 正文 / 标签 / 附件摘要都参与）；标签筛选走 `tag` 参数；
//     `notes.attachSummary` 只追加附件摘要，**不放宽出网口径**（写类回填
//     仍由 OutboundGuard 就地最小化，见 outbound_guard.dart）。
// ============================================================================

import '../../storage/envelope.dart'
    show Note, kNoteMaxTags, normalizeNoteAttachmentSummary, normalizeNoteTags;
import '../../storage/storage_service.dart' show NotesStore;
import '../card_helpers.dart';
import '../data_repositories.dart';
import '../domain_models.dart';
import '../json_utils.dart' show asString;
import '../tool_executor.dart' show originArgsOf;
import '../tool_registry.dart';
import '../commands/command_outcome.dart';
import '../commands/notes_commands.dart';

/// 笔记工具族（6 项）。
class NotesTools {
  /// 构造工具族（无状态）。
  const NotesTools();

  /// 全部笔记工具。
  List<ToolSpec> specs() => const <ToolSpec>[
    NotesAddTool(),
    NotesAppendTool(),
    NotesQueryTool(),
    NotesUpdateTool(),
    NotesDeleteTool(),
    NotesAttachSummaryTool(),
  ];
}

/// 笔记工具基类（命令层取用 + 目标定位 + 原因码渲染）。
abstract class _NotesTool extends ToolSpec {
  /// 构造工具。
  const _NotesTool({
    required super.id,
    required super.description,
    required super.jsonSchema,
    super.isWrite = false,
    super.needsConfirm = false,
    super.outboundPolicy,
  }) : super(module: CardModule.notes);

  /// 取笔记命令层（未接 → 如实失败，不静默成功）。
  NotesCommands commandsOf(ToolContext ctx) {
    final services = ctx.requireServices();
    final commands = services.notesCommands;
    if (commands == null) {
      throw const ToolReadException('笔记存储还没接上，这条操作暂时用不了。');
    }
    return commands;
  }

  /// 稳定原因码 → 可读文案（两入口同因：数据中心表单按同一码表渲染）。
  ///
  /// `maxTags`：超限文案里的标签个数上限（PA-0B-gap Q2：默认
  /// [kNoteMaxTags]，工具执行时传 `services.noteMaxTags`，与命令层校验
  /// 同值——文案不落后于校验；不出该码的路径走默认，无害）。
  String reasonText(String code, {int maxTags = kNoteMaxTags}) {
    switch (code) {
      case 'note_conflict':
        return '笔记已变更，请重新核对。';
      case CommandOutcome.reasonNotFound:
        return '没找到这条笔记，可能已经被删了。';
      case CommandOutcome.reasonReadFailed:
        return '笔记数据读不出来，这次没有改动任何数据。';
      case CommandOutcome.reasonSaveFailed:
        return '笔记没能写进去，可以再试一次。';
      case CommandOutcome.reasonInvalidInput:
        return '这条笔记缺了要改的内容，标题或正文至少要给一个。';
      case errNoteBodyEmpty:
        return '正文不能是空的。';
      case errNoteBodyTooLong:
        return '正文最多 $kNoteBodyMaxCodePoints 字（追加后整篇也算），这条没有写入。';
      case errNoteTitleTooLong:
        return '标题最多 $kNoteTitleMaxCodePoints 个字，这条没有写入。';
      case errNoteTagDuplicate:
        return '已经有同名标签，请换一个名称。';
      case errNoteTagInvalid:
        return '标签要是 1 到 10 个字，不能有换行，也不能重名。';
      case errNoteTooManyTags:
        return '每条笔记最多 $maxTags 个标签。';
      case errNoteSummaryEmpty:
        return '附件摘要不能是空的。';
      case errNoteSummaryTooLong:
        return '附件摘要最多 2000 字，这条没有写入。';
      default:
        return '这条没能记上（$code）。';
    }
  }

  /// 命令失败 → 失败卡（OV-2：如实失败，无成功文案）。
  ///
  /// `maxTags` 透传给 [reasonText]（钉住「校验用设置值、文案同值」——
  /// 漏传会在 N≠3 时显示默认 3）。
  ToolResult failOf(String code, {int maxTags = kNoteMaxTags}) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.notes,
      summary: '这条笔记没记上',
      reason: reasonText(code, maxTags: maxTags),
    ),
  );

  /// 读侧（检索 / 定位）：损坏 / 读失败 → [ToolReadException]（不伪装空库）。
  Future<List<NotesNoteView>> readAll(NotesCommands commands) async {
    final state = await commands.store.loadState();
    if (NotesStore.isReadError(state.state)) {
      throw const ToolReadException('笔记数据读不出来（存储可能损坏）。');
    }
    final notes = state.notes
        .map(
          (n) => NotesNoteView(
            id: n.id,
            title: n.title,
            body: n.body,
            updatedAt: n.updatedAt,
            tags: n.tags,
            attachmentSummary: n.attachmentSummary,
          ),
        )
        .toList();
    notes.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return notes;
  }

  /// 按关键词定位一条（0 → 失败；1 → 命中；多 → 候选卡，不猜）。
  ///
  /// 命中顺序：id 精确命中优先；否则关键词搜「显式标题 / 派生标题 / 正文」。
  /// ⚠️ 候选行 payload 携带**发起工具来源**（`originToolId` + 剥离目标字段后的
  ///   `originArgs`），候选卡「确定」按原工具重放（B05-1/C03-1），不再一律派发
  ///   `$module.delete`——与 ledger / weight 的 `resolveTarget` 同源同形。
  Future<(NotesNoteView?, ToolResult?)> resolveTarget(
    NotesCommands commands,
    Map<String, Object> args,
  ) async {
    final toolId = this.id;
    final all = await readAll(commands);
    final id = asString(args['id']);
    if (id != null && id.isNotEmpty) {
      for (final note in all) {
        if (note.id == id) return (note, null);
      }
      return (null, _notFound(id));
    }
    final keyword = asString(args['keyword']) ?? asString(args['title']);
    if (keyword == null || keyword.isEmpty) {
      return (null, _needTarget());
    }
    final hits = all.where((note) => note.matches(keyword)).toList();
    if (hits.isEmpty) return (null, _notFound(keyword));
    if (hits.length == 1) return (hits.first, null);
    final rows = <CardRow>[
      for (final note in hits)
        CardRow(
          title: note.displayTitle,
          tag: note.firstLine,
          value: formatStamp(note.updatedAt),
          payload: <String, Object>{
            'id': note.id,
            'originToolId': toolId,
            'originArgs': originArgsOf(args),
          },
        ),
    ];
    return (
      null,
      ToolResult(
        status: ToolStatus.candidates,
        card: candidatesCard(
          module: CardModule.notes,
          summary: '找到 ${hits.length} 条相关的笔记',
          question: '是哪一条？',
          candidates: rows,
          hint: '选一条再确定，也可以说得更具体一点。',
        ),
        followUp: CandidatesFollowUp(question: '是哪一条？', candidates: rows),
      ),
    );
  }

  ToolResult _notFound(String what) => ToolResult(
    status: ToolStatus.failed,
    card: failureCard(
      module: CardModule.notes,
      summary: '没有找到相关笔记',
      reason: '没有找到「$what」相关的笔记。',
    ),
  );

  ToolResult _needTarget() => ToolResult(
    status: ToolStatus.needsInput,
    card: CardPayload(
      kind: CardKind.result,
      module: CardModule.notes,
      summary: '要处理哪一条笔记？',
      statusLabel: statusLabelFor(ToolStatus.needsInput),
      status: ToolStatus.needsInput,
    ),
    followUp: const MissingFieldFollowUp(
      field: 'target',
      question: '要处理哪一条笔记？说个标题里的词就行。',
    ),
  );
}

/// 读侧笔记视图（列表 / 检索用；标题派生不落库、现算）。
class NotesNoteView {
  /// 构造视图。
  const NotesNoteView({
    required this.id,
    required this.title,
    required this.body,
    required this.updatedAt,
    this.tags = const <String>[],
    this.attachmentSummary,
  });

  /// 笔记 id。
  final String id;

  /// 显式标题（可空 = 派生）。
  final String? title;

  /// 正文全文。
  final String body;

  /// 最近更新时刻（毫秒）。
  final int updatedAt;

  /// 标签（P1-6）。
  final List<String> tags;

  /// 附件摘要（P1-6）。
  final String? attachmentSummary;

  /// 派生标题（正文首行；U3）。
  String get firstLine => notesFirstLineOf(body);

  /// 展示标题（显式标题优先，否则派生首行）。
  String get displayTitle =>
      (title == null || title!.isEmpty) ? firstLine : title!;

  /// 与存储模型同形的检索口径（`Note.matchesKeyword` 唯一实现；对话
  /// `notes.query` 与列表页检索同一口径，P1-6）。
  Note get _asNote => Note(
    id: id,
    title: title,
    body: body,
    createdAt: 0,
    updatedAt: updatedAt,
    source: 'manual',
    tags: tags,
    attachmentSummary: attachmentSummary,
  );

  /// 关键词是否命中（显式标题 / 派生首行 / 正文 / 标签 / 附件摘要）。
  bool matches(String keyword) => _asNote.matchesKeyword(keyword);

  /// 全文检索（多词分词 AND；空检索 = 全量）。
  bool matchesQuery(String query) => _asNote.matchesQuery(query);
}

/// 正文首行（派生标题的唯一口径；U3）。
String notesFirstLineOf(String body) {
  final text = body.trim();
  final idx = text.indexOf('\n');
  final line = (idx < 0 ? text : text.substring(0, idx)).trim();
  return line.isEmpty ? '（空笔记）' : line;
}

/// 毫秒时刻 → 可读短文案（月-日 时:分）。
String formatStamp(int ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.month}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

// ⚠️ 命令层 outcome.data 形状：`{'note': Note.toMap()}`（裸 Map，字段见存储层）。
NotesNoteView _viewOfMap(Map<String, dynamic> map) => NotesNoteView(
  id: map['id']! as String,
  title: map['title'] as String?,
  body: map['body']! as String,
  updatedAt: map['updatedAt'] is num ? (map['updatedAt']! as num).toInt() : 0,
  tags: normalizeNoteTags(map['tags']),
  attachmentSummary: normalizeNoteAttachmentSummary(map['attachmentSummary']),
);

/// 工具参数里的字符串数组 → `List<String>`（非数组 / 非字符串项 → 丢弃，
/// 不静默猜值；`null` → 空列表）。
List<String> _stringListOf(Object? value) {
  if (value is! List) return const <String>[];
  final out = <String>[];
  for (final item in value) {
    if (item is String) out.add(item);
  }
  return out;
}

Map<String, dynamic> _dataOf(CommandOutcome outcome) =>
    outcome.data! as Map<String, dynamic>;

/// `notes.add` —— 新建一条笔记（NOTE-AC-01：直接落库 + 结果卡）。
class NotesAddTool extends _NotesTool {
  /// 构造工具。
  const NotesAddTool()
    : super(
        id: 'notes.add',
        description:
            '新建一条笔记。正文必填（纯文本）；标题可选（留空就自动用正文'
            '第一行当标题）；标签可选（默认 3 个，可在设置里调高，'
            '每个 1–10 字）。直接落库，不用确认。',
        jsonSchema: _schema,
        isWrite: true,
        // ⚠️ C01-1：写类工具的出站策略**显式标注为 full**（回填全量）——
        //   OutboundGuard 断言①按注册面只约束 countOnly 工具（notes.query），
        //   写类全量回填放行续跑（AD-024 的约束面是「已存内容不随检索回传」，
        //   不是拦截写类结果）。
        outboundPolicy: kOutboundPolicyFull,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'body': <String, Object>{'type': 'string', 'description': '正文（必填，纯文本）。'},
      'title': <String, Object>{
        'type': 'string',
        'description': '显式标题（可选，≤50 字）。',
      },
      'tags': <String, Object>{
        'type': 'array',
        'items': <String, Object>{'type': 'string'},
        'description': '标签（可选，默认 3 个，可在设置里调高，每个 1–10 字）。',
      },
    },
    'required': <String>['body'],
  };

  @override
  List<String> get askableFields => <String>['body'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final body = (asString(args['body']) ?? '').trim();
    if (body.isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.notes,
          summary: '要记什么？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'body',
          question: '要记的内容是什么？说出来我就帮你记下。',
        ),
      );
    }
    final title = asString(args['title'])?.trim();
    // PA-0B-gap Q2：标签个数上限读设置注入值（对话链与界面链同一口径，
    // 设计 2.4「同一口径」）；命令层校验与超限文案同用此值。
    final maxTags = ctx.requireServices().noteMaxTags;
    final outcome = await commands.add(
      title: (title == null || title.isEmpty) ? null : title,
      body: body,
      tags: args.containsKey('tags') ? _stringListOf(args['tags']) : null,
      maxTags: maxTags,
      // ⚠️ AD-039①：对话轮来源如实落库（voice=语音轮 / chat=打字轮 /
      //   manual=卡片动作等兜底），不再一律压成 manual。
      source: switch (ctx.source) {
        RecordSource.voice => 'voice',
        RecordSource.chat => 'chat',
        RecordSource.device => 'manual',
        RecordSource.manual => 'manual',
      },
    );
    if (!outcome.ok) return failOf(outcome.reason, maxTags: maxTags);
    final note = _viewOfMap(_dataOf(outcome)['note']! as Map<String, dynamic>);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.notes,
        summary: '已记一条笔记 · ${note.displayTitle}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[
          field('标题', note.displayTitle),
          field('字数', '${note.body.runes.length}', numeric: true),
          if (note.tags.isNotEmpty) field('标签', note.tags.join('、')),
          if (note.title == null)
            const CardField(label: '标题来源', value: '正文首行（派生）'),
        ],
        actions: <CardAction>[
          viewAction('notes', note.id),
          editAction('notes', note.id),
        ],
      ),
      data: <String, Object>{'module': 'notes', 'id': note.id},
    );
  }
}

/// `notes.append` —— 正文追加（对话 2000 输入受限时的续写路径）。
class NotesAppendTool extends _NotesTool {
  /// 构造工具。
  const NotesAppendTool()
    : super(
        id: 'notes.append',
        description:
            '给一条已有的笔记追加一段文字（接在正文末尾）。整篇仍受 5000 字'
            '上限，超了会如实拒绝、原文不动。',
        jsonSchema: _schema,
        isWrite: true,
        // ⚠️ C01-1：写类回填全量放行（见 NotesAddTool 标注）。
        outboundPolicy: kOutboundPolicyFull,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标笔记 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      'text': <String, Object>{'type': 'string', 'description': '要追加的文字（必填）。'},
    },
    'required': <String>['text'],
  };

  @override
  List<String> get askableFields => <String>['id', 'text'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final text = asString(args['text']) ?? '';
    if (text.trim().isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.notes,
          summary: '要补写什么？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'text',
          question: '要往这条笔记里补写什么内容？',
        ),
      );
    }
    final (note, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (note == null) return failOf(CommandOutcome.reasonNotFound);
    final outcome = await commands.append(
      note.id,
      text: text,
      expected: ctx.expectedNote,
    );
    if (!outcome.ok) return failOf(outcome.reason);
    final updated = _viewOfMap(
      _dataOf(outcome)['note']! as Map<String, dynamic>,
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.notes,
        summary: '已补写笔记 · ${updated.displayTitle}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          field('标题', updated.displayTitle),
          field('追加字数', '${text.runes.length}', numeric: true),
          field('全文字数', '${updated.body.runes.length}', numeric: true),
        ],
        actions: <CardAction>[
          viewAction('notes', updated.id),
          editAction('notes', updated.id),
        ],
      ),
      data: <String, Object>{'module': 'notes', 'id': updated.id},
    );
  }
}

/// `notes.query` —— 本机检索（回填最小集；卡片本机展示）。
///
/// P1-6：全文检索（多词按空白分词，全部命中才算；标题 / 正文 / 标签 /
/// 附件摘要都参与，与列表页检索**同一口径** `Note.matchesQuery`）+
/// 标签筛选（`tag` 精确匹配一个标签）。
class NotesQueryTool extends _NotesTool {
  /// 构造工具。
  const NotesQueryTool()
    : super(
        id: 'notes.query',
        description:
            '在本机搜索笔记（按标题、正文关键词或标签；多词用空格隔开，'
            '要全部命中）。检索只在本机完成；命中条目在卡片上展示，'
            '回传给模型的只有命中数量，不含笔记内容。',
        jsonSchema: _schema,
        outboundPolicy: kOutboundPolicyCountOnly,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'keyword': <String, Object>{
        'type': 'string',
        'description': '关键词（多词用空格隔开，全部命中才算）。',
      },
      'tag': <String, Object>{
        'type': 'string',
        'description': '标签（精确匹配一个标签，可与关键词叠加）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['keyword'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final keyword = asString(args['keyword'])?.trim() ?? '';
    final tag = asString(args['tag'])?.trim() ?? '';
    final all = await readAll(commands);
    final hits = all
        .where(
          (note) =>
              (tag.isEmpty || note.tags.contains(tag)) &&
              note.matchesQuery(keyword),
        )
        .toList();
    if (hits.isEmpty) {
      return ToolResult(
        status: ToolStatus.ok,
        card: CardPayload(
          kind: CardKind.query,
          module: CardModule.notes,
          summary: '没有找到相关笔记',
          statusLabel: statusLabelFor(ToolStatus.ok),
          status: ToolStatus.ok,
        ),
        data: <String, Object>{'module': 'notes', 'count': 0},
        outboundPolicy: kOutboundPolicyCountOnly,
      );
    }
    final shown = hits.take(10).toList();
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.query,
        module: CardModule.notes,
        summary: '找到 ${hits.length} 条笔记',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        rows: <CardRow>[
          for (final note in shown)
            CardRow(
              title: note.displayTitle,
              tag: note.tags.isNotEmpty
                  ? note.tags.join(' · ')
                  : note.title == null
                  ? '标题取首行'
                  : null,
              value: formatStamp(note.updatedAt),
              // ⚠️ 查询卡（CardKind.query）不参与候选重放（无 candidates_confirm
              //   动作、点行只置选中态）→ 只带 id，无需 originToolId/originArgs。
              payload: <String, Object>{
                'id': note.id,
                'updatedAt': note.updatedAt,
              },
            ),
        ],
        pageHint: hits.length > shown.length
            ? '只显示最近 ${shown.length} 条，可以说得更具体一点。'
            : null,
      ),
      data: <String, Object>{'module': 'notes', 'count': hits.length},
      // ⚠️ U8 / AD-024：回填最小集（encodeToolResult 按此只回命中数量）。
      outboundPolicy: kOutboundPolicyCountOnly,
    );
  }
}

/// `notes.update` —— 修改标题 / 正文 / 标签（NOTE-AC-06：首行改动 → 派生标题跟随）。
class NotesUpdateTool extends _NotesTool {
  /// 构造工具。
  const NotesUpdateTool()
    : super(
        id: 'notes.update',
        description:
            '修改一条已有的笔记：改显式标题、改正文或改标签（标签上限默认 3 个，'
            '可在设置里调高，每个 1–10 字）。标题传空 = 清掉显式标题'
            '（回到「正文首行当标题」）；标签传空数组 = 清掉全部标签。未提到的部分保持不变。',
        jsonSchema: _schema,
        isWrite: true,
        // ⚠️ C01-1：写类回填全量放行（见 NotesAddTool 标注）。
        outboundPolicy: kOutboundPolicyFull,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标笔记 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      'title': <String, Object>{
        'type': 'string',
        'description': '新标题（空串 = 清掉显式标题）。',
      },
      'body': <String, Object>{'type': 'string', 'description': '新正文（整篇替换）。'},
      'tags': <String, Object>{
        'type': 'array',
        'items': <String, Object>{'type': 'string'},
        'description':
            '新标签组（整组替换；默认 3 个，可在设置里调高，每个 1–10 字；'
            '空数组 = 清掉全部标签）。',
      },
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (note, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (note == null) return failOf(CommandOutcome.reasonNotFound);
    final hasTitle = args.containsKey('title');
    final hasBody = args.containsKey('body');
    final hasTags = args.containsKey('tags');
    if (!hasTitle && !hasBody && !hasTags) {
      return failOf(CommandOutcome.reasonInvalidInput);
    }
    // PA-0B-gap Q2：标签个数上限读设置注入值（同 NotesAddTool 口径）。
    final maxTags = ctx.requireServices().noteMaxTags;
    final outcome = await commands.update(
      note.id,
      expected: ctx.expectedNote,
      title: hasTitle ? (asString(args['title']) ?? '') : null,
      body: hasBody ? (asString(args['body']) ?? '') : null,
      tags: hasTags ? _stringListOf(args['tags']) : null,
      maxTags: maxTags,
    );
    if (!outcome.ok) return failOf(outcome.reason, maxTags: maxTags);
    final updated = _viewOfMap(
      _dataOf(outcome)['note']! as Map<String, dynamic>,
    );
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.notes,
        summary: '已修改笔记 · ${updated.displayTitle}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          field('标题', updated.displayTitle),
          field('字数', '${updated.body.runes.length}', numeric: true),
          if (hasTags)
            field('标签', updated.tags.isEmpty ? '已清空' : updated.tags.join('、')),
        ],
        actions: <CardAction>[
          viewAction('notes', updated.id),
          editAction('notes', updated.id),
        ],
      ),
      data: <String, Object>{'module': 'notes', 'id': updated.id},
    );
  }
}

/// `notes.delete` —— 删除一条笔记（**确认门**；NOTE-AC-03/04）。
class NotesDeleteTool extends _NotesTool {
  /// 构造工具。
  const NotesDeleteTool()
    : super(
        id: 'notes.delete',
        description: '删除一条笔记。必须先经用户确认。',
        jsonSchema: _schema,
        isWrite: true,
        needsConfirm: true,
        // ⚠️ C01-1：写类回填全量放行（见 NotesAddTool 标注）。
        outboundPolicy: kOutboundPolicyFull,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标笔记 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
    },
  };

  @override
  List<String> get askableFields => <String>['id'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final (note, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (note == null) return failOf(CommandOutcome.reasonNotFound);
    final confirmed =
        ctx.confirmationId != null && ctx.confirmationId!.isNotEmpty;
    if (!confirmed) {
      final confirmationId = 'notes.delete:${note.id}';
      final info = ConfirmInfo(
        confirmationId: confirmationId,
        question: '要删掉「${note.displayTitle}」这条笔记吗？',
        scope: '只删这一条笔记，其他笔记不受影响。',
        irreversible: '底部提示消失后不可撤销。',
      );
      return ToolResult(
        status: ToolStatus.confirmPending,
        card: confirmCard(module: CardModule.notes, confirm: info),
        followUp: ConfirmFollowUp(
          confirmationId: confirmationId,
          question: info.question,
          scope: info.scope,
          irreversible: info.irreversible,
        ),
        data: <String, Object>{'module': 'notes', 'id': note.id},
      );
    }
    final outcome = await commands.delete(note.id);
    if (!outcome.ok) return failOf(outcome.reason);
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.notes,
        summary: '已删除笔记 · ${note.displayTitle}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        fields: <CardField>[field('标题', note.displayTitle)],
      ),
      data: <String, Object>{'module': 'notes', 'id': note.id},
    );
  }
}

/// `notes.attachSummary` —— 附件摘要追加（P1-6）。
///
/// 附件图片 / PDF 发给模型后，模型读出的文字（回填）可追加为目标笔记的
/// **附件摘要**：只追加摘要、不改正文；已有摘要时换行接续；追加后整篇
/// ≤ 2000 字，超了如实拒绝、原文不动。
///
/// ⚠️ **不放宽出网口径**：本工具是 `notes.*` 写类工具，回填由
///   [OutboundGuard] 就地最小化（只留 `{status, note, matchedCount,
///   needField, data:{module,id}}`），摘要内容不出网；摘要本身只存本机。
class NotesAttachSummaryTool extends _NotesTool {
  /// 构造工具。
  const NotesAttachSummaryTool()
    : super(
        id: 'notes.attachSummary',
        description:
            '把附件（图片 / PDF）里的文字追加为一条笔记的附件摘要。'
            '摘要只追加、不改正文；已有摘要时换行接续；追加后整篇最多 2000 字。',
        jsonSchema: _schema,
        isWrite: true,
        // ⚠️ C01-1：写类回填全量放行（见 NotesAddTool 标注）；出网侧仍由
        //   OutboundGuard 最小化，摘要内容不出网。
        outboundPolicy: kOutboundPolicyFull,
      );

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'id': <String, Object>{'type': 'string', 'description': '目标笔记 id。'},
      'keyword': <String, Object>{'type': 'string', 'description': '目标关键词。'},
      'summary': <String, Object>{
        'type': 'string',
        'description': '附件里读出的文字（必填，追加为附件摘要）。',
      },
    },
    'required': <String>['summary'],
  };

  @override
  List<String> get askableFields => <String>['id', 'summary'];

  @override
  Future<ToolResult> execute(Map<String, Object> args, ToolContext ctx) async {
    final commands = commandsOf(ctx);
    final summary = asString(args['summary']) ?? '';
    if (summary.trim().isEmpty) {
      return ToolResult(
        status: ToolStatus.needsInput,
        card: CardPayload(
          kind: CardKind.result,
          module: CardModule.notes,
          summary: '要追加的附件文字是什么？',
          statusLabel: statusLabelFor(ToolStatus.needsInput),
          status: ToolStatus.needsInput,
        ),
        followUp: const MissingFieldFollowUp(
          field: 'summary',
          question: '要追加到这条笔记的附件文字是什么？',
        ),
      );
    }
    final (note, cardResult) = await resolveTarget(commands, args);
    if (cardResult != null) return cardResult;
    if (note == null) return failOf(CommandOutcome.reasonNotFound);
    final outcome = await commands.appendAttachmentSummary(
      note.id,
      summary: summary,
    );
    if (!outcome.ok) return failOf(outcome.reason);
    final updated = _viewOfMap(
      _dataOf(outcome)['note']! as Map<String, dynamic>,
    );
    final total = (updated.attachmentSummary ?? '').runes.length;
    return ToolResult(
      status: ToolStatus.ok,
      card: CardPayload(
        kind: CardKind.result,
        module: CardModule.notes,
        summary: '已追加附件摘要 · ${updated.displayTitle}',
        statusLabel: statusLabelFor(ToolStatus.ok),
        status: ToolStatus.ok,
        edited: true,
        fields: <CardField>[
          field('标题', updated.displayTitle),
          field('本次追加', '${summary.trim().runes.length}', numeric: true),
          field('摘要总字数', '$total', numeric: true),
        ],
        actions: <CardAction>[
          viewAction('notes', updated.id),
          editAction('notes', updated.id),
        ],
      ),
      data: <String, Object>{'module': 'notes', 'id': updated.id},
    );
  }
}
