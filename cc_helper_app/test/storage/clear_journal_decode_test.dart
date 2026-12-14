// ============================================================================
// test/storage/clear_journal_decode_test.dart —— 批 7 · F6 `decodeClearJournal`
//                        **逐条守卫的有效覆盖**
// ----------------------------------------------------------------------------
// 依据：docs/development/handoffs/2026-11-24-batch7/DISPATCH-data.md §五.1
//       + cc_helper_app/tool/l1_golden/source/utils/storage.js 的 `decodeJournal`（:587-601）
//       + 三审回传 F6（测试 T-P2-1）：原覆盖**零有效**——唯一那条非法用例
//         在 **parse 步**就失败了（根本没进结构校验）→ 摘掉 `entries` 长度守卫
//         后 67 例仍全绿。
//
// 【本文件的判据】
//   **每一条守卫类**都必须有一个「**可解析、但结构非法**」的用例把它**打红**：
//   · 输入是**合法 JSON**（→ 一定过 parse 关）；
//   · 只违反**一条**守卫 → `decodeClearJournal` 必须返回 null。
//   → 逐条变异（摘掉某条守卫）时，**对应的那条用例**必须变红（变异台账）。
//
// 【守卫清单（与实现逐条对应）】
//   G0  整体不是 Map / 字符串不可解析      → null
//   G1  version ∉ {1, 2, 3, 4, 5, 6, 7, 8, 9}（v1 = 旧 5 槽表 / v2 = 批 9 · 7 槽表 /
//       v3 = 旧 8 槽表 / v4 = P1-1 · 9 槽表 / v5 = P1-2 · 11 槽表 / v6 = P1-4 · 12 槽表 /
//       v7 = PA-2A 前的 13 槽表 / v8 = PA-2A · 14 槽表 / v9 = PA-2B · 15 槽表）→ null
//   G2  kind ≠ "clearAllUndo"             → null
//   G3  operationId 缺失 / 空串 / 非字符串 → null
//   G4  createdAt 缺失 / 非数字 / 非有限   → null
//   G5  entries 不是 List                  → null
//   G6  entries 长度 ≠ 该版本的槽位数       → null
//   G7  某个 entry 不是 Map                → null
//   G8  entry.slot 名不匹配                → null
//   G9  entry.slot **顺序**错位             → null
//   G10 present 不是布尔                    → null
//   G11 present=false 却带 value           → null
//   G12 present=true 却没有 value          → null
//   G13 序列化往返不一致（键形态漂移）      → null
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 5 个槽位（与 `clearSlots` 同序；**故意写死** → 槽位表变了这里会红）。
const List<String> _slotNames = <String>[
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
];

/// 一份**合法**的 entry（present=true）。
Map<String, dynamic> _entry(int index) => <String, dynamic>{
  'slot': _slotNames[index],
  'present': true,
  'value': 'v$index',
};

/// 一份**合法**的 journal（5 槽全 present）。
Map<String, dynamic> _validJournal() => <String, dynamic>{
  'version': 1,
  'kind': 'clearAllUndo',
  'operationId': 'clear-test-op-1',
  'createdAt': 1700000000000,
  'entries': <Map<String, dynamic>>[
    for (var i = 0; i < _slotNames.length; i++) _entry(i),
  ],
};

/// 一份**合法的 v2 journal**（批 9 · 7 槽全 present；槽名与 `clearSlots` 同序）。
Map<String, dynamic> _v2Journal() => <String, dynamic>{
  'version': 2,
  'kind': 'clearAllUndo',
  'operationId': 'clear-test-op-v2',
  'createdAt': 1700000000000,
  'entries': <Map<String, dynamic>>[
    for (var i = 0; i < _slotNamesV2.length; i++)
      <String, dynamic>{
        'slot': _slotNamesV2[i],
        'present': true,
        'value': 'v$i',
      },
  ],
};

/// 一份**合法的 v3 journal**（旧 8 槽全 present；槽名与旧 `clearSlots` 同序）。
Map<String, dynamic> _v3Journal() => <String, dynamic>{
  'version': 3,
  'kind': 'clearAllUndo',
  'operationId': 'clear-test-op-v3',
  'createdAt': 1700000000000,
  'entries': <Map<String, dynamic>>[
    for (var i = 0; i < _slotNamesV3.length; i++)
      <String, dynamic>{
        'slot': _slotNamesV3[i],
        'present': true,
        'value': 'v$i',
      },
  ],
};

