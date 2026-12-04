import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../data/lolly_sprite_library.dart';
import '../domain/lolly_animation.dart';
import '../domain/models.dart';

class LollySprite extends StatefulWidget {
  const LollySprite({
    super.key,
    required this.pose,
    this.library,
    this.outfit = 'turquoise',
    this.size = 160,
    this.startedAt = Duration.zero,
    this.clock,
    this.reduceMotion = false,
    this.onTap,
    this.onHover,
  });
  final Pose pose;
  final LollySpriteLibrary? library;
  final String outfit;
  final double size;
  final Duration startedAt;
  final Duration Function()? clock;
  final bool reduceMotion;
  final VoidCallback? onTap, onHover;

  @override
  State<LollySprite> createState() => _LollySpriteState();
}

class _LollySpriteState extends State<LollySprite>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_advance);
  final ValueNotifier<int> _frame = ValueNotifier(0);
  late LollyAnimationController _animation = _controller();
  ScrollPosition? _scroll;
  bool _inViewport = true;

  LollyAnimationController _controller() => LollyAnimationController(
    widget.library?.animations ?? const LollyAnimations(),
    widget.pose,
  );

  bool get _reduced =>
      widget.reduceMotion || MediaQuery.disableAnimationsOf(context);

  void _advance(Duration elapsed) {
    final clock = widget.clock;
    final age = clock == null ? elapsed : clock() - widget.startedAt;
    _frame.value = _animation.frameAt(age, reducedMotion: _reduced);
    if (!_animation.loops && age >= _animation.duration) {
      _ticker.stop();
    }
  }

  void _updateTicker() {
    if (_reduced ||
        !_inViewport ||
        !TickerMode.valuesOf(context).enabled ||
        widget.library?.frame(widget.pose, 0, widget.outfit) == null) {
      _ticker.stop();
      if (_reduced) {
        _frame.value = _animation.frameAt(Duration.zero, reducedMotion: true);
      }
      return;
    }
    if (!_ticker.isActive) _ticker.start();
  }

  void _checkViewport() {
    if (!mounted) return;
    final object = context.findRenderObject();
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (object is RenderBox &&
        object.hasSize &&
        viewport is RenderBox &&
        viewport.hasSize) {
      final bounds = object.localToGlobal(Offset.zero) & object.size;
      final viewportBounds =
          viewport.localToGlobal(Offset.zero) & viewport.size;
      final visible = bounds.overlaps(viewportBounds);
      if (visible != _inViewport) {
        _inViewport = visible;
        _updateTicker();
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scroll = Scrollable.maybeOf(context)?.position;
    if (scroll != _scroll) {
      _scroll?.removeListener(_checkViewport);
      _scroll = scroll;
      _scroll?.addListener(_checkViewport);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkViewport());
    _updateTicker();
  }

  @override
  void didUpdateWidget(covariant LollySprite oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose != widget.pose ||
        oldWidget.startedAt != widget.startedAt ||
        oldWidget.library != widget.library) {
      _animation = _controller();
      _ticker.stop();
      _advance(Duration.zero);
    }
    _updateTicker();
  }

  @override
  Widget build(BuildContext context) {
    final library = widget.library;
    final fallback =
        library?.frame(widget.pose, _frame.value, widget.outfit) == null;
    final sprite = SizedBox.square(
      dimension: widget.size,
      child: fallback
          ? const Center(
              child: Text(
                'Lolly’s sprites are unavailable.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white),
              ),
            )
          : RepaintBoundary(
              child: CustomPaint(
                painter: _SpritePainter(
                  library!,
                  widget.pose,
                  widget.outfit,
                  _frame,
                ),
              ),
            ),
    );
    return Semantics(
      image: true,
      label: 'Lolly, ${paintedPose(widget.pose)}',
      child: widget.onTap == null
          ? sprite
          : Tooltip(
              message: 'Interact with Lolly',
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  key: const ValueKey('lolly-interact'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: widget.onTap,
                  onHover: (inside) {
                    if (inside) widget.onHover?.call();
                  },
                  child: sprite,
                ),
              ),
            ),
    );
  }

  @override
  void dispose() {
    _scroll?.removeListener(_checkViewport);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }
}

final class _SpritePainter extends CustomPainter {
  _SpritePainter(this.library, this.pose, this.palette, this.frame)
    : super(repaint: frame);
  final LollySpriteLibrary library;
  final Pose pose;
  final String palette;
  final ValueNotifier<int> frame;

  @override
  void paint(Canvas canvas, Size size) => paintLolly(
    canvas,
    Offset.zero & size,
    library.frame(pose, frame.value, palette),
    pose,
  );

  @override
  bool shouldRepaint(_SpritePainter oldDelegate) =>
      oldDelegate.library != library ||
      oldDelegate.pose != pose ||
      oldDelegate.palette != palette;
}

void paintLolly(Canvas canvas, Rect bounds, SpriteFrame? frame, Pose pose) {
  if (frame == null || bounds.isEmpty) return;
  final source = frame.source;
  final fit = math.min(
    bounds.width / source.width,
    bounds.height / source.height,
  );
  final scale = fit >= 1 ? fit.floorToDouble() : fit;
  final width = source.width * scale;
  final height = source.height * scale;
  final x = (bounds.center.dx - width / 2).floorToDouble();
  final y = (bounds.center.dy - height / 2).floorToDouble();
  final offset = switch (pose) {
    Pose.leaving => frame.index * scale,
    Pose.comeback => (7 - frame.index) * scale,
    _ => 0.0,
  };
  canvas.save();
  canvas.clipRect(bounds, doAntiAlias: false);
  canvas.drawImageRect(
    frame.image,
    source,
    Rect.fromLTWH(x + offset, y, width, height),
    Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false,
  );
  if (pose == Pose.celebrate) {
    final start = frame.index % 4;
    for (final (i, unit) in [
      const Color(0xffffcc72),
      const Color(0xff65e2be),
      const Color(0xffec749b),
    ].indexed) {
      final px = x + (i.isEven ? (2 + i) : 27) * scale;
      final py = y + ((i * 7 + start * 3) % 24) * scale;
      canvas.drawRect(
        Rect.fromLTWH(px, py, scale, scale),
        Paint()
          ..color = unit
          ..isAntiAlias = false,
      );
    }
  }
  canvas.restore();
}

String paintedPose(Pose pose) => switch (pose) {
  Pose.preparingToLeave => 'Getting ready to leave',
  Pose.leaving => 'Taking a break',
  Pose.comeback => 'Back from break',
  Pose.focus => 'Focusing',
  Pose.idle => 'Hanging out',
  _ => '${pose.name[0].toUpperCase()}${pose.name.substring(1)}',
};
