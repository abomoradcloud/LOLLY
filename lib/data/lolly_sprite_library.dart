import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../domain/lolly_animation.dart';
import '../domain/models.dart';

typedef SpriteFrame = ({ui.Image image, ui.Rect source, int index});

final class LollySpriteLibrary {
  LollySpriteLibrary._(this.animations, this._images, this.issues);
  static const root = 'assets/characters/lolly/';
  static const manifest = '${root}animations.json';

  final LollyAnimations animations;
  final Map<(String, String), ui.Image> _images;
  final List<String> issues;

  static Future<LollySpriteLibrary> load(AssetBundle bundle) async {
    final images = <(String, String), ui.Image>{};
    final issues = <String>[];
    late final LollyAnimations animations;
    try {
      animations = LollyAnimations.fromJson(await bundle.loadString(manifest));
    } catch (error) {
      return LollySpriteLibrary._(const LollyAnimations(), images, [
        'Could not load $manifest: $error',
      ]);
    }

    await Future.wait(
      animations.sheets.entries.map((entry) async {
        final metadata = entry.value;
        final path = '$root${metadata.file}';
        try {
          final bytes = await bundle.load(path);
          final codec = await ui.instantiateImageCodec(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
          try {
            if (codec.frameCount != 1) {
              throw const FormatException('Expected a single PNG sheet.');
            }
            final image = (await codec.getNextFrame()).image;
            if (image.width != metadata.width * metadata.count ||
                image.height != metadata.height) {
              final dimensions = '${image.width}×${image.height}';
              image.dispose();
              throw FormatException('Unexpected sheet dimensions $dimensions.');
            }
            final rgba = await image.toByteData(
              format: ui.ImageByteFormat.rawStraightRgba,
            );
            if (rgba == null || !_validTransparency(metadata, rgba)) {
              image.dispose();
              throw const FormatException(
                'Every sprite frame must have a visible foreground and transparent pixels.',
              );
            }
            images[(entry.key, 'original')] = image;
            for (final palette in ['rose', 'sunset']) {
              final pixels = Uint8List.fromList(rgba.buffer.asUint8List());
              for (var y = metadata.height * 19 ~/ 32; y < image.height; y++) {
                for (var x = 0; x < image.width; x++) {
                  final offset = (y * image.width + x) * 4;
                  final r = pixels[offset];
                  final g = pixels[offset + 1];
                  final b = pixels[offset + 2];
                  if (pixels[offset + 3] == 0 ||
                      r < 50 ||
                      r <= 1.6 * g ||
                      r <= 1.45 * b) {
                    continue;
                  }
                  if (palette == 'rose') {
                    pixels[offset + 1] = (g + r * .18).round().clamp(0, 255);
                    pixels[offset + 2] = (b + r * .48).round().clamp(0, 255);
                  } else {
                    pixels[offset + 1] = (g + r * .38).round().clamp(0, 255);
                  }
                }
              }
              for (var offset = 0; offset < pixels.length; offset += 4) {
                final alpha = pixels[offset + 3];
                for (var channel = 0; channel < 3; channel++) {
                  pixels[offset + channel] =
                      (pixels[offset + channel] * alpha + 127) ~/ 255;
                }
              }
              final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
              final descriptor = ui.ImageDescriptor.raw(
                buffer,
                width: image.width,
                height: image.height,
                pixelFormat: ui.PixelFormat.rgba8888,
              );
              try {
                final recolored = await descriptor.instantiateCodec();
                try {
                  images[(entry.key, palette)] =
                      (await recolored.getNextFrame()).image;
                } finally {
                  recolored.dispose();
                }
              } finally {
                descriptor.dispose();
                buffer.dispose();
              }
            }
          } finally {
            codec.dispose();
          }
        } catch (error) {
          issues.add('$path: $error');
        }
      }),
    );
    return LollySpriteLibrary._(animations, images, List.unmodifiable(issues));
  }

  static bool _validTransparency(SpriteSheet sheet, ByteData rgba) {
    final stride = sheet.width * sheet.count;
    for (var frame = 0; frame < sheet.count; frame++) {
      var transparent = false;
      var visible = false;
      for (var y = 0; y < sheet.height && !(visible && transparent); y++) {
        for (var x = 0; x < sheet.width && !(visible && transparent); x++) {
          final alpha = rgba.getUint8(
            (y * stride + frame * sheet.width + x) * 4 + 3,
          );
          transparent |= alpha == 0;
          visible |= alpha > 0;
        }
      }
      if (!transparent || !visible) return false;
    }
    return true;
  }

  SpriteFrame? frame(Pose pose, int frameIndex, String palette) {
    final animation = animations[pose];
    final found =
        _images[(animation.source, palette)] ??
        _images[(animation.source, 'original')];
    final sheet = animations.sheets[animation.source];
    if (found != null && sheet != null) {
      return _frame(found, sheet, frameIndex.clamp(0, sheet.count - 1));
    }
    final fallback =
        _images[('idle', palette)] ?? _images[('idle', 'original')];
    final idle = animations.sheets['idle'];
    return fallback == null || idle == null ? null : _frame(fallback, idle, 0);
  }

  SpriteFrame _frame(ui.Image image, SpriteSheet sheet, int index) => (
    image: image,
    index: index,
    source: ui.Rect.fromLTWH(
      (index * sheet.width).toDouble(),
      0,
      sheet.width.toDouble(),
      sheet.height.toDouble(),
    ),
  );

  void dispose() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }
}
