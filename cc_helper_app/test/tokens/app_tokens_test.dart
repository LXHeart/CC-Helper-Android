// ============================================================================
// test/tokens/app_tokens_test.dart —— 曜石灵岛令牌契约
// ============================================================================

import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('曜石灵岛计数与关键角色', () {
    test('全量 62 项 = 基础表 50 ＋ 身份色 12', () {
      expect(appTokenLightValues.length, 50);
      expect(appTokenDarkValues.length, 50);
      expect(appTokenBatch9LightValues.length, 12);
      expect(appTokenBatch9DarkValues.length, 12);
      expect(AppTokens.names.length, 62);
    });

    test('页面、消息、品牌、发送与固定深色关键值', () {
      expect(AppTokens.light.color('bg').toARGB32(), 0xFFF3F4F7);
      expect(AppTokens.dark.color('bg').toARGB32(), 0xFF0C0D11);
      expect(AppTokens.light.color('card').toARGB32(), 0xFFFFFFFF);
      expect(AppTokens.dark.color('card').toARGB32(), 0xFF171A22);
      expect(AppTokens.light.color('user').toARGB32(), 0xFF161A24);
      expect(AppTokens.dark.color('user').toARGB32(), 0xFF30384A);
      expect(AppTokens.light.color('on-user').toARGB32(), 0xFFFFFFFF);
      expect(AppTokens.dark.color('on-user').toARGB32(), 0xFFF7F9FF);
      expect(AppTokens.light.color('green').toARGB32(), 0xFF315D4D);
      expect(AppTokens.dark.color('green').toARGB32(), 0xFF91BCA5);
      expect(AppTokens.dark.color('on-green').toARGB32(), 0xFF10261B);
      expect(AppTokens.light.color('mint').toARGB32(), 0xFFE7F2EB);
      expect(AppTokens.light.color('send').toARGB32(), 0xFF1677EF);
      expect(AppTokens.dark.color('send').toARGB32(), 0xFF1677EF);
      expect(AppTokens.light.color('island').toARGB32(), 0xFF12141B);
      expect(AppTokens.dark.color('island').toARGB32(), 0xFF12141B);
      expect(AppTokens.light.color('voice').toARGB32(), 0xFF252B35);
      expect(AppTokens.dark.color('voice').toARGB32(), 0xFFDCE5DF);
      expect(AppTokens.dark.color('on-voice').toARGB32(), 0xFF1A2E22);
    });

    test('迁移键只映射到新角色，不再保留旧方向色', () {
      for (final (String old, String current) in <(String, String)>[
        ('bg-chat', 'bg'),
        ('block2', 'block'),
        ('sw-off', 'block'),
        ('text-2', 'text'),
        ('faint', 'sub'),
        ('blue', 'green'),
        ('blue-d', 'green'),
        ('blue-bg', 'mint'),
        ('cancel-bg', 'danger-bg'),
        ('cancel-fg', 'danger'),
        ('voice-glow-blue', 'voice'),
        ('voice-glow-cyan', 'voice-accent'),
      ]) {
        expect(
          appTokenLightValues[old],
          appTokenLightValues[current],
          reason: 'light $old → $current',
        );
        expect(
          appTokenDarkValues[old],
          appTokenDarkValues[current],
          reason: 'dark $old → $current',
        );
      }
    });

    test('旧方向 B 名称仍明确拒绝', () {
      for (final legacy in <String>[
        'surface',
        'text-sub',
        'primary',
        'tag-bg',
        'band-1',
        'accent-2',
        'shadow-e2',
        'bg-grad',
        'mask-strong',
      ]) {
        expect(appTokenLightValues.containsKey(legacy), isFalse);
      }
      for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
        expect(() => tokens.raw('surface'), throwsArgumentError);
        expect(() => tokens.raw('no-such-token'), throwsArgumentError);
      }
    });
  });

  group('圆角、阴影与面纱', () {
    test('十档圆角与原型一致', () {
      for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
        expect(tokens.radius('r-xs').x, 8);
        expect(tokens.radius('r-tail').x, 5);
        expect(tokens.radius('r-sm').x, 16);
        expect(tokens.radius('r-md').x, 11);
        expect(tokens.radius('r-lg').x, 22);
        expect(tokens.radius('r-xl').x, 20);
        expect(tokens.radius('r-blk').x, 20);
        expect(tokens.radius('r-composer').x, 27);
        expect(tokens.radius('r-scenario').x, 18);
        expect(tokens.radius('r-pill').x, 999);
      }
    });

    test('阴影三级与遮罩值保持整串契约', () {
      expect(AppTokens.light.raw('sh1'), '0 1px 2px rgba(16,24,40,.04)');
      expect(AppTokens.dark.raw('sh2'), '0 8px 28px rgba(0,0,0,.50)');
      expect(AppTokens.dark.raw('sh3'), '0 14px 40px rgba(0,0,0,.60)');
      expect(AppTokens.light.shadow('sh1'), hasLength(1));
      expect(AppTokens.light.mask('mask').a, closeTo(0.42, 1e-9));
      expect(AppTokens.light.mask('veil').a, closeTo(0.76, 1e-9));
    });
  });

  group('字阶与身份色', () {
    test('原型字阶关键档位', () {
      expect(AppFontScale.h1.size, 19);
      expect(AppFontScale.h1.weight, FontWeight.w600);
      expect(AppFontScale.cardTitle.size, 13);
      expect(AppFontScale.body.size, 14);
      expect(AppFontScale.body.lineHeight, 1.75);
      expect(AppFontScale.bodySmall.size, 12);
      expect(AppFontScale.field.size, 13);
      expect(AppFontScale.action.size, 12);
      expect(AppFontScale.h1.letterSpacing, closeTo(-0.03, 1e-9));
      expect(AppFontScale.h1.letterSpacingPx, closeTo(-0.57, 1e-9));
    });

    test('六域身份色 12 项继续冻结', () {
      expect(appTokenBatch9LightValues['accent-4'], '#66658E');
      expect(appTokenBatch9DarkValues['accent-3'], '#9E7DCC');
      expect(appTokenBatch9LightValues['accent-1'], '#3F8265');
      expect(appTokenBatch9DarkValues['accent-7'], '#7FBC38');
      expect(appTokenBatch9LightValues.containsKey('accent-2'), isFalse);
    });
  });
}
