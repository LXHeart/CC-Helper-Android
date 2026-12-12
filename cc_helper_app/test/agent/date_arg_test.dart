// ============================================================================
// test/agent/date_arg_test.dart —— 工具层日期 / 时刻客户端解析（PA-1A）
// ----------------------------------------------------------------------------
// 依据：workorders/PA-1A.md 步骤 1–2 与 §4.1（映射表逐行、越界组合、特殊小时、
//       D1 分钟中文范围、D2 半夜 / 凌晨十二点 +1 天、D3 两 = 二、
//       D4 裸中文时刻一律追问、数字形 normalizeTimeArg 回归、组合入口两场景）。
// 待定项 D1–D4 已于 2026-12-11 拍板（工单 §9.1）。
//
// ⚠️ 工单 §4.1 原写「三点 30 分 → 15:30」，与两维表 / D4 冲突（工单与设计
//    :440 已按 D4 回填）。以 D4（用户 2026-12-11 拍板）为准：裸说法（含混用
//    写法）一律解析失败、追问；混用归一化改按带时段词的「下午三点 30 分
//    → 15:30」钉住。
//
// 【覆盖】
//   · `normalizeChineseTimeArg`：两维映射表逐行、午后 / 午夜跨天偏移、
//     越界组合失败、裸时刻失败、分钟后缀（半 / 一刻 / 三刻 / 点 X 分 /
//     点过 X 分 / 中文与阿拉伯混用）、中文数字归一化（两 = 二）、空白容错、
//     尾随内容与非时刻输入失败；
//   · `normalizeTimeArg`：既有数字形行为回归（补零 / 越界 / 「7点」仍 null），
//     并钉住新解析器不重复处理数字形；
//   · `resolveDateTimeArg`：日期 + 时刻统一入口（数字形优先、跨天偏移并入日期、
//     两场景失败回显：①时刻追问回显日期 / ②日期追问回显时刻）、
//     `DateArgUnknown.resolvedTime` 可选回显向后兼容、`resolveDateArg` 不变。
// ============================================================================

