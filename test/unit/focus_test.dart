import 'package:lolly/domain/focus.dart';
import 'package:lolly/domain/models.dart';
import 'package:test/test.dart';

void main() {
  final at = DateTime.utc(2026, 12, 4, 12);
  TimerState newRun() =>
      TimerState(id: 'focus-1', startedAt: at).runningAt(at, 1500000);

  test('restores from deadline and clamps backward clock movement', () {
    final clock = FakeClock(at.add(const Duration(minutes: 8)));
    final state = newRun();
    final time = FocusClock(clock);
    expect(time.restore(state), const Duration(minutes: 17).inMilliseconds);
    clock.wall = at.subtract(const Duration(hours: 1));
    expect(time.restore(state), state.remainingMs);
    clock.wall = at.add(const Duration(hours: 1));
    expect(time.restore(state), 0);
  });

  test('ignores a wall-clock jump while the process is active', () {
    final clock = FakeClock(at);
    final state = newRun();
    final time = FocusClock(clock)..anchor(state.remainingMs);
    clock.wall = at.add(const Duration(hours: 2));
    clock.monotonic = const Duration(seconds: 12);
    expect(time.remaining(state), 1488000);
  });

  test('includes time spent suspended when the monotonic clock stalls', () {
    final clock = FakeClock(at);
    final state = newRun();
    final time = FocusClock(clock)..anchor(state.remainingMs);
    clock.wall = at.add(const Duration(minutes: 20));
    clock.monotonic = const Duration(seconds: 10);
    expect(time.remaining(state, resumedFromSuspension: true), 300000);
    expect(time.remaining(state), 300000);
  });

  test(
    'warns once after ten minutes remaining and respects the long cycle',
    () {
      final state = newRun();
      expect(shouldWarn(state, 600001), isFalse);
      expect(shouldWarn(state, 600000), isTrue);
      expect(
        shouldWarn(state.runningAt(at, 600000, warned: true), 599999),
        isFalse,
      );
      expect(shouldWarn(state.pausedAt(600000), 599999), isFalse);
      expect(shouldWarn(state, 0), isFalse);
      final brief = TimerState(
        id: 'brief',
        startedAt: at,
        totalMs: 300000,
      ).runningAt(at, 300000);
      expect(shouldWarn(brief, 299999), isFalse);
      expect(nextPeriod(Period.focus, 4, 4, finished: true), Period.longBreak);
      expect(
        nextPeriod(Period.focus, 4, 4, finished: false),
        Period.shortBreak,
      );
      expect(nextPeriod(Period.shortBreak, 4, 4, finished: true), Period.focus);
    },
  );
}

final class FakeClock implements Clock {
  FakeClock(this.wall);
  DateTime wall;
  Duration monotonic = Duration.zero;
  @override
  DateTime now() => wall;
  @override
  Duration elapsed() => monotonic;
}
