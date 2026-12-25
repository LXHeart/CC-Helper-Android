import 'dart:convert';

import 'package:cc_helper_app/agent/tool_policy.dart';
import 'package:cc_helper_app/agent/tool_registry.dart';
import 'package:cc_helper_app/agent/tools/tool_registry_impl.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_raw_store.dart';

void main() {
  final tools = buildDefaultToolRegistry();
  test('所有已注册写操作均明确授权，未知破坏性动作拒绝执行', () {
    for (final spec in tools.tools) {
      final risk = ToolPolicy.risk(spec, {});
      expect(risk, isNotNull, reason: spec.id);
      expect(risk == ToolRisk.destructive, spec.needsConfirm, reason: spec.id);
      if (spec.isWrite) expect(risk, isNot(ToolRisk.read), reason: spec.id);
    }
    final kit = tools.byId('kit.life')!;
    expect(ToolPolicy.risk(kit, {'action': 'delete'}), isNull);
    expect(ToolPolicy.action(kit, {'action': 'private text'}), 'query');
  });
  test('操作记录只存枚举与时间，按 30 天和 2000 条裁剪，导出排除', () async {
    final raw = FakeRawStore();
    final queue = SerialWriteQueue();
    final service = StorageService(
      rawStore: raw,
      queue: queue,
      todoStore: TodoStore(rawStore: raw, queue: queue),
    );
    setDB(null);
    addTearDown(() => setDB(null));
    await service.load();
    final log = ToolActivityStore(service);
    final spec = tools.byId('ledger.delete')!;
    final action = ToolPolicy.action(spec, {'note': 'private text'});
    await log.record(spec, action, ToolStatus.ok, true);
    final row = (await log.list()).single;
    expect(row, {
      'time': isA<int>(),
      'tool': 'ledger.delete',
      'action': 'delete',
      'status': 'ok',
      'confirmed': true,
    });
    const key = 'cc.ai.activity.v1';
    raw.seed(
      key,
      jsonEncode([
        {'time': 1},
        ...List.filled(2001, row),
      ]),
    );
    final rows = await log.list();
    expect(rows, hasLength(2000));
    expect(rows.first, row);
    final exported = await service.exportBackup();
    expect(exported.ok, isTrue);
    expect(exported.json, isNot(contains('ledger.delete')));
  });
}
