import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../data/lolly_sprite_library.dart';
import '../domain/focus.dart';
import '../domain/lolly_animation.dart';
import '../domain/models.dart';
import '../domain/personality.dart';
import '../domain/repository.dart';
import '../platform/platform_services.dart';

const studioCosts = {'rose': 15, 'sunset': 25, 'encore': 30};

final class Workspace extends ChangeNotifier {
  Workspace(
    this.repository,
    this.platform,
    Clock clock,
    DialogueCatalog catalog, {
    this.sprites,
  }) : time = FocusClock(clock) {
    character = LollyCharacterController(
      catalog,
      animations: sprites?.animations ?? const LollyAnimations(),
      onTransition: _characterChanged,
    );
  }

  final WorkspaceRepository repository;
  final PlatformServices platform;
  final FocusClock time;
  final LollySpriteLibrary? sprites;
  late final LollyCharacterController character;
  final ValueNotifier<int> remaining = ValueNotifier(1500000);
  final ValueNotifier<Reaction> reaction = ValueNotifier(
    const Reaction(Pose.idle),
  );
  final Random _random = Random.secure();

  late WorkspaceData data;
  TimerState timer = const TimerState();
  bool loaded = false;
  String? error;
  Timer? _ticker;
  Future<void> _queue = Future.value();
  bool _ticking = false;
  bool _disposed = false;
  Duration _lastActivity = Duration.zero;
  bool _reminded = false;
  DateTime? _lastCheckpoint;

  List<Task> get tasks => data.tasks;
  List<Session> get sessions => data.sessions;
  Preferences get settings => data.settings;
  Progress get progress => data.progress;
  DateTime get now => time.clock.now();
  Duration elapsed() => time.clock.elapsed();

