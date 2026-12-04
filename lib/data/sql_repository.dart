import 'dart:convert';

import '../domain/focus.dart';
import '../domain/models.dart';
import '../domain/repository.dart';
import 'schema.dart';
import 'sql_driver.dart';

final class SqlRepository implements WorkspaceRepository {
  SqlRepository(this._db);
  final SqlDriver _db;

  Future<void> initialize() async {
    await _db.run(const [
      Sql('PRAGMA foreign_keys = ON'),
      Sql('PRAGMA busy_timeout = 5000'),
    ]);
    final version =
        (await _db.run(const [Sql('PRAGMA user_version')]))
                .single
                .single
                .values
                .first
            as int;
    if (version > schemaVersion) {
      throw StateError(
        'This workspace was created by a newer version of Lolly.',
      );
    }
    if (version < 1) {
      await _db.run([
        ...schemaV1,
        const Sql('PRAGMA user_version = 1'),
      ], transaction: true);
    }
    if (version < 2) {
      await _db.run([
        ...schemaV2,
        const Sql('PRAGMA user_version = 2'),
      ], transaction: true);
    }
  }

  @override
  Future<WorkspaceData> load() async {
    final rows = await _db.run(const [
      Sql('SELECT * FROM tasks ORDER BY created DESC'),
      Sql('SELECT * FROM pomodoro_sessions ORDER BY ended DESC LIMIT 150'),
      Sql('SELECT value FROM user_settings WHERE id = 1'),
      Sql('SELECT value FROM active_timer WHERE id = 1'),
      Sql(
        'SELECT coalesce(sum(xp), 0) AS xp, coalesce(sum(coins), 0) AS coins FROM user_rewards',
      ),
      Sql('SELECT * FROM daily_statistics ORDER BY day DESC'),
      Sql('SELECT id FROM achievements'),
      Sql('SELECT id FROM character_unlocks'),
    ]);
    final settings = rows[2].isEmpty
        ? const Preferences()
        : Preferences.fromJson(_payload(rows[2].single));
    final timer = rows[3].isEmpty
        ? TimerState.ready(Period.focus, settings, 0)
        : _timerFromJson(_payload(rows[3].single));
    return WorkspaceData(
      List.unmodifiable(rows[0].map(_task)),
      List.unmodifiable(rows[1].map(_session)),
      settings,
      timer,
      Progress(
        xp: rows[4].single['xp'] as int,
        coins: rows[4].single['coins'] as int,
        days: List.unmodifiable(
          rows[5].map(
            (row) => Daily(
              row['day'] as String,
              row['tasks'] as int,
              row['focus'] as int,
              row['breaks'] as int,
            ),
          ),
        ),
        badges: Set.unmodifiable(rows[6].map((row) => row['id'] as String)),
        unlocks: Set.unmodifiable(rows[7].map((row) => row['id'] as String)),
      ),
    );
  }

  @override
  Future<void> saveTask(String id, TaskDraft draft, DateTime now) async {
    draft.validate();
    final category = draft.category.trim();
    await _db.run([
      Sql(
        'INSERT INTO tasks (id,title,description,category,priority,estimate,created,updated,due) '
        'VALUES (?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET title=excluded.title, '
        'description=excluded.description,category=excluded.category,priority=excluded.priority, '
        'estimate=excluded.estimate,updated=excluded.updated,due=excluded.due',
        [
          id,
          draft.title.trim(),
          draft.description.trim(),
          category.isEmpty ? 'Personal' : category,
          draft.priority.index,
          draft.estimatedMinutes,
          _ms(now),
          _ms(now),
          _ms(draft.dueDate),
        ],
      ),
    ]);
  }

