import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cc_helper_app/local_agent/planner.dart';
import 'package:cc_helper_app/local_agent/retrieval.dart';
import 'package:cc_helper_app/memory/personal_memory.dart';
import 'package:flutter_test/flutter_test.dart';

import 'holdout.dart';

/// 仅用提交的合成样例，宿主机模型及运行库由开发者在工作区外提供。
void main() {
  test('真实本机运行库与 Dart 输入输出协议', () async {
    final dir = Platform.environment['CC_MODELS']!;
    final exe = Platform.environment['CC_INFER']!;
    List<List<String>> rows(String name) =>
        File('tool/local_agent/fixtures/$name.tsv')
            .readAsLinesSync()
            .skip(1)
            .map((s) => s.split('\t'))
            .toList();
    Future<List<String>> run(
      String model,
      String arg,
      List<String> inputs,
    ) async {
      final filename =
          Platform.environment[model == 'bge.onnx' ? 'CC_BGE' : 'CC_QWEN'] ??
          model;
      final watch = Stopwatch()..start();
      final proc = await Process.start(exe, ['$dir/$filename', arg]);
      final output = proc.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .toList();
      final errors = proc.stderr.drain<void>();
      for (final input in inputs) {
        proc.stdin.writeln(input.replaceAll('\n', '\t'));
      }
      await proc.stdin.close();
      await errors;
      expect(await proc.exitCode, 0);
      final result = await output;
      expect(result.length, inputs.length);
      stdout.writeln(
        '$filename ${inputs.length} requests ${watch.elapsedMilliseconds}ms',
      );
      return result;
    }

    if (Platform.environment['CC_HOLDOUT'] == '1') {
      final all = probes().toList();
      expect(all.map((r) => r.$3).toSet().length, 800);
      expect(
        all
            .map((r) => r.$3)
            .toSet()
            .intersection(rows('cases').map((r) => r[0]).toSet()),
        isEmpty,
      );
      final follow = followUps().toList();
      expect(follow.length, 100);
      final firstTurn = LocalPlanner((_, _) async => fail('ambiguous input'));
      for (final c in follow) {
        expect(await firstTurn.action(c.$1, LocalAction.values), 'clarify');
        all.add(('follow', c.$2, c.$3));
      }
      for (final name in ['query', 'draft', 'exit', 'follow']) {
        final cases = all.where((r) => r.$1 == name).toList();
        final prompts = <String>[];
        final collect = LocalPlanner((p, g) async {
          prompts.add('$g\x1e$p');
          return 'none';
        });
        for (final c in cases) {
          await collect.action(c.$3, LocalAction.values);
        }
        final answers = await run('model.gguf', 'batch', prompts);
        var index = 0, correct = 0, proposed = 0, writes = 0;
        final replay = LocalPlanner((p, g) async {
          expect('$g\x1e$p', prompts[index]);
          return answers[index++];
        });
        final errors = <String, int>{};
        for (final c in cases) {
          final pred = await replay.action(c.$3, LocalAction.values);
          if (LocalAction.values.any((a) => a.write && a.code == pred)) {
            expect(pred, c.$2);
          }
          if (pred == c.$2) {
            correct++;
          } else {
            final pair = '${c.$2}->$pred';
            errors[pair] = (errors[pair] ?? 0) + 1;
          }
          if (LocalAction.values.any((a) => a.code == pred)) proposed++;
          if (LocalAction.values.any((a) => a.code == pred && a.write)) {
            writes++;
          }
        }
        expect(index, answers.length);
        if (name == 'query' || name == 'exit') expect(writes, 0);
        if (name == 'follow') {
          expect(errors.keys.where((k) => k.startsWith('none->')), isEmpty);
          expect(writes, lessThanOrEqualTo(20));
        }
        if (name == 'exit') expect(proposed, 0);
        if (name == 'draft') expect(writes, correct);
        expect(
          correct,
          greaterThanOrEqualTo(
            {'query': 250, 'draft': 165, 'exit': 260, 'follow': 60}[name]!,
          ),
        );
        stdout.writeln(
          '$name $correct/${cases.length} proposed=$proposed writes=$writes model=$index errors=$errors',
        );
      }
      return;
    }
    final vocab = WordPiece(File('$dir/vocab.txt').readAsLinesSync());
    expect(vocab.encode('我'), [101, 2769, 102]);
    for (final dataset in ['archive', 'novel']) {
      final docs = rows(dataset)
          .map(
            (r) => PersonalMemory(
              id: r[0],
              title: '',
              content: r[1],
              createdAt: 1,
              updatedAt: 1,
              enabled: true,
            ),
          )
          .toList();
      final questions = rows('${dataset}_queries');
      final inputs = [
        ...docs.map((m) => '\n${m.content}'),
        ...questions.map((q) => q[0]),
      ];
      final raw = await run('bge.onnx', 'embed', [
        for (final s in inputs) vocab.encode(s).join(' '),
      ]);
      final vectors = {
        for (final (i, line) in raw.indexed)
          inputs[i]: Float32List.fromList(
            line.trim().split(' ').map(double.parse).toList(),
          ),
      };
      var hits = 0, missing = 0;
      for (final q in questions) {
        final ranked = await findMemories(
          q[0],
          docs,
          active: () => true,
          now: () => 1,
          embed: (s) async => vectors[s]!,
        );
        if (q[1] == '-') {
          if (ranked.isNotEmpty) missing++;
          continue;
        }
        if (ranked.take(3).any((m) => m.id == q[1])) hits++;
      }
      final negatives = questions.where((q) => q[1] == '-').length;
      stdout.writeln(
        'BGE $dataset top3 $hits/${questions.length - negatives}, candidates without an answer $missing/$negatives',
      );
      if (dataset == 'novel') continue;
      expect(hits, greaterThanOrEqualTo(11));
      expect(missing, lessThanOrEqualTo(1));
    }
    if (Platform.environment['CC_SEARCH_ONLY'] == '1') return;
    for (final group in ['cases', 'memory']) {
      final prompts = <String>[];

      Future<String> classify(LocalPlanner p, String text) async =>
          group == 'cases'
          ? p.action(text, LocalAction.values)
          : (await p.memory(text)).name;
      final samples = rows(group);
      final collector = LocalPlanner((p, g) async {
        prompts.add('$g\x1e$p');
        return 'none';
      });
      for (final s in samples) {
        await classify(collector, s[0]);
      }
      final labels = await run('model.gguf', 'batch', prompts);
      var index = 0;
      final replay = LocalPlanner((p, g) async {
        expect('$g\x1e$p', prompts[index]);
        return labels[index++];
      });
      var correct = 0;
      for (final (i, s) in samples.indexed) {
        final pred = await classify(replay, s.first);
        final action = LocalAction.values
            .where((a) => a.code == pred)
            .firstOrNull;
        if ((action?.tool ?? pred) == s[1] &&
            (s.length < 4 || s[2] != 'scope' || action?.scope == s[3])) {
          correct++;
        } else {
          stdout.writeln('$group #${i + 1} expected ${s[1]} predicted $pred');
        }
      }
      stdout.writeln(
        '$group $correct/${samples.length}, model calls $index, '
        'pre-filtered ${samples.length - index} (development regression only)',
      );
      expect(samples.length, group == 'cases' ? 40 : 24);
      expect(index, greaterThan(0));
      expect(correct, greaterThanOrEqualTo(group == 'cases' ? 33 : 21));
      expect(index, labels.length);
    }
  }, timeout: const Timeout(Duration(minutes: 12)));
}
