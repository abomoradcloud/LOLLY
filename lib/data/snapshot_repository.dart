import 'dart:convert';

import '../domain/focus.dart';
import '../domain/models.dart';
import '../domain/repository.dart';
import '../domain/rewards.dart';
import 'record_codec.dart';
import 'sql_driver.dart';

abstract interface class WorkspaceRecordStore {
  Future<String?> read();
  Future<void> update(String Function(String? current) change);
  Future<void> close();
}

final class SnapshotRepository implements WorkspaceRepository {
  SnapshotRepository(this._store);
  final WorkspaceRecordStore _store;

  Future<void> _update(void Function(_Snapshot) change) =>
      _store.update((value) {
        final snapshot = _Snapshot.decode(value);
        change(snapshot);
        return jsonEncode(snapshot.encode());
      });

  @override
  Future<WorkspaceData> load() async =>
      _Snapshot.decode(await _store.read()).view;

  @override
  Future<void> saveTask(String id, TaskDraft draft, DateTime now) {
    draft.validate();
    final category = draft.category.trim();
    return _update((snapshot) {
      final record = snapshot.tasks[id];
      final previous = record == null ? null : taskFromRecord(record);
      snapshot.tasks[id] = taskToRecord(
        Task(
          id: id,
          title: draft.title.trim(),
          description: draft.description.trim(),
          category: category.isEmpty ? 'Personal' : category,
          priority: draft.priority,
          estimatedMinutes: draft.estimatedMinutes,
          actualSeconds: previous?.actualSeconds ?? 0,
          createdAt: previous?.createdAt ?? now,
          updatedAt: now,
          dueDate: draft.dueDate,
          completedAt: previous?.completedAt,
          rewardPoints: previous?.rewardPoints ?? taskRewardXp,
        ),
      );
    });
  }

  @override
  Future<void> setTaskCompleted(String id, bool completed, DateTime now) =>
      _update((snapshot) {
        final task = snapshot.tasks[id];
        if (task == null || (task['completed'] != null) == completed) return;
        task['completed'] = completed ? milliseconds(now) : null;
        task['updated'] = milliseconds(now);
        if (completed &&
            snapshot.addReward(
              'task:$id',
              task['reward'] as int,
              taskRewardCoins,
              now,
            )) {
          snapshot.recordDay(now, tasks: 1);
        }
      });

  @override
  Future<void> deleteTask(String id) => _update((snapshot) {
    snapshot.tasks.remove(id);
    for (final session in snapshot.sessions.values) {
      if (session['task_id'] == id) session['task_id'] = null;
    }
  });

  @override
  Future<void> saveTimer(TimerState timer) =>
      _update((snapshot) => snapshot.timer = timer);

  @override
  Future<void> finishTimer(Session session, TimerState next) =>
      _update((snapshot) {
        if (snapshot.sessions.containsKey(session.id) ||
            snapshot.timer.id != session.id) {
          return;
        }
        final task = snapshot.tasks[session.taskId];
        snapshot.sessions[session.id] = {
          ...sessionToRecord(session),
          'task_id': task == null ? null : session.taskId,
        };
        snapshot.timer = next;
        if (session.skipped) return;
        final reward = periodReward(session.period);
        snapshot.addReward(
          'period:${session.id}',
          reward.xp,
          reward.coins,
          session.endedAt,
        );
        if (session.period == Period.focus) {
          snapshot.recordDay(session.endedAt, focus: session.elapsedSeconds);
          if (task != null) {
            task['actual'] = (task['actual'] as int) + session.elapsedSeconds;
            task['updated'] = milliseconds(session.endedAt);
          }
        } else {
          snapshot.recordDay(session.endedAt, breaks: 1);
        }
      });

  @override
  Future<void> savePreferences(Preferences settings, {TimerState? timer}) =>
      _update((snapshot) {
        snapshot.settings = settings;
        if (timer != null && snapshot.timer.status == RunStatus.ready) {
          snapshot.timer = timer;
        }
      });

  @override
  Future<void> unlock(String item, int cost, DateTime now) {
    if (cost <= 0) throw ArgumentError.value(cost);
    return _update((snapshot) {
      if (snapshot.unlocks.containsKey(item) || snapshot.coins < cost) return;
      snapshot.unlocks[item] = {'id': item, 'earned': milliseconds(now)};
      snapshot.addReward('unlock:$item', 0, -cost, now);
    });
  }