  @override
  Future<void> setTaskCompleted(String id, bool completed, DateTime now) async {
    final timestamp = _ms(now);
    if (!completed) {
      await _db.run([
        Sql(
          'UPDATE tasks SET completed=NULL,updated=? WHERE id=? AND completed IS NOT NULL',
          [timestamp, id],
        ),
      ]);
      return;
    }
    await _db.run([
      Sql(
        'INSERT OR IGNORE INTO user_rewards '
        "SELECT 'task:' || id,reward,4,? FROM tasks WHERE id=? AND completed IS NULL",
        [timestamp, id],
      ),
      _daily(dayKey(now), tasks: 1),
      Sql(
        'UPDATE tasks SET completed=?,updated=? WHERE id=? AND completed IS NULL',
        [timestamp, timestamp, id],
      ),
      ..._badges(now),
    ], transaction: true);
  }

  @override
  Future<void> deleteTask(String id) async {
    await _db.run([
      Sql('DELETE FROM tasks WHERE id=?', [id]),
    ]);
  }

  static Sql _daily(
    String day, {
    int tasks = 0,
    int focus = 0,
    int breaks = 0,
  }) => Sql(
    'INSERT INTO daily_statistics(day,tasks,focus,breaks) '
    'SELECT ?,?,?,? WHERE changes()=1 ON CONFLICT(day) DO UPDATE SET '
    'tasks=tasks+excluded.tasks,focus=focus+excluded.focus,breaks=breaks+excluded.breaks',
    [day, tasks, focus, breaks],
  );

  List<Sql> _badges(DateTime now) {
    final local = now.toLocal();
    final days = [
      for (var offset = 0; offset < 3; offset++)
        dayKey(DateTime(local.year, local.month, local.day - offset)),
    ];
    return [
      Sql(
        "INSERT OR IGNORE INTO achievements SELECT 'firstTask',? WHERE EXISTS(SELECT 1 FROM daily_statistics WHERE tasks>0)",
        [_ms(now)],
      ),
      Sql(
        "INSERT OR IGNORE INTO achievements SELECT 'fiveTasks',? WHERE (SELECT sum(tasks) FROM daily_statistics)>=5",
        [_ms(now)],
      ),
      Sql(
        "INSERT OR IGNORE INTO achievements SELECT 'firstFocus',? WHERE EXISTS(SELECT 1 FROM daily_statistics WHERE focus>0)",
        [_ms(now)],
      ),
      Sql(
        "INSERT OR IGNORE INTO achievements SELECT 'firstBreak',? WHERE EXISTS(SELECT 1 FROM daily_statistics WHERE breaks>0)",
        [_ms(now)],
      ),
      Sql(
        "INSERT OR IGNORE INTO achievements SELECT 'threeDays',? WHERE (SELECT count(*) FROM daily_statistics WHERE day IN (?,?,?))=3",
        [_ms(now), ...days],
      ),
    ];
  }

  @override
  Future<void> finishTimer(Session session, TimerState next) async {
    final focus = session.period == Period.focus;
    final source = 'period:${session.id}';
    final time = _ms(session.endedAt);
    await _db.run([
      Sql(
        'INSERT OR IGNORE INTO pomodoro_sessions VALUES (?,?,?,?,?,?,(SELECT id FROM tasks WHERE id=?))',
        [
          session.id,
          session.period.index,
          _ms(session.startedAt),
          time,
          session.elapsedSeconds,
          session.skipped ? 1 : 0,
          session.taskId,
        ],
      ),
      if (!session.skipped)
        Sql(
          'INSERT OR IGNORE INTO user_rewards SELECT ?,?,?,? WHERE changes()=1',
          [source, focus ? 25 : 8, focus ? 5 : 2, time],
        ),
      if (!session.skipped)
        _daily(
          dayKey(session.endedAt),
          focus: focus ? session.elapsedSeconds : 0,
          breaks: focus ? 0 : 1,
        ),
      if (!session.skipped && focus && session.taskId != null)
        Sql(
          'UPDATE tasks SET actual=actual+?,updated=? WHERE id=? AND changes()=1',
          [session.elapsedSeconds, time, session.taskId],
        ),
      _put('active_timer', _timerJson(next)),
      ..._badges(session.endedAt),
    ], transaction: true);
  }

