import 'dart:async';
import '../local_agent/routing.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/llm_client.dart';
import '../ai/service_check.dart';
import '../chat/chat_controller.dart';
import 'key_store.dart';
import 'settings_controller.dart';

/// 可注入的连接检查口；构造与打开页面均不发请求。
final aiServiceCheckerProvider = Provider<AiServiceChecker>((ref) {
  final checker = AiServiceChecker();
  ref.onDispose(checker.cancel);
  return checker;
});

/// 仅在本次应用会话内保留的检查结果，不含密钥或模型原始响应。
class AiServiceState {
  /// 构造检查状态。
  const AiServiceState({
    this.checking = false,
    this.saving = false,
    this.result,
    this.checkedAt,
  });

  /// 检查请求进行中。
  final bool checking;

  /// 已通过检查，正在落盘；此短阶段不接受重复操作。
  final bool saving;

  /// 当前已保存密钥的最近一次检查结果。
  final AiCheckResult? result;

  /// 检查完成时间；不把上次成功表述成持续在线。
  final DateTime? checkedAt;

  /// 是否有进行中的操作。
  bool get busy => checking || saving;

  /// 根据实际运行故障与显式检查结果生成首页摘要。
  String statusLabel(bool configured, AgentAvailability availability) {
    if (!configured) return '未配置';
    if (result?.isSuccess == false) return '检查未通过';
    if (availability == AgentAvailability.offline) return '网络连接异常';
    if (availability == AgentAvailability.llmDegraded) return '服务暂不可用';
    if (result?.isSuccess == true) return '检查已通过';
    return '待检查';
  }
}

/// 管理检查与密钥替换；失败和取消均不覆盖原配置。
final aiServiceProvider = NotifierProvider<AiServiceController, AiServiceState>(
  AiServiceController.new,
);

/// 页面动作编排，网络协议由 AiServiceChecker 处理。
class AiServiceController extends Notifier<AiServiceState> {
  int _generation = 0;
  bool _committing = false;
  String? _observedKey;

  @override
  AiServiceState build() {
    final checker = ref.read(aiServiceCheckerProvider);
    _observedKey = ref.read(fileKeyStoreProvider).currentKey;
    ref.listen(settingsProvider, (_, next) {
      final key = ref.read(fileKeyStoreProvider).currentKey;
      if (key == _observedKey) return;
      _observedKey = key;
      if (_committing) return;
      cancel();
      state = const AiServiceState();
    });
    ref.onDispose(() {
      _generation++;
      checker.cancel();
    });
    return const AiServiceState();
  }

  bool get _ready {
    final settings = ref.read(settingsProvider).value;
    return settings != null && settings.loadError == null && !settings.busy;
  }

  /// 检查已保存的密钥；不触碰任何业务工具或历史记录。
  Future<void> checkCurrent() async {
    if (state.busy || !_ready || ref.read(aiModeProvider) == AiMode.local) return;
    final key = ref.read(fileKeyStoreProvider).currentKey ?? '';
    final generation = ++_generation;
    final previous = state;
    state = AiServiceState(
      checking: true,
      result: previous.result,
      checkedAt: previous.checkedAt,
    );
    final result = await ref.read(aiServiceCheckerProvider).check(key);
    if (!ref.mounted || generation != _generation) return;
    if (ref.read(fileKeyStoreProvider).currentKey !=
        (key.isEmpty ? null : key)) {
      state = const AiServiceState();
      return;
    }
    state = AiServiceState(result: result, checkedAt: DateTime.now());
    final connectivity = ref.read(connectivityProvider.notifier);
    if (result.isSuccess) {
      connectivity.reportRecovered();
    } else if (result.failure == AiCheckFailure.network ||
        result.failure == AiCheckFailure.timeout) {
      connectivity.reportNetworkFailure();
    } else if (result.failure != AiCheckFailure.noKey) {
      connectivity.reportLlmDegraded();
    }
  }

  /// 候选密钥验证通过后才写入。返回 null 表示保存成功，其余为安全提示。
  Future<String?> checkAndSave(String candidate) async {
    if (ref.read(aiModeProvider) == AiMode.local) return '请先退出纯本地模式。';
    if (state.busy || !_ready) return '正在处理其他设置，请稍后再试。';
    final value = candidate.trim();
    if (value.isEmpty) return '请先输入 API 密钥。';
    final original = ref.read(fileKeyStoreProvider).currentKey;
    final previous = state;
    final generation = ++_generation;
    state = AiServiceState(
      checking: true,
      result: previous.result,
      checkedAt: previous.checkedAt,
    );
    final result = await ref.read(aiServiceCheckerProvider).check(value);
    if (!ref.mounted || generation != _generation) return '检查已取消。';
    if (ref.read(fileKeyStoreProvider).currentKey != original) {
      state = const AiServiceState();
      return '密钥已发生变化，请重新检查。';
    }
    if (!result.isSuccess) {
      state = previous;
      return '${result.message}${original == null ? '' : ' 原密钥仍保留。'}';
    }
    state = AiServiceState(
      saving: true,
      result: previous.result,
      checkedAt: previous.checkedAt,
    );
    _committing = true;
    final saved = await ref.read(settingsProvider.notifier).saveKey(value);
    _committing = false;
    if (!ref.mounted || generation != _generation) return '操作已结束，请查看当前配置。';
    if (!saved) {
      state = previous;
      return original == null
          ? '连接检查通过，但密钥未能保存，请重试。'
          : '连接检查通过，但密钥未能保存。原密钥仍保留，请重试。';
    }
    _observedKey = value;
    state = AiServiceState(result: result, checkedAt: DateTime.now());
    return null;
  }

  /// 用户确认后的移除；落盘失败时保留当前配置与检查记录。
  Future<bool> removeKey() async {
    if (state.busy || !_ready) return false;
    final previous = state;
    state = AiServiceState(
      saving: true,
      result: previous.result,
      checkedAt: previous.checkedAt,
    );
    _committing = true;
    final removed = await ref.read(settingsProvider.notifier).clearKey();
    _committing = false;
    if (!ref.mounted) return false;
    state = removed ? const AiServiceState() : previous;
    return removed;
  }

  /// 退出检查页面或取消编辑时，终止请求并丢弃迟到结果。
  void cancel({bool deferNotification = false}) {
    if (!ref.mounted || !state.checking) return;
    final generation = ++_generation;
    ref.read(aiServiceCheckerProvider).cancel();
    void publish() {
      if (!ref.mounted || generation != _generation) return;
      state = AiServiceState(result: state.result, checkedAt: state.checkedAt);
    }

    // Widget.dispose 期间立即取消请求；延后通知避免在树卸载时触发重建。
    if (deferNotification) {
      scheduleMicrotask(publish);
    } else {
      publish();
    }
  }
}
