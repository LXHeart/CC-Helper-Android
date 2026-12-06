// ============================================================================
// test/tokens/app_tokens_direction_c_test.dart —— 方向 C 令牌契约
// ----------------------------------------------------------------------------
// 依据：docs/android/design/android-design-tokens.md（2026-12-06-c-2）§0.2 / §2 / §3 /
//       §4 / §6 / §9 + AD-046。
// 钉住四件事：① 51 项计数与 C 词汇关键值；② 圆角 / 阴影 / 遮罩新档；
// ③ 旧名明确拒绝（页面迁移完成后删除别名桥）；④ 字阶 C6 重排与身份色冻结。
// ============================================================================

import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('方向 C 计数与关键值（真源 §0.2 / §2）', () {
    test('全量 51 项 = 基础表 39 ＋ 身份色 12', () {
      expect(appTokenLightValues.length, 39);
      expect(appTokenDarkValues.length, 39);
      expect(appTokenBatch9LightValues.length, 12);
      expect(appTokenBatch9DarkValues.length, 12);
      expect(AppTokens.names.length, 51);
    });

    test('C1/C3 底色阶与主色关键值（浅 / 深）', () {
      expect(AppTokens.light.color('bg').toARGB32(), 0xFFF5F6F8);
      expect(AppTokens.dark.color('bg').toARGB32(), 0xFF0E0F12);
      expect(AppTokens.light.color('bg-chat').toARGB32(), 0xFFFFFFFF);
      expect(AppTokens.light.color('card').toARGB32(), 0xFFFFFFFF);
      expect(AppTokens.dark.color('card').toARGB32(), 0xFF1A1C20);
      expect(AppTokens.light.color('block').toARGB32(), 0xFFF3F4F6);
      // C3：主色两主题同值。
      expect(AppTokens.light.color('blue').toARGB32(), 0xFF2563EB);
      expect(AppTokens.dark.color('blue').toARGB32(), 0xFF2563EB);
      expect(AppTokens.dark.color('blue-d').toARGB32(), 0xFF9DBBFF);
    });

    test('取消态 / 关态轨 / 面纱等新增槽位入真源（含深色推导标注）', () {
      expect(AppTokens.light.color('cancel-bg').toARGB32(), 0xFFFFE7E5);
      expect(AppTokens.dark.color('cancel-bg').toARGB32(), 0xFF3A1E20);
      expect(AppTokens.light.color('cancel-fg').toARGB32(), 0xFFC62828);
      expect(AppTokens.dark.color('cancel-fg').toARGB32(), 0xFFFF7A7E);
      expect(AppTokens.light.color('sw-off').toARGB32(), 0xFFD9DCE2);
      expect(AppTokens.dark.color('sw-off').toARGB32(), 0xFF3A3E46);
      expect(AppTokens.light.mask('veil').a, closeTo(0.76, 1e-9));
      expect(AppTokens.dark.mask('veil').a, closeTo(0.78, 1e-9));
    });

    test('B 词汇不在 C 表内（改名 / 删除后的旧名不再占位）', () {
      for (final legacy in <String>[
        'surface',
        'text-sub',
        'primary',
        'tag-bg',
        'band-1',
        'accent-2',
        'accent-planned',
        'shadow-e2',
        'bg-grad',
        'mask-strong',
      ]) {
        expect(
          appTokenLightValues.containsKey(legacy),
          isFalse,
          reason: '旧名 $legacy 不在 C 值表内且不可再经别名桥读取',
        );
      }
    });
  });

  group('圆角 / 阴影 / 遮罩新档（真源 §4）', () {
    test('圆角九档按 C5 改值', () {
      for (final tokens in <AppTokenSet>[AppTokens.light, AppTokens.dark]) {
        expect(tokens.radius('r-xs').x, 8);
        expect(tokens.radius('r-sm').x, 16, reason: '内部块 16');
        expect(tokens.radius('r-md').x, 14, reason: '输入框 14');
        expect(tokens.radius('r-lg').x, 26, reason: '弹层 26');
        expect(tokens.radius('r-xl').x, 22, reason: '卡片 22（反转 B 的 28）');
        expect(tokens.radius('r-blk').x, 20, reason: '消息块 20（新档）');
        expect(tokens.radius('r-composer').x, 30, reason: '输入胶囊 30（新档）');
        expect(tokens.radius('r-scenario').x, 18, reason: '场景例句卡 18');
        expect(tokens.radius('r-pill').x, 999);
      }
    });

    test('阴影收敛为三级 sh1/sh2/sh3（整串，替换须整串匹配）', () {
      expect(AppTokens.light.raw('sh1'), '0 1px 2px rgba(16,24,40,.04)');
      expect(AppTokens.light.raw('sh2'), '0 8px 28px rgba(16,24,40,.10)');
      expect(AppTokens.dark.raw('sh3'), '0 14px 40px rgba(0,0,0,.60)');
      expect(AppTokens.light.shadow('sh1'), hasLength(1));
      expect(AppTokens.light.shadow('sh2').first.blurRadius, 28);
    });
  });

  group('页面迁移收口后拒绝旧名', () {
    test('所有已退役旧名在浅深主题均抛错，避免静默错配身份色', () {
      const legacyNames = <String>[
        'bg2',
        'surface',
        'surface-2',
        'surface-sunken',
        'surface-note',
        'text-sub',
        'text-disabled',
        'hint',
        'label-bg',
        'label-fg',
        'primary',
        'primary-deep',
        'tag-bg',
        'danger-deep',
        'line-2',
        'line-input',
        'line-check',
        'line-btn',
        'line-mark',
        'line-danger',
        'line-warn',
        'line-disabled',
        'line-mark-warn',
        'track-bg',
        'chart-art',
        'accent-2',
        'accent-bg-2',
        'accent-planned',
        'accent-planned-bg',
        'band-1',
        'band-2',
        'band-3',
        'band-4',
        'band-5',
        'mask-strong',
        'shadow-e1',
        'shadow-e2',
        'shadow-e3',
        'shadow-e4',
        'shadow-seg',
        'shadow-card-legacy',
        'shadow-fab',
        'shadow-float',
        'bg-grad',
        'primary-grad',
        'no-such-token',
      ];
      for (final tokens in [AppTokens.light, AppTokens.dark]) {
        for (final name in legacyNames) {
          expect(
            () => tokens.raw(name),
            throwsArgumentError,
            reason: '${tokens.id}: $name',
          );
        }
      }
    });
  });

  group('字阶 C6 重排（真源 §6）', () {
    test('页面标题 18/600、对象标题 24/700、行标题 17/500（新增档）', () {
      expect(AppFontScale.h1.size, 18);
      expect(AppFontScale.h1.weight, FontWeight.w600);
      expect(AppFontScale.h3.size, 24);
      expect(AppFontScale.h3.weight, FontWeight.w700);
      expect(AppFontScale.rowTitle.size, 17);
      expect(AppFontScale.rowTitle.weight, FontWeight.w500);
    });

    test('正文 17/1.65、胶囊 13/500、大数字收进 26–32 区间', () {
      expect(AppFontScale.body.size, 17);
      expect(AppFontScale.body.lineHeight, 1.65);
      expect(AppFontScale.bodySmall.size, 14);
      expect(AppFontScale.micro.size, 13);
      expect(AppFontScale.micro.weight, FontWeight.w500);
      expect(AppFontScale.num.size, 26);
      expect(AppFontScale.numLarge.size, 32);
      expect(AppFontScale.action.size, 13);
      expect(AppFontScale.action.weight, FontWeight.w600);
    });
  });

  group('身份色冻结（真源 §3；AD-043 两项沿裁决）', () {
    test('六域 12 对浅 / 深值不变，accent-2 已删除', () {
      expect(appTokenBatch9LightValues['accent-4'], '#66658E');
      expect(appTokenBatch9DarkValues['accent-3'], '#9E7DCC');
      expect(appTokenBatch9LightValues['accent-1'], '#3F8265');
      expect(appTokenBatch9DarkValues['accent-7'], '#7FBC38');
      expect(appTokenBatch9LightValues.containsKey('accent-2'), isFalse);
      expect(appTokenBatch9LightValues.containsKey('accent-bg-2'), isFalse);
      // 通道纪律之外的读法照常可用（图标位 / 徽章消费点）。
      expect(AppTokens.dark.color('accent-6').toARGB32(), 0xFFC85F88);
    });
  });
}
