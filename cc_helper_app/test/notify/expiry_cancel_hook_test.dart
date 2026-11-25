// ============================================================================
// test/notify/expiry_cancel_hook_test.dart —— expiry 四工具 → **取消预排钩子**
// ----------------------------------------------------------------------------
// 依据：2026-11-23 批 6 派发简报 §三·1
//       （「在 expiry.update/delete/ack/handle 四工具路径挂**取消预排**最小钩子
//         （物品变更/删除后不得再弹出过期内容）」）
//       + §三·5（expiry 工具取消钩子与自愈对账**共用同一取消口**）
//
// 【覆盖】
//   · update / delete / ack / handle 四条路径**都调**取消钩子（带物品 id）；
//   · 钩子没装 → **静默无害**（工具链不炸）。
// ============================================================================

import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/expiry_tools.dart';
import 'package:cc_helper_app/notify/notify_hooks.dart';
import 'package:flutter_test/flutter_test.dart';

/// 记钩子调用（**测试替身**）。
class _Recorder {
  final List<String> calls = <String>[];
}

/// 造一条物品（**直填到期日**）。
ExpiryRecord _record(String id, String name) {
  final now = DateTime.now();
  final expiry = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';
  return ExpiryRecord(
    id: id,
    name: name,
    categoryId: 'c_food',
    categoryName: '食品',
    directExpiryDate: expiry,
  );
}

/// 工具上下文（**内存仓储**）。
///
/// ⚠️ **D-B8-04**：确认门工具的凭证是**确认单**（`confirmationId`），
///   不是模型可自填的 `args['confirmed']` → 走确认门的那两条用例必须带确认单。
ToolContext _context(ToolServices services, {String? confirmationId}) {
  return ToolContext(
    services: services,
    today: '2026-11-23',
    messageId: 'm1',
    confirmationId: confirmationId,
  );
}

void main() {
  tearDown(uninstallScheduledCancelHook);

  test('expiry.update → 调取消钩子（带物品 id）', () async {
    final recorder = _Recorder();
    installScheduledCancelHook((String itemId) async {
      recorder.calls.add(itemId);
    });
    final services = buildDefaultToolServices();
    await services.expiry.add(_record('E1', '牛奶'));

    final result = await const ExpiryUpdateTool().execute(
      <String, Object>{'id': 'E1', 'name': '纯牛奶'},
      _context(services),
    );

    expect(result.status, ToolStatus.ok);
    expect(recorder.calls, contains('E1'), reason: '物品变更 → 撤掉该物品的准点预排');
  });

  test('expiry.ack → 调取消钩子', () async {
    final recorder = _Recorder();
    installScheduledCancelHook((String itemId) async {
      recorder.calls.add(itemId);
    });
    final services = buildDefaultToolServices();
    await services.expiry.add(_record('E1', '牛奶'));

    final result = await const ExpiryAckTool().execute(
      <String, Object>{'id': 'E1'},
      _context(services),
    );

    expect(result.status, ToolStatus.ok);
    expect(recorder.calls, contains('E1'));
  });

  test('expiry.handle → 调取消钩子', () async {
    final recorder = _Recorder();
    installScheduledCancelHook((String itemId) async {
      recorder.calls.add(itemId);
    });
    final services = buildDefaultToolServices();
    await services.expiry.add(_record('E1', '牛奶'));

    final result = await const ExpiryHandleTool().execute(
      <String, Object>{'id': 'E1'},
      _context(services, confirmationId: 'expiry.handle:E1'),
    );

    expect(result.status, ToolStatus.ok);
    expect(recorder.calls, contains('E1'));
  });

  test('expiry.delete（确认门通过）→ 调取消钩子', () async {
    final recorder = _Recorder();
    installScheduledCancelHook((String itemId) async {
      recorder.calls.add(itemId);
    });
    final services = buildDefaultToolServices();
    await services.expiry.add(_record('E1', '牛奶'));

    final result = await const ExpiryDeleteTool().execute(
      <String, Object>{'id': 'E1'},
      _context(services, confirmationId: 'expiry.delete:E1'),
    );

    expect(result.status, ToolStatus.ok);
    expect(recorder.calls, contains('E1'));
  });

  test('**没装钩子** → 工具链照常（静默无害）', () async {
    final services = buildDefaultToolServices();
    await services.expiry.add(_record('E1', '牛奶'));

    final result = await const ExpiryAckTool().execute(
      <String, Object>{'id': 'E1'},
      _context(services),
    );

    expect(result.status, ToolStatus.ok, reason: '没装钩子不影响工具执行');
  });
}
