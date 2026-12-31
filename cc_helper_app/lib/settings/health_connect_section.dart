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

class _HealthConnectSectionState extends ConsumerState<HealthConnectSection>
    with WidgetsBindingObserver {
  final HealthConnectService _service = HealthConnectService();
  HealthConnectStatus? _status;
  HealthConnectPermissions? _permissions;
  HealthConnectSnapshot? _snapshot;
  HealthConnectImportResult? _imported;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refresh());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      unawaited(_refresh());
    }
  }

  Future<void> _refresh({String? request}) async {
    if (_busy) return;
    setState(() {
      _snapshot = null;
      _imported = null;
      _permissions = null;
      _loading = true;
      _busy = true;
      _error = null;
    });
    try {
      final status = await _service.status();
      if (!mounted) return;
      setState(() => _status = status);
      if (status != HealthConnectStatus.available) return;
      if (request != null) await _service.requestPermissions(type: request);
      final permissions = await _service.permissions();
      if (!mounted) return;
      setState(() => _permissions = permissions);
      if (!permissions.canRead) return;
      final snapshot = await _service.read();
      if (!mounted) return;
      if (snapshot == null) {
        setState(() => _error = '授权状态已变化，请检查系统权限后重新读取。');
        return;
      }
      var visible = snapshot;
      if (permissions.sleep) {
        final imported = snapshot.sleep.isEmpty
            ? const HealthConnectImportResult(added: 0)
            : await importHealthConnectSleep(
                snapshot.sleep,
                ref.read(storageSessionProvider).service.sleepStore,
              );
        _imported = imported;
        if (imported.excludedDeviceIds.isNotEmpty) {
          visible = HealthConnectSnapshot(
            steps: snapshot.steps,
            dailySteps: snapshot.dailySteps,
            sleep: snapshot.sleep
                .where(
                  (row) => !imported.excludedDeviceIds.contains(row.localId),
                )
                .toList(),
            origins: snapshot.origins,
            readAt: snapshot.readAt,
          );
        }
      }
      if (mounted) setState(() => _snapshot = visible);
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
        _permissions?.canRead != true
            ? '请选择要授权的健康数据'
            : _snapshot == null
            ? '正在读取近 7 天数据'
            : _snapshot!.sleep.isEmpty && _snapshot!.steps == 0
            ? '近 7 天没有可读记录，请检查手机健康应用是否已共享数据。'
            : '已读取近 7 天的授权数据',
    };
  }

  String _sleepLabel(HealthConnectSleepSession session, {bool full = false}) {
    if (session.startMs.abs() > 8640000000000000 ||
        session.endMs.abs() > 8640000000000000)
      return '设备时刻无效';
    final timing = session.timing;
    if (!timing.valid) return '设备时刻无效';
    final start = timing.startWall;
    final end = timing.endWall;
    String two(int value) => value.toString().padLeft(2, '0');
    String date(DateTime value) =>
        '${value.year}-${two(value.month)}-${two(value.day)}';
    String time(DateTime value) => '${two(value.hour)}:${two(value.minute)}';
    final range = full
        ? '${date(start)} ${time(start)} 至 ${date(end)} ${time(end)}'
        : '${end.month}月${end.day}日 ${time(start)}–${time(end)}';
    return '$range · '
        '${sleepFormatDuration(timing.minutes)}'
        '${timing.offsetChanged ? '（时区偏移变化，按实际时长计算）' : ''}';
  }

  Future<void> _showSleepSessions(
    List<HealthConnectSleepSession> rows,
    Set<String> overlaps,
  ) => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('全部设备睡眠')),
        body: SafeArea(
          child: ListView.separated(
            key: const Key('health-sleep-sessions'),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, index) {
              final row = rows[index];
              final source = row.source.isEmpty ? '未知来源' : row.source;
              return ListTile(
                title: Text(_sleepLabel(row, full: true)),
                subtitle: Text(
                  [
                    '来源 $source · 设备 ${row.deviceLabel}',
                    if (overlaps.contains(row.localId)) '时段重叠，仅用于核对',
                  ].join('\n'),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    final overlaps = _imported?.overlaps ?? const {};
    final unique = <String, HealthConnectSleepSession>{};
    for (final row in snapshot?.sleep ?? const <HealthConnectSleepSession>[]) {
      unique.putIfAbsent(row.localId, () => row);
    }
    final sleep = unique.values.toList()
      ..sort((a, b) {
        final time = b.startMs.compareTo(a.startMs);
        return time != 0 ? time : a.localId.compareTo(b.localId);
      });
    final primary = sleep.where((r) => !overlaps.containsKey(r.localId));
    final preview = primary.take(14).toList();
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
        if (_status == HealthConnectStatus.available)
          for (final type in ['steps', 'sleep'])
            Builder(
              builder: (context) {
                final sleep = type == 'sleep';
                final granted =
                    (sleep ? _permissions?.sleep : _permissions?.steps) == true;
                return SettingsRow(
                  title: sleep ? '睡眠权限' : '步数权限',
                  icon: sleep ? 'moon' : 'chart',
                  description: sleep
                      ? '授权后自动导入近 7 天睡眠，相同时段只保留一次，本机已隐藏的记录不再导入'
                      : '仅读取近 7 天步数',
                  valueText: granted ? '已授权' : '去授权',
                  onTap: _busy
                      ? null
                      : granted
                      ? _openSettings
                      : () => _refresh(request: type),
                );
              },
            ),
        if (authorized)
          SettingsRow(
            title: _loading ? '正在读取' : '重新读取',
            icon: 'chart',
            description: '读取最近 7 天的睡眠和步数',
            onTap: _busy ? null : _refresh,
          ),
        if (snapshot != null) ...<Widget>[
          if (_permissions?.steps == true)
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
          if (_imported case final imported?)
            SettingsRow(
              title: '本次睡眠同步',
              icon: 'moon',
              description: imported.description,
              showChevron: false,
            ),
          if (_permissions?.sleep == true &&
              snapshot.sleep.isEmpty &&
              _imported?.excluded == 0)
            const SettingsRow(
              title: '设备睡眠',
              icon: 'moon',
              description: '最近 7 天没有睡眠记录，请检查设备同步。',
              showChevron: false,
            ),
          if (_permissions?.sleep == true && sleep.isNotEmpty)
            SettingsRow(
              title: '设备睡眠',
              icon: 'moon',
              description: [
                '已展示 ${preview.length} / ${sleep.length} 段',
                ...preview.map(_sleepLabel),
              ].join('\n'),
              valueText: '查看全部',
              onTap: () => _showSleepSessions(sleep, overlaps.keys.toSet()),
            ),
          if (_permissions?.sleep == true && overlaps.isNotEmpty)
            SettingsRow(
              title: '睡眠时段重叠，待核对',
              icon: 'moon',
              description: [
                '重叠达到较长记录的 90% 时只计一次。优先采用已有记录，新记录选较长的一段，等长时按记录编号选取。',
                for (final row in sleep)
                  if (overlaps[row.localId] case final main?)
                    '${_sleepLabel(row)} · ${row.source} ${row.deviceLabel}\n'
                        '采用 ${main.bedtime}–${main.wakeTime} · ${unique[main.id]?.source ?? '本机已有记录'}',
              ].join('\n'),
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