  @override
  Future<String> exportJson() async =>
      const JsonEncoder.withIndent('  ')
          .convert(_Snapshot.decode(await _store.read()).encode());

  @override
  Future<void> close() => _store.close();
}

final class _Snapshot {
  _Snapshot({
    required this.settings,
    required this.timer,
    required this.tasks,
    required this.sessions,
    required this.rewards,
    required this.badges,
    required this.unlocks,
    required this.days,
  });

  factory _Snapshot.decode(String? value) {
    final map = value == null ? <String, Object?>{} : jsonDecode(value) as Row;
    if (value != null &&
        (map['version'] != 1 || map['format'] != 'lolly-workspace')) {
      throw const FormatException('Unsupported browser workspace version.');
    }
    final settings = Preferences.fromJson(map['settings'] as Row? ?? const {});
    final timer = map['timer'] as Row?;
    Map<String, Row> records(String table, String key) => {
      for (final row in (map[table] as List? ?? const []).cast<Row>())
        row[key] as String: row,
    };
    final unlocks = records('character_unlocks', 'id');
    unlocks.putIfAbsent('turquoise', () => {'id': 'turquoise', 'earned': 0});
    return _Snapshot(
      settings: settings,
      timer: timer == null
          ? TimerState.ready(Period.focus, settings, 0)
          : timerFromRecord(timer),
      tasks: records('tasks', 'id'),
      sessions: records('pomodoro_sessions', 'id'),
      rewards: records('user_rewards', 'source'),
      badges: records('achievements', 'id'),
      unlocks: unlocks,
      days: records('daily_statistics', 'day'),
    );
  }

  Preferences settings;
  TimerState timer;
  final Map<String, Row> tasks, sessions, rewards, badges, unlocks, days;

  int get coins =>
      rewards.values.fold(0, (sum, reward) => sum + (reward['coins'] as int));

  bool addReward(String source, int xp, int coins, DateTime now) {
    if (rewards.containsKey(source)) return false;
    rewards[source] = {
      'source': source,
      'xp': xp,
      'coins': coins,
      'earned': milliseconds(now),
    };
    return true;
  }

  void recordDay(DateTime now, {int tasks = 0, int focus = 0, int breaks = 0}) {
    final key = dayKey(now);
    final prior = days[key];
    final previous = prior == null
        ? Daily(key, 0, 0, 0)
        : dailyFromRecord(prior);
    days[key] = dailyToRecord(
      Daily(
        key,
        previous.tasks + tasks,
        previous.focusSeconds + focus,
        previous.breaks + breaks,
      ),
    );
    for (final badge in badgesFor(days.values.map(dailyFromRecord), now)) {
      badges.putIfAbsent(
        badge,
        () => {'id': badge, 'earned': milliseconds(now)},
      );
    }
  }

  WorkspaceData get view {
    final sortedTasks = tasks.values.map(taskFromRecord).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final sortedSessions = sessions.values.map(sessionFromRecord).toList()
      ..sort((a, b) => b.endedAt.compareTo(a.endedAt));
    final sortedDays = days.values.map(dailyFromRecord).toList()
      ..sort((a, b) => b.day.compareTo(a.day));
    return WorkspaceData(
      List.unmodifiable(sortedTasks),
      List.unmodifiable(sortedSessions.take(visibleSessionCount)),
      settings,
      timer,
      Progress(
        xp: rewards.values.fold(
          0,
          (sum, reward) => sum + (reward['xp'] as int),
        ),
        coins: coins,
        days: List.unmodifiable(sortedDays),
        badges: Set.unmodifiable(badges.keys),
        unlocks: Set.unmodifiable(unlocks.keys),
      ),
    );
  }

  Row encode() => {
    'format': 'lolly-workspace',
    'version': 1,
    'settings': settings.toJson(),
    'timer': timerToRecord(timer),
    'tasks': tasks.values.toList(),
    'pomodoro_sessions': sessions.values.toList(),
    'user_rewards': rewards.values.toList(),
    'achievements': badges.values.toList(),
    'character_unlocks': unlocks.values.toList(),
    'daily_statistics': days.values.toList(),
  };
}
