import 'dart:io';

import 'package:lolly/domain/lolly_animation.dart';
import 'package:lolly/domain/models.dart';
import 'package:lolly/domain/personality.dart';
import 'package:test/test.dart';

void main() {
  const prefs = Preferences();
  late LollyCharacterController controller;
  late List<Pose> completed;
  Duration ms(int value) => Duration(milliseconds: value);

  setUp(() {
    completed = [];
    controller = LollyCharacterController(
      DialogueCatalog({
        CompanionEvent.taskDone: ['برافو!', 'أهو ده الشغل!'],
        CompanionEvent.dance: ['وسع كده!'],
        CompanionEvent.hovered: ['شايفاك!', 'أنا هنا.'],
      }),
      onCompleted: completed.add,
    );
  });

  test('focus warning fires once and departure returns to waiting', () {
    void event(CompanionEvent event, int at) =>
        controller.emit(event, ms(at), prefs, id: 'session');
    event(CompanionEvent.focusSoon, 0);
    expect(controller.current.pose, Pose.idle);
    event(CompanionEvent.focusStart, 10);
    expect(controller.current.pose, Pose.focus);
    event(CompanionEvent.focusSoon, 100);
    expect(controller.current.pose, Pose.preparingToLeave);
    event(CompanionEvent.focusSoon, 500);
    expect(controller.current.startedAt, ms(100));
    event(CompanionEvent.focusEnd, 600);
    expect(controller.current.pose, Pose.leaving);
    controller.advance(ms(1160), prefs);
    expect(controller.current.pose, Pose.waiting);
    event(CompanionEvent.focusEnd, 2000);
    expect(controller.current.pose, Pose.waiting);
    expect(completed, [Pose.leaving]);
  });

  test('happy ends at clip duration and restores focus', () {
    controller.emit(CompanionEvent.focusStart, ms(0), prefs);
    controller.emit(CompanionEvent.taskDone, ms(2000), prefs, id: 'a');
    expect(controller.current.pose, Pose.happy);
    controller.advance(ms(3120), prefs);
    expect(controller.current.pose, Pose.focus);
    expect(completed, [Pose.happy]);
  });

  test('earned achievement follows happy and blocks lower-priority motion', () {
    controller.emit(CompanionEvent.taskDone, ms(0), prefs, id: 'a');
    controller.emit(CompanionEvent.achievement, ms(0), prefs, id: 'badge');
    expect(controller.current.pose, Pose.happy);
    controller.advance(ms(1120), prefs);
    expect(controller.current.pose, Pose.celebrate);
    controller.emit(CompanionEvent.dance, ms(1300), prefs);
    controller.emit(CompanionEvent.focusStart, ms(1500), prefs);
    expect(controller.current.pose, Pose.celebrate);
    controller.advance(ms(3360), prefs);
    expect(controller.current.pose, Pose.focus);
    expect(completed, [Pose.happy, Pose.celebrate]);
  });

  test('two different completions shortly apart dance and duplicate IDs do not restart it', () {
    controller.emit(CompanionEvent.taskDone, ms(0), prefs, id: 'a');
    controller.emit(CompanionEvent.taskDone, ms(1300), prefs, id: 'b');
    expect(controller.current.pose, Pose.dance);
    controller.emit(CompanionEvent.taskDone, ms(1500), prefs, id: 'b');
    expect(controller.current.startedAt, ms(1300));
    controller.advance(ms(3540), prefs);
    expect(controller.current.pose, Pose.idle);
  });

  test(
    'speech expires, respects cooldown and does not repeat consecutively',
    () {
      controller.emit(CompanionEvent.hovered, ms(0), prefs);
      final first = controller.current.line;
      expect(first, isNotNull);
      controller.advance(ms(4000), prefs);
      expect(controller.current.line, isNull);
      controller.emit(CompanionEvent.hovered, ms(4100), prefs);
      expect(controller.current.line, isNull);
      controller.emit(CompanionEvent.hovered, ms(9000), prefs);
      expect(controller.current.line, isNot(first));
      controller.clearDialogue();
      controller.emit(
        CompanionEvent.taskDone,
        ms(12000),
        const Preferences(silent: true),
      );
      expect(controller.current.line, isNull);
    },
  );

  test(
    'sleep returns with comeback and hidden focus still changes steady pose',
    () {
      controller.emit(CompanionEvent.sleepy, ms(0), prefs);
      expect(controller.current.pose, Pose.sleepy);
      controller.hide();
      controller.show(ms(1000), prefs);
      expect(controller.current.pose, Pose.comeback);
      controller.advance(ms(1560), prefs);
      expect(controller.current.pose, Pose.idle);
      controller.hide();
      controller.emit(CompanionEvent.focusStart, ms(2000), prefs);
      controller.emit(CompanionEvent.focusSoon, ms(3000), prefs);
      controller.show(ms(4000), prefs);
      expect(controller.current.pose, Pose.focus);
    },
  );

  test(
    'supplied manifest maps all eleven states and includes frame durations',
    () {
      final manifest = LollyAnimations.fromJson(
        File('assets/characters/lolly/animations.json').readAsStringSync(),
      );
      expect(manifest.sheets.length, 8);
      for (final pose in Pose.values) {
        final sheet = manifest.sheets[manifest[pose].source]!;
        expect((sheet.width, sheet.height, sheet.count), (32, 32, 8));
        expect(manifest.orderFor(pose), everyElement(inInclusiveRange(0, 7)));
      }
      final idle = LollyAnimationController(manifest, Pose.idle);
      expect(
        (idle.frameAt(ms(0)), idle.frameAt(ms(220)), idle.frameAt(ms(1760))),
        (0, 1, 0),
      );
      final leaving = LollyAnimationController(manifest, Pose.leaving);
      expect(leaving.frameAt(ms(1500)), 3);
      expect(leaving.frameAt(ms(500), reducedMotion: true), 0);
      expect(
        () => LollyAnimations.fromJson(
          '{"animations":[],"logical_frame_size":[32,32]}',
        ),
        throwsFormatException,
      );
    },
  );
}