/// 旧 8 槽表（v3 冻结；**故意写死** → 冻结表变了这里会红）。
const List<String> _slotNamesV3 = <String>[
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
  'notes',
  'habits',
  'personalMemory',
];

/// 当前 7 槽表（与 `clearSlots` 同序；**故意写死** → 槽位表变了这里会红）。
const List<String> _slotNamesV2 = <String>[
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
  'notes',
  'habits',
];

/// 一份**合法的 v4 journal**（旧 9 槽：v3 + schedule）。
Map<String, dynamic> _v4Journal() => <String, dynamic>{
  'version': 4,
  'kind': 'clearAllUndo',
  'operationId': 'clear-test-op-v4',
  'createdAt': 1700000000000,
  'entries': <Map<String, dynamic>>[
    for (var i = 0; i < _slotNamesV4.length; i++)
      <String, dynamic>{
        'slot': _slotNamesV4[i],
        'present': true,
        'value': 'v$i',
      },
  ],
};

/// 旧 9 槽表（v4；**故意写死** → 兼容口径变了这里会红）。
const List<String> _slotNamesV4 = <String>[
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
  'notes',
  'habits',
  'personalMemory',
  'schedule',
];

/// 一份**合法的 v5 journal**（当前 11 槽：v4 + preferences + weeklySummaries）。
Map<String, dynamic> _v5Journal() => <String, dynamic>{
  'version': 5,
  'kind': 'clearAllUndo',
  'operationId': 'clear-test-op-v5',
  'createdAt': 1700000000000,
  'entries': <Map<String, dynamic>>[
    for (var i = 0; i < _slotNamesV5.length; i++)
      <String, dynamic>{
        'slot': _slotNamesV5[i],
        'present': true,
        'value': 'v$i',
      },
  ],
};

/// 当前 11 槽表（v5；**故意写死** → 槽位表变了这里会红）。
const List<String> _slotNamesV5 = <String>[
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
  'notes',
  'habits',
  'personalMemory',
  'schedule',
  'preferences',
  'weeklySummaries',
];

/// 一份**合法的 v6 journal**（当前 12 槽：v5 + sleep）。
Map<String, dynamic> _v6Journal() => <String, dynamic>{
  'version': 6,
  'kind': 'clearAllUndo',
  'operationId': 'clear-test-op-v6',
  'createdAt': 1700000000000,
  'entries': <Map<String, dynamic>>[
    for (var i = 0; i < _slotNamesV6.length; i++)
      <String, dynamic>{
        'slot': _slotNamesV6[i],
        'present': true,
        'value': 'v$i',
      },
  ],
};

/// 当前 12 槽表（v6；**故意写死** → 槽位表变了这里会红）。
const List<String> _slotNamesV6 = <String>[
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
  'notes',
  'habits',
  'sleep',
  'personalMemory',
  'schedule',
  'preferences',
  'weeklySummaries',
];

/// 一份**合法的 v8 journal**（14 槽；PA-2A 冻结的那张表）。
Map<String, dynamic> _v8Journal() => <String, dynamic>{
  'version': 8,
  'kind': 'clearAllUndo',
  'operationId': 'clear-test-op-v8',
  'createdAt': 1700000000000,
  'entries': <Map<String, dynamic>>[
    for (var i = 0; i < _slotNamesV8.length; i++)
      <String, dynamic>{
        'slot': _slotNamesV8[i],
        'present': true,
        'value': 'v$i',
      },
  ],
};

/// 14 槽表（v8 冻结：PA-2A 时的槽位；**故意写死** → 冻结表变了这里会红）。
const List<String> _slotNamesV8 = <String>[
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
  'notes',
  'habits',
  'sleep',
  'personalMemory',
  'schedule',
  'preferences',
  'weeklySummaries',
  'ledgerBudget',
  'dailyPlan',
];

/// 一份**合法的 v9 journal**（当前 15 槽：v8 + scheduledTasks）。
Map<String, dynamic> _v9Journal() => <String, dynamic>{
  'version': 9,
  'kind': 'clearAllUndo',
  'operationId': 'clear-test-op-v9',
  'createdAt': 1700000000000,
  'entries': <Map<String, dynamic>>[
    for (var i = 0; i < _slotNamesV9.length; i++)
      <String, dynamic>{
        'slot': _slotNamesV9[i],
        'present': true,
        'value': 'v$i',
      },
  ],
};

