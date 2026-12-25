// ============================================================================
// data_center/module_form_page.dart —— 八域**新增 / 编辑表单**（批 9 · S3；P1-1 补日程，P1-4 再加睡眠）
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

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../agent/commands/notes_commands.dart' show noteCodePoints;
import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../agent/tools/alarm_tools.dart' show launchSystemAlarmClock;
import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/expiry/expiry_guard.dart' as expiry_fn;
import '../core_logic/sleep/sleep.dart' as sleep_fn;
import '../core_logic/weight/weight.dart' as weight_fn;
import '../notify/reminder_alarm_policy.dart';
import '../notify/reminder_planner.dart'
    show ReminderConfigSpec, ReminderTaskSpec;
import '../notify/reminder_preview.dart';
import '../records/record_image_store.dart';
import '../records/record_images.dart';
import '../settings/settings_store.dart' show noteMaxTagsProvider;
import '../settings/settings_widgets.dart'
    show showSettingsChoice, showSettingsDate, showSettingsTime;
import '../storage/envelope.dart'
    show Habit, Note, ScheduleEvent, kNoteTagMaxCodePoints;
import '../core_logic/record_image_names.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'data_center_controller.dart';
import '../chat/attachment_channel.dart';
import '../chat/attachment_cache.dart';
import '../chat/attachment.dart';
import 'data_center_models.dart';
import 'data_center_widgets.dart';
import 'dc_writes.dart';
import 'note_editor_view.dart';

/// 金额下限（分；0.01 元）。
const int _kLedgerMinFen = 1;

/// 金额上限（分；9,999,999.99 元）。
const int _kLedgerMaxFen = 999999999;

/// 预计时长空输入的哨兵；与合法的 5–480 分钟不重叠。
const int _invalidEstimatedMinutes = -1;

/// 八域新增 / 编辑表单页。
class ModuleFormPage extends ConsumerStatefulWidget {
  /// 构造表单页。
  ///
  /// [id] = null 表示新增；非空表示编辑该条。
  /// [previewInputsLoader] = 提醒预览的输入装载器（**仅测试注入**；生产 =
  ///   [loadReminderPreviewInputs]，与发布门同一读取路径）。
  const ModuleFormPage({
    super.key,
    required this.module,
    this.id,
    this.previewInputsLoader,
  });

  /// 所属模块。
  final DataCenterModule module;

  /// 编辑目标的业务 id（新增时为 null）。
  final String? id;

  /// 预览输入装载器（null = 生产实现）。
  ///
  /// ⚠️ 组件测试环境没有平台通道（设备时区）与偏好后端 → 不注入就只能靠
  ///   隐式降级，预览会**静默消失**（用户/测试都看不到）。注入点让「同源数字」
  ///   可被确定性断言（与 [ModuleDetailPage.journalFactory] 同一先例）。
  final Future<ReminderPreviewInputs> Function()? previewInputsLoader;

  @override
  ConsumerState<ModuleFormPage> createState() => _ModuleFormPageState();
}

class _ModuleFormPageState extends ConsumerState<ModuleFormPage> {
  final Map<String, TextEditingController> _text =
      <String, TextEditingController>{};
  final Map<String, FocusNode> _focus = <String, FocusNode>{};
  final Map<String, GlobalKey> _fieldAnchors = <String, GlobalKey>{};
  final Map<String, String?> _choice = <String, String?>{};
  List<String> _images = <String>[];
  List<String> _initialImages = <String>[];
  final Set<String> _addedImages = <String>{};
  bool _addedImagesDiscarded = false;
  bool _saveInFlight = false;
  bool _pickingImages = false;

  /// 初始快照（脏稿判定基准；进入时记录一次）。
  late Map<String, String> _initialText;
  late Map<String, String?> _initialChoice;

  bool _busy = false;
  String? _errorText;
  String? _errorFieldKey;

  /// 系统闹钟的执行结果说明（保存成功后当场提示一次；null = 不提示）。
  String? _alarmNote;

  /// 笔记标签输入框（P1-6；**不在 `_text` 表里**——它是临时输入、不是
  /// 草稿字段，进 `_text` 会让「只敲了字还没添加」也被判成脏稿）。
  final TextEditingController _noteTagController = TextEditingController();

  /// 笔记标签的就地报错（只在标签行下显示，不走顶栏 `_errorText`）。
  String? _noteTagError;

  /// 编辑载入是否失败（批 10 · C08-3：失败 → 如实失败态，**不渲染空表单
  /// 和保存条**；返回不弹脏稿保护框 —— 一个字段都没动过）。
  bool _loadFailed = false;
  bool _loaded = false;

  /// 体重编辑的**同源单位**（批 10 · B02-2 / C08-1）。
  ///
  /// ⚠️ 三处（标签 / 回填 / 保存）必须取**同一个单位**：编辑模式 = 被编辑
  ///   记录的录入单位（weight PRD B1.7「编辑既有记录时表单单位取该记录自身
  ///   存储单位」），仅新增时用设置显示单位。否则「按记录单位回填、按显示
  ///   单位保存」会把旧记录数值静默换算错（kg↔斤差 2 倍）。
  String? _weightUnit;

  int? _weightOriginalGrams;
  double? _weightOriginalDisplayValue;

  /// 基线快照是否已记录（见 [_ctrl]：build 阶段新建的字段登记创建时文本）。
  bool _snapshotted = false;

  /// 预览运行期输入（设置 / 时区 / 总开关；批 10 · S10-8）。
  ///
  /// ⚠️ **只读不写、不碰偏好库的写面**：读取走 `loadReminderPreviewInputs`
  ///   （与发布门同一合并函数 → DND 时段 / 总开关**同源**）。
  ///   读不出来 → 保持 null（预览不显示，绝不编数字）。
  ReminderPreviewInputs? _previewInputs;

  /// 输入装载是否失败（失败 → 渲染 [kReminderPreviewUnavailable]，不静默消失）。
  bool _previewInputsFailed = false;

  bool _previewInputsLoading = false;

  @override
  void initState() {
    super.initState();
    _resetDraft(null, null);
    if (widget.id != null) {
      _loadForEdit();
    } else {
      _seedNewDraft();
    }
    if (widget.module == DataCenterModule.todo) {
      _loadPreviewInputs();
    }
  }

  /// 读一次预览输入（异步；失败 → 保留 null，由 [_reminderPreview] 渲染
  /// **如实的「算不出来」行**，不整块消失）。
  Future<void> _loadPreviewInputs() async {
    if (_previewInputsLoading) return;
    _previewInputsLoading = true;
    try {
      final loader = widget.previewInputsLoader ?? loadReminderPreviewInputs;
      final inputs = await loader();
      if (!mounted) return;
      setState(() {
        _previewInputs = inputs;
        _previewInputsFailed = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _previewInputs = null;
        _previewInputsFailed = true;
      });
    } finally {
      _previewInputsLoading = false;
    }
  }

  /// 当前草稿的提醒规格（**已解析形态**；只读投影，不落库）。
  ///
  /// 待办表单的提醒草稿恒有明确模式（缺省提前 10 分钟，不再有「跟随全局」），
  /// 预览与保存用同一份 payload，不会出现预览说不提醒、保存却落了提醒。
  ReminderTaskSpec _previewTaskSpec() {
    final reminder = _reminderPayload();
    final dueDate = _draftText('due');
    final dueTime = _draftText('dueTime');
    final spec = reminderTaskSpecOfFields(
      dueDate: dueDate.isEmpty ? null : dueDate,
      dueTime: dueTime.isEmpty ? null : dueTime,
      reminder: reminder,
    );
    if (spec.reminder != null) return spec;
    // ⚠️ 草稿可能「选了自定义但日期 / 时刻还没填完」：归一化会把这种半组判成
    //   null（= 未配置）→ 预览就会谎称「不提醒」。这里按 planner 既有的
    //   `invalidInput` 挂起口径如实透传（planner 见 customAt 缺字段即挂起，
    //   不另立校验）；保存仍被表单 / 命令层拒绝（同一套规则）。
    if (reminder?['mode'] == 'custom') {
      return ReminderTaskSpec(
        dueDate: dueDate.isEmpty ? null : dueDate,
        dueTime: dueTime.isEmpty ? null : dueTime,
        reminder: const ReminderConfigSpec(mode: 'custom'),
      );
    }
    return spec;
  }

  /// 读草稿文本（**不创建控制器**）。
  ///
  /// ⚠️ build 阶段绝不能经 [_ctrl] 取字段：`putIfAbsent` 会用空文本先建出
  ///   控制器，随后 `_loadForEdit` 的 `_ctrl(key, 回填值)` 见已存在就**不再
  ///   赋值** → 编辑表单丢回填值（预览只是读，不能有这种副作用）。
  String _draftText(String key) => _text[key]?.text.trim() ?? '';

  /// 可空预计时长；空串返回 null，非法返回哨兵。
  int? _parseEstimatedMinutes() {
    final raw = _text['estimatedMinutes']?.text.trim() ?? '';
    if (raw.isEmpty) return null;
    final minutes = int.tryParse(raw);
    if (minutes == null || minutes < 5 || minutes > 480 || minutes % 5 != 0) {
      return _invalidEstimatedMinutes;
    }
    return minutes;
  }

