import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lolly/application/workspace.dart';
import 'package:lolly/data/snapshot_repository.dart';
import 'package:lolly/domain/focus.dart';
import 'package:lolly/domain/models.dart';
import 'package:lolly/domain/personality.dart';
import 'package:lolly/platform/platform_services.dart';
import 'package:lolly/presentation/app.dart';
import 'package:lolly/presentation/sprite.dart';

import 'unit/snapshot_repository_test.dart' show MemoryRecord;

void main() {
  testWidgets('creates and completes a task from the dashboard', (
    tester,
  ) async {
    final workspace = Workspace(
      SnapshotRepository(MemoryRecord()),
      _TestPlatform(),
      SystemClock(),
      DialogueCatalog({
        CompanionEvent.taskDone: ['برافو عليك يا وحش!'],
      }),
    );
    await workspace.initialize();
    try {
      await tester.pumpWidget(LollyApp(workspace: workspace));
      final quickAdd = find.byKey(const ValueKey('quick-add'));
      await tester.ensureVisible(quickAdd);
      await tester.tap(quickAdd);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(
        find.byKey(const ValueKey('task-title')),
        'Read a chapter',
      );
      await tester.tap(find.byKey(const ValueKey('save-task')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final task = workspace.tasks.single;
      expect(task.title, 'Read a chapter');
      final complete = find.byKey(ValueKey('task-check-${task.id}'));
      await tester.ensureVisible(complete);
      await tester.tap(complete);
      await tester.pump();
      expect(workspace.tasks.single.completed, isTrue);
      expect(workspace.progress.coins, 4);
      expect(workspace.reaction.value.pose, Pose.happy);
      expect(find.text('برافو عليك يا وحش!'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      workspace.dispose();
    }
  });

  testWidgets(
    'shows an idle sprite, focus controls and quick add at compact and desktop sizes',
    (tester) async {
      final workspace = Workspace(
        SnapshotRepository(MemoryRecord()),
        _TestPlatform(),
        SystemClock(),
        DialogueCatalog({}),
      );
      await workspace.initialize();
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      try {
        for (final size in [const Size(390, 844), const Size(1280, 850)]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(LollyApp(workspace: workspace));
          await tester.pump(const Duration(milliseconds: 300));
          expect(find.byType(LollySprite), findsOneWidget);
          expect(
            tester.widget<LollySprite>(find.byType(LollySprite)).pose,
            Pose.idle,
          );
          expect(find.byKey(const ValueKey('timer-display')), findsOneWidget);
          expect(find.byKey(const ValueKey('quick-add')), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        workspace.dispose();
      }
    },
  );
}

final class _TestPlatform extends PlatformServices {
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
