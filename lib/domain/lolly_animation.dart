import 'dart:convert';

import 'models.dart';

final class SpriteSheet {
  const SpriteSheet(
    this.file,
    this.width,
    this.height,
    this.count,
    this.frameMs,
  );
  final String file;
  final int width, height, count, frameMs;

  factory SpriteSheet.fromJson(Map<String, Object?> json) {
    final size = json['frame_size'];
    if (size case [final int width, final int height]) {
      final name = json['file'];
      final count = json['frames'];
      final frameMs = json['frame_duration_ms'];
      if (name is String &&
          RegExp(r'^[a-z0-9_]+\.png$').hasMatch(name) &&
          count is int &&
          count >= 1 &&
          count <= 128 &&
          frameMs is int &&
          frameMs >= 16 &&
          frameMs <= 5000 &&
          width >= 1 &&
          height >= 1 &&
          width <= 256 &&
          height <= 256) {
        return SpriteSheet(name, width, height, count, frameMs);
      }
    }
    throw const FormatException('Invalid Lolly sprite sheet metadata.');
  }
}

final class LollyAnimation {
  const LollyAnimation({
    required this.source,
    this.order = const [],
    this.loop = false,
    this.priority = 0,
    this.interruptible = true,
    this.cycles = 1,
    this.frameMs,
  }) : assert(cycles > 0),
       assert(frameMs == null || frameMs > 0);

  final String source;
  final List<int> order;
  final bool loop, interruptible;
  final int priority, cycles;
  final int? frameMs;
}

final class LollyAnimations {
  const LollyAnimations({
    this.sheets = const {},
    this.animations = defaults,
    this.bubbleDuration = const Duration(seconds: 4),
  });

  factory LollyAnimations.fromJson(String input) {
    final map = jsonDecode(input);
    if (map is! Map<String, Object?> ||
        map['animations'] is! Map<String, Object?> ||
        map['logical_frame_size'] is! List) {
      throw const FormatException('Invalid Lolly animation manifest.');
    }
    final size = map['logical_frame_size'] as List;
    final sheets = map['animations'] as Map<String, Object?>;
    return LollyAnimations(
      sheets: Map.unmodifiable({
        for (final entry in sheets.entries)
          entry.key: _parseSheet(entry.value, size),
      }),
    );
  }

  static SpriteSheet _parseSheet(Object? value, List size) {
    if (value is! Map<String, Object?>) {
      throw const FormatException('Missing Lolly sprite sheet metadata.');
    }
    final sheet = SpriteSheet.fromJson(value);
    if (size.length != 2 || size[0] != sheet.width || size[1] != sheet.height) {
      throw const FormatException(
        'Lolly sprite sheets must share a logical frame size.',
      );
    }
    return sheet;
  }

  static const defaults = {
    Pose.idle: LollyAnimation(source: 'idle', loop: true),
    Pose.focus: LollyAnimation(source: 'focus', loop: true),
    Pose.waiting: LollyAnimation(
      source: 'idle',
      loop: true,
      order: [0, 7, 0, 6],
      frameMs: 350,
    ),
    Pose.sleepy: LollyAnimation(source: 'sleepy', loop: true),
    Pose.happy: LollyAnimation(source: 'happy', priority: 40),
    Pose.dance: LollyAnimation(source: 'dance', priority: 60, cycles: 2),
    Pose.celebrate: LollyAnimation(
      source: 'dance',
      priority: 100,
      interruptible: false,
      cycles: 2,
      order: [0, 2, 4, 6, 7, 5, 3, 1],
    ),
    Pose.preparingToLeave: LollyAnimation(
      source: 'preparing_to_leave',
      priority: 50,
    ),
    Pose.leaving: LollyAnimation(
      source: 'leaving_comeback',
      priority: 90,
      interruptible: false,
      order: [0, 1, 2, 3],
    ),
    Pose.comeback: LollyAnimation(
      source: 'leaving_comeback',
      priority: 55,
      order: [4, 5, 6, 7],
    ),
    Pose.annoyed: LollyAnimation(source: 'annoyed', priority: 30),
  };

  final Map<String, SpriteSheet> sheets;
  final Map<Pose, LollyAnimation> animations;
  final Duration bubbleDuration;

  LollyAnimation operator [](Pose pose) => animations[pose] ?? defaults[pose]!;

  List<int> orderFor(Pose pose) {
    final animation = this[pose];
    final count = sheets[animation.source]?.count ?? 8;
    if (animation.order.isEmpty ||
        animation.order.any((index) => index < 0 || index >= count)) {
      return List<int>.generate(count, (index) => index, growable: false);
    }
    return animation.order;
  }

  int frameMsFor(Pose pose) {
    final animation = this[pose];
    return animation.frameMs ??
        sheets[animation.source]?.frameMs ??
        (const {'happy', 'dance', 'leaving_comeback'}.contains(animation.source)
            ? 140
            : 220);
  }

  Duration durationFor(Pose pose) => Duration(
    milliseconds: frameMsFor(pose) * orderFor(pose).length * this[pose].cycles,
  );
}

final class LollyAnimationController {
  LollyAnimationController(this.animations, this.pose)
    : _order = animations.orderFor(pose),
      _stepMs = animations.frameMsFor(pose);

  final LollyAnimations animations;
  final Pose pose;
  final List<int> _order;
  final int _stepMs;
  bool get loops => animations[pose].loop;
  late final Duration duration = Duration(
    milliseconds: _stepMs * _order.length * animations[pose].cycles,
  );

  int frameAt(Duration elapsed, {bool reducedMotion = false}) {
    if (reducedMotion) return _order.first;
    final step = elapsed.isNegative ? 0 : elapsed.inMilliseconds ~/ _stepMs;
    if (!loops && step >= _order.length * animations[pose].cycles) {
      return _order.last;
    }
    return _order[step % _order.length];
  }
}
