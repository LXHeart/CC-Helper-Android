// ============================================================================
// settings/settings_page.dart —— 设置页（**八分组**）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2（八分组：AI 能力 / 通知 / 瘦了么 /
//         保质期 / 显示 / 语言 / 数据 / 隐私与关于）
//       + docs/design/design-spec.md §3（信息架构顺序、布局模式、各分组内容）
//       + docs/android/architecture/development-plan.md §4 批 3
//
// 【分组顺序（design-spec §3.1 定稿）】
//   AI 能力 → 通知 → 瘦了么 → 保质期 → 显示 → 语言 → 数据 → 隐私与关于
//
// 【纪律】
//   · **本页不产生任何业务记录**（aux-ui §2）；
//   · 密钥**只显示掩码**、可一键清除（OV-7 / AUX-AC-01/02）；
//   · 密钥行带**备份排除说明**（AF-3：密钥不随系统自动备份迁移）；
//   · 单位切换 = **显示换算不重算**（B1.2/B1.7 / AUX-AC-04）；
//   · 失败**就地报错**，不用成功提示假装（OV-2 / design-spec §3.4）；
//   · 「使用数据」开关**不出现**（OQ-12：不虚设）。
// ============================================================================

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../chat/chat_controller.dart';
import '../theme/app_theme.dart';
import '../tokens/app_tokens.dart';
import 'data_ops.dart';
import 'key_store.dart';
import 'notification_permission.dart';
import 'settings_controller.dart';
import 'settings_models.dart';
import 'settings_widgets.dart';

/// 设置页（**八分组**）。
class SettingsPage extends ConsumerStatefulWidget {
  /// 构造设置页。
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  /// 通知组的就地错误行（**失败不假报成功**；OV-2）。
  String? _actionError;

  /// 通知组的就地说明行。
  String? _actionNote;

  /// 数据组的就地错误行。
  String? _dataError;

  /// 数据组的就地说明行。
  String? _dataNote;

