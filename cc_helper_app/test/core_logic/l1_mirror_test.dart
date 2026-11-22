// ============================================================================
// test/core_logic/l1_mirror_test.dart —— Dart 镜像断言（软护栏）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.3「双层护栏」第 2 条
//       「Dart 镜像断言（软护栏）：A 类测试中有业务语义的断言在 Dart 侧
//        等价重述（不逐行翻译，按用例意图重写），覆盖金样本外的可读性回归」。
//
// 【与金样本的分工】
//   · 金样本（`test/l1_golden/`）= **逐值**对照原 JS 输出（硬护栏）；
//   · 本文件 = **业务语义**重述（软护栏）——覆盖金样本之外的可读性回归，
//     并把「为什么这条规则存在」写进断言名里（防止后人误删）。
//
// 【口径提醒】
//   · 金样本用例**不覆盖**的分支（如免打扰时段、迁移链、存储三态）在此补齐；
//   · 断言只写**业务结论**，不复制实现细节。
// ============================================================================

import 'package:cc_helper_app/core_logic/alerts/alerts.dart';
import 'package:cc_helper_app/core_logic/core/core.dart';
import 'package:cc_helper_app/core_logic/ledger/ledger.dart';
import 'package:cc_helper_app/core_logic/rule/rule_ledger.dart';
import 'package:cc_helper_app/core_logic/weight/weight.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('core · 到期日三组口径', () {
    test('生产+保质期 / 开封后 / 直填到期日 —— **只对已填组取最早者**', () {
      final eff = coreEffectiveExpiry(<String, dynamic>{
        'prod': '2026-01-01',
        'shelfVal': 6,
        'shelfUnit': 'm',
        'directExpiry': '2026-06-01',
        'openDate': '2026-03-01',
        'openVal': 1,
        'openUnit': 'm',
      });
      expect(eff, isNotNull);
      // 生产 2026-01-01 + 6 月 = 2026-07-01；开封 2026-03-01 + 1 月 = 2026-04-01；
      // 直填 2026-06-01 → **最早者是开封组**。
      expect(coreToIso(eff!['date'] as DateTime?), '2026-04-01');
      expect(eff['source'], 'open', reason: '开封组更早 → 来源标 open');
    });

    test('同日并列时来源优先级 = open > direct > shelf', () {
      final eff = coreEffectiveExpiry(<String, dynamic>{
        'prod': '2026-01-01',
        'shelfVal': 30,
        'shelfUnit': 'd',
        'directExpiry': '2026-01-31',
        'openDate': '2026-01-31',
        'openVal': 0,
        'openUnit': 'm',
      });
      expect(eff, isNotNull);
      expect(coreToIso(eff!['date'] as DateTime?), '2026-01-31');
      expect(eff['source'], 'direct');
    });

    test('非法日历日（如 2026-02-30）被拒 —— 到期日宁可不填也不静默滚成另一天', () {
      expect(coreValidDirectExpiry('2026-02-30'), isNull);
      expect(coreValidDirectExpiry('2024-02-29'), isNotNull);
      expect(coreValidDirectExpiry('1899-12-31'), isNull, reason: '年份下界 1900');
    });

    test('半组（有期限无日期 / 有日期无期限）必须被拒', () {
      expect(
        coreIsHalfGroup(<String, dynamic>{
          'prod': '2026-01-01',
          'shelfVal': 1.5,
        }),
        isTrue,
      );
      expect(
        coreIsHalfGroup(<String, dynamic>{'prod': '', 'shelfVal': 10}),
        isTrue,
      );
      expect(
        coreIsHalfGroup(<String, dynamic>{'prod': '', 'shelfVal': ''}),
        isFalse,
        reason: '两字段皆空 = 惰性记录，合法',
      );
    });
  });

  group('core · 提醒档位与去重位', () {
    test('档位用「区间」判据 —— 剩余天数 ≤ 档位值即视为到达', () {
      expect(coreReachedBuckets(5, 7), contains('T7'));
      expect(
        coreReachedBuckets(5, 7),
        isNot(contains('3')),
        reason: '5 > 3 → 未到 3 天档',
      );
      expect(
        coreReachedBuckets(3, 7),
        contains('3'),
        reason: '3 ≤ 3 → 已到 3 天档',
      );
      expect(coreReachedBuckets(5, 7), isNot(contains('1')), reason: '5 > 1');
      expect(coreReachedBuckets(-1, 7), <String>['E'], reason: '已过期只报 E');
    });

    test('去重位必须按分隔符集合匹配 —— 子串匹配会让 T15 命中 1/3/0', () {
      expect(coreHasBit('T15', '1'), isFalse);
      expect(coreHasBit('T15', '5'), isFalse);
      expect(coreHasBit('T7|3', '3'), isTrue);
    });

    test('置位幂等', () {
      expect(coreAddBit('T7', '3'), 'T7|3');
      expect(coreAddBit('T7|3', '3'), 'T7|3');
      expect(coreAddBit('', 'E'), 'E');
    });
  });

  group('core · 埋点白名单是单一事实源', () {
    test(
      '`voice_result.err` / `ocr_result.err` 的闭集**直接引用** AI_ERROR_KINDS',
      () {
        // ⚠️ 必须是**同一引用**（不是内容相同）→ 否则两份会各自漂。
        expect(
          identical(coreTrackEnums['voice_result.err'], coreAiErrorKinds),
          isTrue,
        );
        expect(
          identical(coreTrackEnums['ocr_result.err'], coreAiErrorKinds),
          isTrue,
        );
      },
    );

    test('白名单**不许**放进识别文本 / 密钥（§12 硬约束）', () {
      for (final ev in <String>['voice_result', 'ocr_result']) {
        for (final bad in <String>['text', 'key', 'raw', 'err_msg']) {
          expect(coreTrackAllowed[ev], isNot(contains(bad)));
        }
        expect(coreTrackAllowed[ev], contains('err'));
      }
    });

    test('闭集里不许有「永远不出现的分类」（死分类）', () {
      const reach = <String, String>{
        'no_key': 'no_key',
        'domain_blocked': 'domain_blocked',
        'network': 'network',
        'no_image': 'no_image',
        'bad_response': 'bad_json',
        'upstream': 'upstream_2013',
        'auth': 'http_401',
        'rate_limit': 'http_429',
        'server': 'http_500',
        'client': 'http_400',
        'unknown': '',
      };
      for (final k in coreAiErrorKinds) {
        expect(reach.containsKey(k), isTrue, reason: '闭集里的「$k」没有对应的错误码');
        expect(coreClassifyAiError(reach[k]), k);
      }
      expect(coreAiErrorKinds.length, reach.length);
    });
  });

  group('core · 语音抽取的「抽到了几个」口径', () {
    test('组合期限整组留空 —— 不许只取首段（到期日静默少算比不录入更糟）', () {
      final parsed = coreParseVoiceText('牛奶 保质期两年三个月');
      expect(parsed['compoundShelf'], isTrue);
      expect(parsed['shelfVal'], '');
      expect(parsed['extracted'], 1, reason: '只抽到「牛奶」这个名字 → 1');
    });

    test('相对日期字段被拒（模型给了「还有 3 天」→ 留空，不猜基准）', () {
      final normalized = coreNormalizeExtracted(<String, dynamic>{
        'name': '纯牛奶',
        'prodDate': '2026-01-01',
        'relative': '还有 3 天',
      });
      expect(normalized['prod'], '');
      expect(normalized['extracted'], 1, reason: '只算名称');
    });

    test('五类判定：`no_field` 与 `not_extracted` 必须分开', () {
      expect(
        coreClassifyVoiceResult(
          <String, dynamic>{'extracted': 0},
          <String>[],
          true,
        ),
        'not_extracted',
      );
      expect(
        coreClassifyVoiceResult(
          <String, dynamic>{'extracted': 2},
          <String>[],
          true,
        ),
        'no_field',
      );
      expect(
        coreClassifyVoiceResult(
          <String, dynamic>{'extracted': 2},
          <String>['name'],
          true,
        ),
        'filled',
      );
      expect(coreClassifyVoiceResult(null, <String>[], false), 'empty');
    });
  });

  group('weight · 换算与口径', () {
    test('磅 → 克四舍五入到克（整数化公式，避免浮点边界抖动）', () {
      expect(weightToGrams(148, 'lb'), 67132);
    });

    test('精度取整 = 四舍五入到 0.1 kg，**只对超过 1 位小数的输入生效**', () {
      expect(weightNormalizeInput('67.55', 'kg')['grams'], 67600);
      final exact = weightNormalizeInput('148', 'lb');
      expect(exact['grams'], 67132, reason: '整数输入不取整');
      expect(exact['rounded'], isFalse);
    });

    test('记录区间 10.0 ~ 500.0 kg，越界报错不静默夹取', () {
      expect(weightNormalizeInput('9.9', 'kg')['ok'], isFalse);
      expect(weightNormalizeInput('500.1', 'kg')['ok'], isFalse);
    });

    test('目标体重**不套记录区间**（60 kg 合法）', () {
      expect(weightValidateTarget(60000)['ok'], isTrue);
      expect(weightValidateTarget(0)['ok'], isFalse);
      expect(weightValidateTarget(600000)['ok'], isFalse);
    });

    test('BMI 分级边界：18.4 / 18.5 / 24.0 / 28.0 各自落在哪一档', () {
      Map<String, dynamic>? bmiOf(double kg) {
        final records = <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'r1',
            'weightG': (kg * 1000).round(),
            'unit': 'kg',
            'date': '2026-11-22',
            'createdAt': 1,
          },
        ];
        return weightBmi(records, 175);
      }

      // 身高 175cm → m² = 3.0625；边界体重取整到 50g。
      expect(bmiOf(56.0)!['band'], 0, reason: 'BMI 18.29 < 18.5');
      expect(bmiOf(56.7)!['band'], 1, reason: 'BMI 18.51 ≥ 18.5');
      expect(bmiOf(73.5)!['band'], 2, reason: 'BMI 24.0 → 24 ≤ BMI < 28');
      expect(bmiOf(85.75)!['band'], 3, reason: 'BMI 28.0 → 28 ≤ BMI < 32');
      expect(bmiOf(98.0)!['band'], 4, reason: 'BMI 32.0 → 最高档');
    });

    test('身高未设 → BMI 整块不显示（不显示占位数值）', () {
      expect(weightBmi(<Map<String, dynamic>>[], null), isNull);
    });
  });

  group('ledger · 金额与分类口径', () {
    test('全程整数分 —— 「0.07」必须是 7 分，不是 7.000000000000001', () {
      expect(ledgerParseAmount('0.07')['fen'], 7);
      expect(ledgerParseAmount('38.5')['fen'], 3850);
      expect(ledgerParseAmount('38.555')['err'], 'amount_format');
      expect(ledgerParseAmount('0')['err'], 'amount_range');
      expect(ledgerParseAmount('10000000')['err'], 'amount_range');
    });

    test('集外分类一律映射到兜底类并置 mapped（宁可落到「其他」，也不写集外分类）', () {
      final norm = ledgerNormalizeCategory('不存在', ledgerTypeExpense);
      expect(norm['id'], 'otherExpense');
      expect(norm['mapped'], isTrue);
      expect(
        ledgerNormalizeCategory('food', ledgerTypeExpense)['mapped'],
        isFalse,
      );
    });

    test('未来日期拒绝记账', () {
      expect(
        ledgerValidateDate('2026-11-23', '2026-11-22')['err'],
        'date_future',
      );
      expect(ledgerValidateDate('2026-11-22', '2026-11-22')['ok'], isTrue);
    });

    test('分类占比合计恰好 100.0（尾差由最大项吸收）', () {
      final entries = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'a',
          'type': 'expense',
          'amountFen': 3333,
          'categoryId': 'food',
          'date': '2026-11-01',
          'createdAt': 1,
        },
        <String, dynamic>{
          'id': 'b',
          'type': 'expense',
          'amountFen': 3333,
          'categoryId': 'transport',
          'date': '2026-11-01',
          'createdAt': 2,
        },
        <String, dynamic>{
          'id': 'c',
          'type': 'expense',
          'amountFen': 3334,
          'categoryId': 'daily',
          'date': '2026-11-01',
          'createdAt': 3,
        },
      ];
      final shares = ledgerCategoryShare(entries, '2026-11');
      final sum = shares.fold<double>(
        0,
        (double acc, Map<String, dynamic> r) => acc + (r['percent'] as double),
      );
      expect(sum, closeTo(100.0, 1e-9));
    });
  });

  group('rule · 规则兜底不猜值', () {
    test('认不出分类 → 归兜底类并如实上报原因', () {
      final r = ruleLedgerFallback('花了 50 买了个东西', '2026-11-22');
      expect(r['categoryId'], 'otherExpense');
      expect(r['categoryMapped'], isTrue);
      expect((r['reasons'] as List), isNotEmpty);
    });

    test('相对日期由客户端按设备本地日期换算（不是模型算）', () {
      expect(ruleLedgerFallback('昨天打车 15', '2026-11-22')['date'], '2026-11-21');
      expect(ruleLedgerFallback('今天吃饭 35', '2026-11-22')['date'], '2026-11-22');
    });

    test('未来日期丢弃留空并给原因（不静默改写成今天）', () {
      final r = ruleLedgerFallback('明天发工资 5000', '2026-11-22');
      expect(r['date'], '');
      expect((r['reasons'] as List).length, greaterThan(0));
    });

    test('中文口语金额：「二十三块五」= 23.5 元', () {
      final amt = ruleLedgerFallbackAmount('二十三块五');
      expect(amt['fen'], 2350);
    });
  });

  group('alerts · 置位与提醒是两件事', () {
    test('静音件照常置位去重位，但不产生提醒', () {
      // ⚠️ **裁定 B（批 4 主理人）· 钉时钟**：夹具 `prod=2026-11-20`+6 天 →
      //   到期 2026-11-26；「只有 T7 一位」仅当剩余天数落在 4~7。真实日历
      //   滚过 2026-11-22 后剩 3 天会多置一位 `3` → 钉到夹具生成日
      //   2026-11-22（剩 4 天），断言恒定（模式同下方案例的 prevNow 注入）。
      final prevNow = coreNow;
      coreNow = () => DateTime(2026, 11, 22, 12, 0);
      try {
        final db = <String, dynamic>{
          'threshold': 7,
          'notify': true,
          'dnd': false,
          'categories': <dynamic>[],
          'items': <dynamic>[
            <String, dynamic>{
              'id': 'i1',
              'cat': 'c_food',
              'prod': '2026-11-20',
              'shelfVal': 6,
              'shelfUnit': 'd',
              'openDate': '',
              'openVal': '',
              'openUnit': 'm',
              'directExpiry': '',
              'ackAt': 1700000000000,
              'handledAt': '',
              'alerted': '',
            },
          ],
        };
        setDB(db);
        final fresh = <CoreRecord>[];
        final changed = alertsPassAlerts(db, fresh);
        expect(changed, isTrue, reason: '档位置位了');
        expect(fresh, isEmpty, reason: '静音件不产生提醒');
        expect((db['items'] as List).first['alerted'], 'T7');
      } finally {
        coreNow = prevNow;
      }
    });

    test('免打扰时段内终局提示**静默挂起** —— 绝不提前写 handledAt', () {
      final db = <String, dynamic>{
        'threshold': 7,
        'notify': true,
        'dnd': true,
        'categories': <dynamic>[],
        'items': <dynamic>[
          <String, dynamic>{
            'id': 'i1',
            'cat': 'c_food',
            'prod': '2026-01-01',
            'shelfVal': 30,
            'shelfUnit': 'd',
            'openDate': '',
            'openVal': '',
            'openUnit': 'm',
            'directExpiry': '',
            'ackAt': 1700000000000,
            'handledAt': '',
            'alerted': '',
          },
        ],
      };
      setDB(db);
      // 注入 23:00（免打扰时段内）。
      final prevNow = coreNow;
      coreNow = () => DateTime(2026, 11, 22, 23, 0);
      try {
        expect(coreInDnd(), isTrue);
        final finals = <CoreRecord>[];
        final changed = alertsPassFinals(db, finals);
        expect(changed, isFalse);
        expect(finals, isEmpty);
        expect(
          (db['items'] as List).first['handledAt'],
          '',
          reason: '免打扰期间绝不提前归档（否则丢掉唯一一次终局提示机会）',
        );
      } finally {
        coreNow = prevNow;
      }
    });
  });
}
