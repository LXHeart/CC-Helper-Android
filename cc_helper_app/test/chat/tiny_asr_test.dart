import 'dart:typed_data';

import 'package:cc_helper_app/ai/tiny_asr.dart';
import 'package:cc_helper_app/chat/local_command.dart';
import 'package:cc_helper_app/chat/reminder_request.dart';
import 'package:cc_helper_app/chat/voice_clean.dart';
import 'package:cc_helper_app/core_logic/rule/chat_rule_engine.dart';
import 'package:cc_helper_app/core_logic/rule/rule_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('TinyASR 的 16 kHz 有符号 PCM 不可错读为 8 kHz 或缺失半个采样', () {
    expect(tinySamples(Uint8List.fromList([0, 128, 0, 0, 0, 64]), 16000), [
      -1,
      0,
      0.5,
    ]);
    expect(() => tinySamples(Uint8List(2), 8000), throwsFormatException);
    expect(() => tinySamples(Uint8List(3), 16000), throwsFormatException);
  });
  for (final (speech, fen) in [
    ('午饭花了32块五。', 3250),
    ('今天买菜花了45块六毛。', 4560),
    ('记一笔咖啡18块八。', 1880),
  ]) {
    test('混合数字听写保留角位 $speech', () {
      final text = cleanVoiceText(speech);
      expect(ruleLedgerFallbackAmount(text)['fen'], fen);
      expect(
        LocalCommand.expenses(
          text,
          const ChatRuleEngine(),
        )!.single.$2['amountFen'],
        fen,
      );
      expect(
        validatePolishedText(
          original: text,
          polished: text.replaceFirst(RegExp(r'块[五六八]毛?'), '块'),
        ),
        isFalse,
      );
    });
  }
  test('金额校正、按笔拆分与其他数词不混淆', () {
    expect(LocalCommand.correction('改成32块五')?.amount, '32.5');
    expect(normalizeMixedCurrency('32块五花肉'), '32块五花肉');
    expect(
      LocalCommand.expenses(
        '午饭32块五，打车20元',
        const ChatRuleEngine(),
      )!.map((r) => r.$2['amountFen']),
      [3250, 2000],
    );
  });
  test('日期跨年、时刻与半点保留原意，改口不直接建提醒', () {
    final now = DateTime(2026, 12, 31, 8);
    expect(
      ReminderRequest.parse('明天上午9点提醒我开会')?.dueAt(now),
      DateTime(2027, 1, 1, 9),
    );
    expect(
      ReminderRequest.parse('后天下午2点半提醒我去医院复查')?.dueAt(now),
      DateTime(2027, 1, 2, 14, 30),
    );
    expect(ReminderRequest.parse('明天下午3点 不对 改成4点半'), isNull);
  });
}
