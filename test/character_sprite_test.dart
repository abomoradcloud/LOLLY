import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lolly/data/lolly_sprite_library.dart';
import 'package:lolly/domain/models.dart';
import 'package:lolly/presentation/design.dart';
import 'package:lolly/presentation/lolly_bubble.dart';
import 'package:lolly/presentation/sprite.dart';
import 'package:material_ui/material_ui.dart';

class LocalSpriteBundle extends CachingAssetBundle {
  LocalSpriteBundle({this.missing});
  final String? missing;

  @override
  Future<ByteData> load(String key) async {
    if (key.endsWith(missing ?? '\u0000')) throw FlutterError('Missing $key');
    return ByteData.sublistView(await File(key).readAsBytes());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('all sprite rows decode with eight transparent 32×32 cells', () async {
    final sprites = await LollySpriteLibrary.load(LocalSpriteBundle());
    addTearDown(sprites.dispose);
    expect(sprites.issues, isEmpty);
    for (final pose in Pose.values) {
      final frame = sprites.frame(pose, 7, 'turquoise')!;
      expect((frame.image.width, frame.image.height), (256, 32));
      expect(frame.source, const Rect.fromLTWH(224, 0, 32, 32));
      final bytes = (await frame.image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      ))!;
      expect(bytes.getUint8(3), 0);
    }
  });

  test(
    'a missing sheet uses original idle art and missing manifest is controlled',
    () async {
      final sprites = await LollySpriteLibrary.load(
        LocalSpriteBundle(missing: 'happy_spritesheet.png'),
      );
      addTearDown(sprites.dispose);
      expect(sprites.issues.single, contains('happy_spritesheet.png'));
      expect(
        sprites.frame(Pose.happy, 7, 'turquoise')?.image,
        same(sprites.frame(Pose.idle, 0, 'turquoise')!.image),
      );
      final missing = await LollySpriteLibrary.load(
        LocalSpriteBundle(missing: 'animations.json'),
      );
      addTearDown(missing.dispose);
      expect(missing.issues.single, contains('animations.json'));
      expect(missing.frame(Pose.idle, 0, 'turquoise'), isNull);
    },
  );

  testWidgets(
    'renders supplied pose, exposes RTL dialogue and supports tap with reduced motion',
    (tester) async {
      final sprites = (await tester.runAsync(
        () => LollySpriteLibrary.load(LocalSpriteBundle()),
      ))!;
      addTearDown(sprites.dispose);
      var taps = 0;
      const line = 'برافو عليك يا وحش!';
      final sprite = find.byType(LollySprite);
      await tester.pumpWidget(
        MaterialApp(
          theme: lollyTheme(Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                LollySprite(
                  pose: Pose.happy,
                  library: sprites,
                  reduceMotion: true,
                  onTap: () => taps++,
                ),
                const LollyBubble(line: line, reduceMotion: true),
              ],
            ),
          ),
        ),
      );
      expect(tester.widget<LollySprite>(sprite).pose, Pose.happy);
      expect(
        find.descendant(of: sprite, matching: find.byType(CustomPaint)),
        findsAtLeastNWidgets(1),
      );
      expect(
        tester.widget<Text>(find.text(line)).textDirection,
        TextDirection.rtl,
      );
      final painter = tester
          .widgetList<CustomPaint>(
            find.descendant(of: sprite, matching: find.byType(CustomPaint)),
          )
          .firstWhere((paint) => paint.painter != null)
          .painter!;
      var frames = 0;
      void repaint() => frames++;
      painter.addListener(repaint);
      await tester.pump(const Duration(milliseconds: 500));
      expect(frames, 0);
      painter.removeListener(repaint);
      await tester.tap(find.byKey(const ValueKey('lolly-interact')));
      expect(taps, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
