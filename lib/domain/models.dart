enum Priority { low, normal, high }

enum TaskFilter { all, today, upcoming, completed }

enum TaskOrder { dueDate, priority, newest }

enum Period { focus, shortBreak, longBreak }

enum RunStatus { ready, running, paused }

enum Style { system, light, dark }

enum CompanionEvent {
  idle,
  taskDone,
  taskCreated,
  achievement,
  dance,
  focusStart,
  focusSoon,
  focusEnd,
  breakStart,
  breakEnd,
  pause,
  procrastinate,
  sleepy,
  userReturned,
  tapped,
  hovered,
  focusTap,
  reset,
}

enum Pose {
  idle,
  happy,
  dance,
  celebrate,
  focus,
  waiting,
  preparingToLeave,
  leaving,
  annoyed,
  sleepy,
  comeback,
}

final class Task {
  const Task({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.priority,
    required this.estimatedMinutes,
    required this.actualSeconds,
    required this.createdAt,
    required this.updatedAt,
    required this.rewardPoints,
    this.dueDate,
    this.completedAt,
  });

  final String id, title, description, category;
  final Priority priority;
  final int estimatedMinutes, actualSeconds, rewardPoints;
  final DateTime createdAt, updatedAt;
  final DateTime? dueDate, completedAt;
  bool get completed => completedAt != null;
}

final class TaskDraft {
  const TaskDraft({
    required this.title,
    this.description = '',
    this.category = 'Personal',
    this.priority = Priority.normal,
    this.estimatedMinutes = 25,
    this.dueDate,
  });
  final String title, description, category;
  final Priority priority;
  final int estimatedMinutes;
  final DateTime? dueDate;

  void validate() {
    if (title.trim().isEmpty || title.trim().length > 120) {
      throw const FormatException('Enter a task title of 1 to 120 characters.');
    }
    if (category.trim().length > 40 || description.length > 2000) {
      throw const FormatException('The category or description is too long.');
    }
    if (estimatedMinutes < 1 || estimatedMinutes > 720) {
      throw const FormatException(
        'An estimate must be between 1 and 720 minutes.',
      );
    }
  }
}