  /// 本地动作是否在跑（**防重复操作**）。
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final async = ref.watch(settingsProvider);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: AppBar(
        backgroundColor: tokens.color('bg'),
        foregroundColor: tokens.color('text'),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const SettingsPageTitle(text: '设置'),
      ),
      body: SafeArea(
        child: async.when(
          data: (SettingsState state) => _buildBody(tokens, state),
          loading: () => _buildLoading(tokens),
          error: (Object error, StackTrace stack) => _buildFailure(tokens),
        ),
      ),
    );
  }

  /// 主体（**单列纸面分组**）。
  Widget _buildBody(AppTokenSet tokens, SettingsState state) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp8,
      ),
      children: <Widget>[
        _aiGroup(tokens, state),
        _notifyGroup(tokens, state),
        _weightGroup(tokens, state),
        _expiryGroup(tokens, state),
        _displayGroup(tokens, state),
        _languageGroup(tokens, state),
        _dataGroup(tokens, state),
        _aboutGroup(),
      ],
    );
  }

  /// 加载态（**加载态 ≠ 空态**；ux-spec 铁律 1）。
  Widget _buildLoading(AppTokenSet tokens) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sp6),
        child: Text(
          '正在读取设置…',
          style: TextStyle(
            fontSize: AppFontScale.body.size,
            color: tokens.color('text-sub'),
          ),
        ),
      ),
    );
  }

  /// 失败态（**读不出来就说读不出来**；OV-3）。
  Widget _buildFailure(AppTokenSet tokens) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sp6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '设置读取失败',
              style: TextStyle(
                fontSize: AppFontScale.body.size,
                color: tokens.color('text'),
              ),
            ),
            const SizedBox(height: AppSpacing.sp3),
            TextButton(
              onPressed: () => ref.read(settingsProvider.notifier).reload(),
              style: TextButton.styleFrom(
                foregroundColor: tokens.color('primary-deep'),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  // ── AI 能力 ────────────────────────────────────────────────────────────

  /// AI 能力组（**密钥行 = 本机存储 + 掩码 + 备份排除说明**）。
  Widget _aiGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: 'AI 能力',
      note: '密钥只保存在这台设备上，不进导出备份、不进日志。'
          '系统自动备份也已把它排除在外——恢复到新设备或重装后需要重新配置。',
      children: <Widget>[
        SettingsRow(
          title: '模型密钥',
          description: state.keyConfigured ? '已配置' : '未配置 · 对话能力需要先配置密钥',
          valueText: state.keyConfigured ? state.keyMask : '未配置',
        ),
        SettingsRow(
          title: state.keyConfigured ? '更换密钥' : '输入密钥',
          description: '保存后对话界面会退出降级引导态',
          onTap: _busy ? null : () => _editKey(state),
          trailing: Text(
            state.keyConfigured ? '更换' : '输入',
            style: TextStyle(
              fontSize: AppFontScale.bodySmall.size,
              fontWeight: FontWeight.w600,
              color: tokens.color('primary-deep'),
            ),
          ),
        ),
        if (state.keyConfigured)
          SettingsRow(
            title: '清除密钥',
            description: '清除后对话进入降级引导态',
            danger: true,
            onTap: _busy ? null : _clearKey,
          ),
      ],
    );
  }

  /// 输入 / 更换密钥（AUX-AC-01）。
  Future<void> _editKey(SettingsState state) async {
    final entered = await showSettingsTextInput(
      context,
      title: state.keyConfigured ? '更换密钥' : '输入密钥',
      description: '密钥只存在这台设备上，不进备份、不进日志。',
      label: '模型密钥',
      hintText: '粘贴你的密钥',
      obscure: true,
      confirmLabel: '保存',
    );
    if (!mounted || entered == null || entered.isEmpty) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).saveKey(entered),
      successNote: '密钥已保存。',
    );
  }

  /// 清除密钥（AUX-AC-02）。
  Future<void> _clearKey() async {
    final confirmed = await showStrongConfirm(
      context,
      title: '要清除模型密钥吗？',
      scopeLines: const <String>[
        '清除后：对话进入降级引导态（只能按固定句式记录）。',
        '不受影响：物品、账目、待办、体重数据都保留。',
        '此操作不可撤销。',
      ],
      confirmLabel: '清除密钥',
    );
    if (!mounted || !confirmed) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).clearKey(),
      successNote: '密钥已清除。',
    );
  }

  // ── 通知 ──────────────────────────────────────────────────────────────

  /// 通知组（**行 UI 落批 3；行为验收归批 6**）。
  Widget _notifyGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '通知',
      children: <Widget>[
        SettingsRow(
          title: '到期提醒',
          description: '关闭后不再推送到期提醒与补报',
          trailing: _switch(
            tokens,
            value: state.notifyEnabled,
            onChanged: (bool value) => _runAction(
              () => ref.read(settingsProvider.notifier).setNotifyEnabled(value),
            ),
          ),
        ),
        SettingsRow(
          title: '免打扰时段',
          description: '时段内静默，解除后按下一个扫描窗口送达',
          valueText: '${state.dndStart}–${state.dndEnd}',
          onTap: _busy ? null : () => _editDndWindow(state),
        ),
        SettingsRow(
          title: '免打扰开关',
          description: '开启后按上面的时段静默',
          trailing: _switch(
            tokens,
            value: state.dndEnabled,
            onChanged: (bool value) => _runAction(
              () => ref.read(settingsProvider.notifier).setDndEnabled(value),
            ),
          ),
        ),
        SettingsRow(
          title: '今日简报',
          description: '每个自然日的首次进入给一份本地汇总',
          trailing: _switch(
            tokens,
            value: state.briefingEnabled,
            onChanged: (bool value) => _runAction(
              () => ref.read(settingsProvider.notifier).setBriefingEnabled(value),
            ),
          ),
        ),
        SettingsRow(
          title: '系统通知权限',
          description: '未允许时收不到通知（提醒数据仍照常记录）',
          valueText: '查看',
          onTap: _busy ? null : _openNotificationSettings,
        ),
        SettingsRow(
          title: '准时提醒',
          description: '可选增强：到点准时送达；未授权仍按当日送达',
          valueText: '去授权',
          onTap: _busy ? null : _openExactAlarmSettings,
        ),
        if (_actionError != null)
          _note(_actionError!, danger: true)
        else if (_actionNote != null)
          _note(_actionNote!),
      ],
    );
  }

  /// 就地说明 / 错误行。
  Widget _note(String text, {bool danger = false}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.sp4,
        AppSpacing.sp3,
        AppSpacing.sp4,
        AppSpacing.sp4,
      ),
      child: SettingsNoteText(text: text, danger: danger),
    );
  }

  /// 免打扰时段（默认 22:00–08:00）。
  Future<void> _editDndWindow(SettingsState state) async {
    final start = await showSettingsTime(
      context,
      title: '免打扰开始',
      initial: state.dndStart,
    );
    if (!mounted || start == null) return;
    final end = await showSettingsTime(
      context,
      title: '免打扰结束',
      initial: state.dndEnd,
    );
    if (!mounted || end == null) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setDndWindow(start, end),
      successNote: '免打扰时段已更新。',
    );
  }

  /// 去系统通知设置。
  Future<void> _openNotificationSettings() async {
    final opened = await NotificationPermission.openNotificationSettings();
    if (!mounted) return;
    setState(() {
      _actionError = opened
          ? null
          : '没能跳到系统通知设置。请手动到「设置 → 应用 → CC Helper → 通知」里打开。';
      _actionNote = opened ? '已跳到系统通知设置。' : null;
    });
  }

  /// 去系统「闹钟和提醒」特殊权限页（AUX-AC-13）。
  Future<void> _openExactAlarmSettings() async {
    final opened = await NotificationPermission.openExactAlarmSettings();
    if (!mounted) return;
    setState(() {
      _actionError = opened ? null : NotificationPermission.manualPathHint;
      _actionNote = opened ? '已跳到系统授权页。' : null;
    });
  }

  // ── 瘦了么 ────────────────────────────────────────────────────────────

  /// 瘦了么组（**显示单位 = 换算不重算**）。
  Widget _weightGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '瘦了么',
      children: <Widget>[
        SettingsRow(
          title: '显示单位',
          description: '历史记录不重算，按新单位换算显示',
          valueText: weightUnitLabel(state.weightUnit),
          onTap: _busy ? null : () => _editWeightUnit(state),
        ),
        SettingsRow(
          title: '身高',
          valueText:
              state.heightCm == null ? '未设置' : '${state.heightCm!.toStringAsFixed(0)} 厘米',
          onTap: _busy ? null : () => _editHeight(state),
        ),
        SettingsRow(
          title: '目标体重',
          valueText: state.targetWeightKg == null
              ? '未设置'
              : '${state.targetWeightKg!.toStringAsFixed(1)} 公斤',
          onTap: _busy ? null : () => _editTargetWeight(state),
        ),
        SettingsRow(
          title: '目标日期',
          valueText: state.targetDate ?? '未设置',
          onTap: _busy ? null : () => _editTargetDate(state),
        ),
      ],
    );
  }

  /// 显示单位（AUX-AC-04）。
  Future<void> _editWeightUnit(SettingsState state) async {
    final picked = await showSettingsChoice<String>(
      context,
      title: '显示单位',
      description: '只改显示口径，已记录的数据不重算。',
      options: kWeightUnitOptions,
      selected: state.weightUnit,
      labelOf: weightUnitLabel,
    );
    if (!mounted || picked == null || picked == state.weightUnit) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setWeightUnit(picked),
      successNote: '显示单位已切换为${weightUnitLabel(picked)}（历史记录未重算）。',
    );
  }

  /// 身高。
  Future<void> _editHeight(SettingsState state) async {
    final entered = await showSettingsTextInput(
      context,
      title: '身高',
      description: '填厘米；留空表示不设。',
      label: '厘米',
      initialValue: state.heightCm?.toStringAsFixed(0) ?? '',
    );
    if (!mounted || entered == null) return;
    if (entered.isEmpty) {
      await _runAction(
        () => ref.read(settingsProvider.notifier).setHeightCm(null),
        successNote: '身高已清除。',
      );
      return;
    }
    final value = double.tryParse(entered);
    if (value == null || value <= 0) {
      _setError('身高得是一个大于 0 的数字（厘米）。');
      return;
    }
    await _runAction(
      () => ref.read(settingsProvider.notifier).setHeightCm(value),
      successNote: '身高已保存。',
    );
  }

  /// 目标体重。
  Future<void> _editTargetWeight(SettingsState state) async {
    final entered = await showSettingsTextInput(
      context,
      title: '目标体重',
      description: '填公斤；留空表示不设。',
      label: '公斤',
      initialValue: state.targetWeightKg?.toStringAsFixed(1) ?? '',
    );
    if (!mounted || entered == null) return;
    if (entered.isEmpty) {
      await _runAction(
        () => ref.read(settingsProvider.notifier).setTargetWeightKg(null),
        successNote: '目标体重已清除。',
      );
      return;
    }
    final value = double.tryParse(entered);
    if (value == null || value <= 0) {
      _setError('目标体重得是一个大于 0 的数字（公斤）。');
      return;
    }
    await _runAction(
      () => ref.read(settingsProvider.notifier).setTargetWeightKg(value),
      successNote: '目标体重已保存。',
    );
  }

  /// 目标日期。
  Future<void> _editTargetDate(SettingsState state) async {
    final picked = await showSettingsDate(context, initial: state.targetDate);
    if (!mounted || picked == null) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setTargetDate(picked),
      successNote: '目标日期已保存。',
    );
  }

  // ── 保质期 ────────────────────────────────────────────────────────────

  /// 保质期组（**临期阈值 3/7/15/30**）。
  Widget _expiryGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '保质期',
      children: <Widget>[
        SettingsRow(
          title: '临期阈值',
          description: '剩余天数不超过这个数就算「即将到期」',
          valueText: '${state.threshold} 天',
          onTap: _busy ? null : () => _editThreshold(state),
        ),
      ],
    );
  }

  /// 临期阈值。
  Future<void> _editThreshold(SettingsState state) async {
    final picked = await showSettingsChoice<int>(
      context,
      title: '临期阈值',
      options: kExpiryThresholdOptions,
      selected: state.threshold,
      labelOf: (int days) => '$days 天',
    );
    if (!mounted || picked == null || picked == state.threshold) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setThreshold(picked),
      successNote: '临期阈值已改为 $picked 天。',
    );
  }

  // ── 显示 ──────────────────────────────────────────────────────────────

  /// 显示组（**主题三档**；批 4 落完整状态机与持久化）。
  Widget _displayGroup(AppTokenSet tokens, SettingsState state) {
    final mode = ref.watch(appThemeModeProvider);
    return SettingsGroup(
      title: '显示',
      children: <Widget>[
        SettingsRow(
          title: '主题',
          description: '跟随系统时随系统深浅色自动切换',
          valueText: _themeLabel(mode),
          onTap: _busy ? null : () => _editTheme(mode),
        ),
      ],
    );
  }

  /// 主题档位文案。
  String _themeLabel(AppThemeMode mode) {
    switch (mode) {
      case AppThemeMode.system:
        return '跟随系统';
      case AppThemeMode.light:
        return '浅色';
      case AppThemeMode.dark:
        return '深色';
    }
  }

  /// 主题三档（**选中即生效**；design-spec §3.3）。
  Future<void> _editTheme(AppThemeMode mode) async {
    final picked = await showSettingsChoice<AppThemeMode>(
      context,
      title: '主题',
      options: AppThemeMode.values,
      selected: mode,
      labelOf: _themeLabel,
    );
    if (!mounted || picked == null || picked == mode) return;
    ref.read(appThemeModeProvider.notifier).setMode(picked);
    setState(() {
      _actionError = null;
      _actionNote = '主题已切到${_themeLabel(picked)}。';
    });
  }

  // ── 语言 ──────────────────────────────────────────────────────────────

  /// 语言组（**界面语言**；对话语言跟随界面语言，OQ-05）。
  Widget _languageGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '语言',
      children: <Widget>[
        SettingsRow(
          title: '界面语言',
          description: '对话语言跟随界面语言；会话里临时换语言只对当次有效',
          valueText: state.language.label,
          onTap: _busy ? null : () => _editLanguage(state),
        ),
      ],
    );
  }

  /// 界面语言。
  Future<void> _editLanguage(SettingsState state) async {
    final picked = await showSettingsChoice<InterfaceLanguage>(
      context,
      title: '界面语言',
      options: InterfaceLanguage.values,
      selected: state.language,
      labelOf: (InterfaceLanguage language) => language.label,
    );
    if (!mounted || picked == null || picked == state.language) return;
    await _runAction(
      () => ref.read(settingsProvider.notifier).setLanguage(picked),
      successNote: '界面语言已切换。',
    );
  }

  // ── 数据 ──────────────────────────────────────────────────────────────

  /// 数据组（**导出 + 模块级清空四行 + 清空全部**）。
  Widget _dataGroup(AppTokenSet tokens, SettingsState state) {
    return SettingsGroup(
      title: '数据',
      note: '清空都不可撤销，会先请你确认；取消则什么都不改。',
      children: <Widget>[
        SettingsRow(
          title: '导出 App 备份',
          description: 'JSON 信封含物品 / 账目 / 待办 / 体重与偏好；不含密钥',
          valueText: '导出',
          onTap: _busy ? null : _exportBackup,
        ),
        SettingsRow(
          title: '清空账目',
          danger: true,
          onTap: _busy ? null : () => _clearModule(ClearScope.ledger),
        ),
        SettingsRow(
          title: '清除已完成待办',
          danger: true,
          onTap: _busy ? null : () => _clearModule(ClearScope.completedTodos),
        ),
        SettingsRow(
          title: '清空物品',
          danger: true,
          onTap: _busy ? null : () => _clearModule(ClearScope.items),
        ),
        SettingsRow(
          title: '清空体重记录',
          danger: true,
          onTap: _busy ? null : () => _clearModule(ClearScope.weights),
        ),
        SettingsRow(
          title: '清空全部数据',
          description: '含四模块数据、密钥与临时态',
          danger: true,
          onTap: _busy ? null : _clearAll,
        ),
        if (_dataError != null)
          _note(_dataError!, danger: true)
        else if (_dataNote != null)
          _note(_dataNote!),
      ],
    );
  }

  /// 导出 App 备份（AUX-AC-05；**不含密钥**）。
  Future<void> _exportBackup() async {
    final ops = DataOps(
      session: ref.read(storageSessionProvider),
      keyStore: ref.read(fileKeyStoreProvider),
    );
    setState(() {
      _busy = true;
      _dataError = null;
      _dataNote = null;
    });
    var outcome = await ops.exportBackup();
    if (outcome.ok) {
      final json = outcome.json ?? '';
      final copied = await _copyToClipboard(json);
      outcome = ExportOutcome(
        ok: copied,
        json: json,
        reason: copied ? null : '已生成备份，但没能复制到剪贴板。',
      );
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _dataError = outcome.reason;
      _dataNote = outcome.ok
          ? '已导出备份（${exportJsonLength(outcome.json ?? '')} 字节）并复制到剪贴板；备份不含密钥。'
          : null;
    });
  }

  /// 复制到剪贴板（**失败如实说**）。
  Future<bool> _copyToClipboard(String text) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      return true;
    } on Object {
      return false;
    }
  }

  /// 模块级清空（AUX-AC-14：**只清自己那一个域**）。
  Future<void> _clearModule(ClearScope scope) async {
    final confirmed = await showStrongConfirm(
      context,
      title: _clearTitle(scope),
      scopeLines: _clearScopeLines(scope),
      confirmLabel: _clearConfirmLabel(scope),
    );
    if (!mounted || !confirmed) return;
    final ops = DataOps(
      session: ref.read(storageSessionProvider),
      keyStore: ref.read(fileKeyStoreProvider),
    );
    setState(() {
      _busy = true;
      _dataError = null;
      _dataNote = null;
    });
    final outcome = await ops.clearModule(scope);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _dataError = outcome.ok ? null : (outcome.reason ?? '清空没完成。');
      _dataNote = outcome.ok ? _clearDoneNote(scope, outcome.removed) : null;
    });
    if (outcome.ok) await ref.read(settingsProvider.notifier).reload();
  }

  /// 清空全部数据（AUX-AC-06/07）。
  Future<void> _clearAll() async {
    final confirmed = await showStrongConfirm(
      context,
      title: '要清空全部数据吗？',
      scopeLines: const <String>[
        '会被清掉：物品、账目、待办、体重记录、模型密钥与临时状态。',
        '不会被清掉：应用本身。',
        '此操作不可撤销。',
      ],
      confirmLabel: '清空全部数据',
    );
    if (!mounted || !confirmed) return;
    final ops = DataOps(
      session: ref.read(storageSessionProvider),
      keyStore: ref.read(fileKeyStoreProvider),
    );
    setState(() {
      _busy = true;
      _dataError = null;
      _dataNote = null;
    });
    final outcome = await ops.clearAll();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _dataError = outcome.ok ? null : (outcome.reason ?? '清空没完成。');
      _dataNote = outcome.ok ? '已清空全部数据（含密钥）。' : null;
    });
    if (outcome.ok) await ref.read(settingsProvider.notifier).reload();
  }

  /// 清空域的标题。
  String _clearTitle(ClearScope scope) {
    switch (scope) {
      case ClearScope.ledger:
        return '要清空账目吗？';
      case ClearScope.completedTodos:
        return '要清除已完成待办吗？';
      case ClearScope.items:
        return '要清空物品吗？';
      case ClearScope.weights:
        return '要清空体重记录吗？';
    }
  }

  /// 清空域的确认按钮文案（**必须写明对象**）。
  String _clearConfirmLabel(ClearScope scope) {
    switch (scope) {
      case ClearScope.ledger:
        return '清空账目';
      case ClearScope.completedTodos:
        return '清除已完成待办';
      case ClearScope.items:
        return '清空物品';
      case ClearScope.weights:
        return '清空体重记录';
    }
  }

  /// 清空域的范围说明（**写清受影响与不受影响项**；OV-6）。
  List<String> _clearScopeLines(ClearScope scope) {
    switch (scope) {
      case ClearScope.ledger:
        return const <String>[
          '会被清掉：全部账目记录。',
          '不会被清掉：物品、待办、体重数据与密钥。',
          '此操作不可撤销。',
        ];
      case ClearScope.completedTodos:
        return const <String>[
          '会被清掉：已完成的待办。',
          '不会被清掉：还没完成的待办、账目、物品、体重数据与密钥。',
          '此操作不可撤销。',
        ];
      case ClearScope.items:
        return const <String>[
          '会被清掉：全部物品记录（含分类归属）。',
          '不会被清掉：账目、待办、体重数据与密钥。',
          '此操作不可撤销。',
        ];
      case ClearScope.weights:
        return const <String>[
          '会被清掉：全部体重记录。',
          '不会被清掉：体重设置（单位 / 身高 / 目标）、物品、账目、待办与密钥。',
          '此操作不可撤销。',
        ];
    }
  }

  /// 清空完成提示（**如实报条数**）。
  String _clearDoneNote(ClearScope scope, int? removed) {
    switch (scope) {
      case ClearScope.ledger:
        return '账目已清空。';
      case ClearScope.completedTodos:
        return removed == null ? '已完成的待办已清除。' : '已清除 $removed 条已完成的待办。';
      case ClearScope.items:
        return '物品已清空。';
      case ClearScope.weights:
        return '体重记录已清空。';
    }
  }

  // ── 隐私与关于 ────────────────────────────────────────────────────────

  /// 隐私与关于组（**出网口径 + 本机数据声明 + 版本**）。
  Widget _aboutGroup() {
    return const SettingsGroup(
      title: '隐私与关于',
      children: <Widget>[
        SettingsRow(
          title: '对话出网口径',
          description: '你发的消息与相关上下文会发给你自配的模型服务商，设备直连、不经过我们的服务器。'
              '只带当次问题需要的上下文。',
        ),
        SettingsRow(
          title: '本机数据声明',
          description: '物品、账目、待办、体重等业务数据只存在这台设备上，不自动上传、不做云同步。',
        ),
        SettingsRow(
          title: '版本',
          valueText: kAppVersion,
        ),
      ],
    );
  }

  // ── 通用件 ────────────────────────────────────────────────────────────

  /// 开关（**选中态轨道主题化**；design-spec §3.2）。
  Widget _switch(
    AppTokenSet tokens, {
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Switch(
      value: value,
      onChanged: _busy ? null : onChanged,
      activeThumbColor: tokens.color('chart-text'),
      activeTrackColor: tokens.color('primary'),
      inactiveThumbColor: tokens.color('surface'),
      inactiveTrackColor: tokens.color('track-bg'),
      trackOutlineColor: WidgetStatePropertyAll<Color>(tokens.color('line-disabled')),
    );
  }

  /// 统一的写入通道（**失败就地报错，成功给事实提示**）。
  Future<void> _runAction(
    Future<void> Function() action, {
    String? successNote,
  }) async {
    setState(() {
      _busy = true;
      _actionError = null;
      _actionNote = null;
    });
    await action();
    if (!mounted) return;
    final state = ref.read(settingsProvider).value;
    final error = state?.actionError;
    setState(() {
      _busy = false;
      _actionError = error;
      _actionNote = error == null ? successNote : null;
    });
  }

  /// 就地错误。
  void _setError(String message) {
    setState(() {
      _actionError = message;
      _actionNote = null;
    });
  }
}
