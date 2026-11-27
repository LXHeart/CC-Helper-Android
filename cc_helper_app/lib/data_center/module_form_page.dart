// ============================================================================
// data_center/module_form_page.dart —— 六域**新增 / 编辑表单**（批 9 · S3）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.4（命令层 =
//         唯一落库入口；两入口同因失败 AUX-AC-31）+ §7 S3
//       + docs/android/requirements/batch9-draft/01-analyst-requirements.md §9
//         （离线可用；落盘成功才算成功 OV-2；§9.2 管理矩阵）
//       + docs/design/design-spec.md §4.4（表单共同契约：保存即校验落盘、
//         失败保留输入、脏稿返回保护）
//       + 原型 docs/design/prototypes/app.js（校验文案 / 脏稿措辞对齐）
//
// 【共同契约（§4.4）】
//   · **保存 → 同源校验 → 持久化 → 成功返回**；不加保存前强确认（AD-007）；
//   · notes / habits / todo 的校验**只在命令层一份**（本页不复制第二套规则，
//     失败按原因码渲染文案）→ 与对话工具同因失败（AUX-AC-31）；
//   · expiry / ledger / weight 沿既有仓储（§2.4 不重写）；表单只做
//     **仓储不覆盖的录入面规则**（物品名 1–30 / 到期来源完整 / 记账不能记未来 /
//     金额可解析），其余校验以仓储抛错为准；
//   · **写失败保留全部输入**，就地报错 + 可重试（AUX-AC-33 / OV-2）；
//   · **脏稿返回保护**：有未保存修改时返回 →「继续编辑 / 放弃本次修改」
//     （原型措辞）；无修改直接退出；
//   · 处理中防重复提交；不用「已保存」提前遮盖未落盘状态。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../core_logic/weight/weight.dart' as weight_fn;
import '../settings/settings_widgets.dart'
    show showSettingsChoice, showSettingsDate, showSettingsTime;
import '../storage/envelope.dart' show Habit, Note;
import '../tokens/app_tokens.dart';
import 'data_center_controller.dart';
import 'data_center_models.dart';
import 'data_center_widgets.dart';
import 'dc_writes.dart';

/// 金额下限（分；0.01 元）。
const int _kLedgerMinFen = 1;

/// 金额上限（分；9,999,999.99 元）。
const int _kLedgerMaxFen = 999999999;

/// 六域新增 / 编辑表单页。
class ModuleFormPage extends ConsumerStatefulWidget {
  /// 构造表单页。
  ///
  /// [id] = null 表示新增；非空表示编辑该条。
  const ModuleFormPage({super.key, required this.module, this.id});

  /// 所属模块。
  final DataCenterModule module;

  /// 编辑目标的业务 id（新增时为 null）。
  final String? id;

  @override
  ConsumerState<ModuleFormPage> createState() => _ModuleFormPageState();
}

class _ModuleFormPageState extends ConsumerState<ModuleFormPage> {
  final Map<String, TextEditingController> _text = <String, TextEditingController>{};
  final Map<String, String?> _choice = <String, String?>{};

  /// 初始快照（脏稿判定基准；进入时记录一次）。
  late Map<String, String> _initialText;
  late Map<String, String?> _initialChoice;

  bool _busy = false;
  String? _errorText;
  bool _loaded = false;

  /// 基线快照是否已记录（见 [_ctrl]：build 阶段新建的字段登记创建时文本）。
  bool _snapshotted = false;

  @override
  void initState() {
    super.initState();
    _resetDraft(null, null);
    if (widget.id != null) {
      _loadForEdit();
    } else {
      _seedNewDraft();
    }
  }

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// 取（或建）字段控制器。
  ///
  /// ⚠️ **build 阶段才创建的控制器也要登记基线**（notes/habits 的字段不在
  ///   `_seedNewDraft` 预置）：若不登记，`_snapshot()` 之后新建的**空字段**
  ///   会被 `_isDirty` 判成「已修改」（初表没有该键 → null ≠ ''）→
  ///   无修改返回也弹脏稿保护框（§4.4 误报，S3 组件测试发现并修复）。
  TextEditingController _ctrl(String key, [String value = '']) {
    return _text.putIfAbsent(key, () {
      if (_snapshotted && !_initialText.containsKey(key)) {
        _initialText[key] = value;
      }
      return TextEditingController(text: value);
    });
  }

  String? _pick(String key) => _choice[key];

  void _setChoice(String key, String? value) {
    setState(() {
      _choice[key] = value;
      _errorText = null;
    });
  }

  void _resetDraft(Map<String, String>? text, Map<String, String?>? choice) {
    _text.clear();
    _choice.clear();
    _initialText = text ?? const <String, String>{};
    _initialChoice = choice ?? const <String, String?>{};
  }

