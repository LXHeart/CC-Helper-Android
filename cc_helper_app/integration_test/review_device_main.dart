import 'dart:async';
import 'dart:convert';
import 'dart:developer' show Timeline;
import 'dart:io';
import 'dart:ui' show FramePhase, FrameTiming, PlatformDispatcher;

import 'package:cc_helper_app/outreach/planning.dart';
import 'package:cc_helper_app/records/record_image_store.dart';
import 'package:cc_helper_app/records/record_images.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/memory_raw_store.dart';
import 'package:cc_helper_app/storage/outreach_state.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/tools/extra/extra_tools_pages.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../test/support/sample_image.dart';
import 'review_performance_baseline.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final route = PlatformDispatcher.instance.defaultRouteName;
  final match = RegExp(r'^/schedule/(old|new)/(dense|sparse)$')
      .firstMatch(route);
  if (match != null) {
    runApp(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('采样中'))),
      ),
    );
    unawaited(_schedule(old: match[1] == 'old', dense: match[2] == 'dense'));
  } else if (route == '/barrage') {
    runApp(const MaterialApp(home: _FrameSample()));
  } else {
    unawaited(_recordImages());
  }
}

void _report(Map<String, Object?> values) =>
    debugPrint('CCH_REVIEW ${jsonEncode(values)}');

class _FrameSample extends StatefulWidget {
  const _FrameSample();

  @override
  State<_FrameSample> createState() => _FrameSampleState();
}

class _FrameSampleState extends State<_FrameSample> {
  static final String _text = '日程与记录皆可随手查看，长文滚动对照测试。' * 23;
  static const _order = [true, false, false, true];
  final _frames = <FrameTiming>[];
  int _layouts = 0;
  bool _record = false;
  int? _index;
  bool _running = false;

  void _timings(List<FrameTiming> value) {
    if (_record) _frames.addAll(value);
  }

  Future<void> _sample() async {
    SchedulerBinding.instance.addTimingsCallback(_timings);
    setState(() => _running = true);
    try {
      for (var i = 0; i < _order.length; i++) {
        final old = _order[i];
        _layouts = 0;
        setState(() => _index = i);
        await Future<void>.delayed(const Duration(seconds: 3));
        _frames.clear();
        final start = Timeline.now;
        _record = true;
        await Future<void>.delayed(const Duration(seconds: 12));
        final end = Timeline.now;
        await Future<void>.delayed(const Duration(seconds: 1));
        _record = false;
        final measured = _frames.where((f) {
          final begin = f.timestampInMicroseconds(FramePhase.vsyncStart);
          return start <= begin && begin < end;
        }).toList();
        if (!mounted) return;
        final refreshRate = View.of(context).display.refreshRate;
        _report({
          'item': 'CC-0198',
          'variant': old ? 'old' : 'new',
          'repeat': i,
          'chars': _text.length,
          'size': 96,
          'cycleSeconds': 10,
          'hz': refreshRate,
          'count': measured.length,
          'layouts': old ? null : _layouts,
          'buildUs': _percentiles(
            measured.map((f) => f.buildDuration.inMicroseconds),
          ),
          'rasterUs': _percentiles(
            measured.map((f) => f.rasterDuration.inMicroseconds),
          ),
          'totalUs': _percentiles(
            measured.map((f) => f.totalSpan.inMicroseconds),
          ),
          'overFrameBudget': measured
              .where((f) => f.totalSpan.inMicroseconds > 1000000 / refreshRate)
              .length,
        });
        setState(() => _index = null);
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    } finally {
      SchedulerBinding.instance.removeTimingsCallback(_timings);
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final index = _index;
    if (index != null) {
      return _order[index]
          ? BaselineBarrageDisplay(
              text: _text,
              fontSize: 96,
              seconds: 10,
              scheme: 'plain',
            )
          : BarrageDisplay(
              text: _text,
              fontSize: 96,
              seconds: 10,
              scheme: 'plain',
              onLayout: () => _layouts++,
            );
    }
    return Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: _running ? null : _sample,
          child: Text(_running ? '采样中' : '开始弹幕采样'),
        ),
      ),
    );
  }
}

List<int> _percentiles(Iterable<int> values) {
  final sorted = values.toList()..sort();
  if (sorted.isEmpty) return [];
  return [
    for (final p in [0.5, 0.95, 0.99])
      sorted[((sorted.length - 1) * p).round()],
  ];
}

Future<void> _schedule({required bool old, required bool dense}) async {
  final now = DateTime(2027, 1, 8, 10);
  const day = '2027-01-08';
  final raw = MemoryRawStore();
  final db = StorageService(
    rawStore: raw,
    todoStore: TodoStore(rawStore: raw),
  );
  await OutreachState(
    raw,
    now: () => now,
  ).edit((box) => box['calendar'] = true);
  final events = [
    for (var i = 0; i < 300; i++)
      ScheduleEvent(
        id: 'meeting-$i',
        title: '会议 $i',
        startDate: day,
        endDate: day,
        startTime: clockText(dense ? 740 : 611 + i * 2),
        endTime: clockText(dense ? 800 : 612 + i * 2 + (i % 18 == 0 ? 2 : 0)),
        createdAt: i,
        updatedAt: i,
        note: '本人必须参加，需要协调',
        reminder: const {'mode': 'at'},
      ),
  ];
  const warmups = 3;
  final elapsed = <int>[];
  final rss = ProcessInfo.currentRss;
  late Set<String> handled;
  late int count;
  for (var i = 0; i < 10 + warmups; i++) {
    final view = await PlanView.read(db, now, current: events);
    final timer = Stopwatch()..start();
    final rows = old ? BaselineSchedule(view).conflicts : view.conflicts;
    timer.stop();
    if (i >= warmups) elapsed.add(timer.elapsedMicroseconds);
    count = rows.length;
    if (i == 0) {
      handled = <String>{};
      if (old) {
        for (final row in rows as List<BaselineConflict>) {
          handled.add(row.first.id);
          handled.add(row.second.id);
        }
      } else {
        for (final row in rows as List<Conflict>) {
          handled.addAll(row.members.map((e) => e.id));
        }
      }
    }
  }
  _report({
    'item': 'CC-0309',
    'variant': old ? 'old' : 'new',
    'dataset': dense ? 'dense' : 'sparse',
    'inputs': events.length,
    'sourceHash': stamp(events.map((e) => e.toMap()).toList()),
    'resultRows': count,
    'covered': handled.length,
    'coverageHash': stamp(handled.toList()..sort()),
    'rssBefore': rss,
    'rssPeak': ProcessInfo.maxRss,
    'samplesUs': elapsed,
    'p50p95p99Us': _percentiles(elapsed),
  });
}

Future<void> _recordImages() async {
  final directory = await getTemporaryDirectory();
  final shared = Directory('${directory.path}/record_images')
    ..createSync(recursive: true);
  const names = ['ri_review_first.jpg', 'ri_review_second.png'];
  for (final name in names) {
    File('${shared.path}/$name').writeAsBytesSync(sampleImage(name));
  }
  final images = ValueNotifier(names);
  runApp(
    ProviderScope(
      overrides: [
        recordImageDirectoryProvider.overrideWithValue(() async => directory),
      ],
      child: MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('记录图片')),
          body: ValueListenableBuilder(
            valueListenable: images,
            builder: (context, value, child) => RecordImagePicker(
              images: value,
              onChanged: (next) => images.value = next,
              onAdd: () async {},
            ),
          ),
        ),
      ),
    ),
  );
}
