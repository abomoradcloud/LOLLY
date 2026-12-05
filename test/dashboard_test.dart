import 'package:flutter/services.dart';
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
      await tester.tap(quickAdd);
      await tester.pump();
      expect(workspace.tasks, isEmpty);
      final title = find.byKey(const ValueKey('quick-task-title'));
      await tester.enterText(title, 'Read a chapter');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 300));
      final task = workspace.tasks.single;
      expect(task.title, 'Read a chapter');
      await tester.enterText(title, 'Review the slides');
      await tester.tap(quickAdd);
      await tester.pump();
      expect(
        workspace.tasks.map((item) => item.title),
        contains('Review the slides'),
      );
      final complete = find.byKey(ValueKey('task-check-${task.id}'));
      await tester.ensureVisible(complete);
      await tester.tap(complete);
      await tester.pump();
      expect(
        workspace.tasks.singleWhere((item) => item.id == task.id).completed,
        isTrue,
      );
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

  testWidgets('shows the web companion when the stage scrolls out of view', (
    tester,
  ) async {
    final workspace = Workspace(
      SnapshotRepository(MemoryRecord()),
      _TestPlatform(hasPageCompanion: true),
      SystemClock(),
      DialogueCatalog({}),
    );
    await workspace.initialize();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final companion = find.byKey(const ValueKey('page-companion'));
    try {
      final app = LollyApp(workspace: workspace);
      for (final size in [const Size(390, 560), const Size(1280, 850)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(app);
        await tester.pump();
        expect(companion, findsNothing);
        if (workspace.timer.status == RunStatus.ready) await workspace.start();
        await tester.pump();
        expect(companion, findsNothing);
        final tasks = find.text('Tasks');
        await tester.tap(tasks.last);
        await tester.pump();
        expect(companion, findsOneWidget);
        await tester.tap(companion);
        await tester.pump();
        expect(find.text('Focus timer'), findsOneWidget);
        await tester.tap(
          find.text(size.width < 760 ? 'Home' : 'Dashboard').first,
        );
        await tester.pump();
        await tester.pump();
        expect(companion, findsNothing);
        if (size.width < 760) {
          await tester.drag(
            find.byKey(const PageStorageKey('/')),
            const Offset(0, -650),
          );
          await tester.pump();
          await tester.pump();
          expect(companion, findsOneWidget);
          await workspace.pause();
          await tester.pump();
          expect(companion, findsOneWidget);
          await tester.drag(
            find.byKey(const PageStorageKey('/')),
            const Offset(0, 800),
          );
          await tester.pumpAndSettle();
          expect(companion, findsNothing);
        }
      }
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      workspace.dispose();
    }
  });
}

final class _TestPlatform extends PlatformServices {
  _TestPlatform({this.hasPageCompanion = false});

  @override
  final bool hasPageCompanion;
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
