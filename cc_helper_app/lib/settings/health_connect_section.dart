import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core_logic/sleep/sleep.dart' show sleepFormatDuration;
import '../storage/storage_session.dart';
import 'health_connect.dart';
import 'settings_widgets.dart';

/// Health Connect 状态、读取和睡眠同步入口。
class HealthConnectSection extends ConsumerStatefulWidget {
  /// 创建健康数据设置分组。
  const HealthConnectSection({super.key});

  @override
  ConsumerState<HealthConnectSection> createState() =>
      _HealthConnectSectionState();
}

class _HealthConnectSectionState extends ConsumerState<HealthConnectSection> {
  final HealthConnectService _service = HealthConnectService();
  HealthConnectStatus? _status;
  HealthConnectPermissions? _permissions;
  HealthConnectSnapshot? _snapshot;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() {
      _loading = true;
      _busy = true;
      _error = null;
    });
    try {
      final status = await _service.status();
      if (!mounted) return;
      setState(() => _status = status);
      if (status != HealthConnectStatus.available) return;
      final permissions = await _service.permissions();
      if (!mounted) return;
      setState(() => _permissions = permissions);
      if (!permissions.canRead) return;
      final snapshot = await _service.read();
      if (!mounted) return;
      setState(() => _snapshot = snapshot);
    } on HealthConnectException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '健康数据读取失败，请稍后重试。');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _requestPermissions() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final permissions = await _service.requestPermissions();
      if (!mounted) return;
      setState(() => _permissions = permissions);
      if (!permissions.canRead) return;
      final snapshot = await _service.read();
      if (mounted) setState(() => _snapshot = snapshot);
    } on HealthConnectException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      if (mounted) setState(() => _error = '授权没有完成，请重试。');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _busy = false;
        });
      }
    }
  }

  Future<void> _importSleep() async {
    final snapshot = _snapshot;
    if (_busy || snapshot == null || snapshot.sleep.isEmpty) return;
    final store = ref.read(storageSessionProvider).service.sleepStore;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await importHealthConnectSleep(snapshot.sleep, store);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _loading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.added == 0
                ? '没有新的设备睡眠需要添加。'
                : '已新增 ${result.added} 条睡眠记录，${result.skipped} 条已存在或未导入。',
          ),
        ),
      );
    } on HealthConnectException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _loading = false;
          _error = error.message;
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _busy = false;
          _loading = false;
          _error = '设备睡眠同步失败，请重试。';
        });
      }
    }
  }

  Future<void> _openSettings() async {
    if (await _service.openSettings() || !mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('无法打开系统健康数据设置。')));
  }

  String get _connectionLabel {
    if (_loading && _status == null) return '检查中';
    return switch (_status) {
      null => '尚未检查',
      HealthConnectStatus.unavailable => '手机暂不支持',
      HealthConnectStatus.providerUpdateRequired => '需要更新服务',
      HealthConnectStatus.available =>
        _permissions?.canRead == true ? '已授权' : '待授权',
    };
  }

  String get _connectionDescription {
    if (_error != null) return '读取没有完成，可重试。';
    return switch (_status) {
      null => '正在检查手机的健康数据服务',
      HealthConnectStatus.unavailable => '当前手机没有可用的 Health Connect',
      HealthConnectStatus.providerUpdateRequired => '请先更新手机的健康数据服务',
      HealthConnectStatus.available =>
        _permissions?.canRead == true ? '可读取设备共享到手机的睡眠和步数' : '授权后读取睡眠和步数',
    };
  }

  String _sleepLabel(HealthConnectSleepSession session) {
    final start = session.startLocal;
    final end = session.endLocal;
    final duration = end.difference(start).inMinutes;
    return '${end.month}月${end.day}日 '
        '${start.hour.toString().padLeft(2, '0')}:'
        '${start.minute.toString().padLeft(2, '0')}–'
        '${end.hour.toString().padLeft(2, '0')}:'
        '${end.minute.toString().padLeft(2, '0')} · '
        '${sleepFormatDuration(duration)}';
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final authorized = _permissions?.canRead == true;
    final dailySteps = snapshot?.dailySteps ?? const [];
    final newestFirst = [...dailySteps]
      ..sort((a, b) => b.date.compareTo(a.date));
    final devices =
        snapshot?.sleep
            .map((session) => session.deviceLabel)
            .toSet()
            .toList() ??
        const <String>[];
    final origins = snapshot?.origins ?? const <String>[];
    return SettingsGroup(
      title: '设备数据 · Health Connect',
      note: _error,
      children: <Widget>[
        SettingsRow(
          title: '接入状态',
          icon: 'info',
          description: _connectionDescription,
          valueText: _connectionLabel,
          showChevron: false,
        ),
        if (_status == HealthConnectStatus.available && !authorized)
          SettingsRow(
            title: '连接并授权',
            icon: 'flag',
            description: '读取睡眠与步数，不向系统健康数据写入',
            onTap: _busy ? null : _requestPermissions,
          ),
        if (authorized)
          SettingsRow(
            title: _loading ? '正在读取' : '重新读取',
            icon: 'chart',
            description: '读取最近 7 天的睡眠和步数',
            onTap: _busy ? null : _refresh,
          ),
        if (snapshot != null) ...<Widget>[
          SettingsRow(
            title: '最近 7 天步数',
            icon: 'chart',
            description: newestFirst.isEmpty
                ? '最近 7 天没有步数记录'
                : newestFirst
                      .map((day) => '${day.date}  ${day.steps} 步')
                      .join('\n'),
            valueText: '${snapshot.steps} 步',
            showChevron: false,
          ),
          if (snapshot.sleep.isNotEmpty)
            SettingsRow(
              title: '设备睡眠',
              icon: 'moon',
              description: snapshot.sleep.take(14).map(_sleepLabel).join('\n'),
              valueText: '${snapshot.sleep.length} 段',
              showChevron: false,
            ),
          if (devices.isNotEmpty)
            SettingsRow(
              title: '睡眠设备',
              icon: 'info',
              description: devices.join('\n'),
              showChevron: false,
            ),
          if (origins.isNotEmpty)
            SettingsRow(
              title: '实际数据来源',
              icon: 'info',
              description: origins.join('\n'),
              showChevron: false,
            ),
          SettingsRow(
            title: '同步睡眠到健康记录',
            icon: 'scale',
            description: '只添加新记录，不覆盖手动记录',
            onTap: _busy || snapshot.sleep.isEmpty ? null : _importSleep,
          ),
        ],
        if (_status != HealthConnectStatus.unavailable)
          SettingsRow(
            title: '系统健康数据设置',
            icon: 'info',
            description: '管理已授权的应用和数据',
            onTap: _openSettings,
          ),
      ],
    );
  }
}