/// 当前 15 槽表（v9；**故意写死** → 槽位表变了这里会红）。
const List<String> _slotNamesV9 = <String>[
  'main',
  'prefs',
  'aiKey',
  'todo',
  'corrupted',
  'notes',
  'habits',
  'sleep',
  'personalMemory',
  'schedule',
  'preferences',
  'weeklySummaries',
  'ledgerBudget',
  'dailyPlan',
  'scheduledTasks',
];

/// 造一份「只违反一条守卫」的 journal。
Map<String, dynamic> _journalWith(void Function(Map<String, dynamic>) mutate) {
  final journal = _validJournal();
  mutate(journal);
  return journal;
}

void main() {
  group('合法 journal → 认下来', () {
    test('结构完全合法 → 非 null（且字段原样保留）', () {
      final decoded = StorageService.decodeClearJournal(
        jsonEncode(_validJournal()),
      );
      expect(decoded, isNotNull);
      expect(decoded!['version'], 1);
      expect(decoded['kind'], 'clearAllUndo');
      expect(decoded['operationId'], 'clear-test-op-1');
      expect((decoded['entries']! as List<dynamic>).length, 5);
    });

    test('直接给 Map（不是 JSON 串）也认', () {
      final decoded = StorageService.decodeClearJournal(_validJournal());
      expect(decoded, isNotNull);
    });
  });

  group('G0 整体形状 / 可解析性', () {
    test('字符串不是合法 JSON → null', () {
      expect(StorageService.decodeClearJournal('{ 这不是 JSON'), isNull);
    });

    test('整体不是 Map（是个数组）→ null', () {
      expect(
        StorageService.decodeClearJournal(jsonEncode(<dynamic>[1, 2])),
        isNull,
      );
    });

    test('整体是 null → null', () {
      expect(StorageService.decodeClearJournal(null), isNull);
    });
  });

  group('G1 version', () {
    test('version = 99（当前之上）→ null（当前只认识 v1–v9）', () {
      final j = _journalWith((Map<String, dynamic> m) => m['version'] = 99);
      expect(
        StorageService.decodeClearJournal(jsonEncode(j)),
        isNull,
        reason: '**不认识的版本**一律拒绝',
      );
    });

    test('version = 99 且 entries 正好是当前槽位数（15 条）→ null', () {
      // ⚠️ 槽位数与当前表一致 → 唯一挡得住的就是**版本守卫**本身。
      final j = _v9Journal();
      j['version'] = 99;
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('version = 4（旧版）但 entries 还是 **5 槽** → null（版本与槽位数必须配对）', () {
      final j = _journalWith((Map<String, dynamic> m) => m['version'] = 4);
      expect(
        StorageService.decodeClearJournal(jsonEncode(j)),
        isNull,
        reason: 'v4 要求 9 槽（main/prefs/aiKey/todo/corrupted/notes/habits/sleep/personalMemory）',
      );
    });

    test('version = 3（旧版）配 8 槽 → 仍认（在途 v3 journal 跨升级可解码）', () {
      final j = _v3Journal();
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNotNull);
    });

    test('version = 3 但 entries 还是 **5 槽** → null（版本与槽位数必须配对）', () {
      final j = _journalWith((Map<String, dynamic> m) => m['version'] = 3);
      expect(
        StorageService.decodeClearJournal(jsonEncode(j)),
        isNull,
        reason: 'v3 要求 8 槽（main/prefs/aiKey/todo/corrupted/notes/habits/personalMemory）',
      );
    });

    test('version = 2 但 entries 还是 **5 槽** → null（版本与槽位数必须配对）', () {
      final j = _journalWith((Map<String, dynamic> m) => m['version'] = 2);
      expect(
        StorageService.decodeClearJournal(jsonEncode(j)),
        isNull,
        reason: 'v2 要求 7 槽（main/prefs/aiKey/todo/corrupted/notes/habits）',
      );
    });

    test('version = 2.0（double）→ null（**类型也要对**：必须是 int）', () {
      final j = _journalWith((Map<String, dynamic> m) => m['version'] = 2.0);
      expect(StorageService.decodeClearJournal(j), isNull);
    });

    test('version 缺失 → null', () {
      final j = _journalWith((Map<String, dynamic> m) => m.remove('version'));
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('version = "1"（字符串）→ null（**类型也要对**）', () {
      final j = _journalWith((Map<String, dynamic> m) => m['version'] = '1');
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });
  });

  group('G2 kind', () {
    test('kind 写错 → null', () {
      final j = _journalWith(
        (Map<String, dynamic> m) => m['kind'] = 'clearAllUndoV2',
      );
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('kind 缺失 → null', () {
      final j = _journalWith((Map<String, dynamic> m) => m.remove('kind'));
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });
  });

  group('G3 operationId', () {
    test('operationId 缺失 → null', () {
      final j = _journalWith(
        (Map<String, dynamic> m) => m.remove('operationId'),
      );
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('operationId 为空串 → null', () {
      final j = _journalWith((Map<String, dynamic> m) => m['operationId'] = '');
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('operationId 不是字符串（数字）→ null', () {
      final j = _journalWith((Map<String, dynamic> m) => m['operationId'] = 42);
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });
  });

  group('G4 createdAt', () {
    test('createdAt 缺失 → null', () {
      final j = _journalWith((Map<String, dynamic> m) => m.remove('createdAt'));
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('createdAt 不是数字（字符串）→ null', () {
      final j = _journalWith(
        (Map<String, dynamic> m) => m['createdAt'] = '1700000000000',
      );
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('createdAt = NaN（JSON 不可编码）→ null', () {
      final j = _journalWith(
        (Map<String, dynamic> m) => m['createdAt'] = double.nan,
      );
      // ⚠️ NaN 过不了 JSON 编码 → 往返校验那一步就炸 → 结果必须是 null。
      expect(StorageService.decodeClearJournal(j), isNull);
    });
  });

  group('G5/G6 entries 的形状与长度', () {
    test('entries 不是 List → null', () {
      final j = _journalWith((Map<String, dynamic> m) => m['entries'] = 'nope');
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('entries 缺失 → null', () {
      final j = _journalWith((Map<String, dynamic> m) => m.remove('entries'));
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('entries 少一个槽（4 个）→ null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        m['entries'] = (m['entries']! as List<dynamic>).sublist(0, 4);
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('entries 多一个槽（6 个）→ null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        list.add(_entry(0));
        m['entries'] = list;
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('批 9 · **v2 journal（7 槽）→ 合法**（含 notes / habits 两个新槽）', () {
      final j = _v2Journal();
      final decoded = StorageService.decodeClearJournal(jsonEncode(j));
      expect(decoded, isNotNull);
      expect(decoded!['version'], 2);
      expect((decoded['entries']! as List<dynamic>).length, 7);
    });

    test('P1-2 · **v3 journal（8 槽）→ 合法**（在途清空跨升级不丢数据）', () {
      final j = _v3Journal();
      final decoded = StorageService.decodeClearJournal(jsonEncode(j));
      expect(decoded, isNotNull);
      expect(decoded!['version'], 3);
      expect((decoded['entries']! as List<dynamic>).length, 8);
    });

    test('P1-1 · **v4 journal（9 槽）→ 合法**（含 schedule）', () {
      final j = _v4Journal();
      final decoded = StorageService.decodeClearJournal(jsonEncode(j));
      expect(decoded, isNotNull);
      expect(decoded!['version'], 4);
      expect((decoded['entries']! as List<dynamic>).length, 9);
    });

    test('P1-2 · **v5 journal（11 槽）→ 合法**（含 preferences / weeklySummaries）',
        () {
      final j = _v5Journal();
      final decoded = StorageService.decodeClearJournal(jsonEncode(j));
      expect(decoded, isNotNull);
      expect(decoded!['version'], 5);
      expect((decoded['entries']! as List<dynamic>).length, 11);
    });

    test('P1-4 · **v6 journal（12 槽）→ 合法**（含 sleep）', () {
      final j = _v6Journal();
      final decoded = StorageService.decodeClearJournal(jsonEncode(j));
      expect(decoded, isNotNull);
      expect(decoded!['version'], 6);
      expect((decoded['entries']! as List<dynamic>).length, 12);
    });

    test('PA-2A · **v8 journal（14 槽）→ 合法**（含 dailyPlan）', () {
      final j = _v8Journal();
      final decoded = StorageService.decodeClearJournal(jsonEncode(j));
      expect(decoded, isNotNull, reason: '在途 v8 journal 跨升级仍可解码');
      expect(decoded!['version'], 8);
      expect((decoded['entries']! as List<dynamic>).length, 14);
    });

    test('PA-2B · **v9 journal（15 槽）→ 合法**（含 scheduledTasks）', () {
      final j = _v9Journal();
      final decoded = StorageService.decodeClearJournal(jsonEncode(j));
      expect(decoded, isNotNull);
      expect(decoded!['version'], 9);
      final entries = decoded['entries']! as List<dynamic>;
      expect(entries, hasLength(15));
      expect((entries.last as Map<String, dynamic>)['slot'], 'scheduledTasks');
    });

    test('PA-2B · v9 entries 少一个槽（14 个）→ null', () {
      final j = _v9Journal();
      j['entries'] = (j['entries']! as List<dynamic>).sublist(0, 14);
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('PA-2B · v9 末槽名写错（scheduledTasks → scheduled_tasks）→ null', () {
      final j = _v9Journal();
      final list = j['entries']! as List<dynamic>;
      (list[14] as Map<String, dynamic>)['slot'] = 'scheduled_tasks';
      expect(
        StorageService.decodeClearJournal(jsonEncode(j)),
        isNull,
        reason: '槽位名是驼峰（命名口径），蛇形不算同一个槽',
      );
    });

    test('P1-2 · v3 entries 少一个槽（7 个）→ null', () {
      final j = _v3Journal();
      j['entries'] = (j['entries']! as List<dynamic>).sublist(0, 7);
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('批 9 · v2 entries 少一个槽（6 个）→ null', () {
      final j = _v2Journal();
      j['entries'] = (j['entries']! as List<dynamic>).sublist(0, 6);
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('批 9 · v2 新槽名写错（notes → notess）→ null', () {
      final j = _v2Journal();
      final list = j['entries']! as List<dynamic>;
      (list[5] as Map<String, dynamic>)['slot'] = 'notess';
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('批 9 · v2 新槽**顺序**错位（notes 与 habits 对调）→ null', () {
      final j = _v2Journal();
      final list = j['entries']! as List<dynamic>;
      final a = list[5];
      final b = list[6];
      list[5] = b;
      list[6] = a;
      expect(
        StorageService.decodeClearJournal(jsonEncode(j)),
        isNull,
        reason: '槽位顺序受约束（journal 的 entries 顺序 = 槽位表顺序）',
      );
    });
  });

  group('G7 逐条 entry 的形状', () {
    test('某个 entry 不是 Map → null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        list[2] = 'not-a-map';
        m['entries'] = list;
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });
  });

  group('G8/G9 entry.slot 的名与序', () {
    test('slot 名写错（main → mains）→ null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        (list[0] as Map<String, dynamic>)['slot'] = 'mains';
        m['entries'] = list;
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('slot **顺序**错位（main 与 prefs 对调）→ null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        final a = list[0] as Map<String, dynamic>;
        final b = list[1] as Map<String, dynamic>;
        list[0] = b;
        list[1] = a;
        m['entries'] = list;
      });
      expect(
        StorageService.decodeClearJournal(jsonEncode(j)),
        isNull,
        reason: '槽位**顺序**也受约束（journal 的 entries 顺序 = 槽位表顺序）',
      );
    });
  });

  group('G10 present 的类型', () {
    test('present 是字符串 "true" → null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        (list[1] as Map<String, dynamic>)['present'] = 'true';
        m['entries'] = list;
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('present 缺失 → null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        (list[1] as Map<String, dynamic>).remove('present');
        m['entries'] = list;
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });
  });

  group('G11/G12 present 与 value 的一致性', () {
    test('present=false 却带 value → null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        final e = list[1] as Map<String, dynamic>;
        e['present'] = false;
        e['value'] = 'ghost';
        m['entries'] = list;
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('present=true 却没有 value → null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        (list[1] as Map<String, dynamic>).remove('value');
        m['entries'] = list;
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNull);
    });

    test('present=false 且没有 value → **合法**（该槽本来就不在盘上）', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        final e = list[1] as Map<String, dynamic>;
        e['present'] = false;
        e.remove('value');
        m['entries'] = list;
      });
      expect(StorageService.decodeClearJournal(jsonEncode(j)), isNotNull);
    });
  });

  group('G13 序列化往返一致', () {
    test('值里带 int 键的 Map → 编码后键变字符串 → 往返不一致 → null', () {
      final j = _journalWith((Map<String, dynamic> m) {
        final list = <dynamic>[...(m['entries']! as List<dynamic>)];
        (list[0] as Map<String, dynamic>)['value'] = <Object?, Object?>{1: 'x'};
        m['entries'] = list;
      });
      expect(
        StorageService.decodeClearJournal(j),
        isNull,
        reason: '**往返不一致**的 journal 不可用（还原会写出别的东西）',
      );
    });
  });
}
