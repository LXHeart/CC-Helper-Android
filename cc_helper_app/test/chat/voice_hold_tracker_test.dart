import 'dart:async';

import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/voice_hold_tracker.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter_test/flutter_test.dart';

class _FakeTimer implements Timer {
  _FakeTimer(this.callback);

  final void Function() callback;
  bool _isActive = true;

  @override
  bool get isActive => _isActive;

  @override
  int get tick => _isActive ? 0 : 1;

  @override
  void cancel() => _isActive = false;

  void fire() {
    if (!_isActive) return;
    _isActive = false;
    callback();
  }
}

class _TrackerHarness {
  final List<_FakeTimer> timers = <_FakeTimer>[];
  int taps = 0;
  int holds = 0;
  int releases = 0;
  int cancels = 0;
  final List<bool> armChanges = <bool>[];

  VoiceHoldTracker create({
    bool Function()? canStartHold,
    Duration expectedDelay = kVoiceHoldDelay,
  }) {
    return VoiceHoldTracker(
      createTimer: (delay, callback) {
        expect(delay, expectedDelay);
        final timer = _FakeTimer(callback);
        timers.add(timer);
        return timer;
      },
      onTap: () => taps++,
      onHold: () => holds++,
      onRelease: () => releases++,
      onCancel: () => cancels++,
      onCancelArmedChanged: armChanges.add,
      canStartHold: canStartHold,
    );
  }

  void down(VoiceHoldTracker tracker, {int pointer = 1, double y = 100}) {
    tracker.pointerDown(
      pointer: pointer,
      isPrimary: true,
      globalX: 50,
      globalY: y,
    );
  }

  void hold() => timers.last.fire();
}

void main() {
  group('VoiceHoldTracker', () {
    test('空输入框长按时延为 350ms，达到后进入 hold', () {
      expect(kEmptyVoiceHoldDelay, const Duration(milliseconds: 350));
      final harness = _TrackerHarness();
      final tracker = harness.create(expectedDelay: kEmptyVoiceHoldDelay);
      tracker.pointerDown(
        pointer: 1,
        isPrimary: true,
        globalX: 50,
        globalY: 100,
        holdDelay: kEmptyVoiceHoldDelay,
      );
      harness.hold();
      expect(tracker.isHolding, isTrue);
      expect(harness.holds, 1);
    });

    test('500ms 前松手按点按处理，不启动语音 hold', () {
      final harness = _TrackerHarness();
      final tracker = harness.create();
      harness.down(tracker);
      tracker.pointerUp(pointer: 1);

      expect(harness.taps, 1);
      expect(harness.holds, 0);
      expect(harness.releases, 0);
    });

    test('达到长按延迟后进入 hold，松手结束 hold', () {
      final harness = _TrackerHarness();
      final tracker = harness.create();
      harness.down(tracker);
      harness.hold();
      expect(tracker.isHolding, isTrue);
      expect(harness.holds, 1);

      tracker.pointerUp(pointer: 1);
      expect(harness.releases, 1);
    });

    test('350ms 前位移超过 touch slop 作废本轮，即使计时到点也不启动', () {
      final harness = _TrackerHarness();
      final tracker = harness.create(expectedDelay: kEmptyVoiceHoldDelay);
      tracker.pointerDown(
        pointer: 1,
        isPrimary: true,
        globalX: 50,
        globalY: 100,
        holdDelay: kEmptyVoiceHoldDelay,
      );
      tracker.pointerMove(
        pointer: 1,
        globalX: 50 + kTouchSlop + 1,
        globalY: 100,
      );
      harness.hold();
      tracker.pointerUp(pointer: 1);

      expect(harness.holds, 0);
      expect(harness.taps, 0);
      expect(harness.cancels, 0);
    });

    test('向上 56dp 进入取消态，40dp 保持，低于 32dp 解除', () {
      final harness = _TrackerHarness();
      final tracker = harness.create();
      harness.down(tracker);
      harness.hold();

      tracker.pointerMove(pointer: 1, globalX: 50, globalY: 44);
      expect(tracker.isCancelArmed, isTrue);
      tracker.pointerMove(pointer: 1, globalX: 50, globalY: 60);
      expect(tracker.isCancelArmed, isTrue);
      tracker.pointerMove(pointer: 1, globalX: 50, globalY: 69);
      expect(tracker.isCancelArmed, isFalse);
      expect(harness.armChanges, <bool>[true, false]);
    });

    test('PointerCancel 取消当前 hold，但不把等待期当作录音取消', () {
      final harness = _TrackerHarness();
      final tracker = harness.create();
      harness.down(tracker);
      tracker.pointerCancel(pointer: 1);
      expect(harness.cancels, 0);
      expect(tracker.phase, VoiceHoldPhase.idle);

      harness.down(tracker);
      harness.hold();
      tracker.pointerCancel(pointer: 1);
      expect(harness.cancels, 1);
      expect(tracker.phase, VoiceHoldPhase.idle);
    });

    test('忽略非主指针和非活动指针事件', () {
      final harness = _TrackerHarness();
      final tracker = harness.create();
      tracker.pointerDown(pointer: 2, isPrimary: false, globalX: 0, globalY: 0);
      expect(harness.timers, isEmpty);

      harness.down(tracker);
      tracker.pointerUp(pointer: 2);
      expect(tracker.phase, VoiceHoldPhase.waiting);
      expect(harness.taps, 0);
      tracker.dispose();
    });

    test('350ms 计时到期时选择仍活动就阻断 hold 和 tap', () {
      var canHold = true;
      final harness = _TrackerHarness();
      final tracker = harness.create(
        canStartHold: () => canHold,
        expectedDelay: kEmptyVoiceHoldDelay,
      );
      tracker.pointerDown(
        pointer: 1,
        isPrimary: true,
        globalX: 50,
        globalY: 100,
        holdDelay: kEmptyVoiceHoldDelay,
      );
      canHold = false;
      harness.hold();
      tracker.pointerUp(pointer: 1);

      expect(harness.holds, 0);
      expect(harness.taps, 0);
      expect(harness.releases, 0);
      expect(harness.cancels, 0);
    });

    test('按下时存在选择区就取消 hold 并仍可点按', () {
      final harness = _TrackerHarness();
      final tracker = harness.create();
      harness.down(tracker);
      tracker.cancelPendingHold();
      harness.hold();
      tracker.pointerUp(pointer: 1);

      expect(harness.holds, 0);
      expect(harness.taps, 1);
      expect(harness.cancels, 0);
    });

    test('dispose 后取消定时器，手动触发也不再回调', () {
      final harness = _TrackerHarness();
      final tracker = harness.create();
      harness.down(tracker);
      final timer = harness.timers.single;
      tracker.dispose();
      timer.fire();

      expect(timer.isActive, isFalse);
      expect(harness.holds, 0);
    });
  });
}
