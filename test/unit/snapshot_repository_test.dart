import 'dart:convert';

import 'package:lolly/data/snapshot_repository.dart';
import 'package:lolly/domain/focus.dart';
import 'package:lolly/domain/models.dart';
import 'package:test/test.dart';

void main() {
  late SnapshotRepository repository;
  late MemoryRecord store;
  final at = DateTime.utc(2026, 12, 4, 12);

  setUp(() {
    store = MemoryRecord();
    repository = SnapshotRepository(store);
  });

  test(
    'reloads tasks, due date, search fields and settings from the store',
    () async {
      final due = at.add(const Duration(days: 3));
      await repository.saveTask(
        'task',
        TaskDraft(
          title: ' Write a proposal ',
          description: 'Outline project',
          category: 'Work',
          dueDate: due,
          priority: Priority.high,
          estimatedMinutes: 15,
        ),
        at,
      );
      await repository.savePreferences(
        const Preferences(style: Style.dark, silent: true),
      );
      final restored = await SnapshotRepository(store).load();
      expect(restored.settings.style, Style.dark);
      expect(restored.settings.silent, isTrue);
      expect(restored.tasks.single.title, 'Write a proposal');
      expect(restored.tasks.single.dueDate, due);
      expect(
        filterTasks(
          restored.tasks,
          now: at,
          filter: TaskFilter.upcoming,
          priority: Priority.high,
          search: 'Outline',
          category: 'Work',
        ),
        hasLength(1),
      );
    },
  );

  test(
    'reopening and completing a task cannot grant extra coins or progress',
    () async {
      await repository.saveTask('task', const TaskDraft(title: 'Read'), at);
      await repository.setTaskCompleted('task', true, at);
      await repository.setTaskCompleted('task', false, at);
      await repository.setTaskCompleted('task', true, at);
      final result = await repository.load();
      expect(result.progress.xp, 20);
      expect(result.progress.coins, 4);
      expect(result.progress.today(at).tasks, 1);
      expect(result.progress.badges, contains('firstTask'));
      expect(result.tasks.single.completed, isTrue);
    },
  );

  test('persists timer warning, attributes focus once, and preserves history on deletion', () async {
    await repository.saveTask('task', const TaskDraft(title: 'Read'), at);
    final timer = TimerState(
      id: 'focus',
      taskId: 'task',
      startedAt: at,
    ).runningAt(at, 1500000, warned: true);
    await repository.saveTimer(timer);
    expect((await SnapshotRepository(store).load()).timer.warned, isTrue);
    final end = at.add(const Duration(minutes: 25));
    final session = Session(
      id: timer.id!,
      period: Period.focus,
      startedAt: at,
      endedAt: end,
      elapsedSeconds: 1500,
      skipped: false,
      taskId: timer.taskId,
    );
    final next = TimerState.ready(Period.shortBreak, const Preferences(), 1);
    await repository.finishTimer(session, next);
    await repository.finishTimer(session, next);
    final result = await repository.load();
    expect(result.tasks.single.actualSeconds, 1500);
    expect(result.progress.today(at).focusSeconds, 1500);
    expect(result.progress.xp, 25);
    expect(result.sessions, hasLength(1));
    expect(result.timer.completedFocus, 1);
    await repository.deleteTask('task');
    expect((await repository.load()).sessions.single.taskId, isNull);
  });

  test('credits breaks and spends coins once per unlock', () async {
    for (var i = 0; i < 4; i++) {
      await repository.saveTask('task-$i', const TaskDraft(title: 'Read'), at);
      await repository.setTaskCompleted('task-$i', true, at);
    }
    final timer = TimerState(
      id: 'break',
      startedAt: at,
      period: Period.shortBreak,
    ).runningAt(at, 300000);
    await repository.saveTimer(timer);
    final end = at.add(const Duration(minutes: 5));
    await repository.finishTimer(
      Session(
        id: timer.id!,
        period: timer.period,
        startedAt: at,
        endedAt: end,
        elapsedSeconds: 300,
        skipped: false,
      ),
      TimerState.ready(Period.focus, const Preferences(), 0),
    );
    await repository.unlock('rose', 15, at);
    await repository.unlock('rose', 15, at);
    final result = await repository.load();
    expect(result.progress.coins, 3);
    expect(result.progress.unlocks, contains('rose'));
    expect(result.progress.badges, contains('firstBreak'));
    final exported = jsonDecode(await repository.exportJson()) as Map;
    expect(exported['version'], 1);
    expect(exported['tasks'], hasLength(4));
  });

  test('failed validation preserves the last commit', () async {
    await repository.saveTask('task', const TaskDraft(title: 'Read'), at);
    final before = store.value;
    expect(
      () => repository.saveTask('task', const TaskDraft(title: ''), at),
      throwsFormatException,
    );
    expect(store.value, before);
  });
}

final class MemoryRecord implements WorkspaceRecordStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> update(String Function(String? current) change) async =>
      value = change(value);
  @override
  Future<void> close() async {}
}
