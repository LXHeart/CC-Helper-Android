// ============================================================================
// test/agent/notes_egress_test.dart —— 端点指纹与「已说明」记录单测
// （批 9 S7 · AD-024 / §6.3 · **NOTE-AC-14 候选层**）
// ----------------------------------------------------------------------------
// ⚠️ 【候选层】说明的记忆 / 重置 / 换端点细则 = NOTE-AC-14 专业候选（Q6 未
//    逐项批准）；本组测试按候选口径断言实现行为，验收分层登记。
// ============================================================================

import 'package:cc_helper_app/agent/notes_egress.dart';
import 'package:cc_helper_app/chat/notes_egress_prefs.dart';
import 'package:cc_helper_app/settings/settings_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('端点指纹 · 身份口径（不以 key 明文作身份）', () {
    test('同端点同指纹；换服务商 / 基址 / 模型 → 换指纹', () {
      const a = NotesEgressEndpoint(
        providerId: 'minimax',
        baseUrl: 'https://api.minimaxi.com/v1',
        model: 'MiniMax-M3.1-Flash',
      );
      const a2 = NotesEgressEndpoint(
        providerId: 'minimax',
        baseUrl: 'https://api.minimaxi.com/v1',
        model: 'MiniMax-M3.1-Flash',
      );
      const b = NotesEgressEndpoint(
        providerId: 'minimax',
        baseUrl: 'https://api.minimaxi.com/v1',
        model: 'MiniMax-Other',
      );
      const c = NotesEgressEndpoint(
        providerId: 'other',
        baseUrl: 'https://api.other.com/v1',
        model: 'MiniMax-M3.1-Flash',
      );
      const d = NotesEgressEndpoint(
        providerId: 'minimax',
        baseUrl: 'https://custom.example.com/v1',
        model: 'MiniMax-M3.1-Flash',
      );

      expect(a.fingerprint, a2.fingerprint, reason: '同端点 → 同指纹（不重复说明）');
      expect(a.fingerprint, isNot(b.fingerprint), reason: '换模型 → 重新说明');
      expect(a.fingerprint, isNot(c.fingerprint), reason: '换服务商 → 重新说明');
      expect(a.fingerprint, isNot(d.fingerprint), reason: '换自定义端点 → 重新说明');
    });

    test('指纹是 64 位十六进制摘要；label 不含密钥与完整基址查询参数', () {
      const endpoint = NotesEgressEndpoint(
        providerId: 'minimax',
        baseUrl: 'https://api.minimaxi.com/v1',
        model: 'MiniMax-M3.1-Flash',
      );
      expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(endpoint.fingerprint), isTrue);
      expect(endpoint.label.contains('minimaxi.com'), isTrue);
      expect(endpoint.label.contains('sk-'), isFalse);
    });

    test('密钥不影响指纹（指纹输入只有 服务商、基址、协议和模型）', () {
      const endpoint = NotesEgressEndpoint(
        providerId: 'minimax',
        baseUrl: 'https://api.minimaxi.com/v1',
        model: 'M',
      );
      // 指纹不消费 key：构造函数根本没有 key 字段（结构性保证），此处钉死行为。
      expect(
        endpoint.fingerprint,
        fnv1a64Hex(
          '["minimax","https://api.minimaxi.com/v1","chatCompletions","M"]',
        ),
      );
    });
  });

  group('「已说明」记录 · 内存实现', () {
    test('未记录 → isExplained false；记录后 true；同端点幂等', () async {
      final store = MemoryNotesEgressConsentStore();
      expect(await store.isExplained('fp-a'), isFalse);
      await store.markExplained('fp-a');
      await store.markExplained('fp-a');
      expect(await store.isExplained('fp-a'), isTrue);
      expect(await store.explainedCount(), 1);
    });

    test('resetAll 清空（设置页重置后同端点也重新说明）', () async {
      final store = MemoryNotesEgressConsentStore();
      await store.markExplained('fp-a');
      await store.markExplained('fp-b');
      expect(await store.explainedCount(), 2);
      await store.resetAll();
      expect(await store.isExplained('fp-a'), isFalse);
      expect(await store.explainedCount(), 0);
    });
  });

  group('「已说明」记录 · 偏好层实装（骑 SettingsPrefs 抽象口）', () {
    test('记忆 / 重置走轻偏好键；坏数据按「未记录」处理（保守方向）', () async {
      final prefs = MemorySettingsPrefs();
      final store = PrefsNotesEgressConsentStore(prefs);
      expect(await store.isExplained('fp-a'), isFalse);

      await store.markExplained('fp-a');
      // 批 9 S8a：键并回集中表（S7 就近常量 kNotesEgressExplainedKey 已回收）。
      expect(
        prefs.getString(SettingsPrefKeys.notesEgressExplained),
        contains('fp-a'),
      );
      expect(await store.isExplained('fp-a'), isTrue);
      expect(await store.explainedCount(), 1);

      await store.resetAll();
      expect(await store.isExplained('fp-a'), isFalse);

      // 坏数据 → 视为未记录（宁可重新说明，绝不漏说明）。
      await prefs.setString(SettingsPrefKeys.notesEgressExplained, 'not-json');
      expect(await store.isExplained('fp-a'), isFalse);
      await prefs.setString(
        SettingsPrefKeys.notesEgressExplained,
        '{"not":"list"}',
      );
      expect(await store.isExplained('fp-a'), isFalse);
    });

    test('换端点各自记录；重置一处即全部重新说明（候选口径：设置可重置）', () async {
      final prefs = MemorySettingsPrefs();
      final store = PrefsNotesEgressConsentStore(prefs);
      await store.markExplained('fp-a');
      await store.markExplained('fp-b');
      expect(await store.explainedCount(), 2);
      await store.resetAll();
      expect(await store.explainedCount(), 0);
    });
  });

  group('注入段时刻格式', () {
    test('formatStampForContext 输出 月-日 时:分', () {
      final ms = DateTime(2026, 11, 27, 9, 5).millisecondsSinceEpoch;
      expect(formatStampForContext(ms), '11-27 09:05');
    });
  });
}
