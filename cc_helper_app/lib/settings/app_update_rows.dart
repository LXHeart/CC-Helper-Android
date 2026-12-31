import 'package:material_ui/material_ui.dart';

import 'app_update.dart';
import 'settings_models.dart';
import 'settings_widgets.dart';

/// 关于页的本机版本和手动更新操作。
class AppUpdateRows extends StatefulWidget {
  /// 更新客户端由本组件持有，退出页面时释放。
  const AppUpdateRows({super.key, this.updates});

  /// 测试可替换下载和安装操作。
  final AppUpdates? updates;

  @override
  State<AppUpdateRows> createState() => _AppUpdateRowsState();
}

class _AppUpdateRowsState extends State<AppUpdateRows>
    with AutomaticKeepAliveClientMixin {
  late final AppUpdates _updates = widget.updates ?? AppUpdates();
  String? _version;
  AndroidRelease? _release;
  String? _message;
  bool _busy = false;
  bool _ready = false;
  bool _cancelled = false;
  int _progress = 0;
  UpdateStage? _stage;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _readVersion();
  }

  Future<void> _readVersion() async {
    try {
      final version = await _updates.installedVersion();
      if (mounted) setState(() => _version = version);
    } on Exception {
      // 展示随应用构建的版本，检查前再次向 Android 读取真实构建号。
      return;
    }
  }

  @override
  void dispose() {
    _updates.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_busy) return;
    final release = _release;
    setState(() {
      _busy = true;
      _cancelled = false;
      _progress = 0;
      _ready = false;
      _stage = null;
      _message = null;
    });
    try {
      if (release == null) {
        final version = _version ?? await _updates.installedVersion();
        if (!mounted) return;
        _version = version;
        _release = await _updates.check(version);
        if (_release == null) _message = '已是最新版本';
        return;
      }
      await _updates.prepare(
        release,
        (percent) {
          if (mounted && percent != _progress) {
            setState(() => _progress = percent);
          }
        },
        onStage: (stage) {
          if (mounted && !_cancelled) setState(() => _stage = stage);
        },
      );
      if (!mounted || _cancelled) return;
      _ready = true;
      if (ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        _message = '安装包已就绪，点击继续安装。';
        return;
      }
      _message = switch (await _updates.install(release)) {
        'permission' => '允许 CC 安装应用后，返回这里点继续安装。',
        'installer' => '请在系统安装界面确认更新。取消后可再次安装。',
        _ => '无法打开系统安装器，请重试。',
      };
    } on FormatException catch (error) {
      _message = error.message;
      _ready = false;
      _release = null;
    } on Exception {
      _message = _ready
          ? '无法打开系统安装器，请重试。'
          : release == null
          ? '检查失败，请检查网络后重试。'
          : _stage == UpdateStage.verify
          ? '校验未完成，请重新尝试更新。'
          : '下载失败，请检查网络和可用空间后重试。';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (_cancelled) _message = '下载已取消';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final release = _release;
    final downloading = _busy && _stage == UpdateStage.download;
    final title = _busy
        ? switch (_stage) {
            null => '正在检查…',
            UpdateStage.cache => '正在检查安装包缓存…',
            UpdateStage.download => '正在下载 $_progress%',
            UpdateStage.verify => '正在校验安装包…',
            UpdateStage.install => '正在等待系统安装…',
          }
        : release == null
        ? '检查更新'
        : _ready
        ? '继续安装'
        : '立即更新';
    return Column(
      children: [
        SettingsRow(
          title: '版本',
          icon: 'info',
          valueText: 'V${(_version ?? kAppVersion).split('+').first}',
          showChevron: false,
        ),
        SettingsRow(
          topDivider: true,
          title: title,
          icon: 'refresh',
          description: release == null
              ? _message ?? '从 GitHub 获取最新正式版'
              : [
                  'CC V${release.version} · ${(release.size / 1048576).toStringAsFixed(1)} MB',
                  if (_message != null)
                    _message!
                  else if (release.notes.isNotEmpty)
                    release.notes,
                  if (_updates.cleanupFailures.isNotEmpty)
                    '部分旧缓存未能清理，下次下载时会重试。',
                ].join('\n'),
          onTap: _busy ? null : _run,
          showChevron: !_busy,
          trailing: downloading
              ? TextButton(
                  onPressed: () {
                    _cancelled = true;
                    _updates.cancel();
                  },
                  child: const Text('取消'),
                )
              : null,
        ),
      ],
    );
  }
}