  /// 记录初始快照（在草稿填好之后调用一次）。
  void _snapshot() {
    _initialText = <String, String>{
      for (final MapEntry<String, TextEditingController> e in _text.entries)
        e.key: e.value.text,
    };
    _initialChoice = <String, String?>{..._choice};
    _snapshotted = true;
  }

  /// 是否有未保存修改（脏稿）。
  bool get _isDirty {
    for (final e in _text.entries) {
      if (_initialText[e.key] != e.value.text) return true;
    }
    for (final key in _choice.keys) {
      if (_initialChoice[key] != _choice[key]) return true;
    }
    return false;
  }

  /// 新增默认值（原型 `defaults` 口径；日期默认今天）。
  void _seedNewDraft() {
    final today = todayIso();
    switch (widget.module) {
      case DataCenterModule.expiry:
        _pickPut('dateMode', 'direct');
        _pickPut('shelfUnit', 'm');
        _pickPut('openUnit', 'm');
        _pickPut('categoryId', '');
        break;
      case DataCenterModule.ledger:
        _pickPut('direction', 'out');
        _pickPut('categoryId', 'food');
        _ctrl('date', today);
        break;
      case DataCenterModule.todo:
        _pickPut('repeat', '');
        _pickPut('reminderMode', 'inherit');
        _pickPut('sound', 'inherit');
        break;
      case DataCenterModule.weight:
        _ctrl('date', today);
        break;
      case DataCenterModule.notes:
      case DataCenterModule.habits:
        break;
    }
    _snapshot();
    if (mounted) {
      setState(() {
        _loaded = true;
      });
    }
  }

  void _pickPut(String key, String? value) => _choice[key] = value;

