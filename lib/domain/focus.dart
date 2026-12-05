import 'dart:math' as math;

import 'models.dart';

String formatCountdown(int milliseconds) {
  final seconds = (milliseconds + 999) ~/ 1000;
  final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
  return '$minutes:${(seconds % 60).toString().padLeft(2, '0')}';
}

abstract interface class Clock {
  DateTime now();
  Duration elapsed();
}

final class SystemClock implements Clock {
  final Stopwatch _stopwatch = Stopwatch()..start();

  @override
  DateTime now() => DateTime.now().toUtc();

  @override
  Duration elapsed() => _stopwatch.elapsed;
}

final class TimerState {
  const TimerState({
    this.period = Period.focus,
    this.status = RunStatus.ready,
    this.id,
    this.taskId,
    this.startedAt,
    this.targetAt,
    this.remainingMs = 25 * 60000,
    this.totalMs = 25 * 60000,
    this.completedFocus = 0,
    this.warned = false,
  });

  final Period period;
  final RunStatus status;
  final String? id, taskId;
  final DateTime? startedAt, targetAt;
  final int remainingMs, totalMs, completedFocus;
  final bool warned;

  TimerState runningAt(DateTime now, int remaining, {bool? warned}) =>
      TimerState(
        period: period,
        status: RunStatus.running,
        id: id,
        taskId: taskId,
        startedAt: startedAt,
        targetAt: now.add(Duration(milliseconds: remaining)),
        remainingMs: remaining,
        totalMs: totalMs,
        completedFocus: completedFocus,
        warned: warned ?? this.warned,
      );

  TimerState pausedAt(int remaining) => TimerState(
    period: period,
    status: RunStatus.paused,
    id: id,
    taskId: taskId,
    startedAt: startedAt,
    remainingMs: remaining,
    totalMs: totalMs,
    completedFocus: completedFocus,
    warned: warned,
  );

  static TimerState ready(Period period, Preferences settings, int count) {
    final duration = settings.seconds(period) * 1000;
    return TimerState(
      period: period,
      remainingMs: duration,
      totalMs: duration,
      completedFocus: count,
    );
  }
}

final class FocusClock {
  FocusClock(this.clock);
  final Clock clock;
  Duration? _anchored;
  DateTime? _wallAtAnchor;
  int _initial = 0;
  int? _lastRemaining;

  void anchor(int remaining) {
    _anchored = clock.elapsed();
    _wallAtAnchor = clock.now();
    _initial = remaining;
    _lastRemaining = remaining;
  }

  int restore(TimerState state) => state.status == RunStatus.running
      ? state.targetAt!
            .difference(clock.now())
            .inMilliseconds
            .clamp(0, state.remainingMs)
      : state.remainingMs;

  int remaining(TimerState state, {bool resumedFromSuspension = false}) {
    final anchorPoint = _anchored;
    if (state.status != RunStatus.running || anchorPoint == null) {
      return state.remainingMs;
    }
    final monoElapsed = (clock.elapsed() - anchorPoint).inMilliseconds;
    final wallElapsed = clock.now().difference(_wallAtAnchor!).inMilliseconds;
    // Some monotonic clocks stop during suspension. On a lifecycle resume,
    // account for plausible forward time while ignoring a backward adjustment.
    final delta = resumedFromSuspension && wallElapsed > monoElapsed
        ? wallElapsed
        : monoElapsed;
    final calculated = math.max(0, _initial - delta);
    _lastRemaining = math.min(_lastRemaining ?? calculated, calculated);
    return _lastRemaining!;
  }
}

bool shouldWarn(TimerState timer, int remainingMs) =>
    timer.period == Period.focus &&
    timer.status == RunStatus.running &&
    !timer.warned &&
    timer.totalMs > 600000 &&
    remainingMs > 0 &&
    remainingMs <= 600000;

Period nextPeriod(
  Period current,
  int completedFocus,
  int cycle, {
  required bool finished,
}) => current != Period.focus
    ? Period.focus
    : finished && completedFocus % cycle == 0
    ? Period.longBreak
    : Period.shortBreak;