  @override
  Future<void> saveTimer(TimerState timer) async {
    await _db.run([_put('active_timer', _timerJson(timer))]);
  }

  @override
  Future<void> savePreferences(
    Preferences settings, {
    TimerState? timer,
  }) async {
    await _db.run([
      _put('user_settings', settings.toJson()),
      if (timer != null) _put('active_timer', _timerJson(timer)),
    ], transaction: true);
  }

  @override
  Future<void> unlock(String item, int cost, DateTime now) async {
    if (cost <= 0) throw ArgumentError.value(cost);
    await _db.run([
      Sql(
        'INSERT OR IGNORE INTO character_unlocks SELECT ?,? '
        'WHERE (SELECT coalesce(sum(coins),0) FROM user_rewards)>=?',
        [item, _ms(now), cost],
      ),
      Sql('INSERT INTO user_rewards SELECT ?,0,?,? WHERE changes()=1', [
        'unlock:$item',
        -cost,
        _ms(now),
      ]),
    ], transaction: true);
  }

  @override
  Future<String> exportJson() async {
    const tables = [
      'tasks',
      'pomodoro_sessions',
      'user_settings',
      'active_timer',
      'user_rewards',
      'achievements',
      'character_unlocks',
      'daily_statistics',
    ];
    final rows = await _db.run(
      tables.map((table) => Sql('SELECT * FROM $table')).toList(),
      transaction: true,
    );
    return const JsonEncoder.withIndent('  ').convert({
      'version': schemaVersion,
      for (final (index, table) in tables.indexed) table: rows[index],
    });
  }

  @override
  Future<void> close() => _db.close();
}

int? _ms(DateTime? value) => value?.millisecondsSinceEpoch;
DateTime? _date(Object? value) => value is int
    ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
    : null;
Map<String, Object?> _payload(Row row) =>
    jsonDecode(row['value'] as String) as Map<String, Object?>;
Sql _put(String table, Map<String, Object?> value) => Sql(
  'INSERT INTO $table VALUES(1,?) ON CONFLICT(id) DO UPDATE SET value=excluded.value',
  [jsonEncode(value)],
);

Task _task(Row row) => Task(
  id: row['id'] as String,
  title: row['title'] as String,
  description: row['description'] as String,
  category: row['category'] as String,
  priority: Priority.values[row['priority'] as int],
  estimatedMinutes: row['estimate'] as int,
  actualSeconds: row['actual'] as int,
  createdAt: _date(row['created'])!,
  updatedAt: _date(row['updated'])!,
  dueDate: _date(row['due']),
  completedAt: _date(row['completed']),
  rewardPoints: row['reward'] as int,
);

Session _session(Row row) => Session(
  id: row['id'] as String,
  period: Period.values[row['period'] as int],
  startedAt: _date(row['started'])!,
  endedAt: _date(row['ended'])!,
  elapsedSeconds: row['elapsed'] as int,
  skipped: row['skipped'] == 1,
  taskId: row['task_id'] as String?,
);

Map<String, Object?> _timerJson(TimerState timer) => {
  'period': timer.period.name,
  'status': timer.status.name,
  'id': timer.id,
  'task': timer.taskId,
  'started': _ms(timer.startedAt),
  'target': _ms(timer.targetAt),
  'remaining': timer.remainingMs,
  'total': timer.totalMs,
  'count': timer.completedFocus,
  'warned': timer.warned,
};

TimerState _timerFromJson(Row row) => TimerState(
  period: Period.values.byName(row['period'] as String),
  status: RunStatus.values.byName(row['status'] as String),
  id: row['id'] as String?,
  taskId: row['task'] as String?,
  startedAt: _date(row['started']),
  targetAt: _date(row['target']),
  remainingMs: row['remaining'] as int,
  totalMs: row['total'] as int,
  completedFocus: row['count'] as int,
  warned: row['warned'] as bool,
);
