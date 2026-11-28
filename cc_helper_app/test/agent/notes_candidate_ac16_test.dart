// ============================================================================
// test/agent/notes_candidate_ac16_test.dart —— NOTE-AC-16 候选层补测
// （批 9 S7 · 需求稿 §16.2 / §15.2）
// ----------------------------------------------------------------------------
// ⚠️ 【候选层 NOTE-AC-16】笔记输入数值（显式标题 ≤50、正文非全空白且 ≤5000
//    码点、换行按码点、派生首行不套显式标题规则）是**专业候选**（Q6 未逐项
//    批准）；实现按候选口径落码，验收分层登记，不冒称用户逐项已选。
//
// 【与既有测试的关系】上限主面（5001 拒绝 / 5000 整好 / 51 标题拒绝 / 非 BMP
//   计数 / append 合并超限原文不动）已由 test/agent/commands/commands_test.dart
//   T5 组覆盖；本文件补其未覆盖的子项：
//   · 换行按 1 码点计（多行正文边界）；
//   · 派生首行超 50 不被当非法显式标题（原文完整）；
//   · 显式标题 0（空串）/ 50 边界；
//   · 对话 2000 输入基线不受笔记数值影响（同一份 composer 常量）。
// ============================================================================

import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/tools/notes_tools.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';

import '../support/fake_raw_store.dart';

import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

NotesCommands _commands(FakeRawStore store) {
  final queue = SerialWriteQueue();
  return NotesCommands(NotesStore(rawStore: store, queue: queue));
}

void main() {
  test('【候选层 NOTE-AC-16】换行按 1 码点计（多行正文边界 4998+2 个换行）', () async {
    final store = FakeRawStore();
    final commands = _commands(store);
    // 4998 个「内」+ 2 个换行 = 5000 码点 → 合法；再加 1 码点 → 拒绝。
    final exact = await commands.add(body: '${'内' * 4998}\n\n');
    expect(exact.ok, isTrue, reason: '换行按 1 码点计，合计 5000 = 合法');

    final over = await commands.add(body: '${'内' * 4998}\n\n内');
    expect(over.reason, errNoteBodyTooLong);
    expect(
      store.has('shelf-life-manager-v1_notes'),
      isTrue,
      reason: '第一条已落库；第二条拒绝不影响既有数据',
    );
  });

  test('【候选层 NOTE-AC-16】派生首行超 50 码点不被当非法显式标题（原文完整）', () async {
    final store = FakeRawStore();
    final commands = _commands(store);
    // 首行 60 码点（>50）：派生标题路径不做 50 字拒绝（读侧呈现裁剪归 UI）。
    final body = '${'首' * 60}\n后续正文';
    final outcome = await commands.add(title: null, body: body);
    expect(outcome.ok, isTrue, reason: '派生首行不套显式标题 50 字规则');
    final note =
        (outcome.data! as Map<String, dynamic>)['note'] as Map<String, dynamic>;
    expect(note['title'], isNull, reason: '派生标题不落库');
    expect(note['body'], body, reason: '原文完整（不偷裁）');

    // 读侧派生标题 = 首行整段（60 码点仍在）。
    final view = NotesNoteView(
      id: note['id']! as String,
      title: note['title'] as String?,
      body: note['body']! as String,
      updatedAt: 0,
    );
    expect(view.displayTitle.runes.length, 60);
  });

  test('【候选层 NOTE-AC-16】显式标题 0（空串）= 派生路径；50 码点整好可存', () async {
    final store = FakeRawStore();
    final commands = _commands(store);
    final empty = await commands.add(title: '', body: '正文');
    final emptyNote =
        (empty.data! as Map<String, dynamic>)['note'] as Map<String, dynamic>;
    expect(emptyNote['title'], isNull, reason: '空串标题 = 派生路径');

    final exact = await commands.add(title: '标' * 50, body: '正文');
    expect(exact.ok, isTrue, reason: '50 码点整好 = 合法（≤）');
  });

  test('【候选层 NOTE-AC-16】正文全空白（含纯换行 / 空格）拒绝', () async {
    final store = FakeRawStore();
    final commands = _commands(store);
    expect((await commands.add(body: '\n\n')).reason, errNoteBodyEmpty);
    expect((await commands.add(body: '   \t ')).reason, errNoteBodyEmpty);
    expect(store.has('shelf-life-manager-v1_notes'), isFalse, reason: '拒绝即不落库');
  });

  test('【候选层 NOTE-AC-16】对话 2000 输入基线不变（与笔记数值同一 composer 常量面）', () {
    // 笔记数值候选只管笔记域；对话输入仍是 2000 字上限（CHAT-AC-04 基线）。
    expect(kMaxInputChars, 2000);
    final within = evaluateComposer(text: '内' * 2000, voiceAvailable: false);
    expect(within.canSend, isTrue);
    final over = evaluateComposer(text: '内' * 2001, voiceAvailable: false);
    expect(over.canSend, isFalse, reason: '对话 2000 基线不受批 9 笔记数值影响');
  });
}
