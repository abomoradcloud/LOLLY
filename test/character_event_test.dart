import 'package:flutter_test/flutter_test.dart';
import 'package:lolly/application/workspace.dart';
import 'package:lolly/data/snapshot_repository.dart';
import 'package:lolly/domain/models.dart';
import 'package:lolly/domain/personality.dart';
import 'package:lolly/platform/platform_services.dart';

import 'unit/focus_test.dart' show FakeClock;
import 'unit/snapshot_repository_test.dart' show MemoryRecord;

void main() {
  test(
    'workspace persists warning once and completes hidden Pomodoro',
    () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 4, 12));
      final repository = SnapshotRepository(MemoryRecord());
      final workspace = Workspace(
        repository,
        _NoPlatform(),
        clock,
        DialogueCatalog({}),
      );
      await workspace.initialize();
      addTearDown(workspace.dispose);

      void move(Duration duration) {
        clock.wall = clock.wall.add(duration);
        clock.monotonic += duration;
      }

      await workspace.start();
      expect(workspace.reaction.value.pose, Pose.focus);
      move(const Duration(minutes: 15));
      await workspace.tick();
      final warning = workspace.reaction.value;
      expect(warning.pose, Pose.preparingToLeave);
      expect((await repository.load()).timer.warned, isTrue);
      await workspace.tick();
      expect(workspace.reaction.value, same(warning));
      workspace.setCharacterVisible(false);
      move(const Duration(minutes: 10));
      await workspace.tick();
      workspace.setCharacterVisible(true);
      expect(workspace.timer.period, Period.shortBreak);
      expect(workspace.sessions.length, 1);
      expect(workspace.reaction.value.pose, Pose.waiting);
      await workspace.tick();
      expect(workspace.sessions.length, 1);
    },
  );
}

final class _NoPlatform extends PlatformServices {
  @override
  bool get hasFloatingCompanion => false;
  @override
  bool get hasAudio => false;
  @override
  bool get hasNotifications => false;
  @override
  Future<void> sound(
    CompanionEvent event,
    Preferences settings, {
    Duration? duration,
  }) async {}
  @override
  Future<void> stopSound() async {}
  @override
  Future<void> schedule(Period period, DateTime target) async {}
  @override
  Future<void> cancelNotification() async {}
  @override
  Future<void> notify(Period period) async {}
}
