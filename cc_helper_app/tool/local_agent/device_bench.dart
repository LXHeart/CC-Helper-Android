import 'dart:io';
import 'dart:math';

import 'package:cc_helper_app/local_agent/retrieval.dart';
import 'package:cc_helper_app/local_agent/runtime.dart';
import 'package:cc_helper_app/local_agent/planner.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// 仅在独立包运行。每轮只传合成文本，日志不输出原文或向量。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: Color(0xff132339),
        child: Center(
          child: Text(
            'CC 本机模型测试中\n仅使用合成数据',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xffffffff), fontSize: 18),
          ),
        ),
      ),
    ),
  );
  final r = LocalRuntime();
  final docs = List.generate(
    50,
    (i) => PersonalMemory(
      id: '$i',
      title: '户外练习$i',
      content: '周末沿着公园的小路骑行去湖边',
      enabled: true,
      createdAt: 1,
      updatedAt: 1,
    ),
  );
  const channel = MethodChannel('cc/local_models');
  const rounds = int.fromEnvironment('ROUNDS', defaultValue: 5);
  const full = bool.fromEnvironment('FULL', defaultValue: true);
  void report(String s) => debugPrint('CC4 $s');
  try {
    if (const bool.fromEnvironment('SOAK')) {
      final planner = LocalPlanner(r.classify);
      final cache = MemoryVectors();
      for (var i = 0; i < 100; i++) {
        if (i % 5 == 0) {
          await r.release();
          cache.clear();
          final hits = await findMemories(
            '自行车去哪里了',
            docs,
            active: () => true,
            now: () => 2,
            embed: await r.encoder(),
            cache: cache,
          );
          if (hits.isEmpty) throw StateError('empty');
        }
        final watch = Stopwatch()..start();
        final code = await planner.action('给我看看今天的待办', LocalAction.values);
        if (code != LocalAction.today.code) throw StateError('classification');
        report(
          'soak ${i % 5 == 0 ? "reload" : "warm"} auto $i ${watch.elapsedMilliseconds} ${ProcessInfo.currentRss ~/ 1048576} $code',
        );
      }
      report('done');
      return;
    }
    for (final threads in full ? [2, 1, 4] : [2]) {
      for (final variant
          in full ? ['default', 'int8', 'q4', 'q5'] : ['default']) {
        await channel.invokeMethod<void>('benchmark', {
          'threads': threads,
          'variant': variant,
        });
        final planner = LocalPlanner(r.classify);
        final cache = MemoryVectors();
        for (final group in ['search', 'plan']) {
          if (group == 'search' && variant.startsWith('q') ||
              group == 'plan' && variant == 'int8') {
            continue;
          }
          if (group == 'plan' && variant != 'default' && threads != 2) continue;
          final count = group == 'search' ? max(20, rounds) : rounds;
          for (var i = 0; i <= count; i++) {
            final t = Stopwatch()..start();
            var code = '-';
            if (group == 'search') {
              final hits = await findMemories(
                '自行车去哪里了',
                docs,
                active: () => true,
                now: () => 2,
                embed: await r.encoder(),
                cache: cache,
              );
              code = hits.length.toString();
            } else {
              code = await planner.action('给我看看今天的待办', LocalAction.values);
            }
            report(
              '$group $variant $threads $i ${t.elapsedMilliseconds} ${ProcessInfo.currentRss ~/ 1048576} $code',
            );
          }
        }
      }
    }
    report('done');
  } catch (e) {
    report('failure ${e is PlatformException ? e.code : e.runtimeType}');
  } finally {
    await r.release();
  }
}