  Future<void> initialize() async {
    data = await repository.load();
    timer = data.timer;
    remaining.value = time.restore(timer);
    if (timer.status == RunStatus.running) time.anchor(remaining.value);
    loaded = true;
    character.restore(switch (timer.status) {
      RunStatus.paused => Pose.waiting,
      RunStatus.running =>
        timer.period == Period.focus ? Pose.focus : Pose.waiting,
      _ => Pose.idle,
    }, elapsed());
    _lastActivity = elapsed();
    if (timer.status == RunStatus.ready) _event(CompanionEvent.idle);
    await tick();
    refreshFocusCompanion();
    _ticker = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => unawaited(tick()),
    );
  }

  void dismissError() {
    error = null;
    notifyListeners();
  }

  void logError(Object failure, StackTrace stack) {
    debugPrint('Lolly: ${failure.runtimeType}');
    debugPrintStack(stackTrace: stack);
  }

  Future<bool> _command(Future<void> Function() run) {
    final result = _queue.then((_) async {
      if (_disposed) return false;
      try {
        await run();
        return true;
      } catch (failure, stack) {
        logError(failure, stack);
        if (!_disposed) {
          error = failure is FormatException
              ? failure.message
              : 'Lolly couldn’t save that change. Try again.';
          notifyListeners();
        }
        return false;
      }
    });
    _queue = result.then((_) {});
    return result;
  }

  Future<void> _reload() async {
    data = await repository.load();
    if (!_disposed) notifyListeners();
  }

  String _id() =>
      List.generate(20, (_) => _random.nextInt(16).toRadixString(16)).join();

  Future<bool> saveTask(TaskDraft draft, {String? id}) => _command(() async {
    touch();
    await repository.saveTask(id ?? _id(), draft, now);
    await _reload();
    if (id == null) _event(CompanionEvent.taskCreated);
  });

  Future<bool> toggleTask(Task task) => _command(() async {
    touch();
    final current = tasks.where((value) => value.id == task.id).firstOrNull;
    if (current == null || current.completed != task.completed) return;
    final badges = progress.badges;
    await repository.setTaskCompleted(task.id, !task.completed, now);
    await _reload();
    if (!task.completed) _event(CompanionEvent.taskDone, id: task.id);
    _celebrateBadges(badges);
  });

  Future<bool> deleteTask(Task task) => _command(() async {
    touch();
    await repository.deleteTask(task.id);
    await _reload();
  });

  Future<bool> setPreference(String key, Object? value) =>
      setPreferences({key: value});

  Future<bool> setPreferences(Map<String, Object?> changes) =>
      _command(() async {
        final next = Preferences.fromJson({...settings.toJson(), ...changes});
        final ready = timer.status == RunStatus.ready
            ? TimerState.ready(timer.period, next, timer.completedFocus)
            : null;
        await repository.savePreferences(next, timer: ready);
        if (ready != null) _showTimer(ready);
        await _reload();
        refreshFocusCompanion();
        if (next.silent) character.clearDialogue();
        if (next.muted || next.master == 0) _platform(platform.stopSound());
        if (next.notifications && timer.status == RunStatus.running) {
          _platform(platform.schedule(timer.period, timer.targetAt!));
        } else if (!next.notifications) {
          _platform(platform.cancelNotification());
        }
      });

  Future<bool> buy(String item) => _command(() async {
    final cost = studioCosts[item];
    if (cost == null || progress.unlocks.contains(item)) return;
    if (progress.coins < cost) {
      throw const FormatException('Earn more coins to unlock this item.');
    }
    await repository.unlock(item, cost, now);
    await _reload();
    if (progress.unlocks.contains(item)) {
      _event(CompanionEvent.achievement, id: 'outfit:$item');
    }
  });

  void preview({bool dance = false}) {
    touch();
    _event(dance ? CompanionEvent.dance : CompanionEvent.tapped);
  }

  void touch() {
    if (_disposed || !loaded) return;
    final wasInactive =
        elapsed() - _lastActivity >=
        Duration(minutes: settings.sleepAfterMinutes);
    _lastActivity = elapsed();
    _reminded = false;
    if (wasInactive && timer.status == RunStatus.ready) {
      _event(CompanionEvent.userReturned);
    }
  }

  void onCharacterHovered() => _event(CompanionEvent.hovered);

  void setCharacterVisible(bool visible) {
    if (_disposed || !loaded) return;
    if (visible) {
      character.show(elapsed(), settings);
    } else {
      character.hide();
      _platform(platform.stopSound());
    }
  }

  Future<bool> selectPeriod(Period period) => _command(() async {
    if (timer.status != RunStatus.ready) return;
    final next = TimerState.ready(period, settings, timer.completedFocus);
    await repository.saveTimer(next);
    _showTimer(next);
  });

  Future<bool> start({String? taskId}) => _command(() async {
    touch();
    if (timer.status == RunStatus.running) return;
    final start = now;
    final initial = timer.status == RunStatus.paused
        ? timer
        : TimerState(
            period: timer.period,
            id: _id(),
            taskId: taskId,
            startedAt: start,
            remainingMs: timer.totalMs,
            totalMs: timer.totalMs,
            completedFocus: timer.completedFocus,
          );
    final next = initial.runningAt(start, initial.remainingMs);
    await repository.saveTimer(next);
    time.anchor(next.remainingMs);
    _lastCheckpoint = now;
    final wasPaused = timer.status == RunStatus.paused;
    _showTimer(next);
    if (!wasPaused) {
      _event(
        next.period == Period.focus
            ? CompanionEvent.focusStart
            : CompanionEvent.breakStart,
        id: next.id,
      );
    } else {
      character.synchronizeSteady(
        next.period == Period.focus ? Pose.focus : Pose.waiting,
        elapsed(),
      );
    }
    if (settings.notifications) {
      _platform(platform.schedule(next.period, next.targetAt!));
    }
  });

  Future<bool> pause() => _command(() async {
    if (timer.status != RunStatus.running) return;
    final left = time.remaining(timer);
    if (left == 0) {
      await _finish(left, skipped: false);
      return;
    }
    final next = timer.pausedAt(left);
    await repository.saveTimer(next);
    _showTimer(next);
    _event(CompanionEvent.pause);
    _platform(platform.cancelNotification());
  });

  Future<bool> reset() => _command(() async {
    touch();
    final next = TimerState.ready(timer.period, settings, timer.completedFocus);
    await repository.saveTimer(next);
    _showTimer(next);
    _event(CompanionEvent.reset);
    _platform(platform.cancelNotification());
  });

  Future<bool> skip() => _command(() async {
    touch();
    if (timer.status == RunStatus.ready) {
      final next = TimerState.ready(
        nextPeriod(
          timer.period,
          timer.completedFocus,
          settings.cycle,
          finished: false,
        ),
        settings,
        timer.completedFocus,
      );
      await repository.saveTimer(next);
      _showTimer(next);
      return;
    }
    final left = time.remaining(timer);
    await _finish(left, skipped: left > 0);
  });

  Future<void> tick({bool resumed = false}) async {
    if (_disposed || !loaded || (_ticking && !resumed)) return;
    _ticking = true;
    try {
      character.advance(elapsed(), settings);
      if (timer.status == RunStatus.running) {
        remaining.value = time.remaining(timer, resumedFromSuspension: resumed);
        final sinceCheckpoint = _lastCheckpoint == null
            ? 60
            : now.difference(_lastCheckpoint!).inSeconds.abs();
        final deadlineDrift =
            (timer.targetAt!.difference(now).inMilliseconds - remaining.value)
                .abs() >
            2000;
        if (resumed ||
            remaining.value == 0 ||
            shouldWarn(timer, remaining.value) ||
            sinceCheckpoint >= 20 ||
            deadlineDrift) {
          await _command(() async {
            if (timer.status != RunStatus.running) return;
            final left = time.remaining(timer, resumedFromSuspension: resumed);
            if (left == 0) {
              await _finish(left, skipped: false);
              return;
            }
            final warning = shouldWarn(timer, left);
            final nowTime = now;
            final next = timer.runningAt(
              nowTime,
              left,
              warned: timer.warned || warning,
            );
            await repository.saveTimer(next);
            timer = next;
            if (resumed) time.anchor(left);
            _lastCheckpoint = nowTime;
            if (resumed || deadlineDrift) refreshFocusCompanion();
            if (warning && settings.departures) {
              _event(CompanionEvent.focusSoon, id: next.id);
            }
            if (settings.notifications && (resumed || deadlineDrift)) {
              _platform(platform.schedule(next.period, next.targetAt!));
            }
          });
        }
      } else if (timer.status == RunStatus.ready) {
        final idle = elapsed() - _lastActivity;
        final sleep = Duration(minutes: settings.sleepAfterMinutes);
        if (idle >= sleep && reaction.value.pose != Pose.sleepy) {
          _event(CompanionEvent.sleepy);
        } else if (!_reminded &&
            idle >= sleep * .66 &&
            tasks.any((task) => !task.completed) &&
            reaction.value.pose == Pose.idle) {
          _reminded = true;
          _event(CompanionEvent.procrastinate);
        }
      }
    } finally {
      _ticking = false;
    }
  }

  Future<void> _finish(int left, {required bool skipped}) async {
    final current = timer;
    final focus = current.period == Period.focus;
    final count = current.completedFocus + (!skipped && focus ? 1 : 0);
    final ended = !skipped && now.isAfter(current.targetAt ?? now)
        ? current.targetAt!
        : now;
    final next = TimerState.ready(
      nextPeriod(current.period, count, settings.cycle, finished: !skipped),
      settings,
      count,
    );
    final history = Session(
      id: current.id!,
      period: current.period,
      startedAt: current.startedAt!,
      endedAt: ended.isBefore(current.startedAt!) ? current.startedAt! : ended,
      elapsedSeconds: (current.totalMs - left) ~/ 1000,
      skipped: skipped,
      taskId: current.taskId,
    );
    final badges = progress.badges;
    await repository.finishTimer(history, next);
    _showTimer(next, completed: !skipped);
    await _reload();
    if (skipped) {
      _platform(platform.cancelNotification());
      _event(CompanionEvent.reset);
      return;
    }
    _event(
      focus ? CompanionEvent.focusEnd : CompanionEvent.breakEnd,
      id: history.id,
    );
    _celebrateBadges(badges);
    if (focus &&
        count % settings.cycle == 0 &&
        progress.badges.difference(badges).isEmpty) {
      _event(CompanionEvent.achievement, id: 'cycle:$count');
    }
    if (settings.notifications) _platform(platform.notify(current.period));
  }

  void refreshFocusCompanion() {
    if (!platform.hasAndroidCompanion) return;
    _platform(platform.updateFocusCompanion(timer, settings));
  }

  void _showTimer(TimerState next, {bool completed = false}) {
    timer = next;
    remaining.value = next.remainingMs;
    if (platform.hasAndroidCompanion) {
      _platform(
        platform.updateFocusCompanion(next, settings, completed: completed),
      );
    }
    if (!_disposed) notifyListeners();
  }

  void _event(CompanionEvent event, {String? id}) {
    if (_disposed || !loaded) return;
    character.emit(event, elapsed(), settings, id: id);
    if (character.visible &&
        (event == CompanionEvent.focusStart ||
            event == CompanionEvent.focusEnd ||
            event == CompanionEvent.breakStart ||
            event == CompanionEvent.breakEnd)) {
      _platform(platform.sound(event, settings));
    }
  }

  void _celebrateBadges(Set<String> previous) {
    final earned = progress.badges.difference(previous);
    if (earned.isNotEmpty) _event(CompanionEvent.achievement, id: earned.first);
  }

  void _characterChanged(
    Reaction previous,
    Reaction next,
    CompanionEvent? cause,
  ) {
    if (_disposed) return;
    reaction.value = next;
    if (previous.pose == Pose.dance && next.pose != Pose.dance) {
      _platform(platform.stopSound());
    }
    if (cause == CompanionEvent.dance ||
        cause == CompanionEvent.taskDone ||
        cause == CompanionEvent.achievement ||
        cause == CompanionEvent.procrastinate) {
      _platform(
        platform.sound(
          cause!,
          settings,
          duration: next.pose == Pose.dance
              ? character.animations.durationFor(Pose.dance)
              : null,
        ),
      );
    }
  }

  void _platform(Future<void> call) {
    unawaited(
      call.catchError(
        (Object failure, StackTrace stack) => logError(failure, stack),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    platform.dispose();
    sprites?.dispose();
    reaction.dispose();
    remaining.dispose();
    super.dispose();
  }
}