  /// 待办提醒预览的三行（**同源**：planner 唯一口径 + §4.7 状态表）。
  ///
  /// ⚠️ **输入读不到也要出声**：`_previewInputs == null` 时渲染标题 + 一行
  ///   [kReminderPreviewUnavailable]，**不整块消失**（§4.7「选择后立即给可读
  ///   预览」；静默消失会被读成「没有提醒计划」）。装载中则先给标题 + 占位。
  Widget _reminderPreview(AppTokenSet tokens) {
    final inputs = _previewInputs;
    if (inputs == null) {
      return _previewShell(
        tokens,
        warn: false,
        lines: <Widget>[
          Text(
            _previewInputsFailed
                ? kReminderPreviewUnavailable
                : '正在按当前设备时区与全局设置计算…',
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: 1.45,
              color: tokens.color('sub'),
            ),
          ),
        ],
      );
    }
    final preview = buildReminderPreview(
      task: _previewTaskSpec(),
      settings: inputs.settings,
      zone: inputs.zone,
      nowMs: coreNow().millisecondsSinceEpoch,
      draft: true,
      reminderSwitchOn: inputs.reminderSwitchOn,
    );
    final warn = preview.statusKind == 'timeNeedsConfirmation';
    return _previewShell(
      tokens,
      warn: warn,
      lines: <Widget>[
        for (final ReminderPreviewRow row in preview.rows)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 88,
                  child: Text(
                    row.label,
                    style: TextStyle(
                      fontSize: AppFontScale.micro.size,
                      color: tokens.color('sub'),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    row.value,
                    style: TextStyle(
                      fontSize: AppFontScale.micro.size,
                      height: 1.45,
                      color: warn
                          ? tokens.color('warn')
                          : tokens.color('text-2'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (preview.note != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sp1),
          Text(
            preview.note!,
            style: TextStyle(
              fontSize: AppFontScale.micro.size,
              height: 1.45,
              color: tokens.color('sub'),
            ),
          ),
        ],
      ],
    );
  }

  /// 预览容器外壳（标题 + 内容行；内容由调用方给）。
  Widget _previewShell(
    AppTokenSet tokens, {
    required bool warn,
    required List<Widget> lines,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sp3),
      padding: const EdgeInsets.all(AppSpacing.sp3),
      decoration: BoxDecoration(
        color: warn ? tokens.color('warn-bg') : tokens.color('block2'),
        borderRadius: BorderRadius.all(tokens.radius('r-sm')),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            kReminderPreviewTitle,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('text'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          ...lines,
        ],
      ),
    );
  }

  @override
  void dispose() {
    _discardUnsavedImages(allowInFlight: false);
    for (final controller in _text.values) {
      controller.dispose();
    }
    for (final node in _focus.values) {
      node.dispose();
    }
    _noteTagController.dispose();
    super.dispose();
  }

  /// 取（或建）表单控件焦点节点。
  FocusNode _focusNode(String key) => _focus.putIfAbsent(key, () {
    final node = FocusNode(debugLabel: 'module-form-$key');
    node.addListener(() {
      if (mounted && _loaded) setState(() {});
    });
    return node;
  });

  GlobalKey _fieldAnchor(String key) =>
      _fieldAnchors.putIfAbsent(key, () => GlobalKey());

  void _revealAndFocusField(String fieldKey) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final anchor = _fieldAnchors[fieldKey]?.currentContext;
      if (anchor != null) {
        Scrollable.ensureVisible(anchor, alignment: 0.3);
      }
      _focusNode(fieldKey).requestFocus();
    });
  }

  /// 字段错误焦点；文本字段交给 InputDecorator 绘制聚焦错误边界。
  bool _hasFieldError(String key) => _errorFieldKey == key;

  /// 控件边界颜色：**只在字段错误时给 danger 描边**（dc-form 镜头的输入
  /// 静息 / 聚焦都无描边——block 底 r14；错误态保留可见警示）。
  Color? _fieldSideColor(AppTokenSet tokens, String key) {
    if (!_hasFieldError(key)) return null;
    return tokens.color('danger');
  }

  /// 选择 / 日期 / 时刻行的错误描边（无错误 = 无描边）。
  Border? _fieldBorder(AppTokenSet tokens, String key) {
    final side = _fieldSideColor(tokens, key);
    return Border.all(color: side ?? tokens.color('line'));
  }

  /// 字段**就地**错误文案（§3.2「首次校验定位首错」）。
  ///
  /// 校验首错紧跟在出错字段下方显示，不再只在字段列表末尾的整条错误条里
  /// 出现——物品表单追加图片选择后列表变长，末尾错误条在窄屏/测试面下
  /// 落在视口外，用户看不到「到底哪里错了」。
  Widget? _fieldErrorText(AppTokenSet tokens, String key) {
    if (_errorFieldKey != key) return null;
    final message = _errorText;
    if (message == null) return null;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sp1),
      child: Text(
        message,
        style: TextStyle(
          fontSize: AppFontScale.bodySmall.size,
          color: tokens.color('danger'),
        ),
      ),
    );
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
    if (!mounted || _busy) return;
    setState(() {
      _choice[key] = value;
      _errorText = null;
      _errorFieldKey = null;
    });
  }

  void _resetDraft(Map<String, String>? text, Map<String, String?>? choice) {
    _text.clear();
    _choice.clear();
    _initialText = text ?? const <String, String>{};
    _initialChoice = choice ?? const <String, String?>{};
    _images = <String>[];
    _initialImages = <String>[];
    _addedImages.clear();
  }

  /// 记录初始快照（在草稿填好之后调用一次）。
  void _snapshot() {
    _initialText = <String, String>{
      for (final MapEntry<String, TextEditingController> e in _text.entries)
        e.key: e.value.text,
    };
    _initialChoice = <String, String?>{..._choice};
    _initialImages = List<String>.of(_images);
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
    return _images.join('\n') != _initialImages.join('\n');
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
        _pickPut('reminderMode', '10m');
        _pickPut('sound', 'silent');
        _pickPut('channel', 'notification');
        break;
      case DataCenterModule.weight:
        _ctrl('date', today);
        break;
      case DataCenterModule.schedule:
        _ctrl('startDate', today);
        _pickPut('repeat', 'none');
        _pickPut('reminderMode', 'atDeadline');
        _pickPut('sound', 'silent');
        _pickPut('channel', 'notification');
        break;
      case DataCenterModule.sleep:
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
          _ctrl(
            'shelfValue',
            record.shelfLifeValue == null ? '' : '${record.shelfLifeValue}',
          );
          _pickPut('shelfUnit', record.shelfLifeUnit ?? 'm');
          _ctrl('openDate', record.openDate ?? '');
          _ctrl(
            'openValue',
            record.openLifeValue == null ? '' : '${record.openLifeValue}',
          );
          // ⚠️ **批 10 · B01-2**：存量 openUnit 'y' 按导入容错口径读作「月」
          //   （PRD §7.1 只有 m/d；引擎口径本就按月）→ 编辑保存即自愈为 'm'。
          _pickPut(
            'openUnit',
            expiry_fn.normalizeOpenLifeUnit(record.openLifeUnit),
          );
          _ctrl('directDate', record.directExpiryDate ?? '');
          _images = List<String>.of(record.images);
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
          _pickPut(
            'direction',
            record.direction == LedgerDirection.income ? 'in' : 'out',
          );
          _pickPut('categoryId', record.categoryId);
          _ctrl('date', record.dateKey);
          _ctrl('note', record.note);
          _images = List<String>.of(record.images);
          break;
        case DataCenterModule.todo:
          final list = await ref.read(todoListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record = _findById<TodoRecord>(
            list.value!,
            widget.id!,
            (TodoRecord r) => r.id,
          );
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
          _pickPut('sound', record.reminder?['sound']?.toString() ?? 'silent');
          _pickPut(
            'channel',
            record.reminder?['channel']?.toString() ?? 'notification',
          );
          _ctrl(
            'estimatedMinutes',
            record.estimatedMinutes == null ? '' : '${record.estimatedMinutes}',
          );
          _images = List<String>.of(record.images);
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
          // ⚠️ **批 10 · B02-2 / C08-1**：编辑单位 = 记录录入单位（标签 / 回填 /
          //   保存三处同源；新增时 _weightUnit 为 null → 用显示单位）。
          _weightUnit = record.unit;
          final value = weight_fn.weightFromGrams(record.grams, record.unit);
          final shownValue = value == null
              ? null
              : double.tryParse(
                  value.toStringAsFixed(record.unit == 'lb' ? 2 : 1),
                );
          _weightOriginalGrams = record.grams;
          _weightOriginalDisplayValue = shownValue;
          _ctrl(
            'value',
            value == null
                ? ''
                : value.toStringAsFixed(record.unit == 'lb' ? 2 : 1),
          );
          _ctrl('date', record.dateKey);
          _ctrl('note', record.note);
          break;
        case DataCenterModule.notes:
          final list = await ref.read(notesListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record = _findById<Note>(
            list.value!,
            widget.id!,
            (Note n) => n.id,
          );
          if (record == null) throw StateError('gone');
          _ctrl('title', record.title ?? '');
          _ctrl('body', record.body);
          // ⚠️ P1-6：标签以 '\n' 连接进 `_choice['tags']`（标签名不含换行，
          //   命令层校验保证）→ `_snapshot` / `_isDirty` 复用既有草稿机制。
          _pickPut('tags', record.tags.join('\n'));
          break;
        case DataCenterModule.habits:
          final list = await ref.read(habitsListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record = _findById<Habit>(
            list.value!.habits,
            widget.id!,
            (Habit h) => h.id,
          );
          if (record == null) throw StateError('gone');
          _ctrl('name', record.name);
          break;
        case DataCenterModule.schedule:
          final list = await ref.read(scheduleListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record = _findById<ScheduleEvent>(
            list.value!,
            widget.id!,
            (ScheduleEvent e) => e.id,
          );
          if (record == null) throw StateError('gone');
          _ctrl('title', record.title);
          _ctrl('startDate', record.startDate);
          _ctrl('startTime', record.startTime ?? '');
          _ctrl('endDate', record.endDate ?? '');
          _ctrl('endTime', record.endTime ?? '');
          _ctrl('location', record.location ?? '');
          _ctrl('note', record.note);
          _pickPut('repeat', record.repeat ?? 'none');
          _pickPut('reminderMode', _reminderModeOf(record.reminder));
          final custom = record.reminder?['customAt'];
          if (custom is Map) {
            _ctrl('customDate', custom['dateKey']?.toString() ?? '');
            _ctrl('customTime', custom['time']?.toString() ?? '');
          }
          _pickPut('sound', record.reminder?['sound']?.toString() ?? 'silent');
          _pickPut(
            'channel',
            record.reminder?['channel']?.toString() ?? 'notification',
          );
          _ctrl(
            'estimatedMinutes',
            record.estimatedMinutes == null ? '' : '${record.estimatedMinutes}',
          );
          _images = List<String>.of(record.images);
          break;
        case DataCenterModule.sleep:
          final list = await ref.read(sleepListProvider.future);
          if (list.failed) throw StateError(list.error ?? '读取失败');
          final record = _findById<SleepEntry>(
            list.value!.entries,
            widget.id!,
            (SleepEntry e) => e.id,
          );
          if (record == null) throw StateError('gone');
          _ctrl('bedtime', record.bedtime);
          _ctrl('wakeTime', record.wakeTime);
          _ctrl('date', record.dateKey);
          _ctrl('note', record.note);
          break;
      }
      _snapshot();
      if (mounted) {
        setState(() {
          _loaded = true;
        });
      }
    } on Object {
      // ⚠️ **批 10 · C08-3**：载入失败 → 如实失败态（无字段、无保存条、
      //   可重试重载），不再伪装空表单；也不登记基线（字段一个没动过，
      //   返回不该弹「放弃本次修改？」——脏稿保护只保护真的改过的稿）。
      if (mounted) {
        setState(() {
          _errorText = '这条记录读不出来，没法编辑。';
          _loadFailed = true;
          _loaded = true;
        });
      }
    }
  }

  /// 失败态的重试（重新载入；仍在读不出 / 记录已不在 → 继续如实失败态）。
  void _retryLoad() {
    setState(() {
      _loadFailed = false;
      _loaded = false;
      _errorText = null;
    });
    _loadForEdit();
  }

  /// 编辑装载的到期方式（批 10 · S03-4 / C08-2）。
  ///
  /// ⚠️ **直填到期日优先判**：表单只能表达单模式（既有设计，多组并存待
  ///   另行裁定），而保存会把非当前模式的组对称置空 —— 直填组最容易被
  ///   productionDate 残留误判回旧模式（S03-4），故直填非空即 direct。
  String _dateModeOf(ExpiryRecord record) {
    if (record.directExpiryDate != null) return 'direct';
    if (record.productionDate != null || record.shelfLifeValue != null) {
      return 'prod';
    }
    if (record.openDate != null || record.openLifeValue != null) return 'open';
    return 'direct';
  }

  /// 编辑时的提醒模式（null = 未配置 → off，保持零追发；其余按 mode）。
  String _reminderModeOf(Map<String, dynamic>? reminder) {
    if (reminder == null) return 'off';
    switch (reminder['mode']) {
      case 'off':
        return 'off';
      case 'offset':
        return reminder['offset']?.toString() ?? '10m';
      case 'atDeadline':
        return 'atDeadline';
      case 'custom':
        return 'custom';
      default:
        return '10m';
    }
  }

  T? _findById<T>(List<T> records, String id, String Function(T) keyOf) {
    for (final record in records) {
      if (keyOf(record) == id) return record;
    }
    return null;
  }

  bool _isRecordImageModule() =>
      widget.module == DataCenterModule.expiry ||
      widget.module == DataCenterModule.ledger ||
      widget.module == DataCenterModule.todo ||
      widget.module == DataCenterModule.schedule;

  Widget? _recordImageFields() {
    if (!_isRecordImageModule()) return null;
    return RecordImagePicker(
      images: _images,
      onChanged: _changeRecordImages,
      onAdd: _pickRecordImages,
    );
  }

  Future<void> _pickRecordImages() async {
    if (!mounted || _busy || _pickingImages || _addedImagesDiscarded) return;
    final remaining = kMaxRecordImages - _images.length;
    if (remaining <= 0) return;
    setState(() {
      _pickingImages = true;
    });
    final channel = ref.read(attachmentChannelProvider);
    final store = ref.read(recordImageStoreProvider);
    final cacheDirectoryProvider = ref.read(attachmentCacheDirectoryProvider);
    AttachmentPickResult result;
    try {
      result = await channel.pickImages(remaining);
    } on Object {
      result = AttachmentPickResult.failed(
        attachmentFailureOf(AttachmentErrorCode.failed),
      );
    }
    var failure =
        result.failure?.message ??
        (result.itemFailures.isEmpty
            ? null
            : result.itemFailures.first.message);
    final imported = <String>[];
    for (final attachment in result.attachments) {
      if (imported.length >= remaining) break;
      String? name;
      try {
        name = await store.importImage(attachment);
      } on Object {
        name = null;
      }
      if (name == null) {
        failure = '有图片没能保存到本机，请重试。';
      } else {
        imported.add(name);
      }
    }
    await deleteAttachmentArtifacts(
      result.attachments,
      cacheDirectory: cacheDirectoryProvider,
    );
    if (_saveInFlight) {
      await store.discardNew(imported);
      return;
    }
    if (!mounted || _addedImagesDiscarded) {
      await store.discardNew(imported);
      return;
    }
    setState(() {
      _pickingImages = false;
    });
    _addedImages.addAll(imported);
    if (failure != null) {
      setState(() {
        _errorText = failure;
        _errorFieldKey = null;
      });
    }
    if (imported.isNotEmpty) {
      setState(() {
        _images.addAll(imported);
      });
    }
  }

  void _changeRecordImages(List<String> images) {
    if (!mounted || _busy) return;
    setState(() {
      _images = List<String>.of(images);
      _errorText = null;
      _errorFieldKey = null;
    });
  }

  void _discardUnsavedImages({bool allowInFlight = true}) {
    if (_saveInFlight && !allowInFlight) return;
    if (_addedImagesDiscarded) return;
    _addedImagesDiscarded = true;
    final names = List<String>.of(_addedImages);
    _addedImages.clear();
    if (names.isEmpty) return;
    unawaited(ref.read(recordImageStoreProvider).discardNew(names));
  }

  Future<void> _cleanupAfterSaveSuccess(
    List<String> saved,
    Set<String> candidates,
  ) async {
    final store = ref.read(recordImageStoreProvider);
    final expiry = ref.read(expiryRepositoryProvider);
    final ledger = ref.read(ledgerRepositoryProvider);
    final todo = ref.read(todoRepositoryProvider);
    final schedule = ref.read(scheduleCommandsProvider).store;
    final referenced = await referencedRecordImages(
      expiry: () async =>
          (await expiry.list(limit: null))
              .expand((ExpiryRecord record) => record.images),
      ledger: () async =>
          (await ledger.list()).expand((LedgerRecord record) => record.images),
      todo: () async =>
          (await todo.list()).expand((TodoRecord record) => record.images),
      schedule: () async => (await schedule.loadState()).events.expand(
        (ScheduleEvent record) => record.images,
      ),
    );
    await deleteUnreferencedRecordImages(
      store,
      candidates..removeAll(saved),
      referenced,
    );
  }

  // ── 脏稿返回保护（继续编辑 / 放弃本次修改） ────────────────────────────

  Future<bool> _confirmLeave() async {
    // 提交已开始便不能声称“放弃后不保存”；等本次短事务落定再离开。
    if (_busy) return false;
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
                foregroundColor: tokens.color('blue-d'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('继续编辑'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('sub'),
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
          // ⚠️ **批 10 · B01-3（表单侧）**：§6.4「生产 / 开封日期 ≤ 今天」——
          //   与对话工具**同一套校验、同一口径**（`expiry_guard.isDateAfterToday`），
          //   否则手填错年份也能存，埋下永不提醒的错档（直填到期日不在此限：
          //   到期日本来就在未来）。
          if (expiry_fn.isDateAfterToday(
            _ctrl('prod').text.trim(),
            todayIso(),
          )) {
            return '生产日期不能晚于今天，这条没加上。';
          }
          final value = int.tryParse(_ctrl('shelfValue').text.trim());
          if (value == null || value < 1 || value > 9999) {
            return '保质期要是 1 到 9999 之间的整数。';
          }
        }
        if (mode == 'open') {
          if (_ctrl('openDate').text.trim().isEmpty) return '开封日期还没填。';
          // ⚠️ 同上（B01-3 表单侧；两入口同因失败 AUX-AC-31）。
          if (expiry_fn.isDateAfterToday(
            _ctrl('openDate').text.trim(),
            todayIso(),
          )) {
            return '开封日期不能晚于今天，这条没加上。';
          }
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
        // ⚠️ **批 10 · B03-1（表单侧）**：标题必填就地校验（与 expiry 分支
        //   同型；字段标注「必填，1–50 字」——空标题落库会让下次 loadState
        //   把整库判损坏，待办 / 对话工具 / 提醒引擎全部不可读写）。
        final title = _ctrl('title').text.trim();
        if (title.isEmpty) return '标题必填（1–50 字），不能是空的。';
        final dueTime = _ctrl('dueTime').text.trim();
        if (dueTime.isNotEmpty && _ctrl('due').text.trim().isEmpty) {
          return '有截止时刻必须先有截止日期。';
        }
        final mode = _reminderMode();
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
      case DataCenterModule.schedule:
        final title = _ctrl('title').text.trim();
        if (title.isEmpty) return '标题必填（1–50 字），不能是空的。';
        if (_ctrl('startDate').text.trim().isEmpty) return '日程要选开始日期。';
        // ⚠️ PA-1A · M1 / M4：重复日程忽略 `endDate`（工单 §9.3）——它的结束
        //   时刻是每场墙钟时刻，不需要系列终点日期。表单只在**非重复**日程上
        //   要求「有结束时刻必须有结束日期」，否则「重复 + endTime、无 endDate」
        //   这种合法形状连只改标题都存不了。
        final repeat = _pick('repeat') ?? 'none';
        final recurring = repeat.isNotEmpty && repeat != 'none';
        if (!recurring &&
            _ctrl('endTime').text.trim().isNotEmpty &&
            _ctrl('endDate').text.trim().isEmpty) {
          return '有结束时刻必须先有结束日期。';
        }
        final mode = _reminderMode();
        if (mode == 'custom') {
          if (_ctrl('customDate').text.trim().isEmpty ||
              _ctrl('customTime').text.trim().isEmpty) {
            return '自定义提醒要选具体的日期和时刻。';
          }
        }
        return null;
      case DataCenterModule.sleep:
        if (_ctrl('bedtime').text.trim().isEmpty ||
            _ctrl('wakeTime').text.trim().isEmpty) {
          return '入睡和起床的时刻都要填。';
        }
        final bed = sleep_fn.sleepParseTime(_ctrl('bedtime').text.trim());
        final wake = sleep_fn.sleepParseTime(_ctrl('wakeTime').text.trim());
        if (bed == null || wake == null) {
          return '时刻写法不对，要 HH:mm 这样的 24 小时制时刻。';
        }
        final duration = sleep_fn.sleepDurationMinutes(bed, wake);
        if (sleep_fn.sleepValidateDuration(duration)['ok'] != true) {
          return '睡眠时长要在 30 分钟到 16 小时之间。';
        }
        if (_ctrl('date').text.trim().isEmpty) return '记睡眠要选日期。';
        if (_ctrl('date').text.trim().compareTo(todayIso()) > 0) {
          return '不能记录未来的睡眠。';
        }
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

  /// 当前校验首错对应的表单字段（与 `_prevalidate` 的检查顺序一致）。
  String? _firstInvalidFieldKey() {
    switch (widget.module) {
      case DataCenterModule.expiry:
        final name = _ctrl('name').text.trim();
        if (name.isEmpty || name.length > 30) return 'name';
        final mode = _pick('dateMode') ?? 'direct';
        if (mode == 'direct' && _ctrl('directDate').text.trim().isEmpty) {
          return 'directDate';
        }
        if (mode == 'prod') {
          final prod = _ctrl('prod').text.trim();
          if (prod.isEmpty || expiry_fn.isDateAfterToday(prod, todayIso())) {
            return 'prod';
          }
          final shelfValue = int.tryParse(_ctrl('shelfValue').text.trim());
          if (shelfValue == null || shelfValue < 1 || shelfValue > 9999) {
            return 'shelfValue';
          }
        }
        if (mode == 'open') {
          final openDate = _ctrl('openDate').text.trim();
          if (openDate.isEmpty ||
              expiry_fn.isDateAfterToday(openDate, todayIso())) {
            return 'openDate';
          }
          final openValue = int.tryParse(_ctrl('openValue').text.trim());
          if (openValue == null || openValue < 1 || openValue > 9999) {
            return 'openValue';
          }
        }
        return 'name';
      case DataCenterModule.ledger:
        if (_parseAmountFen(_ctrl('amount').text) == null) return 'amount';
        if (_ctrl('date').text.trim().isEmpty ||
            _ctrl('date').text.trim().compareTo(todayIso()) > 0) {
          return 'date';
        }
        return 'amount';
      case DataCenterModule.todo:
        if (_ctrl('title').text.trim().isEmpty) return 'title';
        if (_ctrl('dueTime').text.trim().isNotEmpty &&
            _ctrl('due').text.trim().isEmpty) {
          return 'due';
        }
        final mode = _reminderMode();
        if (mode == 'custom' && _ctrl('customDate').text.trim().isEmpty) {
          return 'customDate';
        }
        if (mode == 'custom' && _ctrl('customTime').text.trim().isEmpty) {
          return 'customTime';
        }
        return 'title';
      case DataCenterModule.weight:
        return 'date';
      case DataCenterModule.schedule:
        if (_ctrl('title').text.trim().isEmpty) return 'title';
        if (_ctrl('startDate').text.trim().isEmpty) return 'startDate';
        final repeat = _pick('repeat') ?? 'none';
        final recurring = repeat.isNotEmpty && repeat != 'none';
        if (!recurring &&
            _ctrl('endTime').text.trim().isNotEmpty &&
            _ctrl('endDate').text.trim().isEmpty) {
          return 'endDate';
        }
        final mode = _reminderMode();
        if (mode == 'custom' && _ctrl('customDate').text.trim().isEmpty) {
          return 'customDate';
        }
        if (mode == 'custom' && _ctrl('customTime').text.trim().isEmpty) {
          return 'customTime';
        }
        return 'title';
      case DataCenterModule.sleep:
        if (sleep_fn.sleepParseTime(_ctrl('bedtime').text.trim()) == null) {
          return 'bedtime';
        }
        if (sleep_fn.sleepParseTime(_ctrl('wakeTime').text.trim()) == null) {
          return 'wakeTime';
        }
        return 'date';
      case DataCenterModule.notes:
        return 'body';
      case DataCenterModule.habits:
        return 'name';
    }
  }

  /// 命令 / 仓储写入校验失败 → 首个相关字段（只作定位，不复刻校验规则）。
  String? _fieldKeyForSaveFailure(String failure) {
    switch (widget.module) {
      case DataCenterModule.notes:
        if (failure.contains('标题最多')) return 'title';
        return 'body';
      case DataCenterModule.habits:
        return 'name';
      case DataCenterModule.schedule:
        if (failure.contains('标题')) return 'title';
        if (failure.contains('开始日期')) return 'startDate';
        // ⚠️ PA-1A · M7：命令层「只给了结束时刻、没给开始时刻」→ 焦点回到
        //   开始时刻，而不是被下面的「结束」误判成结束日期。
        if (failure.contains('开始时刻')) return 'startTime';
        if (failure.contains('结束')) return 'endDate';
        if (failure.contains('时刻')) return 'startTime';
        if (failure.contains('地点')) return 'location';
        if (failure.contains('备注')) return 'note';
        if (failure.contains('重复')) return 'repeat';
        if (failure.contains('提醒')) return 'reminderMode';
        return null;
      case DataCenterModule.todo:
        if (failure.contains('标题')) return 'title';
        if (failure.contains('截止时刻')) return 'dueTime';
        if (failure.contains('截止日期') || failure.contains('到期日期')) {
          return 'due';
        }
        if (failure.contains('提醒')) return 'reminderMode';
        return null;
      case DataCenterModule.expiry:
        return switch (failure) {
          '物品名不能是空的。' || '物品名最多 30 个字，这条没加上。' => 'name',
          '生产日期还没填。' || '生产日期不能晚于今天，这条没加上。' => 'prod',
          '保质期要是 1 到 9999 之间的整数。' => 'shelfValue',
          '开封日期还没填。' || '开封日期不能晚于今天，这条没加上。' => 'openDate',
          '开封后期限要是 1 到 9999 之间的整数。' => 'openValue',
          '要给一个到期来源：直填到期日，或生产 / 开封日期加期限。' => 'directDate',
          _ => null,
        };
      case DataCenterModule.ledger:
        if (failure.contains('金额')) return 'amount';
        if (failure.contains('选日期') || failure.contains('未来的账')) {
          return 'date';
        }
        return null;
      case DataCenterModule.weight:
        if (failure.contains('选日期')) return 'date';
        if (failure.contains('体重')) return 'value';
        return null;
      case DataCenterModule.sleep:
        if (failure.contains('时刻')) return 'bedtime';
        if (failure.contains('时长')) return 'wakeTime';
        if (failure.contains('选日期') || failure.contains('未来的睡眠')) {
          return 'date';
        }
        return null;
    }
  }

  // ── 保存（同源校验 → 持久化 → 成功返回） ────────────────────────────────

  Future<void> _save() async {
    if (_busy) return;
    if (_pickingImages) {
      setState(() {
        _errorText = '图片还在处理，请稍后再保存。';
        _errorFieldKey = null;
      });
      return;
    }
    setState(() {
      _errorText = null;
      _errorFieldKey = null;
    });
    final preError = _prevalidate();
    if (preError != null) {
      setState(() {
        _errorText = preError;
        _errorFieldKey = _firstInvalidFieldKey();
      });
      final fieldKey = _errorFieldKey;
      if (fieldKey != null) {
        _revealAndFocusField(fieldKey);
      }
      return;
    }
    // A widget deep link may push another page while persistence is pending.
    // Keep the identity of this form so completion cannot pop that newer page.
    final navigator = Navigator.of(context);
    final formRoute = ModalRoute.of(context);
    setState(() {
      _busy = true;
    });
    _saveInFlight = true;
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
        case DataCenterModule.sleep:
          failure = await _saveSleep();
          break;
        case DataCenterModule.notes:
          failure = await _saveNotes();
          break;
        case DataCenterModule.habits:
          failure = await _saveHabits();
          break;
        case DataCenterModule.schedule:
          failure = await _saveSchedule();
          break;
      }
    } on ToolWriteException catch (error) {
      failure = error.reason;
    } on ToolReadException {
      failure = '数据读不出来，这次没有改动任何数据。';
    } on Object {
      failure = '保存失败，内容仍保留。点击保存重试，不会重复新增。';
    }
    _saveInFlight = false;
    if (!mounted) {
      if (failure != null) {
        unawaited(ref.read(recordImageStoreProvider).discardNew(_addedImages));
      }
      return;
    }
    // ⚠️ **批 10 · C08-2**：用户在「将清除隐藏组」确认框取消 → 静默中止
    //   （不落库、不报错、解除处理中态，输入全部保留）。
    if (failure == _kSaveCancelled) {
      setState(() {
        _busy = false;
      });
      return;
    }
    if (failure != null) {
      final errorMessage = failure;
      setState(() {
        _busy = false;
        _errorText = errorMessage;
        _errorFieldKey = _fieldKeyForSaveFailure(errorMessage);
      });
      final fieldKey = _errorFieldKey;
      if (fieldKey != null) _revealAndFocusField(fieldKey);
      return;
    }
    final alarmNote = _alarmNote;
    _alarmNote = null;
    if (alarmNote != null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(alarmNote)));
    }
    final savedImages = List<String>.of(_images);
    final retiredImages = <String>{..._initialImages, ..._addedImages}
      ..removeAll(savedImages);
    _addedImagesDiscarded = true;
    _addedImages.clear();
    if (formRoute == null || !formRoute.isActive) {
      unawaited(_cleanupAfterSaveSuccess(savedImages, retiredImages));
      return;
    }
    unawaited(_cleanupAfterSaveSuccess(savedImages, retiredImages));
    if (formRoute.isCurrent) {
      navigator.pop(true);
    } else {
      navigator.removeRoute(formRoute, true);
    }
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
    // ⚠️ **批 10 · C08-2**：表单只表达单模式（既有设计），保存会把非当前
    //   模式的组清掉；对话侧允许多组并存 → 编辑前若存在将被清除的隐藏组，
    //   就地提示将清除哪些字段，取消则不落库（不静默丢数据）。
    if (existing != null) {
      final hidden = _hiddenGroupsOf(existing, mode);
      if (hidden.isNotEmpty) {
        final allowed = await _confirmClearHiddenGroups(hidden);
        if (!allowed) return _kSaveCancelled;
      }
    }
    // ⚠️ **批 10 · S03-4**：productionDate 与其余组**对称**——非 prod 模式
    //   一并置空（原先反常保留 → 模式被误判回 prod、直填日期看不见）。
    final record = ExpiryRecord(
      id: widget.id ?? '',
      name: _ctrl('name').text.trim(),
      categoryId: categoryId,
      categoryName: categoryName,
      productionDate: mode == 'prod' ? _ctrl('prod').text.trim() : null,
      shelfLifeValue: mode == 'prod'
          ? int.tryParse(_ctrl('shelfValue').text.trim())
          : null,
      shelfLifeUnit: mode == 'prod' ? (_pick('shelfUnit') ?? 'm') : null,
      openDate: mode == 'open' ? _ctrl('openDate').text.trim() : null,
      openLifeValue: mode == 'open'
          ? int.tryParse(_ctrl('openValue').text.trim())
          : null,
      openLifeUnit: mode == 'open' ? (_pick('openUnit') ?? 'm') : null,
      directExpiryDate: mode == 'direct'
          ? _ctrl('directDate').text.trim()
          : null,
      ackAt: existing?.ackAt,
      handledAt: existing?.handledAt,
      images: List<String>.of(_images),
    );
    if (widget.id == null) {
      await repo.add(record);
    } else {
      await repo.update(record);
    }
    return null;
  }

  /// 用户在「将清除隐藏组」确认框点了取消（静默中止保存，不报错）。
  static const String _kSaveCancelled = '__cancelled__';

  /// 编辑记录里**会被当前模式清除的组**描述（C08-2 保存前提示的数据源）。
  List<String> _hiddenGroupsOf(ExpiryRecord existing, String mode) {
    final hidden = <String>[];
    if (mode != 'prod' &&
        (existing.productionDate != null || existing.shelfLifeValue != null)) {
      hidden.add(
        '生产日期 + 保质期'
        '${existing.productionDate == null ? '' : '（原 ${existing.productionDate}）'}',
      );
    }
    if (mode != 'open' &&
        (existing.openDate != null || existing.openLifeValue != null)) {
      hidden.add(
        '开封日期 + 开封后期限'
        '${existing.openDate == null ? '' : '（原 ${existing.openDate}）'}',
      );
    }
    if (mode != 'direct' && existing.directExpiryDate != null) {
      hidden.add('直填到期日（原 ${existing.directExpiryDate}）');
    }
    return hidden;
  }

  /// 「保存会清除以下原有到期信息」确认框（取消 = 零变更）。
  Future<bool> _confirmClearHiddenGroups(List<String> hidden) async {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final allowed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('保存会清除原有的其他到期信息'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final line in hidden) ...<Widget>[
                Text(line),
                const SizedBox(height: AppSpacing.sp1),
              ],
              const SizedBox(height: AppSpacing.sp2),
              Text(
                '表单一次只保留一种到期方式；被清除的信息不再参与到期计算。',
                style: TextStyle(
                  fontSize: AppFontScale.bodySmall.size,
                  color: tokens.color('sub'),
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('sub'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('blue-d'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('继续保存'),
            ),
          ],
        );
      },
    );
    return allowed ?? false;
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
      images: List<String>.of(_images),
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
    final estimated = _parseEstimatedMinutes();
    final title = _ctrl('title').text.trim();
    if (estimated == _invalidEstimatedMinutes) {
      return '预估时长要是 5 到 480 分钟，按 5 分钟递增。';
    }
    if (widget.id == null) {
      final outcome = await commands.add(
        title: title,
        dueISO: _ctrl('due').text.trim(),
        repeat: _pick('repeat') ?? '',
        note: _ctrl('note').text.trim(),
        dueTime: dueTime,
        reminder: reminder,
        images: List<String>.of(_images),
        estimatedMinutes: estimated,
      );
      if (!outcome.ok) return todoReasonText(outcome.reason);
      final created =
          (outcome.data as Map<String, dynamic>?)?['task']
              as Map<String, dynamic>?;
      if (created != null) {
        await _syncSystemAlarm(
          title: title,
          reminder: reminder,
          fallback: (next) async => (await commands.edit(
            created['id']! as String,
            {'reminder': next},
          )).ok,
        );
      }
      return null;
    }
    final outcome = await commands.edit(widget.id!, <String, dynamic>{
      'title': title,
      'dueISO': _ctrl('due').text.trim(),
      'repeat': _pick('repeat') ?? '',
      'note': _ctrl('note').text.trim(),
      'dueTime': dueTime,
      'reminder': reminder,
      'images': List<String>.of(_images),
      if (estimated == null)
        'estimatedMinutes': null
      else
        'estimatedMinutes': estimated,
    });
    if (!outcome.ok) return todoReasonText(outcome.reason);
    await _syncSystemAlarm(
      title: title,
      reminder: reminder,
      fallback: (next) async => (await commands.edit(
        widget.id!,
        <String, dynamic>{'reminder': next},
      )).ok,
    );
    return null;
  }

  /// 当前草稿的提醒模式：待办缺省提前 10 分钟，日程缺省开始时提醒。
  String _reminderMode() =>
      _pick('reminderMode') ??
      (widget.module == DataCenterModule.schedule ? 'atDeadline' : '10m');

  /// 提醒模式选择 → 命令层 payload。
  ///
  /// ⚠️ 文本一律经 [_draftText]（**不创建控制器**）：本方法也会在 build 阶段被
  ///   预览调用，而 `_ctrl` 的 `putIfAbsent` 会先建出空控制器 → 随后
  ///   `_loadForEdit` 的回填见已存在就不再赋值（编辑表单丢值）。
  ///   字段不存在时 `_draftText` 返回空串，与「新建空控制器」等价。
  ///
  /// 默认值按模块给：待办提前 10 分钟，日程开始时提醒；提醒方式默认通知栏。
  Map<String, dynamic>? _reminderPayload() {
    final sound = _pick('sound') ?? 'silent';
    final channel = _pick('channel') ?? 'notification';
    switch (_reminderMode()) {
      case 'off':
        return <String, dynamic>{
          'mode': 'off',
          'sound': sound,
          'channel': 'notification',
        };
      case 'atDeadline':
        return <String, dynamic>{
          'mode': 'atDeadline',
          'sound': sound,
          'channel': channel,
        };
      case 'custom':
        return <String, dynamic>{
          'mode': 'custom',
          'sound': sound,
          'channel': channel,
          'customAt': <String, dynamic>{
            'dateKey': _draftText('customDate'),
            'time': _draftText('customTime'),
          },
        };
      case '10m':
      case '1h':
      case '1d':
      case '7d':
        return <String, dynamic>{
          'mode': 'offset',
          'offset': _pick('reminderMode'),
          'sound': sound,
          'channel': channel,
        };
      default:
        return null;
    }
  }

  /// 当前草稿算出来的提醒目标时刻（系统闹钟能不能选、几点响都看它）。
  DateTime? _alarmTarget() {
    final isSchedule = widget.module == DataCenterModule.schedule;
    return reminderTargetDateTime(
      dueDate: _draftText(isSchedule ? 'startDate' : 'due'),
      dueTime: _draftText(isSchedule ? 'startTime' : 'dueTime'),
      reminder: _reminderPayload(),
    );
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');

  /// 保存成功后设置系统闹钟；设不上就把这条记录改回通知栏提醒。
  ///
  /// 通知栏提醒一直都在排（提醒方式不参与排程判定），所以「选闹钟同时发
  /// 通知兜底」不需要额外动作；这里只负责系统时钟那一条。
  Future<void> _syncSystemAlarm({
    required String title,
    required Map<String, dynamic>? reminder,
    required Future<bool> Function(Map<String, dynamic> reminder) fallback,
  }) async {
    if (reminder == null ||
        reminder['mode'] == 'off' ||
        reminder['channel'] != 'alarm') {
      return;
    }
    final target = _alarmTarget();
    final notificationOnly = <String, dynamic>{
      ...reminder,
      'channel': 'notification',
    };
    if (target == null || !systemAlarmEligible(target, DateTime.now())) {
      final ok = await fallback(notificationOnly);
      _alarmNote = ok ? '这个时间设不了系统闹钟，已改用通知栏提醒。' : '这个时间设不了系统闹钟，请改用通知栏提醒。';
      return;
    }
    final launched = await launchSystemAlarmClock(
      hour: target.hour,
      minute: target.minute,
      label: title,
    );
    if (launched) {
      _alarmNote =
          '已设置系统闹钟 ${_twoDigits(target.hour)}:${_twoDigits(target.minute)}，'
          '通知栏提醒按所选的提醒规则另行安排。';
      return;
    }
    final ok = await fallback(notificationOnly);
    _alarmNote = ok ? '系统闹钟没设上，已改用通知栏提醒。' : '系统闹钟没设上，请到时钟里手动设置。';
  }

  Future<String?> _saveWeight() async {
    final repo = ref.read(weightRepositoryProvider);
    // ⚠️ **批 10 · B02-2 / C08-1**：保存单位与回填 / 标签同源——编辑用
    //   记录录入单位，新增用显示单位（不再一律按显示单位换算回克）。
    //   ⚠️ 显式两条分支各自给非空 `unit` 赋值（声明即非空类型，不靠类型提升、
    //   也不用 `!` 强压）——编辑单位优先，缺省回落显示单位。
    final String unit;
    final editingUnit = _weightUnit;
    if (editingUnit != null) {
      unit = editingUnit;
    } else {
      final read = await ref.read(weightDisplayUnitProvider.future);
      unit = read.value ?? 'kg';
    }
    final valueText = _ctrl('value').text.trim();
    final enteredValue = double.tryParse(valueText);
    final grams =
        widget.id != null &&
            _weightOriginalGrams != null &&
            _weightOriginalDisplayValue != null &&
            unit == _weightUnit &&
            enteredValue == _weightOriginalDisplayValue
        ? _weightOriginalGrams!
        : weight_fn.weightToGrams(valueText, unit);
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

  Future<String?> _saveSleep() async {
    final repo = ref.read(sleepRepositoryProvider);
    final bedtime = _ctrl('bedtime').text.trim();
    final wakeTime = _ctrl('wakeTime').text.trim();
    final dateKey = _ctrl('date').text.trim();
    final note = _ctrl('note').text.trim();
    final made = sleep_fn.sleepMakeRecord(<String, dynamic>{
      'bedtime': bedtime,
      'wakeTime': wakeTime,
      'date': dateKey,
      'today': todayIso(),
      'note': note,
      'createdAt': coreNow().millisecondsSinceEpoch,
    });
    if (made['ok'] != true) return _sleepSaveReason(made['code'] as String);
    final record = made['record'] as Map<String, dynamic>;
    final entry = SleepEntry(
      id: widget.id ?? '',
      dateKey: record['date'] as String,
      bedtime: record['bedtime'] as String,
      wakeTime: record['wakeTime'] as String,
      minutes: record['minutes'] as int,
      note: record['note'] as String,
      edited: widget.id != null,
      createdAt: record['createdAt'] as int,
    );
    if (widget.id == null) {
      await repo.add(entry);
    } else {
      // 编辑保留原创建时刻（列表同日时序不变）。
      final current = await repo.find(widget.id!);
      await repo.update(
        entry.copyWith(createdAt: current?.createdAt ?? entry.createdAt),
      );
    }
    return null;
  }

  /// 睡眠保存校验失败 → 可读原因（与工具层同文案）。
  String _sleepSaveReason(String code) {
    switch (code) {
      case 'E_SLEEP_TIME':
        return '时刻写法不对，要 HH:mm 这样的 24 小时制时刻。';
      case 'E_SLEEP_DURATION':
        return '睡眠时长要在 30 分钟到 16 小时之间。';
      case 'E_SLEEP_DATE':
        return '日期写法不对，要 YYYY-MM-DD 这样的真实日期。';
      case 'E_SLEEP_FUTURE':
        return '不能记录未来的睡眠。';
      case 'E_SLEEP_NOTE':
        return '备注太长了，最多 50 个字。';
      default:
        return '这条睡眠记录没通过校验。';
    }
  }

  Future<String?> _saveNotes() async {
    final commands = ref.read(notesCommandsProvider);
    // ⚠️ 校验上限读**设置值**（PA-0B-gap Q2）：与标签栏即时反馈同源
    //   `noteMaxTagsProvider` → 命令层校验与失败文案同值（两入口同因）。
    final maxTags = ref.read(noteMaxTagsProvider);
    final titleText = _ctrl('title').text;
    final bodyText = _ctrl('body').text;
    if (widget.id == null) {
      final outcome = await commands.add(
        title: titleText.trim().isEmpty ? null : titleText,
        body: bodyText,
        tags: _noteTags,
        maxTags: maxTags,
      );
      return outcome.ok
          ? null
          : notesReasonText(outcome.reason, maxTags: maxTags);
    }
    final outcome = await commands.update(
      widget.id!,
      title: titleText,
      body: bodyText,
      tags: _noteTags,
      maxTags: maxTags,
    );
    return outcome.ok
        ? null
        : notesReasonText(outcome.reason, maxTags: maxTags);
  }

  /// 当前草稿的标签组（`_choice['tags']` 以 '\n' 连接；无标签 = 空列表）。
  List<String> get _noteTags {
    final raw = _pick('tags');
    if (raw == null || raw.isEmpty) return const <String>[];
    return raw.split('\n').where((String tag) => tag.isNotEmpty).toList();
  }

  /// 写回草稿标签组（经 `_setChoice` → 脏稿判定与 `_snapshot` 复用既有机制）。
  void _setNoteTags(List<String> tags) {
    _setChoice('tags', tags.join('\n'));
  }

  /// 添加一个标签（P1-6：表单侧只做**即时反馈**——空 / 超 10 字 / 重名 /
  /// 已满上限就地报错（上限读设置值，PA-0B-gap Q2）；最终校验仍在命令层
  /// 一份，不复制规则）。
  void _addNoteTag() {
    final name = _noteTagController.text.trim();
    if (name.isEmpty || noteCodePoints(name) > kNoteTagMaxCodePoints) {
      setState(() {
        _noteTagError = '标签名要是 1 到 10 个字。';
      });
      return;
    }
    final tags = _noteTags;
    if (tags.contains(name)) {
      setState(() {
        _noteTagError = '已经有这个标签了。';
      });
      return;
    }
    final maxTags = ref.read(noteMaxTagsProvider);
    if (tags.length >= maxTags) {
      setState(() {
        _noteTagError = '每条笔记最多 $maxTags 个标签。';
      });
      return;
    }
    _noteTagController.clear();
    setState(() {
      _noteTagError = null;
    });
    _setNoteTags(<String>[...tags, name]);
  }

  /// 摘掉一个标签。
  void _removeNoteTag(String tag) {
    setState(() {
      _noteTagError = null;
    });
    _setNoteTags(_noteTags.where((String item) => item != tag).toList());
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

  /// 日程保存（P1-1；命令层唯一落库入口；提醒沿用 todo 同形 `_reminderPayload`）。
  ///
  /// 提醒模式缺省时日程用 `atDeadline`（开始时提醒），待办用提前 10 分钟；
  /// 表单不再有「跟随全局」，payload 恒为明确配置。
  Future<String?> _saveSchedule() async {
    final commands = ref.read(scheduleCommandsProvider);
    final title = _ctrl('title').text;
    final startDate = _ctrl('startDate').text.trim();
    final startTime = _ctrl('startTime').text.trim();
    final endDate = _ctrl('endDate').text.trim();
    final endTime = _ctrl('endTime').text.trim();
    final location = _ctrl('location').text;
    final note = _ctrl('note').text;
    final repeat = _pick('repeat') ?? 'none';
    final reminder = _reminderPayload();
    final estimated = _parseEstimatedMinutes();
    if (estimated == _invalidEstimatedMinutes) {
      return '预估时长要是 5 到 480 分钟，按 5 分钟递增。';
    }
    if (widget.id == null) {
      final outcome = await commands.add(
        title: title,
        startDate: startDate,
        startTime: startTime.isEmpty ? null : startTime,
        endDate: endDate.isEmpty ? null : endDate,
        endTime: endTime.isEmpty ? null : endTime,
        location: location,
        note: note,
        repeat: repeat,
        reminder: reminder,
        images: List<String>.of(_images),
        estimatedMinutes: estimated,
      );
      if (!outcome.ok) return scheduleReasonText(outcome.reason);
      final created =
          (outcome.data as Map<String, dynamic>?)?['event']
              as Map<String, dynamic>?;
      if (created != null) {
        await _syncSystemAlarm(
          title: title,
          reminder: reminder,
          fallback: (next) async => (await commands.update(
            created['id']! as String,
            reminder: next,
          )).ok,
        );
      }
      return null;
    }
    final outcome = await commands.update(
      widget.id!,
      title: title,
      startDate: startDate,
      startTime: startTime.isEmpty ? null : startTime,
      clearStartTime: startTime.isEmpty,
      endDate: endDate.isEmpty ? null : endDate,
      clearEndDate: endDate.isEmpty,
      endTime: endTime.isEmpty ? null : endTime,
      clearEndTime: endTime.isEmpty,
      location: location,
      clearLocation: location.trim().isEmpty,
      note: note,
      repeat: repeat,
      reminder: reminder,
      images: List<String>.of(_images),
      estimatedMinutes: estimated,
      clearEstimatedMinutes: estimated == null,
    );
    if (!outcome.ok) return scheduleReasonText(outcome.reason);
    await _syncSystemAlarm(
      title: title,
      reminder: reminder,
      fallback: (next) async =>
          (await commands.update(widget.id!, reminder: next)).ok,
    );
    return null;
  }

  // ── 界面 ──────────────────────────────────────────────────────────────

  /// 清除笔记画布正在显示的保存错误。
  void _clearNoteError() {
    if (!mounted || (_errorText == null && _errorFieldKey == null)) return;
    setState(() {
      _errorText = null;
      _errorFieldKey = null;
    });
  }

  /// 笔记标签栏（P1-6：画布可滚动区底部；已有标签 chips 可摘 + 输入框添加）。
  ///
  /// ⚠️ 画布本身已有左右 `sp5` 内边距，这里只留上下间距，不再加左右边距。
  Widget _buildNoteTagBar(AppTokenSet tokens) {
    final tags = _noteTags;
    // ⚠️ 满上限判定读**设置值**（PA-0B-gap Q2）：watch `noteMaxTagsProvider`
    //   ——设置改动 → Provider 失效 → 本栏重建（hintText 跟随）；与
    //   `_addNoteTag` / `_saveNotes` 的 read 同源，同一上限口径。
    final maxTags = ref.watch(noteMaxTagsProvider);
    final full = tags.length >= maxTags;
    return Container(
      padding: const EdgeInsets.fromLTRB(0, AppSpacing.sp2, 0, AppSpacing.sp3),
      decoration: BoxDecoration(
        color: tokens.color('card'),
        border: Border(top: BorderSide(color: tokens.color('line'))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sp2),
              child: Wrap(
                spacing: AppSpacing.sp2,
                runSpacing: AppSpacing.sp1,
                children: <Widget>[
                  for (final tag in tags)
                    InputChip(
                      key: ValueKey<String>('note-tag-chip-$tag'),
                      label: Text(tag),
                      labelStyle: TextStyle(
                        fontSize: AppFontScale.bodySmall.size,
                        color: tokens.color('text'),
                      ),
                      backgroundColor: tokens.color('card'),
                      deleteIconColor: tokens.color('sub'),
                      visualDensity: VisualDensity.compact,
                      onDeleted: () => _removeNoteTag(tag),
                    ),
                ],
              ),
            ),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: const Key('note-tag-input'),
                  controller: _noteTagController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addNoteTag(),
                  style: TextStyle(
                    fontSize: AppFontScale.body.size,
                    color: tokens.color('text'),
                  ),
                  decoration: InputDecoration(
                    hintText: full ? '每条笔记最多 $maxTags 个标签' : '加个标签（1–10 个字）',
                    isDense: true,
                    filled: true,
                    fillColor: tokens.color('bg'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sp3,
                      vertical: AppSpacing.sp3,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(tokens.radius('r-md')),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.all(tokens.radius('r-md')),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.all(tokens.radius('r-md')),
                      borderSide: BorderSide.none,
                    ),
                    disabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.all(tokens.radius('r-md')),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sp2),
              TextButton(
                key: const Key('note-tag-add'),
                // ⚠️ 满上限也不禁用按钮（上限为设置值）：点添加时
                //   `_addNoteTag` 就地报错（禁用会让「为什么加不上」零反馈）。
                onPressed: _addNoteTag,
                style: TextButton.styleFrom(
                  foregroundColor: tokens.color('blue-d'),
                  minimumSize: const Size(44, 44),
                ),
                child: const Text('添加'),
              ),
            ],
          ),
          if (_noteTagError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sp1),
            Text(
              _noteTagError!,
              key: const Key('note-tag-error'),
              style: TextStyle(
                fontSize: AppFontScale.bodySmall.size,
                color: tokens.color('danger'),
              ),
            ),
          ],
        ],
      ),
    );
  }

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
        _discardUnsavedImages();
        navigator.pop(false);
      },
      child: Scaffold(
        backgroundColor: tokens.color('bg'),
        // dc-form 镜头：保存 = 顶栏「保存」tbtn + 内容底部整宽主钮**两处**，
        // 共用同一 `_save`（同源校验、同一次提交）；载入失败不给任何保存口。
        appBar: DataCenterAppBar(
          title: '$verb${widget.module.title}',
          backgroundColor: tokens.color('bg'),
          actions: (!_loaded || _loadFailed)
              ? null
              : <Widget>[
                  TextButton(
                    key: const Key('dc-form-save-top'),
                    onPressed: _busy ? null : _save,
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.color('blue-d'),
                      minimumSize: const Size(44, 44),
                    ),
                    child: const Text('保存'),
                  ),
                ],
        ),
        body: SafeArea(
          child: !_loaded
              ? const DataCenterSkeleton(rows: 4)
              // ⚠️ **批 10 · C08-3**：编辑载入失败 → 如实失败态（无字段、
              //   无保存条、重试重载），不伪装空表单。
              : _loadFailed
              ? DataCenterErrorState(
                  message: _errorText ?? '这条记录读不出来，没法编辑。',
                  onRetry: _retryLoad,
                )
              : Column(
                  children: <Widget>[
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                        children: <Widget>[
                          DataCenterCard(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: AbsorbPointer(
                                absorbing: _busy,
                                child: ExcludeFocus(
                                  excluding: _busy,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        '记录内容',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: tokens.color('text'),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      ..._buildFields(context, tokens),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (widget.module != DataCenterModule.notes &&
                              _errorText != null &&
                              _errorFieldKey == null) ...<Widget>[
                            const SizedBox(height: AppSpacing.sp2),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sp2),
                              decoration: BoxDecoration(
                                color: tokens.color('danger-bg'),
                                borderRadius: BorderRadius.all(
                                  tokens.radius('r-sm'),
                                ),
                              ),
                              child: Text(
                                _errorText!,
                                style: TextStyle(
                                  fontSize: AppFontScale.bodySmall.size,
                                  color: tokens.color('danger'),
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

  Widget _buildSaveBar(AppTokenSet tokens) {
    return Container(
      key: const Key('dc-form-save-bar'),
      color: tokens.color('bg'),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        children: [
          FilledButton(
            key: const Key('dc-form-save'),
            onPressed: _busy ? null : _save,
            style: recordActionStyle(tokens, primary: true),
            child: Text(
              _busy
                  ? '正在保存…'
                  : widget.id == null
                  ? '保存记录'
                  : '保存修改',
            ),
          ),
          OutlinedButton(
            onPressed: _busy ? null : () => Navigator.maybePop(context),
            style: recordActionStyle(tokens),
            child: const Text('取消'),
          ),
        ],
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
      case DataCenterModule.sleep:
        return _sleepFields(context, tokens);
      case DataCenterModule.notes:
        return [
          NoteEditorView(
            titleController: _ctrl('title'),
            bodyController: _ctrl('body'),
            titleFocusNode: _focusNode('title'),
            bodyFocusNode: _focusNode('body'),
            errorText: _errorText,
            isBusy: _busy,
            onTitleChanged: (_) => _clearNoteError(),
            onBodyChanged: (_) => _clearNoteError(),
            footer: _buildNoteTagBar(tokens),
          ),
        ];
      case DataCenterModule.habits:
        return _habitsFields(context, tokens);
      case DataCenterModule.schedule:
        return _scheduleFields(context, tokens);
    }
  }

  /// 可见 label + 输入框（**label 不靠 placeholder 代替**，§4.4）。
  ///
  /// ⚠️ dc-form 镜头：输入无描边、block 底 r14（index.html:232）；错误态
  ///   保留 danger 描边做可见警示（`_fieldSideColor`）。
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
    final hasError = _hasFieldError(key);
    final errorSide = _fieldSideColor(tokens, key);
    return Padding(
      key: _fieldAnchor(key),
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          Container(
            decoration: BoxDecoration(
              color: tokens.color('bg'),
              borderRadius: BorderRadius.all(tokens.radius('r-md')),
              border: Border.all(color: errorSide ?? tokens.color('line')),
            ),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp3),
            child: TextField(
              key: ValueKey<String>('module-form-input-$key'),
              controller: _ctrl(key),
              focusNode: _focusNode(key),
              enabled: enabled,
              readOnly: _busy,
              onChanged: (_) {
                if (_hasFieldError(key)) {
                  setState(() {
                    _errorText = null;
                    _errorFieldKey = null;
                  });
                }
              },
              maxLines: multiline ? 6 : 1,
              keyboardType: multiline
                  ? TextInputType.multiline
                  : TextInputType.text,
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('text'),
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(
                  fontSize: AppFontScale.body.size,
                  color: tokens.color('faint'),
                ),
                suffixIcon: suffix,
                isDense: true,
                filled: false,
                error: hasError ? const SizedBox.shrink() : null,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.sp3,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                focusedErrorBorder: InputBorder.none,
              ),
            ),
          ),
          if (helper != null) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              helper,
              style: TextStyle(
                fontSize: AppFontScale.micro.size,
                color: tokens.color('sub'),
              ),
            ),
          ],
          ?_fieldErrorText(tokens, key),
        ],
      ),
    );
  }

  /// 行内 seg chips 直选（dc-form 镜头 `.seg`：选中蓝底白字、可换行）。
  Widget _choiceField(
    BuildContext context,
    AppTokenSet tokens, {
    required String label,
    required String key,
    required List<(String, String)> options, // (value, 显示名)
    String emptyText = '未选',
    Set<String> disabledValues = const <String>{},
    String Function(String value)? disabledReasonOf,
  }) {
    final current =
        _pick(key) ??
        (key == 'dateMode'
            ? 'direct'
            : key == 'categoryId'
            ? ''
            : null);
    final display = options
        .firstWhere(
          ((String, String) o) => o.$1 == current,
          orElse: () => ('', emptyText),
        )
        .$2;
    return Padding(
      key: _fieldAnchor(key),
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          Focus(
            focusNode: _focusNode(key),
            child: InkWell(
              onTap: () async {
                _focusNode(key).requestFocus();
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
                  disabled: disabledValues,
                  disabledReasonOf: disabledReasonOf,
                );
                if (selected != null) _setChoice(key, selected);
              },
              borderRadius: BorderRadius.all(tokens.radius('r-md')),
              child: Container(
                key: ValueKey<String>('module-form-choice-$key'),
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp3,
                  vertical: AppSpacing.sp2,
                ),
                decoration: BoxDecoration(
                  color: tokens.color('bg'),
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  border: _fieldBorder(tokens, key),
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
                    RotatedBox(
                      quarterTurns: 1,
                      child: LineIcon(
                        'chev',
                        size: 18,
                        color: tokens.color('sub'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ?_fieldErrorText(tokens, key),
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
      key: _fieldAnchor(key),
      padding: const EdgeInsets.only(bottom: AppSpacing.sp3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              color: tokens.color('sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          Focus(
            focusNode: _focusNode(key),
            child: InkWell(
              onTap: () async {
                _focusNode(key).requestFocus();
                final picked = await showSettingsDate(context, initial: value);
                if (picked != null) {
                  setState(() {
                    _ctrl(key).text = picked;
                    _errorText = null;
                    _errorFieldKey = null;
                  });
                }
              },
              borderRadius: BorderRadius.all(tokens.radius('r-md')),
              child: Container(
                key: ValueKey<String>('module-form-date-$key'),
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp3,
                  vertical: AppSpacing.sp2,
                ),
                decoration: BoxDecoration(
                  color: tokens.color('bg'),
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  border: _fieldBorder(tokens, key),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        value.isEmpty ? '未选' : value,
                        style: TextStyle(
                          fontSize: AppFontScale.body.size,
                          color: value.isEmpty
                              ? tokens.color('faint')
                              : tokens.color('text'),
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    if (clearable && value.isNotEmpty)
                      IconButton(
                        onPressed: () => setState(() {
                          _ctrl(key).text = '';
                        }),
                        icon: LineIcon(
                          'close',
                          size: 18,
                          color: tokens.color('sub'),
                        ),
                        tooltip: '清除',
                      )
                    else
                      LineIcon(
                        'calendar',
                        size: 18,
                        color: tokens.color('sub'),
                      ),
                  ],
                ),
              ),
            ),
          ),
          ?_fieldErrorText(tokens, key),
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
              color: tokens.color('sub'),
            ),
          ),
          const SizedBox(height: AppSpacing.sp1),
          Focus(
            focusNode: _focusNode(key),
            child: InkWell(
              onTap: () async {
                _focusNode(key).requestFocus();
                final picked = await showSettingsTime(
                  context,
                  title: label,
                  initial: value,
                );
                if (picked != null) {
                  setState(() {
                    _ctrl(key).text = picked;
                    _errorText = null;
                    _errorFieldKey = null;
                  });
                }
              },
              borderRadius: BorderRadius.all(tokens.radius('r-md')),
              child: Container(
                key: ValueKey<String>('module-form-time-$key'),
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sp3,
                  vertical: AppSpacing.sp2,
                ),
                decoration: BoxDecoration(
                  color: tokens.color('bg'),
                  borderRadius: BorderRadius.all(tokens.radius('r-md')),
                  border: _fieldBorder(tokens, key),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        value.isEmpty ? '未选' : value,
                        style: TextStyle(
                          fontSize: AppFontScale.body.size,
                          color: value.isEmpty
                              ? tokens.color('faint')
                              : tokens.color('text'),
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    LineIcon('clock', size: 18, color: tokens.color('sub')),
                  ],
                ),
              ),
            ),
          ),
          ?_fieldErrorText(tokens, key),
        ],
      ),
    );
  }

  // ── 物品 ──────────────────────────────────────────────────────────────

  List<Widget> _expiryFields(BuildContext context, AppTokenSet tokens) {
    final categories =
        ref.watch(expiryCategoriesProvider).value?.value ??
        const <ExpiryCategory>[];
    final mode = _pick('dateMode') ?? 'direct';
    final fields = <Widget>[
      _textField(tokens, label: '物品名（必填）', key: 'name', hint: '如：牛奶'),
      _choiceField(
        context,
        tokens,
        label: '分类（物品）',
        key: 'categoryId',
        options: <(String, String)>[
          ('', '未分类'),
          for (final category in categories) (category.id, category.name),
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
        _dateField(context, tokens, label: '到期日（必填）', key: 'directDate'),
      );
    } else if (mode == 'prod') {
      fields
        ..add(_dateField(context, tokens, label: '生产日期（必填）', key: 'prod'))
        ..add(
          _textField(
            tokens,
            label: '保质期（必填，1–9999 的整数）',
            key: 'shelfValue',
            hint: '如：7',
          ),
        )
        ..add(
          _choiceField(
            context,
            tokens,
            label: '保质期单位',
            key: 'shelfUnit',
            options: const <(String, String)>[
              ('y', '年'),
              ('m', '个月'),
              ('d', '天'),
            ],
          ),
        );
    } else {
      fields
        ..add(_dateField(context, tokens, label: '开封日期（必填）', key: 'openDate'))
        ..add(
          _textField(
            tokens,
            label: '开封后期限（必填，1–9999 的整数）',
            key: 'openValue',
            hint: '如：3',
          ),
        )
        // ⚠️ **批 10 · B01-2**：开封后期限单位收敛 m/d（PRD §7.1；原选项
        //   含「年」→ 展示按加年、提醒引擎按加月，同一物品两条到期日）。
        ..add(
          _choiceField(
            context,
            tokens,
            label: '开封后期限单位（个月 / 天）',
            key: 'openUnit',
            options: const <(String, String)>[('m', '个月'), ('d', '天')],
          ),
        );
    }
    return <Widget>[...fields, ?_recordImageFields()];
  }

  // ── 账目 ──────────────────────────────────────────────────────────────

  List<Widget> _ledgerFields(BuildContext context, AppTokenSet tokens) {
    final direction = _pick('direction') ?? 'out';
    final options = kLedgerCategories
        .where(
          (LedgerCategoryDef c) =>
              c.direction ==
              (direction == 'in'
                  ? LedgerDirection.income
                  : LedgerDirection.out),
        )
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
      _choiceField(
        context,
        tokens,
        label: '分类',
        key: 'categoryId',
        options: options,
      ),
      _dateField(context, tokens, label: '日期（默认今天；不能记未来）', key: 'date'),
      _textField(tokens, label: '备注（可空）', key: 'note', hint: '如：午餐'),
      ?_recordImageFields(),
    ];
  }

  // ── 待办 ──────────────────────────────────────────────────────────────

  List<Widget> _todoFields(BuildContext context, AppTokenSet tokens) {
    final mode = _reminderMode();
    final channel = _pick('channel') ?? 'notification';
    final alarmTarget = _alarmTarget();
    final alarmDisabled = !systemAlarmEligible(alarmTarget, DateTime.now());
    final fields = <Widget>[
      _textField(tokens, label: '标题（必填，1–50 字）', key: 'title', hint: '如：领快递'),
      _dateField(
        context,
        tokens,
        label: '截止日期（可空）',
        key: 'due',
        clearable: true,
      ),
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
      _textField(
        tokens,
        label: '预估时长（分钟，可空；5–480，按 5 分钟递增）',
        key: 'estimatedMinutes',
        hint: '如：30',
      ),
      _choiceField(
        context,
        tokens,
        label: '提醒',
        key: 'reminderMode',
        options: const <(String, String)>[
          ('10m', '提前 10 分钟'),
          ('1h', '提前 1 小时'),
          ('1d', '提前 1 天'),
          ('7d', '提前 7 天'),
          ('atDeadline', '截止时提醒'),
          ('custom', '自定义日期和时刻'),
          ('off', '关闭提醒'),
        ],
      ),
      if (mode != 'off') ...<Widget>[
        _choiceField(
          context,
          tokens,
          label: '提醒方式',
          key: 'channel',
          options: const <(String, String)>[
            ('notification', '通知栏通知'),
            ('alarm', '自动设置系统闹钟'),
          ],
          disabledValues: alarmDisabled ? const <String>{'alarm'} : const {},
          disabledReasonOf: alarmDisabled
              ? (String _) =>
                    systemAlarmDisabledReason(alarmTarget, DateTime.now())
              : null,
        ),
        if (channel == 'alarm' && alarmTarget != null && !alarmDisabled)
          _hintLine(
            tokens,
            '系统闹钟设为 ${_twoDigits(alarmTarget.hour)}:${_twoDigits(alarmTarget.minute)}；'
            '通知栏提醒按下方预览时间另行安排。'
            '闹钟建好后不能在本应用里取消或改期，改期请到时钟里调整。',
          ),
        if (channel == 'alarm' && alarmDisabled)
          _hintLine(
            tokens,
            systemAlarmDisabledReason(alarmTarget, DateTime.now()),
          ),
        if (channel == 'notification')
          _choiceField(
            context,
            tokens,
            label: '提醒声音',
            key: 'sound',
            options: const <(String, String)>[
              ('silent', '静默'),
              ('sound', '有声'),
            ],
          ),
      ],
    ];
    if (mode == 'custom') {
      fields
        ..add(_dateField(context, tokens, label: '自定义提醒日期', key: 'customDate'))
        ..add(
          _timeField(
            context,
            tokens,
            label: '自定义提醒时刻',
            key: 'customTime',
            clearable: false,
          ),
        );
    }
    // ⚠️ **批 10 · S10-8 / S03-2**：截止 / 提醒任一变化后**实时**展示同源
    //   三行预览（基础提醒点 / 免打扰后目标 / 当前状态），替换原先那条只有
    //   「计划是否建立由提醒引擎判定」的静态免责说明——用户能提前看到提醒
    //   到底会不会建立、顺延到哪、为什么不会建立。
    fields.add(_reminderPreview(tokens));
    fields.add(_hintLine(tokens, '预览按当前设备时区与全局设置现算；保存后按命令层重新计划。'));
    return <Widget>[...fields, ?_recordImageFields()];
  }

  // ── 日程（P1-1） ──────────────────────────────────────────────────────

  List<Widget> _scheduleFields(BuildContext context, AppTokenSet tokens) {
    final mode = _reminderMode();
    final channel = _pick('channel') ?? 'notification';
    final alarmTarget = _alarmTarget();
    final alarmDisabled = !systemAlarmEligible(alarmTarget, DateTime.now());
    final fields = <Widget>[
      _textField(tokens, label: '标题（必填，1–50 字）', key: 'title', hint: '如：开会'),
      _dateField(context, tokens, label: '开始日期（必填）', key: 'startDate'),
      _timeField(context, tokens, label: '开始时刻（可空；不填 = 全天）', key: 'startTime'),
      _dateField(
        context,
        tokens,
        label: '结束日期（可空）',
        key: 'endDate',
        clearable: true,
      ),
      _timeField(
        context,
        tokens,
        label: '结束时刻（可空；非重复日程有时刻必须有结束日期）',
        key: 'endTime',
      ),
      _textField(
        tokens,
        label: '地点（可空，最多 100 字）',
        key: 'location',
        hint: '如：三楼会议室',
      ),
      _choiceField(
        context,
        tokens,
        label: '重复',
        key: 'repeat',
        options: const <(String, String)>[
          ('none', '不重复'),
          ('daily', '每天'),
          ('weekly', '每周'),
          ('monthly', '每月'),
          ('yearly', '每年'),
        ],
      ),
      _textField(tokens, label: '备注（可空，最多 200 字）', key: 'note'),
      _textField(
        tokens,
        label: '预估时长（分钟，可空；5–480，按 5 分钟递增）',
        key: 'estimatedMinutes',
        hint: '如：30',
      ),
      _choiceField(
        context,
        tokens,
        label: '提醒',
        key: 'reminderMode',
        options: const <(String, String)>[
          ('atDeadline', '开始时提醒'),
          ('10m', '提前 10 分钟'),
          ('1h', '提前 1 小时'),
          ('1d', '提前 1 天'),
          ('7d', '提前 7 天'),
          ('custom', '自定义日期和时刻'),
          ('off', '关闭提醒'),
        ],
      ),
      if (mode != 'off') ...<Widget>[
        _choiceField(
          context,
          tokens,
          label: '提醒方式',
          key: 'channel',
          options: const <(String, String)>[
            ('notification', '通知栏通知'),
            ('alarm', '自动设置系统闹钟'),
          ],
          disabledValues: alarmDisabled ? const <String>{'alarm'} : const {},
          disabledReasonOf: alarmDisabled
              ? (String _) =>
                    systemAlarmDisabledReason(alarmTarget, DateTime.now())
              : null,
        ),
        if (channel == 'alarm' && alarmTarget != null && !alarmDisabled)
          _hintLine(
            tokens,
            '系统闹钟设为 ${_twoDigits(alarmTarget.hour)}:${_twoDigits(alarmTarget.minute)}；'
            '通知栏提醒按日程的提醒规则另行安排，全天日程按 23:59 计算。'
            '闹钟建好后不能在本应用里取消或改期，改期请到时钟里调整。',
          ),
        if (channel == 'alarm' && alarmDisabled)
          _hintLine(
            tokens,
            systemAlarmDisabledReason(alarmTarget, DateTime.now()),
          ),
        if (channel == 'notification')
          _choiceField(
            context,
            tokens,
            label: '提醒声音',
            key: 'sound',
            options: const <(String, String)>[
              ('silent', '静默'),
              ('sound', '有声'),
            ],
          ),
      ],
    ];
    if (mode == 'custom') {
      fields
        ..add(_dateField(context, tokens, label: '自定义提醒日期', key: 'customDate'))
        ..add(
          _timeField(
            context,
            tokens,
            label: '自定义提醒时刻',
            key: 'customTime',
            clearable: false,
          ),
        );
    }
    return <Widget>[...fields, ?_recordImageFields()];
  }

  // ── 体重 ──────────────────────────────────────────────────────────────

  List<Widget> _weightFields(BuildContext context, AppTokenSet tokens) {
    // ⚠️ **批 10 · B02-2 / C08-1**：编辑模式取被编辑记录的录入单位（与
    //   回填 / 保存同源）；仅新增时用设置显示单位。三处不同源会把旧记录
    //   数值按错误单位换算（kg↔斤恰差 2 倍）。
    final unit =
        _weightUnit ??
        ref.watch(weightDisplayUnitProvider).value?.value ??
        'kg';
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

  // ── 睡眠 ──────────────────────────────────────────────────────────────

  List<Widget> _sleepFields(BuildContext context, AppTokenSet tokens) {
    return <Widget>[
      _textField(
        tokens,
        label: '入睡时刻（必填，HH:mm）',
        key: 'bedtime',
        hint: '如：23:30',
      ),
      _textField(
        tokens,
        label: '起床时刻（必填，HH:mm）',
        key: 'wakeTime',
        hint: '如：07:00',
        helper: '时长按起止时刻算（跨午夜自动处理）；30 分钟到 16 小时。',
      ),
      _dateField(context, tokens, label: '日期（起床那天，默认今天）', key: 'date'),
      _textField(tokens, label: '备注（可空）', key: 'note'),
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
        helper: '每天一次；历史日期可在详情日历中补充或撤销。',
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
          color: tokens.color('sub'),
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
