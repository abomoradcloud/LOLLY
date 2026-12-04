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
    Future<Workspace> open() async {
      final repository = await openRepository();
      final sprites = await LollySpriteLibrary.load(rootBundle);
      expect(sprites.issues, isEmpty);
      final workspace = Workspace(
        repository,
        createPlatformServices(),
        SystemClock(),
        catalog,
        sprites: sprites,
      );
      await workspace.initialize();
      return workspace;
    }

    Future<void> waitFor(bool Function() isReady) async {
      for (var i = 0; i < 50 && !isReady(); i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      expect(isReady(), isTrue);
    }

    var workspace = await open();
    Future<void> mount() async {
      await waitFor(() => workspace.loaded);
      await tester.pumpWidget(LollyApp(workspace: workspace));
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> close() async {
      await tester.pumpWidget(const SizedBox.shrink());
      workspace.dispose();
      await workspace.repository.close();
    }

    await mount();
    try {
      expect(find.byType(LollySprite), findsOneWidget);
      final quickAdd = find.byKey(const ValueKey('quick-add'));
      await tester.ensureVisible(quickAdd);
      await tester.tap(quickAdd);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byKey(const ValueKey('task-title')), title);
      await tester.tap(find.byKey(const ValueKey('save-task')));
      await waitFor(() => workspace.tasks.any((task) => task.title == title));
      await tester.pump(const Duration(milliseconds: 350));
      final task = workspace.tasks.singleWhere((task) => task.title == title);
      final complete = find.byKey(ValueKey('task-check-${task.id}'));
      await tester.ensureVisible(complete);
      await tester.tap(complete);
      await waitFor(
        () =>
            workspace.tasks.any((item) => item.id == task.id && item.completed),
      );
      expect(workspace.reaction.value.pose, anyOf(Pose.happy, Pose.celebrate));
      expect(workspace.progress.badges, contains('firstTask'));

      final timer = find.byKey(const ValueKey('start-focus'));
      await tester.ensureVisible(timer);
      await tester.tap(timer);
      await waitFor(() => workspace.timer.status == RunStatus.running);
      await tester.tap(timer);
      await waitFor(() => workspace.timer.status == RunStatus.paused);
      final remaining = workspace.timer.remainingMs;

      await close();
      workspace = await open();
      await mount();
      expect(workspace.timer.status, RunStatus.paused);
      expect(workspace.timer.remainingMs, remaining);
      expect(
        workspace.tasks.singleWhere((item) => item.id == task.id).completed,
        isTrue,
      );
      await workspace.reset();
      await workspace.deleteTask(task);
    } finally {
      await close();
    }
  });
}
