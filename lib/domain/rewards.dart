import 'models.dart';

const taskRewardXp = 20;
const taskRewardCoins = 4;
const taskBadgeTarget = 5;
const streakBadgeTarget = 3;
const visibleSessionCount = 150;

({int xp, int coins}) periodReward(Period period) =>
    period == Period.focus ? (xp: 25, coins: 5) : (xp: 8, coins: 2);

List<String> recentDayKeys(DateTime now, int count) {
  final local = now.toLocal();
  return [
    for (var offset = 0; offset < count; offset++)
      dayKey(DateTime(local.year, local.month, local.day - offset)),
  ];
}

Set<String> badgesFor(Iterable<Daily> days, DateTime now) {
  var tasks = 0;
  var hasFocus = false;
  var hasBreak = false;
  final activeDays = <String>{};
  for (final day in days) {
    tasks += day.tasks;
    hasFocus |= day.focusSeconds > 0;
    hasBreak |= day.breaks > 0;
    if (day.tasks > 0 || day.focusSeconds > 0 || day.breaks > 0) {
      activeDays.add(day.day);
    }
  }
  return {
    if (tasks > 0) 'firstTask',
    if (tasks >= taskBadgeTarget) 'fiveTasks',
    if (hasFocus) 'firstFocus',
    if (hasBreak) 'firstBreak',
    if (recentDayKeys(now, streakBadgeTarget).every(activeDays.contains))
      'threeDays',
  };
}