  /// 编辑模式：读当前条目填草稿（读失败 → 如实失败页，不伪装空表单）。
  Future<void> _loadForEdit() async {
    try {
      switch (widget.module) {
        case DataCenterModule.expiry:
          final list = await ref.read(expiryListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record = _findById<ExpiryRecord>(
            list.value!.records,
            widget.id!,
            (ExpiryRecord r) => r.id,
          );
          if (record == null) throw StateError('gone');
          _pickPut('dateMode', _dateModeOf(record));
          _ctrl('name', record.name);
          _pickPut('categoryId', record.categoryId);
          _ctrl('prod', record.productionDate ?? '');
          _ctrl('shelfValue',
              record.shelfLifeValue == null ? '' : '${record.shelfLifeValue}');
          _pickPut('shelfUnit', record.shelfLifeUnit ?? 'm');
          _ctrl('openDate', record.openDate ?? '');
          _ctrl('openValue',
              record.openLifeValue == null ? '' : '${record.openLifeValue}');
          _pickPut('openUnit', record.openLifeUnit ?? 'm');
          _ctrl('directDate', record.directExpiryDate ?? '');
          break;
        case DataCenterModule.ledger:
          final list = await ref.read(ledgerListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record = _findById<LedgerRecord>(
            list.value!.records,
            widget.id!,
            (LedgerRecord r) => r.id,
          );
          if (record == null) throw StateError('gone');
          _ctrl('amount', (record.amountCents / 100).toStringAsFixed(2));
          _pickPut('direction',
              record.direction == LedgerDirection.income ? 'in' : 'out');
          _pickPut('categoryId', record.categoryId);
          _ctrl('date', record.dateKey);
          _ctrl('note', record.note);
          break;
        case DataCenterModule.todo:
          final list = await ref.read(todoListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record =
              _findById<TodoRecord>(list.value!, widget.id!, (TodoRecord r) => r.id);
          if (record == null) throw StateError('gone');
          _ctrl('title', record.title);
          _ctrl('due', record.dueDate ?? '');
          _ctrl('dueTime', record.dueTime ?? '');
          _pickPut('repeat', record.repeat ?? '');
          _ctrl('note', record.note);
          _pickPut('reminderMode', _reminderModeOf(record.reminder));
          final custom = record.reminder?['customAt'];
          if (custom is Map) {
            _ctrl('customDate', custom['dateKey']?.toString() ?? '');
            _ctrl('customTime', custom['time']?.toString() ?? '');
          }
          _pickPut('sound', record.reminder?['sound']?.toString() ?? 'inherit');
          break;
        case DataCenterModule.weight:
          final list = await ref.read(weightListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final data = list.value!;
          final record = _findById<WeightEntry>(
            data.entries,
            widget.id!,
            (WeightEntry e) => e.id,
          );
          if (record == null) throw StateError('gone');
          final value = weight_fn.weightFromGrams(record.grams, record.unit);
          _ctrl('value',
              value == null ? '' : value.toStringAsFixed(record.unit == 'lb' ? 2 : 1));
          _ctrl('date', record.dateKey);
          _ctrl('note', record.note);
          break;
        case DataCenterModule.notes:
          final list = await ref.read(notesListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record = _findById<Note>(list.value!, widget.id!, (Note n) => n.id);
          if (record == null) throw StateError('gone');
          _ctrl('title', record.title ?? '');
          _ctrl('body', record.body);
          break;
        case DataCenterModule.habits:
          final list = await ref.read(habitsListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record =
              _findById<Habit>(list.value!.habits, widget.id!, (Habit h) => h.id);
          if (record == null) throw StateError('gone');
          _ctrl('name', record.name);
          break;
      }
      _snapshot();
      if (mounted) {
        setState(() {
          _loaded = true;
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _errorText = '这条记录读不出来，没法编辑。';
          _loaded = true;
        });
      }
    }
  }

  String _dateModeOf(ExpiryRecord record) {
    if (record.productionDate != null || record.shelfLifeValue != null) return 'prod';
    if (record.openDate != null || record.openLifeValue != null) return 'open';
    return 'direct';
  }

  /// 编辑时的提醒模式（null=未配置 → inherit；off → off；其余按 mode）。
  String _reminderModeOf(Map<String, dynamic>? reminder) {
    if (reminder == null) return 'inherit';
    switch (reminder['mode']) {
      case 'off':
        return 'off';
      case 'offset':
        return reminder['offset']?.toString() ?? 'inherit';
      case 'atDeadline':
        return 'atDeadline';
      case 'custom':
        return 'custom';
      case 'default':
      default:
        return 'default';
    }
  }

  T? _findById<T>(List<T> records, String id, String Function(T) keyOf) {
    for (final record in records) {
      if (keyOf(record) == id) return record;
    }
    return null;
  }

  // ── 脏稿返回保护（继续编辑 / 放弃本次修改） ────────────────────────────

  Future<bool> _confirmLeave() async {
    if (!_isDirty) return true;
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final leave = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('放弃本次修改？'),
          content: const Text('未保存内容只在本页保留，不会自动提交。'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('primary-deep'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('继续编辑'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('text-sub'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('放弃本次修改'),
            ),
          ],
        );
      },
    );
    return leave ?? false;
  }

  // ── 校验（**表单层只管仓储不覆盖的录入面规则**） ─────────────────────────

  /// 返回错误文案；null = 通过。
  String? _prevalidate() {
    switch (widget.module) {
      case DataCenterModule.expiry:
        final name = _ctrl('name').text.trim();
        if (name.isEmpty) return '物品名不能是空的。';
        if (name.length > 30) return '物品名最多 30 个字，这条没加上。';
        final mode = _pick('dateMode') ?? 'direct';
        if (mode == 'direct' && _ctrl('directDate').text.trim().isEmpty) {
          return '要给一个到期来源：直填到期日，或生产 / 开封日期加期限。';
        }
        if (mode == 'prod') {
          if (_ctrl('prod').text.trim().isEmpty) return '生产日期还没填。';
          final value = int.tryParse(_ctrl('shelfValue').text.trim());
          if (value == null || value < 1 || value > 9999) {
            return '保质期要是 1 到 9999 之间的整数。';
          }
        }
        if (mode == 'open') {
          if (_ctrl('openDate').text.trim().isEmpty) return '开封日期还没填。';
          final value = int.tryParse(_ctrl('openValue').text.trim());
          if (value == null || value < 1 || value > 9999) {
            return '开封后期限要是 1 到 9999 之间的整数。';
          }
        }
        return null;
      case DataCenterModule.ledger:
        final parse = _parseAmountFen(_ctrl('amount').text);
        if (parse == null) return '金额要在 0.01 到 9,999,999.99 之间（最多两位小数）。';
        if (_ctrl('date').text.trim().isEmpty) return '记一笔账要选日期。';
        if (_ctrl('date').text.trim().compareTo(todayIso()) > 0) {
          // ⚠️ 未来日期拒绝不改写（ledger F-02 / B3.3；与对话工具同口径文案）。
          return '不能记未来的账，这条没有记上。';
        }
        return null;
      case DataCenterModule.todo:
        final dueTime = _ctrl('dueTime').text.trim();
        if (dueTime.isNotEmpty && _ctrl('due').text.trim().isEmpty) {
          return '有截止时刻必须先有截止日期。';
        }
        final mode = _pick('reminderMode') ?? 'inherit';
        if (mode == 'custom') {
          if (_ctrl('customDate').text.trim().isEmpty ||
              _ctrl('customTime').text.trim().isEmpty) {
            return '自定义提醒要选具体的日期和时刻。';
          }
        }
        return null;
      case DataCenterModule.weight:
        if (_ctrl('date').text.trim().isEmpty) return '记体重要选日期。';
        return null;
      case DataCenterModule.notes:
      case DataCenterModule.habits:
        // ⚠️ 新域校验只在命令层一份（AUX-AC-31）→ 表单不复制规则。
        return null;
    }
  }

  /// 金额文本 → 分（null = 不可解析 / 越界 / 超两位小数）。
  int? _parseAmountFen(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    if (value == null || !value.isFinite) return null;
    if (value <= 0) return null;
    final scaled = value * 100;
    final rounded = scaled.roundToDouble();
    if ((scaled - rounded).abs() > 1e-9) return null; // 超两位小数
    final fen = rounded.toInt();
    if (fen < _kLedgerMinFen || fen > _kLedgerMaxFen) return null;
    return fen;
  }

  // ── 保存（同源校验 → 持久化 → 成功返回） ────────────────────────────────

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _errorText = null;
    });
    final preError = _prevalidate();
    if (preError != null) {
      setState(() {
        _errorText = preError;
      });
      return;
    }
    setState(() {
      _busy = true;
    });
    String? failure;
    try {
      switch (widget.module) {
        case DataCenterModule.expiry:
          failure = await _saveExpiry();
          break;
        case DataCenterModule.ledger:
          failure = await _saveLedger();
          break;
        case DataCenterModule.todo:
          failure = await _saveTodo();
          break;
        case DataCenterModule.weight:
          failure = await _saveWeight();
          break;
        case DataCenterModule.notes:
          failure = await _saveNotes();
          break;
        case DataCenterModule.habits:
          failure = await _saveHabits();
          break;
      }
    } on ToolWriteException catch (error) {
      failure = error.reason;
    } on ToolReadException {
      failure = '数据读不出来，这次没有改动任何数据。';
    } on Object {
      failure = '保存失败，内容仍保留。点击保存重试，不会重复新增。';
    }
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _errorText = failure;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  Future<String?> _saveExpiry() async {
    final repo = ref.read(expiryRepositoryProvider);
    final mode = _pick('dateMode') ?? 'direct';
    final categoryId = _pick('categoryId') ?? '';
    final categories = await repo.categories();
    var categoryName = '未分类';
    for (final category in categories) {
      if (category.id == categoryId) {
        categoryName = category.name;
        break;
      }
    }
    final existing = widget.id == null
        ? null
        : _findById<ExpiryRecord>(
            (await ref.read(expiryListProvider.future)).value?.records ??
                const <ExpiryRecord>[],
            widget.id!,
            (ExpiryRecord r) => r.id,
          );
    final record = ExpiryRecord(
      id: widget.id ?? '',
      name: _ctrl('name').text.trim(),
      categoryId: categoryId,
      categoryName: categoryName,
      productionDate: mode == 'prod' ? _ctrl('prod').text.trim() : existing?.productionDate,
      shelfLifeValue:
          mode == 'prod' ? int.tryParse(_ctrl('shelfValue').text.trim()) : null,
      shelfLifeUnit: mode == 'prod' ? (_pick('shelfUnit') ?? 'm') : null,
      openDate: mode == 'open' ? _ctrl('openDate').text.trim() : null,
      openLifeValue:
          mode == 'open' ? int.tryParse(_ctrl('openValue').text.trim()) : null,
      openLifeUnit: mode == 'open' ? (_pick('openUnit') ?? 'm') : null,
      directExpiryDate: mode == 'direct' ? _ctrl('directDate').text.trim() : null,
      ackAt: existing?.ackAt,
      handledAt: existing?.handledAt,
    );
    if (widget.id == null) {
      await repo.add(record);
    } else {
      await repo.update(record);
    }
    return null;
  }

  Future<String?> _saveLedger() async {
    final repo = ref.read(ledgerRepositoryProvider);
    final fen = _parseAmountFen(_ctrl('amount').text)!;
    final direction = _pick('direction') == 'in'
        ? LedgerDirection.income
        : LedgerDirection.out;
    final categoryId = _pick('categoryId') ?? 'otherExpense';
    final record = LedgerRecord(
      id: widget.id ?? '',
      amountCents: fen,
      direction: direction,
      categoryId: categoryId,
      categoryName: ledgerCategoryName(categoryId) ?? '其他',
      dateKey: _ctrl('date').text.trim(),
      note: _ctrl('note').text.trim(),
      edited: widget.id != null,
    );
    if (widget.id == null) {
      await repo.add(record);
    } else {
      await repo.update(record);
    }
    return null;
  }

  Future<String?> _saveTodo() async {
    final commands = ref.read(todoCommandsProvider);
    final reminder = _reminderPayload();
    final dueTimeText = _ctrl('dueTime').text.trim();
    final dueTime = dueTimeText.isEmpty ? null : dueTimeText;
    if (widget.id == null) {
      final outcome = await commands.add(
        title: _ctrl('title').text.trim(),
        dueISO: _ctrl('due').text.trim(),
        repeat: _pick('repeat') ?? '',
        note: _ctrl('note').text.trim(),
        dueTime: dueTime,
        reminder: reminder,
      );
      return outcome.ok ? null : todoReasonText(outcome.reason);
    }
    final outcome = await commands.edit(
      widget.id!,
      <String, dynamic>{
        'title': _ctrl('title').text.trim(),
        'dueISO': _ctrl('due').text.trim(),
        'repeat': _pick('repeat') ?? '',
        'note': _ctrl('note').text.trim(),
        'dueTime': dueTime,
        'reminder': reminder,
      },
    );
    return outcome.ok ? null : todoReasonText(outcome.reason);
  }

  /// 提醒模式选择 → 命令层 payload（inherit → null = 未配置，U16 区分保存）。
  Map<String, dynamic>? _reminderPayload() {
    final sound = _pick('sound') ?? 'inherit';
    switch (_pick('reminderMode') ?? 'inherit') {
      case 'inherit':
        return null;
      case 'off':
        return <String, dynamic>{'mode': 'off', 'sound': sound};
      case 'atDeadline':
        return <String, dynamic>{'mode': 'atDeadline', 'sound': sound};
      case 'custom':
        return <String, dynamic>{
          'mode': 'custom',
          'sound': sound,
          'customAt': <String, dynamic>{
            'dateKey': _ctrl('customDate').text.trim(),
            'time': _ctrl('customTime').text.trim(),
          },
        };
      case 'default':
        return <String, dynamic>{'mode': 'default', 'sound': sound};
      case '10m':
      case '1h':
      case '1d':
      case '7d':
        return <String, dynamic>{
          'mode': 'offset',
          'offset': _pick('reminderMode'),
          'sound': sound,
        };
      default:
        return null;
    }
  }

  Future<String?> _saveWeight() async {
    final repo = ref.read(weightRepositoryProvider);
    final unit = await ref
        .read(weightDisplayUnitProvider.future)
        .then((DataCenterRead<String> read) => read.value ?? 'kg');
    final grams = weight_fn.weightToGrams(_ctrl('value').text.trim(), unit);
    if (grams == null) return '体重要在 10.0 到 500.0 公斤之间。';
    final entry = WeightEntry(
      id: widget.id ?? '',
      grams: grams,
      dateKey: _ctrl('date').text.trim(),
      note: _ctrl('note').text.trim(),
      unit: unit,
      edited: widget.id != null,
    );
    if (widget.id == null) {
      await repo.add(entry);
    } else {
      await repo.update(entry);
    }
    return null;
  }

  Future<String?> _saveNotes() async {
    final commands = ref.read(notesCommandsProvider);
    final titleText = _ctrl('title').text;
    final bodyText = _ctrl('body').text;
    if (widget.id == null) {
      final outcome = await commands.add(
        title: titleText.trim().isEmpty ? null : titleText,
        body: bodyText,
      );
      return outcome.ok ? null : notesReasonText(outcome.reason);
    }
    final outcome = await commands.update(
      widget.id!,
      title: titleText,
      body: bodyText,
    );
    return outcome.ok ? null : notesReasonText(outcome.reason);
  }

  Future<String?> _saveHabits() async {
    final commands = ref.read(habitsCommandsProvider);
    final name = _ctrl('name').text;
    if (widget.id == null) {
      final outcome = await commands.create(name: name);
      return outcome.ok ? null : habitsReasonText(outcome.reason);
    }
    final outcome = await commands.rename(widget.id!, name: name);
    return outcome.ok ? null : habitsReasonText(outcome.reason);
  }

  // ── 界面 ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final verb = widget.id == null ? '新增' : '编辑';
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, bool? result) async {
        if (didPop) return;
        // ⚠️ 先同步取 navigator（异步间隙后不用 context；脏稿保护见 _confirmLeave）。
        final navigator = Navigator.of(context);
        final allowed = await _confirmLeave();
        if (!mounted || !allowed) return;
        navigator.pop(false);
      },
      child: Scaffold(
        backgroundColor: tokens.color('bg'),
        appBar: DataCenterAppBar(title: '$verb${widget.module.title}'),
        body: SafeArea(
          child: !_loaded
              ? const DataCenterSkeleton(rows: 4)
              : Column(
                  children: <Widget>[
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(AppSpacing.sp4),
                        children: <Widget>[
                          ..._buildFields(context, tokens),
                          if (_errorText != null) ...<Widget>[
                            const SizedBox(height: AppSpacing.sp2),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sp2),
                              decoration: BoxDecoration(
                                color: tokens.color('danger-bg'),
                                borderRadius:
                                    BorderRadius.all(tokens.radius('r-sm')),
                              ),
                              child: Text(
                                _errorText!,
                                style: TextStyle(
                                  fontSize: AppFontScale.bodySmall.size,
                                  color: tokens.color('danger-deep'),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    _buildSaveBar(tokens),
                  ],
                ),
        ),
      ),
    );
  }

  /// 底部保存条（主按钮 56dp；失败不清输入，可重试）。
  Widget _buildSaveBar(AppTokenSet tokens) {
    return Container(
      decoration: BoxDecoration(
        color: tokens.color('surface'),
        border: Border(top: BorderSide(color: tokens.color('line'))),
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp4,
      ),
      child: SizedBox(
        height: 56,
        width: double.infinity,
        child: FilledButton(
          onPressed: _busy ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: tokens.color('primary'),
            foregroundColor: tokens.color('chart-text'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(tokens.radius('r-pill')),
            ),
          ),
          child: _busy
              ? const Text('正在保存…')
              : const Text('保存', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  // ── 各域字段 ──────────────────────────────────────────────────────────

  List<Widget> _buildFields(BuildContext context, AppTokenSet tokens) {
    switch (widget.module) {
      case DataCenterModule.expiry:
        return _expiryFields(context, tokens);
      case DataCenterModule.ledger:
        return _ledgerFields(context, tokens);
      case DataCenterModule.todo:
        return _todoFields(context, tokens);
      case DataCenterModule.weight:
        return _weightFields(context, tokens);
      case DataCenterModule.notes:
        return _notesFields(context, tokens);
      case DataCenterModule.habits:
        return _habitsFields(context, tokens);
    }
  }

  /// 可见 label + 输入框（**label 不靠 placeholder 代替**，§4.4）。
  Widget _textField(
    AppTokenSet tokens, {
    required String label,
    required String key,
    String? helper,
    String? hint,
    bool multiline = false,
    Widget? suffix,
    bool enabled = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('text-sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          TextField(
            controller: _ctrl(key),
            enabled: enabled,
            maxLines: multiline ? 6 : 1,
            keyboardType: multiline ? TextInputType.multiline : TextInputType.text,
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              color: tokens.color('text'),
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('text-disabled'),
              ),
              suffixIcon: suffix,
              isDense: true,
              filled: true,
              fillColor: tokens.color('surface'),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sp3,
                vertical: AppSpacing.sp3,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
                borderSide: BorderSide(color: tokens.color('line-2')),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
                borderSide: BorderSide(color: tokens.color('line-2')),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
                borderSide: BorderSide(color: tokens.color('primary-deep')),
              ),
            ),
          ),
          if (helper != null) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              helper,
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                color: tokens.color('text-sub'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 选择行（打开既有 `showSettingsChoice` 居中选择器；取消不丢外层表单）。
  Widget _choiceField(
    BuildContext context,
    AppTokenSet tokens, {
    required String label,
    required String key,
    required List<(String, String)> options, // (value, 显示名)
    String emptyText = '未选',
  }) {
    final current = _pick(key);
    final display = options
        .firstWhere(
          ((String, String) o) => o.$1 == current,
          orElse: () => ('', emptyText),
        )
        .$2;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('text-sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          InkWell(
            onTap: () async {
              final selected = await showSettingsChoice<String>(
                context,
                title: label,
                options: options.map(((String, String) o) => o.$1).toList(),
                selected: current ?? '',
                labelOf: (String value) => options
                    .firstWhere(
                      ((String, String) o) => o.$1 == value,
                      orElse: () => ('', value),
                    )
                    .$2,
              );
              if (selected != null) _setChoice(key, selected);
            },
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sp3,
                vertical: AppSpacing.sp2,
              ),
              decoration: BoxDecoration(
                color: tokens.color('surface'),
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
                border: Border.all(color: tokens.color('line-2')),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      display,
                      style: TextStyle(
                        fontSize: AppFontScale.body.size,
                        color: tokens.color('text'),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.expand_more,
                    size: 18,
                    color: tokens.color('text-sub'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 日期行（点开既有日期选择器；显示当前值，可清空当可空字段）。
  Widget _dateField(
    BuildContext context,
    AppTokenSet tokens, {
    required String label,
    required String key,
    bool clearable = false,
  }) {
    final value = _ctrl(key).text;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('text-sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          InkWell(
            onTap: () async {
              final picked = await showSettingsDate(context, initial: value);
              if (picked != null) {
                setState(() {
                  _ctrl(key).text = picked;
                  _errorText = null;
                });
              }
            },
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sp3,
                vertical: AppSpacing.sp2,
              ),
              decoration: BoxDecoration(
                color: tokens.color('surface'),
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
                border: Border.all(color: tokens.color('line-2')),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      value.isEmpty ? '未选' : value,
                      style: TextStyle(
                        fontSize: AppFontScale.body.size,
                        color: value.isEmpty
                            ? tokens.color('text-disabled')
                            : tokens.color('text'),
                        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (clearable && value.isNotEmpty)
                    IconButton(
                      onPressed: () => setState(() {
                        _ctrl(key).text = '';
                      }),
                      icon: Icon(
                        Icons.close,
                        size: 18,
                        color: tokens.color('text-sub'),
                      ),
                      tooltip: '清除',
                    )
                  else
                    Icon(
                      Icons.event_outlined,
                      size: 18,
                      color: tokens.color('text-sub'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 时刻行（点开既有时刻选择器；`HH:mm`）。
  Widget _timeField(
    BuildContext context,
    AppTokenSet tokens, {
    required String label,
    required String key,
    bool clearable = true,
  }) {
    final value = _ctrl(key).text;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('text-sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          InkWell(
            onTap: () async {
              final picked = await showSettingsTime(
                context,
                title: label,
                initial: value,
              );
              if (picked != null) {
                setState(() {
                  _ctrl(key).text = picked;
                  _errorText = null;
                });
              }
            },
            borderRadius: BorderRadius.all(tokens.radius('r-md')),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sp3,
                vertical: AppSpacing.sp2,
              ),
              decoration: BoxDecoration(
                color: tokens.color('surface'),
                borderRadius: BorderRadius.all(tokens.radius('r-md')),
                border: Border.all(color: tokens.color('line-2')),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      value.isEmpty ? '未选' : value,
                      style: TextStyle(
                        fontSize: AppFontScale.body.size,
                        color: value.isEmpty
                            ? tokens.color('text-disabled')
                            : tokens.color('text'),
                        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Icon(
                    Icons.schedule_outlined,
                    size: 18,
                    color: tokens.color('text-sub'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 物品 ──────────────────────────────────────────────────────────────

  List<Widget> _expiryFields(BuildContext context, AppTokenSet tokens) {
    final categories =
        ref.watch(expiryCategoriesProvider).value?.value ?? const <ExpiryCategory>[];
    final mode = _pick('dateMode') ?? 'direct';
    final fields = <Widget>[
      _textField(
        tokens,
        label: '物品名（必填，1–30 字）',
        key: 'name',
        hint: '如：牛奶',
      ),
      _choiceField(
        context,
        tokens,
        label: '分类',
        key: 'categoryId',
        options: <(String, String)>[
          ('', '未分类'),
          for (final category in categories)
            (category.id, category.name),
        ],
      ),
      _choiceField(
        context,
        tokens,
        label: '到期方式',
        key: 'dateMode',
        options: const <(String, String)>[
          ('direct', '直填到期日'),
          ('prod', '生产日期 + 保质期'),
          ('open', '开封日期 + 开封后期限'),
        ],
      ),
    ];
    if (mode == 'direct') {
      fields.add(
        _dateField(
          context,
          tokens,
          label: '到期日（必填）',
          key: 'directDate',
        ),
      );
    } else if (mode == 'prod') {
      fields
        ..add(_dateField(context, tokens, label: '生产日期（必填）', key: 'prod'))
        ..add(_textField(
          tokens,
          label: '保质期（必填，1–9999 的整数）',
          key: 'shelfValue',
          hint: '如：7',
        ))
        ..add(_choiceField(
          context,
          tokens,
          label: '保质期单位',
          key: 'shelfUnit',
          options: const <(String, String)>[('y', '年'), ('m', '个月'), ('d', '天')],
        ));
    } else {
      fields
        ..add(_dateField(context, tokens, label: '开封日期（必填）', key: 'openDate'))
        ..add(_textField(
          tokens,
          label: '开封后期限（必填，1–9999 的整数）',
          key: 'openValue',
          hint: '如：3',
        ))
        ..add(_choiceField(
          context,
          tokens,
          label: '开封后期限单位',
          key: 'openUnit',
          options: const <(String, String)>[('y', '年'), ('m', '个月'), ('d', '天')],
        ));
    }
    return fields;
  }

  // ── 账目 ──────────────────────────────────────────────────────────────

  List<Widget> _ledgerFields(BuildContext context, AppTokenSet tokens) {
    final direction = _pick('direction') ?? 'out';
    final options = kLedgerCategories
        .where((LedgerCategoryDef c) =>
            c.direction ==
            (direction == 'in' ? LedgerDirection.income : LedgerDirection.out))
        .map((LedgerCategoryDef c) => (c.id, c.name))
        .toList();
    final current = _pick('categoryId') ?? '';
    final valid = options.any(((String, String) o) => o.$1 == current);
    if (!valid && options.isNotEmpty) {
      _choice['categoryId'] = options.first.$1;
    }
    return <Widget>[
      _textField(
        tokens,
        label: '金额（元，必填；0.01–9,999,999.99，最多两位小数）',
        key: 'amount',
        hint: '如：35.00',
      ),
      _choiceField(
        context,
        tokens,
        label: '收支方向',
        key: 'direction',
        options: const <(String, String)>[('out', '支出'), ('in', '收入')],
      ),
      _choiceField(context, tokens, label: '分类', key: 'categoryId', options: options),
      _dateField(context, tokens, label: '日期（默认今天；不能记未来）', key: 'date'),
      _textField(tokens, label: '备注（可空）', key: 'note', hint: '如：午餐'),
    ];
  }

  // ── 待办 ──────────────────────────────────────────────────────────────

  List<Widget> _todoFields(BuildContext context, AppTokenSet tokens) {
    final mode = _pick('reminderMode') ?? 'inherit';
    final fields = <Widget>[
      _textField(tokens, label: '标题（必填，1–50 字）', key: 'title', hint: '如：领快递'),
      _dateField(context, tokens, label: '截止日期（可空）', key: 'due', clearable: true),
      _timeField(context, tokens, label: '截止时刻（可空；有时刻必须有日期）', key: 'dueTime'),
      _choiceField(
        context,
        tokens,
        label: '重复',
        key: 'repeat',
        options: const <(String, String)>[
          ('', '不重复'),
          ('daily', '每天'),
          ('weekly', '每周'),
          ('monthly', '每月'),
          ('yearly', '每年'),
        ],
      ),
      _textField(tokens, label: '备注（可空）', key: 'note'),
      _choiceField(
        context,
        tokens,
        label: '提醒',
        key: 'reminderMode',
        options: const <(String, String)>[
          ('inherit', '跟随全局（未单独配置）'),
          ('default', '按产品默认策略'),
          ('10m', '提前 10 分钟'),
          ('1h', '提前 1 小时'),
          ('1d', '提前 1 天'),
          ('7d', '提前 7 天'),
          ('atDeadline', '截止时提醒'),
          ('custom', '自定义日期和时刻'),
          ('off', '关闭提醒'),
        ],
      ),
    ];
    if (mode == 'custom') {
      fields
        ..add(_dateField(context, tokens, label: '自定义提醒日期', key: 'customDate'))
        ..add(_timeField(
          context,
          tokens,
          label: '自定义提醒时刻',
          key: 'customTime',
          clearable: false,
        ));
    }
    fields.add(_choiceField(
      context,
      tokens,
      label: '提醒声音（受系统渠道与静音设置约束）',
      key: 'sound',
      options: const <(String, String)>[
        ('inherit', '跟随全局'),
        ('silent', '静默'),
        ('sound', '有声'),
      ],
    ));
    fields.add(_hintLine(
      tokens,
      '提醒选择保存后按命令层重新计划；计划是否建立由提醒引擎判定，'
      '「待办已保存」不等于「提醒已安排」。',
    ));
    return fields;
  }

  // ── 体重 ──────────────────────────────────────────────────────────────

  List<Widget> _weightFields(BuildContext context, AppTokenSet tokens) {
    final unit =
        ref.watch(weightDisplayUnitProvider).value?.value ?? 'kg';
    return <Widget>[
      _textField(
        tokens,
        label: '体重（必填；${_unitName(unit)}；10.0–500.0 公斤）',
        key: 'value',
        hint: '如：67.5',
      ),
      _dateField(context, tokens, label: '日期（默认今天）', key: 'date'),
      _textField(tokens, label: '备注（可空）', key: 'note'),
    ];
  }

  // ── 笔记 ──────────────────────────────────────────────────────────────

  List<Widget> _notesFields(BuildContext context, AppTokenSet tokens) {
    // ⚠️ 标签沿原型 `app.js` 字段文案（≤50 / ≤5000 Unicode码点）：上限按
    //   **Unicode 码点**计（命令层 `noteCodePoints`；不按 UTF-16 单元），
    //   校验失败文案只在命令层一份（notesReasonText → 与对话同因 AUX-AC-31）。
    return <Widget>[
      _textField(
        tokens,
        label: '标题（可空，≤50 Unicode码点）',
        key: 'title',
        helper: '标题为空时动态取正文首行；纯文本，不渲染Markdown。',
      ),
      _textField(
        tokens,
        label: '正文（必填，≤5000 Unicode码点）',
        key: 'body',
        multiline: true,
      ),
    ];
  }

  // ── 习惯 ──────────────────────────────────────────────────────────────

  List<Widget> _habitsFields(BuildContext context, AppTokenSet tokens) {
    // ⚠️ 标签沿原型 `app.js` 字段文案（单行1–30 Unicode码点）；名称校验只在
    //   命令层一份（validateHabitName → habitsReasonText，两入口同因）。
    //   打卡 / 撤销「仅今天」由命令层唯一校验（habit_commands.dart）。
    return <Widget>[
      _textField(
        tokens,
        label: '习惯名称（必填，单行1–30 Unicode码点）',
        key: 'name',
        hint: '如：跑步',
        helper: '每天一次、仅今天打卡；历史只读。',
      ),
    ];
  }

  Widget _hintLine(AppTokenSet tokens, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Text(
        text,
        style: TextStyle(
          fontSize: AppFontScale.micro.size,
          color: tokens.color('text-sub'),
        ),
      ),
    );
  }
}

/// 体重单位显示名。
String _unitName(String unit) {
  switch (unit) {
    case 'kg':
      return '公斤';
    case 'jin':
      return '斤';
    case 'lb':
      return '磅';
    default:
      return unit;
  }
}
