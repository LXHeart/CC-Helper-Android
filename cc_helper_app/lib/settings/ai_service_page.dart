import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ai/dio_llm_client.dart' show kLlmModel;
import '../chat/chat_controller.dart';
import '../tokens/app_tokens.dart';
import 'ai_service_controller.dart';
import '../agent/tool_policy.dart';
import '../island/island_page.dart';
import 'settings_controller.dart';
import 'settings_models.dart';
import 'settings_store.dart';
import 'settings_widgets.dart';

/// AI 服务详情：配置、显式连接检查、能力边界与密钥管理。
class AiServicePage extends ConsumerStatefulWidget {
  /// 构造详情页；打开页面不触发模型请求。
  const AiServicePage({super.key});

  @override
  ConsumerState<AiServicePage> createState() => _AiServicePageState();
}

class _AiServicePageState extends ConsumerState<AiServicePage> {
  String? _message;
  late final AiServiceController _controller;
  bool _didPop = false;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(aiServiceProvider.notifier);
  }

  @override
  void dispose() {
    if (!_didPop) _controller.cancel(deferNotification: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final settings = ref.watch(settingsProvider);
    final check = ref.watch(aiServiceProvider);
    return PopScope(
      canPop: !check.saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _didPop = true;
          _controller.cancel();
        }
      },
      child: Scaffold(
        backgroundColor: tokens.color('bg'),
        appBar: const SettingsTopBar(title: 'AI 服务'),
        body: SafeArea(
          child: settings.when(
            data: (value) => value.loadError == null
                ? _body(tokens, value, check)
                : _readFailure(tokens),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => _readFailure(tokens),
          ),
        ),
      ),
    );
  }

  Widget _readFailure(AppTokenSet tokens) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text('设置读取失败，请重试', style: _style(tokens)),
        TextButton(
          onPressed: () => ref.read(settingsProvider.notifier).reload(),
          child: const Text('重试'),
        ),
      ],
    ),
  );

  Widget _body(
    AppTokenSet tokens,
    SettingsState settings,
    AiServiceState check,
  ) {
    final availability = ref.watch(connectivityProvider);
    final status = check.statusLabel(settings.keyConfigured, availability);
    final verified = status == '检查已通过';
    final busy = check.busy || settings.busy;
    final currentFailure = check.result?.isSuccess == false;
    final description = !settings.keyConfigured
        ? '配置 MiniMax API 密钥后，即可连接 AI 服务。'
        : currentFailure
        ? check.result!.message
        : verified
        ? '连接与操作调用格式已通过检查。'
        : status == '待检查'
        ? '密钥已保存，尚未检查连接。'
        : '最近一次使用遇到连接问题，请重新检查。';
    final statusColor = verified ? 'ok' : 'text';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: <Widget>[
        // 连接卡（方向 C 四字段式：服务 / 模型 / 状态 / 最近检查，原型
        // settings-ai 镜头）；状态仍出自 statusLabel 六态如实渲染。
        Container(
          key: const Key('ai-connection-card'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: tokens.color('card'),
            border: Border.all(color: tokens.color('line')),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                '服务状态',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              _fieldDivider(tokens),
              _field(tokens, '服务', 'MiniMax'),
              _fieldDivider(tokens),
              _field(tokens, '模型', kLlmModel),
              _fieldDivider(tokens),
              Semantics(
                liveRegion: true,
                child: _field(
                  tokens,
                  '状态',
                  check.checking ? '正在检查连接…' : status,
                  valueRole: statusColor,
                  valueKey: const Key('ai-connection-status'),
                ),
              ),
              _fieldDivider(tokens),
              _field(
                tokens,
                '最近检查',
                check.checkedAt == null
                    ? '尚未检查'
                    : '${_formatTime(check.checkedAt!)} · 仅代表当时结果',
              ),
              // 状态细情（如实：检查未通过给原因、待检查给现状）保持在卡内。
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sp3),
                child: Text(
                  description,
                  style: _style(
                    tokens,
                    level: AppFontScale.bodySmall,
                    role: 'sub',
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sp4),
              FilledButton(
                key: const Key('ai-check-button'),
                onPressed: busy
                    ? null
                    : settings.keyConfigured
                    ? () {
                        setState(() => _message = null);
                        _controller.checkCurrent();
                      }
                    : _editKey,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.color('blue'),
                  foregroundColor: tokens.color('chart-text'),
                  minimumSize: const Size(44, 48),
                  // 整宽胶囊主钮（方向 C：r-pill 999）。
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(tokens.radius('r-pill')),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                child: Text(
                  check.saving
                      ? '正在保存…'
                      : check.checking
                      ? '检查中…'
                      : settings.keyConfigured
                      ? '检查连接'
                      : '配置 API 密钥',
                  textAlign: TextAlign.center,
                ),
              ),
              if (check.checking)
                TextButton(
                  onPressed: () =>
                      ref.read(aiServiceProvider.notifier).cancel(),
                  child: const Text('取消检查'),
                ),
              const SizedBox(height: AppSpacing.sp3),
              Text(
                '检查会向 MiniMax 发送少量测试内容，可能产生 API 费用。不读取对话或业务数据。',
                style: _style(
                  tokens,
                  level: AppFontScale.bodySmall,
                  role: 'sub',
                ),
              ),
            ],
          ),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(_message!, style: _style(tokens)),
            ),
          ),
        // 能力状态 5 项（**含「操作调用」披露与「文档读取」原命名**，不照
        // 原型删披露项），行列表呈现。
        SettingsGroup(
          title: '能力状态',
          children: <Widget>[
            SettingsRow(
              title: '文字对话',
              icon: 'spark',
              description: '理解消息与生成回复',
              valueText: verified ? '基础连接已验证' : '待检查',
              showChevron: false,
            ),
            SettingsRow(
              title: '操作调用',
              icon: 'db',
              description: '按请求查询或记录数据；检查时不会执行真实操作',
              valueText: verified ? '已通过检查' : '待检查',
              showChevron: false,
            ),
            SwitchListTile(
              title: const Text('云端语音识别'),
              subtitle: Text(
                !settings.keyConfigured
                    ? '当前使用本机识别，配置密钥后可选择云端。'
                    : ref.watch(cloudAsrProvider)
                    ? '上传录音到已配置的语音识别服务。'
                    : '在本机转写，识别失败时提示重试。',
              ),
              value: settings.keyConfigured && ref.watch(cloudAsrProvider),
              onChanged: !settings.keyConfigured
                  ? null
                  : (value) async {
                      final prefs = await ref.read(
                        settingsPrefsProvider.future,
                      );
                      final saved = await prefs.trySetBool(
                        SettingsPrefKeys.cloudAsr,
                        value,
                      );
                      if (!mounted) return;
                      ref.invalidate(cloudAsrProvider);
                      if (!saved) setState(() => _message = '识别方式保存失败，请重试。');
                    },
            ),
            const SettingsRow(
              title: '图片理解',
              icon: 'image',
              description: '能添加图片不代表模型能够理解图片内容',
              valueText: '待验证',
              showChevron: false,
            ),
            const SettingsRow(
              title: '文档读取',
              icon: 'file',
              description: '本机解析支持的文件；模型理解效果需用实际文件验证',
              valueText: '待验证',
              showChevron: false,
            ),
          ],
        ),
        // API 密钥直排两行（方向 C 原型；交互契约不变：密钥行=管理 sheet、
        // 移除行=既有强确认）。
        SettingsGroup(
          title: 'AI 操作记录',
          children: [
            SettingsRow(
              title: '查看 AI 操作记录',
              icon: 'history',
              description: '仅保留近 30 天的 2000 条记录，不保存参数',
              onTap: () => Navigator.of(context).push(
                IslandRoute<void>(
                  builder: (_) => _ActivityPage(
                    store: ToolActivityStore(
                      ref.read(storageSessionProvider).service,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        SettingsGroup(
          title: 'API 密钥',
          children: <Widget>[
            SettingsRow(
              title: '密钥',
              icon: 'lock',
              valueText: settings.keyConfigured
                  ? (settings.keyMask ?? '已保存')
                  : '未配置',
              showChevron: false,
              onTap: busy
                  ? null
                  : settings.keyConfigured
                  ? _manageKey
                  : _editKey,
            ),
            if (settings.keyConfigured)
              SettingsRow(
                title: '删除密钥',
                icon: 'trash',
                danger: true,
                onTap: busy ? null : _removeKey,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sp5),
        // ⚠️ AF-3：备份排除完整口径**保持可展开**（不照原型压成单行 sub）。
        Theme(
          data: Theme.of(context).copyWith(dividerColor: tokens.color('bg')),
          child: ExpansionTile(
            key: const Key('ai-privacy'),
            tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            title: Text('隐私与备份', style: _style(tokens)),
            iconColor: tokens.color('sub'),
            collapsedIconColor: tokens.color('sub'),
            children: <Widget>[
              Text(
                '密钥只保存在这台设备上，不进导出备份、不进日志。系统自动备份也已排除密钥，换设备或重装后需要重新配置。\n\n'
                '使用 AI 时，你发送的内容会交给 MiniMax 处理。连接检查只使用测试内容，不发送你的历史记录。\n\n'
                '检查结果仅在本次应用会话内保留；重新启动后需要再次检查。',
                style: _style(
                  tokens,
                  level: AppFontScale.bodySmall,
                  role: 'sub',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 连接卡字段（原型 `.field`：13px 标签 + 17px 值）。
  Widget _field(
    AppTokenSet tokens,
    String label,
    String value, {
    String valueRole = 'text',
    Key? valueKey,
  }) {
    return Row(
      key: valueKey,
      children: [
        Expanded(
          child: Text(
            label,
            style: _style(tokens, level: AppFontScale.micro, role: 'sub'),
          ),
        ),
        Expanded(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: _style(tokens, role: valueRole),
          ),
        ),
      ],
    );
  }

  Widget _fieldDivider(AppTokenSet tokens) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sp3),
    child: Divider(height: 1, color: tokens.color('line')),
  );

  Future<void> _editKey() async {
    setState(() => _message = null);
    final configured = ref.read(settingsProvider).value?.keyConfigured ?? false;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _KeyEditor(replacing: configured),
    );
    if (!mounted || saved != true) return;
    setState(() => _message = '密钥已保存。');
  }

  Future<void> _manageKey() async {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: tokens.color('card'),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.sp4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('管理 API 密钥', style: _style(tokens, level: AppFontScale.h3)),
              const SizedBox(height: AppSpacing.sp3),
              SettingsRow(
                title: '更换密钥',
                icon: 'edit',
                description: '新密钥检查通过后才替换原密钥',
                onTap: () => Navigator.pop(context, 'replace'),
              ),
              SettingsRow(
                title: '删除密钥',
                icon: 'trash',
                description: '停止连接 AI 服务，已有记录仍保留',
                danger: true,
                onTap: () => Navigator.pop(context, 'remove'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'replace') await _editKey();
    if (action == 'remove') await _removeKey();
  }

  Future<void> _removeKey() async {
    final confirmed = await showStrongConfirm(
      context,
      title: '要移除 API 密钥吗？',
      scopeLines: const <String>[
        '删除后可继续使用本机语音识别和本地规则。',
        '已有记录会保留，仍可查看数据并使用本地支持的固定指令。',
        '再次连接 AI 服务需要重新输入密钥。',
      ],
      confirmLabel: '删除密钥',
    );
    if (!mounted || !confirmed) return;
    final removed = await ref.read(aiServiceProvider.notifier).removeKey();
    if (removed && mounted) {
      final prefs = await ref.read(settingsPrefsProvider.future);
      await prefs.trySetBool(SettingsPrefKeys.cloudAsr, false);
      if (mounted) ref.invalidate(cloudAsrProvider);
    }
    if (!mounted) return;
    setState(() => _message = removed ? '密钥已移除。' : '密钥未能移除，请重试。');
  }
}

class _KeyEditor extends ConsumerStatefulWidget {
  const _KeyEditor({required this.replacing});

  final bool replacing;

  @override
  ConsumerState<_KeyEditor> createState() => _KeyEditorState();
}

class _KeyEditorState extends ConsumerState<_KeyEditor> {
  final _input = TextEditingController();
  String? _error;
  late final AiServiceController _controller;
  bool _didPop = false;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(aiServiceProvider.notifier);
  }

  @override
  void dispose() {
    if (!_didPop) _controller.cancel(deferNotification: true);
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    final error = await ref
        .read(aiServiceProvider.notifier)
        .checkAndSave(_input.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final check = ref.watch(aiServiceProvider);
    return PopScope(
      canPop: !check.saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _didPop = true;
          _controller.cancel();
        }
      },
      child: AlertDialog(
        backgroundColor: tokens.color('card'),
        scrollable: true,
        title: Text(widget.replacing ? '更换 API 密钥' : '配置 API 密钥'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.replacing
                  ? '新密钥检查通过后才会保存。检查失败会保留原密钥。'
                  : '使用 MiniMax API 密钥连接服务，检查通过后保存到本机。',
              style: _style(tokens, level: AppFontScale.bodySmall, role: 'sub'),
            ),
            const SizedBox(height: AppSpacing.sp4),
            TextField(
              key: const Key('ai-key-input'),
              controller: _input,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enabled: !check.busy,
              decoration: const InputDecoration(
                labelText: 'API 密钥',
                hintText: '粘贴你的密钥',
              ),
              onSubmitted: (_) {
                if (!check.busy) _submit();
              },
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sp3),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: _style(
                    tokens,
                    level: AppFontScale.bodySmall,
                    role: 'danger',
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sp3),
            Text(
              '检查会发送少量测试内容，可能产生 API 费用。密钥不进备份、不进日志。',
              style: _style(tokens, level: AppFontScale.bodySmall, role: 'sub'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: check.saving
                ? null
                : () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: check.busy ? null : _submit,
            child: Text(
              check.saving
                  ? '正在保存…'
                  : check.checking
                  ? '正在检查…'
                  : '检查并保存',
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _style(
  AppTokenSet tokens, {
  FontLevel level = AppFontScale.body,
  String role = 'text',
}) => TextStyle(
  color: tokens.color(role),
  fontSize: level.size,
  fontWeight: level.weight,
  height: level.lineHeight,
  fontFamilyFallback: AppFontScale.sansStack,
);

String _formatTime(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.month)}-${two(date.day)} ${two(date.hour)}:${two(date.minute)}';
}

class _ActivityPage extends StatefulWidget {
  const _ActivityPage({required this.store});
  final ToolActivityStore store;
  @override
  State<_ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<_ActivityPage> {
  late final Future<List<Map<String, dynamic>>> _records = widget.store.list();
  static const _labels = {
    'ok': '成功',
    'failed': '失败',
    'cancelled': '已取消',
    'confirmPending': '等待确认',
    'needsInput': '待补充',
    'candidates': '待选择',
  };
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SettingsTopBar(title: 'AI 操作记录'),
    body: FutureBuilder(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('记录读取失败，请稍后重新打开。'));
        }
        final rows = snapshot.data;
        if (rows == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (rows.isEmpty) return const Center(child: Text('近 30 天没有操作记录'));
        return ListView.builder(
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final date = DateTime.fromMillisecondsSinceEpoch(row['time'] as int)
                .toString()
                .substring(0, 19);
            final confirmed = row['confirmed'] == true ? '已确认' : '未确认';
            return ListTile(
              title: Text('${row['tool']} · ${row['action']}'),
              subtitle: Text('$date · $confirmed'),
              trailing: Text(_labels[row['status']] ?? '未知'),
            );
          },
        );
      },
    ),
  );
}