import 'package:cc_helper_app/agent/tools/date_arg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 断言「能解析出指定 HH:mm 与跨天偏移」。
  void expectChineseTime(
    Object? raw,
    String hhmm, {
    int dayOffset = 0,
    String? reason,
  }) {
    final label = reason == null ? '' : '$reason：';
    final result = normalizeChineseTimeArg(raw);
    expect(result, isNotNull, reason: '$label应能解析：$raw');
    expect(result!.hhmm, hhmm, reason: '${label}HH:mm 不符：$raw');
    expect(result.dayOffset, dayOffset, reason: '$label跨天偏移不符：$raw');
  }

  // 断言「解析失败 → 上层追问一次，不猜」。
  void expectAsk(Object? raw) {
    expect(normalizeChineseTimeArg(raw), isNull, reason: '应判失败：$raw');
  }

  group('两维映射表逐行', () {
    test('早上 / 上午 + 6–11 → 原值', () {
      expectChineseTime('早上七点', '07:00');
      expectChineseTime('上午七点', '07:00');
      expectChineseTime('上午十点半', '10:30', reason: '映射表原文示例');
      expectChineseTime('上午十一点', '11:00');
    });

    test('中午 + 11、12 → 原值；+ 1、2 → 12 + h', () {
      expectChineseTime('中午十二点', '12:00');
      expectChineseTime('中午十一点', '11:00');
      expectChineseTime('中午一点', '13:00');
      expectChineseTime('中午两点', '14:00');
    });

    test('下午 + 12 → 原值；+ 1–5 → 12 + h', () {
      expectChineseTime('下午十二点', '12:00');
      expectChineseTime('下午一点', '13:00');
      expectChineseTime('下午三点', '15:00');
      expectChineseTime('下午五点', '17:00');
    });

    test('晚上 + 6–11 → 12 + h', () {
      expectChineseTime('晚上六点', '18:00');
      expectChineseTime('晚上七点半', '19:30');
      expectChineseTime('晚上十一点', '23:00');
    });

    test('凌晨 / 半夜 + 1–5 → 原值', () {
      expectChineseTime('凌晨一点', '01:00');
      expectChineseTime('凌晨五点', '05:00');
      expectChineseTime('半夜三点', '03:00');
    });

    test('小时后缀为阿拉伯数字时按同一时段规则换算', () {
      expectChineseTime('下午3点', '15:00');
      expectChineseTime('晚上7点半', '19:30');
    });
  });

  group('分钟后缀（独立于小时维度）', () {
    test('无后缀 → :00', () {
      expectChineseTime('下午三点', '15:00');
      expectChineseTime('早上七点', '07:00');
    });

    test('半 / 一刻 / 三刻', () {
      expectChineseTime('下午三点半', '15:30');
      expectChineseTime('下午三点一刻', '15:15');
      expectChineseTime('下午三点三刻', '15:45');
    });

    test('点 X 分：中文、阿拉伯与混用', () {
      expectChineseTime('下午三点二十分', '15:20');
      expectChineseTime('下午三点十五分', '15:15');
      expectChineseTime('下午三点零五分', '15:05');
      expectChineseTime('下午三点五十九分', '15:59');
      expectChineseTime('下午三点 30 分', '15:30');
      expectChineseTime('下午三点0分', '15:00');
    });

    test('点过 X 分与点 X 分同义', () {
      expectChineseTime('早上九点过十分', '09:10');
      expectChineseTime('下午三点过 5 分', '15:05');
    });

    test('词表外 / 越界分钟 → 失败，不猜', () {
      expectAsk('下午三点二刻');
      expectAsk('下午三点四刻');
      expectAsk('下午三点六十分');
      expectAsk('下午三点100分');
      expectAsk('下午三点半刻');
    });
  });

  group('午夜零点与跨天偏移（B5 / D2）', () {
    test('晚上十二点 → 00:00 且跨天 +1', () {
      expectChineseTime('晚上十二点', '00:00', dayOffset: 1);
      expectChineseTime('晚上十二点半', '00:30', dayOffset: 1);
      expectChineseTime('晚上十二点过十分', '00:10', dayOffset: 1);
    });

    test('凌晨 / 半夜十二点同口径 +1 天（D2）', () {
      expectChineseTime('凌晨十二点', '00:00', dayOffset: 1);
      expectChineseTime('半夜十二点', '00:00', dayOffset: 1);
    });

    test('非十二点的凌晨 / 半夜不跨天', () {
      expectChineseTime('凌晨一点', '01:00');
      expectChineseTime('半夜两点半', '02:30');
    });
  });

  group('中文数字归一化（D3：两 = 二）', () {
    test('凌晨两点 / 两点半', () {
      expectChineseTime('凌晨两点', '02:00');
      expectChineseTime('凌晨两点半', '02:30');
      expectChineseTime('凌晨两点 30 分', '02:30');
    });

    test('两按二参与时段换算', () {
      expectChineseTime('中午两点', '14:00');
      // 晚上只接受 6–11 与 12：两点越界 → 失败。
      expectAsk('晚上两点');
    });
  });

  group('越界组合 → 解析失败，不猜', () {
    test('工单列举组合', () {
      expectAsk('下午六点');
      expectAsk('早上一点');
      expectAsk('凌晨六点');
    });

    test('其余边界组合', () {
      expectAsk('中午三点');
      expectAsk('早上五点');
      expectAsk('早上十二点');
      expectAsk('晚上五点');
      expectAsk('凌晨十一点');
    });
  });

  group('无时段词裸中文时刻 → 一律追问（B1 / B2 / D4）', () {
    test('裸中文时刻', () {
      expectAsk('三点');
      expectAsk('两点半');
      expectAsk('七点二十');
      expectAsk('十二点');
    });

    test('裸混用写法同样追问（D4，用户 2026-12-11 拍板）', () {
      expectAsk('三点 30 分');
    });

    test('裸数字形时刻', () {
      expectAsk('12点');
      expectAsk('7点');
    });
  });

  group('认不出 → 解析失败', () {
    test('空值 / 非时刻内容 / 尾随内容', () {
      expectAsk(null);
      expectAsk('');
      expectAsk('   ');
      expectAsk('下午三点开会');
      expectAsk('今天下午三点');
      expectAsk('下午');
      expectAsk('下午三点？');
      expectAsk(1500);
    });
  });

  group('数字形：normalizeTimeArg 既有行为不变', () {
    test('7:00 / 19:30 原样归一化', () {
      expect(normalizeTimeArg('7:00'), '07:00');
      expect(normalizeTimeArg('19:30'), '19:30');
    });

    test('既有宽容补零与越界返回 null', () {
      expect(normalizeTimeArg('7:0'), '07:00');
      expect(normalizeTimeArg('25:00'), isNull);
      expect(normalizeTimeArg('07:60'), isNull);
    });

    test('「7点」「早上七点」仍不由 normalizeTimeArg 处理', () {
      expect(normalizeTimeArg('7点'), isNull);
      expect(normalizeTimeArg('早上七点'), isNull);
    });

    test('新解析器不重复处理数字形时刻', () {
      expectAsk('7:00');
      expectAsk('19:30');
    });
  });

  group('统一入口 resolveDateTimeArg（步骤 2）', () {
    // 固定「设备今天」，断言的 ISO 不随运行日漂移。
    const today = '2026-12-13';
    DateTimeArgResolution resolve(Object? date, Object? time) =>
        resolveDateTimeArg(date, time, today);

    test('日期 + 中文时刻都解析：明天下午三点 → 次日 + 15:00', () {
      final r = resolve('明天', '下午三点');
      expect(r, isA<DateTimeArgResolved>());
      final v = r as DateTimeArgResolved;
      expect(v.iso, '2026-12-14');
      expect(v.hhmm, '15:00');
      expect(v.dayOffset, 0);
    });

    test('数字形时刻优先走 normalizeTimeArg（含既有宽容补零）', () {
      final a = resolve('明天', '19:30') as DateTimeArgResolved;
      expect(a.iso, '2026-12-14');
      expect(a.hhmm, '19:30');
      final b = resolve('明天', '7:0') as DateTimeArgResolved;
      expect(b.hhmm, '07:00');
      final c = resolve('明天', '7:00') as DateTimeArgResolved;
      expect(c.hhmm, '07:00');
    });

    test('已是真实日期原样放行，时刻照常解析', () {
      final v = resolve('2026-12-20', '下午三点') as DateTimeArgResolved;
      expect(v.iso, '2026-12-20');
      expect(v.hhmm, '15:00');
    });

    test('没给时刻 → 只有日期，hhmm 为 null', () {
      final a = resolve('明天', null) as DateTimeArgResolved;
      expect(a.iso, '2026-12-14');
      expect(a.hhmm, isNull);
      expect(a.dayOffset, 0);
      final b = resolve('明天', '   ') as DateTimeArgResolved;
      expect(b.iso, '2026-12-14');
      expect(b.hhmm, isNull);
    });

    test('日期与时刻都没给 → DateTimeArgAbsent', () {
      expect(resolve(null, null), isA<DateTimeArgAbsent>());
      expect(resolve('', ''), isA<DateTimeArgAbsent>());
    });

    test('午夜零点的跨天偏移并入日期（B5 / D2）', () {
      final a = resolve('明天', '晚上十二点') as DateTimeArgResolved;
      expect(a.iso, '2026-12-15'); // 明天再 +1 天
      expect(a.hhmm, '00:00');
      expect(a.dayOffset, 1);
      final b = resolve('明天', '半夜十二点') as DateTimeArgResolved;
      expect(b.iso, '2026-12-15');
      expect(b.hhmm, '00:00');
      expect(b.dayOffset, 1);
      final c = resolve('明天', '凌晨十二点') as DateTimeArgResolved;
      expect(c.iso, '2026-12-15');
      expect(c.hhmm, '00:00');
      expect(c.dayOffset, 1);
    });

    test('非午夜时刻不偏移日期', () {
      final v = resolve('明天', '晚上七点半') as DateTimeArgResolved;
      expect(v.iso, '2026-12-14');
      expect(v.hhmm, '19:30');
      expect(v.dayOffset, 0);
      final early = resolve('明天', '凌晨一点') as DateTimeArgResolved;
      expect(early.iso, '2026-12-14');
      expect(early.hhmm, '01:00');
      expect(early.dayOffset, 0);
    });

    test('场景①：日期已解析 + 时刻不可解析 → 时刻追问、回显已解析日期', () {
      for (final bad in <Object?>[
        '下午六点', // 越界组合
        '三点', // 无时段词裸中文（D4）
        '12点', // 数字形裸值（B1）
        '25:00', // 数字形越界
        '乱写', // 认不出
      ]) {
        final r = resolve('明天', bad);
        expect(r, isA<DateTimeArgTimeUnknown>(), reason: '应判时刻不可解析：$bad');
        final v = r as DateTimeArgTimeUnknown;
        expect(v.iso, '2026-12-14', reason: '回显已解析日期：$bad');
        expect(v.rawTime, bad.toString().trim(), reason: '原入参复述：$bad');
      }
    });

    test('场景②：日期词表外 + 时刻已解析 → 日期追问回显时刻、不丢（设计 :432）', () {
      final r = resolve('下下周', '下午三点');
      expect(r, isA<DateTimeArgDateUnknown>());
      final v = r as DateTimeArgDateUnknown;
      expect(v.raw, '下下周');
      expect(v.resolvedTime, '15:00');
      expect(v.date.raw, '下下周');
      expect(v.date.resolvedTime, '15:00');
    });

    test('场景②：非真实日期同样回显已解析时刻（数字形）', () {
      final v = resolve('2026-02-30', '19:30') as DateTimeArgDateUnknown;
      expect(v.raw, '2026-02-30');
      expect(v.resolvedTime, '19:30');
      expect(v.dayOffset, 0);
    });

    test('场景②：日期词表外 + 午夜十二点 → 回显 00:00 且保留 +1 天偏移（T6）', () {
      final v = resolve('下下周', '晚上十二点') as DateTimeArgDateUnknown;
      expect(v.raw, '下下周');
      expect(v.resolvedTime, '00:00');
      expect(v.dayOffset, 1, reason: '午夜零点语义是次日，追问回显不能丢');
      expect(v.date.dayOffset, 1);
      // 非午夜时刻不携带偏移。
      final plain = resolve('下下周', '下午三点') as DateTimeArgDateUnknown;
      expect(plain.dayOffset, 0);
    });

    test('日期词表外且没给时刻 / 时刻也解析不出 → 日期追问，无时刻回显', () {
      final a = resolve('下下周', null) as DateTimeArgDateUnknown;
      expect(a.raw, '下下周');
      expect(a.resolvedTime, isNull);
      // 两边都认不出 → 先追问日期（原入参由追问机制保留，下一轮再问时刻）。
      final b = resolve('下下周', '下午六点') as DateTimeArgDateUnknown;
      expect(b.raw, '下下周');
      expect(b.resolvedTime, isNull);
    });

    test('只给时刻没给日期 → 追问日期、回显时刻（既有 U6 口径）', () {
      final a = resolve(null, '下午三点') as DateTimeArgTimeOnly;
      expect(a.hhmm, '15:00');
      expect(a.dayOffset, 0);
      final b = resolve('', '晚上十二点') as DateTimeArgTimeOnly;
      expect(b.hhmm, '00:00');
      expect(b.dayOffset, 1);
    });

    test('只给时刻且解析不出 → 时刻追问，无日期回显', () {
      final v = resolve(null, '下午六点') as DateTimeArgTimeUnknown;
      expect(v.iso, isNull);
      expect(v.rawTime, '下午六点');
    });

    test('DateArgUnknown 可选回显字段向后兼容（构造默认参数）', () {
      const legacy = DateArgUnknown('下下周');
      expect(legacy.raw, '下下周');
      expect(legacy.resolvedTime, isNull);
      expect(legacy.dayOffset, 0, reason: '新增可选字段向后兼容');
      const echoed = DateArgUnknown('下下周', resolvedTime: '15:00');
      expect(echoed.raw, '下下周');
      expect(echoed.resolvedTime, '15:00');
    });

    test('resolveDateArg 既有行为不变（新入口不改日期侧解析）', () {
      final unknown = resolveDateArg('下下周', today);
      expect(unknown, isA<DateArgUnknown>());
      expect((unknown as DateArgUnknown).resolvedTime, isNull);
      final resolved = resolveDateArg('明天', today);
      expect(resolved, isA<DateArgResolved>());
      expect((resolved as DateArgResolved).iso, '2026-12-14');
      expect(resolveDateArg(null, today), isA<DateArgAbsent>());
      expect(resolveDateArg('  ', today), isA<DateArgAbsent>());
    });
  });
}
