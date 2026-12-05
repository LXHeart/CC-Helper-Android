import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ai/dio_llm_client.dart' show kLlmModel;
import '../chat/chat_controller.dart';
import '../tokens/app_tokens.dart';
import 'ai_service_controller.dart';
import 'settings_controller.dart';
import 'settings_models.dart';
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
        appBar: AppBar(
          backgroundColor: tokens.color('bg'),
          foregroundColor: tokens.color('text'),
          elevation: 0,
          scrolledUnderElevation: 0,
          title: const SettingsPageTitle(text: 'AI 服务'),
        ),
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
        Container(
          key: const Key('ai-connection-card'),
          padding: const EdgeInsets.all(AppSpacing.sp5),
          decoration: BoxDecoration(
            color: tokens.color('surface'),
            borderRadius: BorderRadius.all(tokens.radius('r-xl')),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('MiniMax', style: _style(tokens, level: AppFontScale.h3)),
              const SizedBox(height: AppSpacing.sp1),
              Text(kLlmModel, style: _style(tokens, role: 'text-sub')),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sp4),
                child: Divider(height: 1, color: tokens.color('line-2')),
              ),
              Semantics(
                liveRegion: true,
                child: Text(
                  check.checking ? '正在检查连接…' : status,
                  style: _style(
                    tokens,
                    level: AppFontScale.h3,
                    role: statusColor,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sp2),
              Text(description, style: _style(tokens, role: 'text-sub')),
              if (check.checkedAt != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sp2),
                Text(
                  '最近检查 ${_formatTime(check.checkedAt!)} · 仅代表当时结果',
                  style: _style(
                    tokens,
                    level: AppFontScale.micro,
                    role: 'text-sub',
                  ),
                ),
              ],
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
                  backgroundColor: tokens.color('primary'),
                  foregroundColor: tokens.color('chart-text'),
                  minimumSize: const Size(44, 48),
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
                  role: 'text-sub',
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
        SettingsGroup(
          title: '访问凭据',
          children: <Widget>[
            SettingsRow(
              title: 'API 密钥',
              description: settings.keyConfigured
                  ? '已保存 · ${settings.keyMask}'
                  : '尚未配置',
              valueText: settings.keyConfigured ? '管理' : '配置',
              onTap: busy
                  ? null
                  : settings.keyConfigured
                  ? _manageKey
                  : _editKey,
            ),
          ],
        ),
        SettingsGroup(
          title: '能力状态',
          children: <Widget>[
            _Capability(
              title: '文字对话',
              description: '理解消息与生成回复',
              status: verified ? '基础连接已验证' : '待检查',
              verified: verified,
            ),
            _Capability(
              title: '操作调用',
              description: '按请求查询或记录数据；检查时不会执行真实操作',
              status: verified ? '已通过检查' : '待检查',
              verified: verified,
            ),
            const _Capability(
              title: '语音识别',
              description: '使用独立的语音接口，需要实际语音验证',
              status: '待验证',
            ),
            const _Capability(
              title: '图片理解',
              description: '能添加图片不代表模型能够理解图片内容',
              status: '待验证',
            ),
            const _Capability(
              title: '文档读取',
              description: '本机解析支持的文件；模型理解效果需用实际文件验证',
              status: '待验证',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sp5),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: tokens.color('bg')),
          child: ExpansionTile(
            key: const Key('ai-privacy'),
            tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.sp4),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            title: Text('隐私与备份', style: _style(tokens)),
            iconColor: tokens.color('text-sub'),
            collapsedIconColor: tokens.color('text-sub'),
            children: <Widget>[
              Text(
                '密钥只保存在这台设备上，不进导出备份、不进日志。系统自动备份也已排除密钥，换设备或重装后需要重新配置。\n\n'
                '使用 AI 时，你发送的内容会交给 MiniMax 处理。连接检查只使用测试内容，不发送你的历史记录。\n\n'
                '检查结果仅在本次应用会话内保留；重新启动后需要再次检查。',
                style: _style(
                  tokens,
                  level: AppFontScale.bodySmall,
                  role: 'text-sub',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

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
      backgroundColor: tokens.color('surface'),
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
                description: '新密钥检查通过后才替换原密钥',
                onTap: () => Navigator.pop(context, 'replace'),
              ),
              SettingsRow(
                title: '移除密钥',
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
        '移除后无法使用 AI 对话与语音识别。',
        '已有记录会保留，仍可查看数据并使用本地支持的固定指令。',
        '再次连接 AI 服务需要重新输入密钥。',
      ],
      confirmLabel: '移除密钥',
    );
    if (!mounted || !confirmed) return;
    final removed = await ref.read(aiServiceProvider.notifier).removeKey();
    if (!mounted) return;
    setState(() => _message = removed ? '密钥已移除。' : '密钥未能移除，请重试。');
  }
}

class _Capability extends StatelessWidget {
  const _Capability({
    required this.title,
    required this.description,
    required this.status,
    this.verified = false,
  });

  final String title;
  final String description;
  final String status;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sp4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sp3,
            runSpacing: AppSpacing.sp1,
            children: <Widget>[
              Text(title, style: _style(tokens)),
              Text(
                status,
                style: _style(
                  tokens,
                  level: AppFontScale.bodySmall,
                  role: verified ? 'ok' : 'text-sub',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sp1),
          Text(
            description,
            style: _style(
              tokens,
              level: AppFontScale.bodySmall,
              role: 'text-sub',
            ),
          ),
        ],
      ),
    );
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
        backgroundColor: tokens.color('surface'),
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
              style: _style(
                tokens,
                level: AppFontScale.bodySmall,
                role: 'text-sub',
              ),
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
              style: _style(
                tokens,
                level: AppFontScale.bodySmall,
                role: 'text-sub',
              ),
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