String dayKey(DateTime value) {
  final day = value.toLocal();
  return '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}

DateTime dayStart(DateTime value) {
  final day = value.toLocal();
  return DateTime(day.year, day.month, day.day);
}

List<Task> filterTasks(
  Iterable<Task> tasks, {
  required DateTime now,
  TaskFilter filter = TaskFilter.all,
  TaskOrder order = TaskOrder.dueDate,
  String search = '',
  String? category,
  Priority? priority,
}) {
  final today = dayStart(now);
  final query = search.trim().toLowerCase();
  final filtered = tasks.where((task) {
    final due = task.dueDate;
    final matches = switch (filter) {
      TaskFilter.all => true,
      TaskFilter.today =>
        !task.completed && (due == null || !dayStart(due).isAfter(today)),
      TaskFilter.upcoming =>
        !task.completed && due != null && dayStart(due).isAfter(today),
      TaskFilter.completed => task.completed,
    };
    return matches &&
        (category == null || category == task.category) &&
        (priority == null || priority == task.priority) &&
        '${task.title} ${task.category} ${task.description}'
            .toLowerCase()
            .contains(query);
  }).toList();
  filtered.sort((a, b) {
    if (a.completed != b.completed) return a.completed ? 1 : -1;
    int dueOrder() => switch ((a.dueDate, b.dueDate)) {
      (final DateTime left, final DateTime right) => left.compareTo(right),
      (DateTime(), null) => -1,
      (null, DateTime()) => 1,
      _ => 0,
    };
    final difference = switch (order) {
      TaskOrder.dueDate => dueOrder(),
      TaskOrder.priority => b.priority.index.compareTo(a.priority.index),
      TaskOrder.newest => b.createdAt.compareTo(a.createdAt),
    };
    return difference == 0 ? b.createdAt.compareTo(a.createdAt) : difference;
  });
  return filtered;
}

final class Preferences {
  const Preferences({
    this.focus = 25,
    this.shortBreak = 5,
    this.longBreak = 15,
    this.cycle = 4,
    this.style = Style.system,
    this.intensity = 2,
    this.silent = false,
    this.departures = true,
    this.reducedMotion = false,
    this.sleepAfterMinutes = 30,
    this.muted = false,
    this.music = true,
    this.notifications = true,
    this.master = 0.65,
    this.musicVolume = 0.55,
    this.effects = 0.7,
    this.palette = 'turquoise',
    this.companionSize = 1,
    this.companionX,
    this.companionY,
    this.clickThrough = false,
    this.autoShowCompanion = false,
    this.androidOverlay = false,
  });

  factory Preferences.fromJson(Map<String, Object?> map) {
    return Preferences(
      focus: (map['focus'] as int? ?? 25).clamp(1, 180),
      shortBreak: (map['shortBreak'] as int? ?? 5).clamp(1, 60),
      longBreak: (map['longBreak'] as int? ?? 15).clamp(1, 90),
      cycle: (map['cycle'] as int? ?? 4).clamp(1, 12),
      style: Style.values.byName(map['style'] as String? ?? 'system'),
      intensity: (map['intensity'] as int? ?? 2).clamp(1, 3),
      silent: map['silent'] as bool? ?? false,
      departures: map['departures'] as bool? ?? true,
      reducedMotion: map['reducedMotion'] as bool? ?? false,
      sleepAfterMinutes: (map['sleepAfterMinutes'] as int? ?? 30).clamp(5, 120),
      muted: map['muted'] as bool? ?? false,
      music: map['music'] as bool? ?? true,
      notifications: map['notifications'] as bool? ?? true,
      master: (map['master'] as num? ?? 0.65).toDouble().clamp(0, 1),
      musicVolume: (map['musicVolume'] as num? ?? 0.55).toDouble().clamp(0, 1),
      effects: (map['effects'] as num? ?? 0.7).toDouble().clamp(0, 1),
      palette: map['palette'] as String? ?? 'turquoise',
      companionSize: (map['companionSize'] as num? ?? 1).toDouble().clamp(
        0.75,
        1.75,
      ),
      companionX: map['companionX'] as int?,
      companionY: map['companionY'] as int?,
      clickThrough: map['clickThrough'] as bool? ?? false,
      autoShowCompanion: map['autoShowCompanion'] as bool? ?? false,
      androidOverlay: map['androidOverlay'] as bool? ?? false,
    );
  }

  final int focus, shortBreak, longBreak, cycle, intensity;
  final int sleepAfterMinutes;
  final bool reducedMotion;
  final Style style;
  final bool silent, departures, muted, music, notifications, clickThrough;
  final bool autoShowCompanion, androidOverlay;
  final double master, musicVolume, effects, companionSize;
  final String palette;
  final int? companionX, companionY;

  int seconds(Period period) =>
      60 *
      switch (period) {
        Period.focus => focus,
        Period.shortBreak => shortBreak,
        Period.longBreak => longBreak,
      };

  Map<String, Object?> toJson() => {
    'focus': focus,
    'shortBreak': shortBreak,
    'longBreak': longBreak,
    'cycle': cycle,
    'style': style.name,
    'intensity': intensity,
    'silent': silent,
    'departures': departures,
    'reducedMotion': reducedMotion,
    'sleepAfterMinutes': sleepAfterMinutes,
    'muted': muted,
    'music': music,
    'notifications': notifications,
    'master': master,
    'musicVolume': musicVolume,
    'effects': effects,
    'palette': palette,
    'companionSize': companionSize,
    'companionX': companionX,
    'companionY': companionY,
    'clickThrough': clickThrough,
    'autoShowCompanion': autoShowCompanion,
    'androidOverlay': androidOverlay,
  };
}

final class Session {
  const Session({
    required this.id,
    required this.period,
    required this.startedAt,
    required this.endedAt,
    required this.elapsedSeconds,
    required this.skipped,
    this.taskId,
  });

  final String id;
  final Period period;
  final DateTime startedAt, endedAt;
  final int elapsedSeconds;
  final bool skipped;
  final String? taskId;
}

final class Daily {
  const Daily(this.day, this.tasks, this.focusSeconds, this.breaks);
  final String day;
  final int tasks, focusSeconds, breaks;
  int get score =>
      ((tasks.clamp(0, 5) * 12) +
              ((focusSeconds ~/ 60).clamp(0, 60) ~/ 2) +
              (breaks > 0 ? 10 : 0))
          .clamp(0, 100);
}

final class Progress {
  const Progress({
    this.xp = 0,
    this.coins = 0,
    this.days = const [],
    this.badges = const {},
    this.unlocks = const {'turquoise'},
  });
  final int xp, coins;
  final List<Daily> days;
  final Set<String> badges, unlocks;
  int get level => 1 + xp ~/ 100;
  Daily today(DateTime now) =>
      days.where((d) => d.day == dayKey(now)).firstOrNull ??
      Daily(dayKey(now), 0, 0, 0);

  int streak(DateTime now) {
    final activeDays = days
        .where((d) => d.tasks > 0 || d.focusSeconds > 0 || d.breaks > 0)
        .map((d) => d.day)
        .toSet();
    final local = now.toLocal();
    var offset = activeDays.contains(dayKey(now)) ? 0 : 1;
    final start = offset;
    while (activeDays.contains(
      dayKey(DateTime(local.year, local.month, local.day - offset)),
    )) {
      offset++;
    }
    return offset - start;
  }
}

const badgeNames = {
  'firstTask': 'First step',
  'fiveTasks': 'Making moves',
  'firstFocus': 'In the zone',
  'firstBreak': 'Well rested',
  'threeDays': 'On a roll',
};
