// ============================================================================
// test/core_logic/memory/preference_candidate_rules_test.dart
// ----------------------------------------------------------------------------
// PA-1B 步骤 7（工单 §4 步骤 6）：候选偏好纯规则层单测。
// 覆盖工单 §5 测试计划步骤 6 的 ①–⑤：
//   ① 四类句式各至少一条命中并产出正确 (category, title, content) 草稿；
//   ② 无关文本返回 0 条；
//   ③ 首尾空白 / 连续空白折叠后指纹相同；
//   ④ 多候选同轮只出第一条；
//   ⑤ 纯 Dart：文件不 import Flutter（这里用源码扫描自动钉住 import 区）。
// 另加：分类存储值与 PreferenceCategory.storageValue 对齐、标题截断、
// 超长内容不产出草稿（防两份口径漂移 / 防写入非法条目）。
// ============================================================================

import 'dart:io';

import 'package:cc_helper_app/core_logic/memory/preference_candidate_rules.dart';
import 'package:cc_helper_app/memory/user_preference.dart';
import 'package:flutter_test/flutter_test.dart';

/// 定位包根（向上找含候选规则源文件的目录），用于「纯 Dart」源码扫描。
Directory _findPackageRoot() {
  var dir = Directory.current.absolute;
  for (var i = 0; i < 8; i++) {
    if (File(
      '${dir.path}/lib/core_logic/memory/preference_candidate_rules.dart',
    ).existsSync()) {
      return dir;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  throw StateError('未能定位包根（找不到候选规则源文件）');
}

void main() {
  group('① 四类句式命中', () {
    test('以后别… → 作息', () {
      final draft = detectPreferenceCandidate('以后别在我睡觉时打电话');
      expect(draft, isNotNull);
      expect(draft!.category, PreferenceCandidateCategory.schedule);
      expect(draft.title, '以后别在我睡觉时打电话');
      expect(draft.content, '以后别在我睡觉时打电话');
      expect(draft.sourceDetail, preferenceCandidateRuleSourceDetail);
    });

    test('我不吃… → 饮食忌口', () {
      final draft = detectPreferenceCandidate('我不吃香菜');
      expect(draft, isNotNull);
      expect(draft!.category, PreferenceCandidateCategory.diet);
      expect(draft.title, '我不吃香菜');
      expect(draft.content, '我不吃香菜');
      expect(draft.sourceDetail, preferenceCandidateRuleSourceDetail);
    });

    test('记住，我… → 关键词粗分（作息）', () {
      final draft = detectPreferenceCandidate('记住，我每天早上七点起床');
      expect(draft, isNotNull);
      expect(draft!.category, PreferenceCandidateCategory.schedule);
      expect(draft.title, '记住，我每天早上七点起床');
      expect(draft.content, '记住，我每天早上七点起床');
    });

    test('下次提醒我… → 作息', () {
      final draft = detectPreferenceCandidate('下次提醒我周四交房租');
      expect(draft, isNotNull);
      expect(draft!.category, PreferenceCandidateCategory.schedule);
      expect(draft.title, '下次提醒我周四交房租');
      expect(draft.content, '下次提醒我周四交房租');
    });

    test('「记住，我…」按关键词粗分五档，分不出时落其他', () {
      expect(
        detectPreferenceCandidate('记住，我对花生过敏')!.category,
        PreferenceCandidateCategory.diet,
      );
      expect(
        detectPreferenceCandidate('记住，我常去那家超市')!.category,
        PreferenceCandidateCategory.places,
      );
      expect(
        detectPreferenceCandidate('记住，我每月记账')!.category,
        PreferenceCandidateCategory.spending,
      );
      expect(
        detectPreferenceCandidate('记住，我喜欢蓝色')!.category,
        PreferenceCandidateCategory.other,
      );
    });
  });

  group('② 无关文本', () {
    test('无显式句式 → 返回 null（0 条草稿）', () {
      for (final text in <String>[
        '今天天气不错',
        '帮我看看今天的待办',
        '我吃了饭',
        '',
        '   \n  ',
      ]) {
        expect(detectPreferenceCandidate(text), isNull, reason: 'text=$text');
      }
    });
  });

  group('③ 归一化与指纹', () {
    test('去首尾空白、折叠连续空白', () {
      expect(
        normalizePreferenceCandidateContent('  我   不吃\t香菜  '),
        '我 不吃 香菜',
      );
      expect(
        detectPreferenceCandidate('  以后别   在我睡觉时打电话  ')!.content,
        '以后别 在我睡觉时打电话',
      );
    });

    test('首尾空白 / 连续空白折叠后指纹相同，分类不同则指纹不同', () {
      final compact = detectPreferenceCandidate('我不吃 香菜')!;
      final spaced = detectPreferenceCandidate('  我不吃   香菜  ')!;
      expect(spaced.content, compact.content);
      expect(spaced.fingerprint, compact.fingerprint);
      expect(
        preferenceCandidateFingerprint('diet', '  我不吃   香菜  '),
        preferenceCandidateFingerprint('diet', '我不吃 香菜'),
      );
      expect(
        preferenceCandidateFingerprint('diet', '我不吃 香菜'),
        isNot(preferenceCandidateFingerprint('schedule', '我不吃 香菜')),
      );
    });
  });

  group('④ 每轮至多 1 条', () {
    test('多候选同轮只出文本中最先出现的一条', () {
      final first = detectPreferenceCandidate('以后别在我睡觉时打电话。我不吃香菜。');
      expect(first, isNotNull);
      expect(first!.category, PreferenceCandidateCategory.schedule);
      expect(first.content, '以后别在我睡觉时打电话');
      expect(first.content, isNot(contains('香菜')));

      final reversed = detectPreferenceCandidate(
        '我不吃香菜。以后别在我睡觉时打电话。',
      );
      expect(reversed, isNotNull);
      expect(reversed!.category, PreferenceCandidateCategory.diet);
      expect(reversed.content, '我不吃香菜');

      final sameClause = detectPreferenceCandidate('以后别在我睡觉时打电话，我不吃香菜');
      expect(sameClause, isNotNull);
      expect(sameClause!.category, PreferenceCandidateCategory.schedule);
      expect(sameClause.content, '以后别在我睡觉时打电话');
    });

    test('多行输入：换行是硬边界，另一行不拼进候选内容（评审 C2）', () {
      // 命中在第一行 → 只取第一行这一句。
      final firstLine = detectPreferenceCandidate('以后别在我睡觉时打电话\n我不吃香菜');
      expect(firstLine, isNotNull);
      expect(firstLine!.content, '以后别在我睡觉时打电话');
      expect(firstLine.content, isNot(contains('香菜')));

      // 命中在第二行 → 第一行（未命中）不拼进来。
      final secondLine = detectPreferenceCandidate('今天好累\n我不吃香菜');
      expect(secondLine, isNotNull);
      expect(secondLine!.content, '我不吃香菜');
      expect(secondLine.content, isNot(contains('今天好累')));

      // CRLF 同口径；两行都命中仍只出第一行。
      final crlf = detectPreferenceCandidate('我不吃香菜\r\n以后别在我睡觉时打电话');
      expect(crlf, isNotNull);
      expect(crlf!.content, '我不吃香菜');
      expect(
        detectPreferenceCandidate('以后别在我睡觉时打电话\r\n我不吃香菜')!.category,
        PreferenceCandidateCategory.schedule,
      );
    });
  });

  group('草稿边界', () {
    test('标题超长时截到 40 字（39 单元 + 省略号），内容不截断', () {
      final content = '以后别${'在晚上十点以后给我打电话打扰我休息' * 3}';
      final draft = detectPreferenceCandidate(content);
      expect(draft, isNotNull);
      expect(draft!.content, content);
      expect(draft.title.length, preferenceCandidateMaxTitleLength);
      expect(draft.title.endsWith('…'), isTrue);
      expect(content.startsWith(draft.title.substring(0, 39)), isTrue);
    });

    test('分句超过 500 字 → 本轮不提议（不截断原话）', () {
      final overlong = '以后别${'请安静' * 200}';
      expect(
        overlong.length,
        greaterThan(preferenceCandidateMaxContentLength),
      );
      expect(detectPreferenceCandidate(overlong), isNull);
    });
  });

  group('⑤ 纯 Dart 与分类对齐', () {
    test('源文件不 import Flutter / 不依赖其他层', () {
      final root = _findPackageRoot();
      final source = File(
        '${root.path}/lib/core_logic/memory/preference_candidate_rules.dart',
      ).readAsStringSync();
      final importLines = source
          .split('\n')
          .where((line) => line.trimLeft().startsWith('import '))
          .toList();
      expect(
        importLines,
        isEmpty,
        reason: 'core_logic 纯 Dart：零 Flutter 依赖、不反向依赖数据层',
      );
      expect(source, isNot(contains('package:flutter')));
      expect(source, isNot(contains('dart:ui')));
    });

    test('五个分类存储值与 PreferenceCategory.storageValue 完全一致', () {
      expect(
        PreferenceCandidateCategory.values
            .map((category) => category.storageValue)
            .toSet(),
        PreferenceCategory.values
            .map((category) => category.storageValue)
            .toSet(),
      );
      for (final category in PreferenceCandidateCategory.values) {
        expect(
          PreferenceCategory.fromStorage(category.storageValue),
          isNotNull,
          reason: category.name,
        );
      }
    });
  });
}
