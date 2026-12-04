import '../domain/focus.dart';
import '../domain/models.dart';
import 'sql_driver.dart';

int? milliseconds(DateTime? value) => value?.millisecondsSinceEpoch;
DateTime? dateFromRecord(Object? value) => value is int
    ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
    : null;

Task taskFromRecord(Row row) => Task(
  id: row['id'] as String,
  title: row['title'] as String,
  description: row['description'] as String,
  category: row['category'] as String,
  priority: Priority.values[row['priority'] as int],
  estimatedMinutes: row['estimate'] as int,
  actualSeconds: row['actual'] as int,
  createdAt: dateFromRecord(row['created'])!,
  updatedAt: dateFromRecord(row['updated'])!,
  dueDate: dateFromRecord(row['due']),
  completedAt: dateFromRecord(row['completed']),
  rewardPoints: row['reward'] as int,
);

Row taskToRecord(Task task) => {
  'id': task.id,
  'title': task.title,
  'description': task.description,
  'category': task.category,
  'priority': task.priority.index,
  'estimate': task.estimatedMinutes,
  'actual': task.actualSeconds,
  'created': milliseconds(task.createdAt),
  'updated': milliseconds(task.updatedAt),
  'due': milliseconds(task.dueDate),
  'completed': milliseconds(task.completedAt),
  'reward': task.rewardPoints,
};

Session sessionFromRecord(Row row) => Session(
  id: row['id'] as String,
  period: Period.values[row['period'] as int],
  startedAt: dateFromRecord(row['started'])!,
  endedAt: dateFromRecord(row['ended'])!,
  elapsedSeconds: row['elapsed'] as int,
  skipped: row['skipped'] == 1,
  taskId: row['task_id'] as String?,
);

Row sessionToRecord(Session session) => {
  'id': session.id,
  'period': session.period.index,
  'started': milliseconds(session.startedAt),
  'ended': milliseconds(session.endedAt),
  'elapsed': session.elapsedSeconds,
  'skipped': session.skipped ? 1 : 0,
  'task_id': session.taskId,
};

Row timerToRecord(TimerState timer) => {
  'period': timer.period.name,
  'status': timer.status.name,
  'id': timer.id,
  'task': timer.taskId,
  'started': milliseconds(timer.startedAt),
  'target': milliseconds(timer.targetAt),
  'remaining': timer.remainingMs,
  'total': timer.totalMs,
  'count': timer.completedFocus,
  'warned': timer.warned,
};

TimerState timerFromRecord(Row row) => TimerState(
  period: Period.values.byName(row['period'] as String),
  status: RunStatus.values.byName(row['status'] as String),
  id: row['id'] as String?,
  taskId: row['task'] as String?,
  startedAt: dateFromRecord(row['started']),
  targetAt: dateFromRecord(row['target']),
  remainingMs: row['remaining'] as int,
  totalMs: row['total'] as int,
  completedFocus: row['count'] as int,
  warned: row['warned'] as bool,
);

Daily dailyFromRecord(Row row) => Daily(
  row['day'] as String,
  row['tasks'] as int,
  row['focus'] as int,
  row['breaks'] as int,
);

Row dailyToRecord(Daily day) => {
  'day': day.day,
  'tasks': day.tasks,
  'focus': day.focusSeconds,
  'breaks': day.breaks,
};
