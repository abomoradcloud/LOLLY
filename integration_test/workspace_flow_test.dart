import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lolly/application/workspace.dart';
import 'package:lolly/data/lolly_sprite_library.dart';
import 'package:lolly/domain/focus.dart';
import 'package:lolly/domain/models.dart';
import 'package:lolly/domain/personality.dart';
import 'package:lolly/platform/platform_services.dart';
import 'package:lolly/presentation/app.dart';
import 'package:lolly/presentation/sprite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('creates and completes a task and restores a paused timer', (
    tester,
  ) async {
    final title = 'Integration task ${DateTime.now().millisecondsSinceEpoch}';
    final catalog = DialogueCatalog.fromJson(
      await rootBundle.loadString('assets/dialogue.json'),
    );
    Future<void> withWorkspace(Future<void> Function(Workspace) verify) async {
      final repository = await openRepository();
      try {
        final sprites = await LollySpriteLibrary.load(rootBundle);
        final workspace = Workspace(
          repository,
          createPlatformServices(),
          SystemClock(),
          catalog,
          sprites: sprites,
        );
        try {
          expect(sprites.issues, isEmpty);
          await workspace.initialize();
          await tester.pumpWidget(LollyApp(workspace: workspace));
          await tester.pump(const Duration(milliseconds: 300));
          await verify(workspace);
        } finally {
          try {
            await tester.pumpWidget(const SizedBox.shrink());
          } finally {
            workspace.dispose();
          }
        }
      } finally {
        await repository.close();
      }
    }

    Future<void> waitFor(bool Function() isReady) async {
      for (var i = 0; i < 50 && !isReady(); i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(isReady(), isTrue);
    }

    late final Task task;
    late final int remaining;
    await withWorkspace((workspace) async {
      expect(find.byType(LollySprite), findsOneWidget);
      final quickAdd = find.byKey(const ValueKey('quick-add'));
      final input = find.byKey(const ValueKey('quick-task-title'));
      await tester.ensureVisible(input);
      await tester.enterText(input, title);
      await tester.tap(quickAdd);
      await waitFor(() => workspace.tasks.any((task) => task.title == title));
      await tester.pump(const Duration(milliseconds: 350));
      task = workspace.tasks.singleWhere((task) => task.title == title);
      final actions = find.byTooltip('Actions for $title');
      await tester.ensureVisible(actions);
      await tester.tap(actions);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Focus on this'));
      await tester.pump(const Duration(milliseconds: 300));

      final timer = find.byKey(const ValueKey('start-focus'));
      await tester.ensureVisible(timer);
      await tester.tap(timer);
      await waitFor(() => workspace.timer.status == RunStatus.running);
      expect(workspace.timer.taskId, task.id);
      await tester.tap(timer);
      await waitFor(() => workspace.timer.status == RunStatus.paused);
      remaining = workspace.timer.remainingMs;
    });

    await withWorkspace((workspace) async {
      expect(workspace.timer.status, RunStatus.paused);
      expect(workspace.timer.remainingMs, remaining);
      expect(workspace.timer.taskId, task.id);
      final complete = find.byKey(ValueKey('task-check-${task.id}'));
      await tester.ensureVisible(complete);
      await tester.tap(complete);
      await waitFor(
        () =>
            workspace.tasks.any((item) => item.id == task.id && item.completed),
      );
      expect(workspace.reaction.value.pose, anyOf(Pose.happy, Pose.celebrate));
      expect(workspace.progress.badges, contains('firstTask'));
      await workspace.reset();
      await workspace.deleteTask(task);
    });
  });
}
