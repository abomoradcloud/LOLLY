import 'focus.dart';
import 'models.dart';

final class WorkspaceData {
  const WorkspaceData(
    this.tasks,
    this.sessions,
    this.settings,
    this.timer,
    this.progress,
  );
  final List<Task> tasks;
  final List<Session> sessions;
  final Preferences settings;
  final TimerState timer;
  final Progress progress;
}

abstract interface class WorkspaceRepository {
  Future<WorkspaceData> load();
  Future<void> saveTask(String id, TaskDraft draft, DateTime now);
  Future<void> setTaskCompleted(String id, bool completed, DateTime now);
  Future<void> deleteTask(String id);
  Future<void> saveTimer(TimerState timer);
  Future<void> finishTimer(Session session, TimerState next);
  Future<void> savePreferences(Preferences settings, {TimerState? timer});
  Future<void> unlock(String item, int cost, DateTime now);
  Future<String> exportJson();
  Future<void> close();
}
