import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../application/workspace.dart';
import '../domain/focus.dart';
import '../domain/lolly_animation.dart';
import '../domain/models.dart';
import '../presentation/design.dart';
import '../presentation/sprite.dart';
import 'platform_services.dart';

final class FloatingCompanion extends ChangeNotifier {
  FloatingCompanion(
    this.workspace, {
    required this.onQuickAdd,
    required this.onOpen,
  });
  final Workspace workspace;
  final VoidCallback onQuickAdd, onOpen;
  static const _channel = nativePlatformChannel;
  bool visible = false;
  bool _changing = false;
  bool _rendering = false;
  bool _disposed = false;
  bool _connected = false;
  Timer? _ticker;
  LollyAnimationController? _animation;
  Object? _rendered;
  String? _lastFocusSession;

  void attach() {
    if (!workspace.platform.hasFloatingCompanion) return;
    _channel.setMethodCallHandler(_receive);
    workspace.addListener(_syncPreferences);
    _connected = true;
    _syncPreferences();
  }

  Future<void> toggle() async {
    if (_changing || !_connected) return;
    _changing = true;
    try {
      if (visible) {
        await _channel.invokeMethod<void>('hide');
        _setVisible(false);
      } else {
        final settings = workspace.settings;
        await _channel.invokeMethod<void>('show', {
          'x': settings.companionX,
          'y': settings.companionY,
          'width': _width,
          'clickThrough': settings.clickThrough,
        });
        _setVisible(true);
      }
    } on PlatformException catch (failure, stack) {
      workspace.logError(failure, stack);
      workspace.error = 'The floating companion couldn’t open. Try again.';
      workspace.notifyListeners();
    } finally {
      _changing = false;
    }
  }

  int get _width => (240 * workspace.settings.companionSize).round();
  bool? _clickThrough;

  void _syncPreferences() {
    final timer = workspace.timer;
    if (timer.period == Period.focus &&
        timer.status == RunStatus.running &&
        timer.id != _lastFocusSession) {
      _lastFocusSession = timer.id;
      if (workspace.settings.autoShowCompanion && !visible) {
        unawaited(toggle());
      }
    }
    final click = workspace.settings.clickThrough;
    if (!visible || click == _clickThrough) return;
    _clickThrough = click;
    unawaited(
      _channel
          .invokeMethod<void>('clickThrough', click)
          .catchError(workspace.logError),
    );
  }

  Future<Object?> _receive(MethodCall call) async {
    if (_disposed) return null;
    switch (call.method) {
      case 'hidden':
        _setVisible(false);
      case 'bounds':
        final map = Map<Object?, Object?>.from(call.arguments as Map);
        await workspace.setPreferences({
          'companionX': map['x'],
          'companionY': map['y'],
          'companionSize': (map['width'] as int) / 240,
        });
      case 'openDashboard':
        onOpen();
      case 'quickAdd':
        onQuickAdd();
      case 'resumed':
        await workspace.tick(resumed: true);
      case 'timer':
        if (workspace.timer.status == RunStatus.running) {
          await workspace.pause();
        } else {
          await workspace.start();
        }
    }
    return null;
  }

  void _setVisible(bool value) {
    if (_disposed || visible == value) return;
    visible = value;
    _ticker?.cancel();
    if (value) {
      workspace.setCharacterVisible(true);
      _rendered = null;
      _clickThrough = workspace.settings.clickThrough;
      unawaited(_render());
      _ticker = Timer.periodic(
        const Duration(milliseconds: 140),
        (_) => unawaited(_render()),
      );
    }
    notifyListeners();
  }

  Future<void> _render() async {
    if (_rendering || !visible || _disposed) return;
    _rendering = true;
    try {
      final width = _width;
      final height = (width * .875).round();
      final scale = width / 240;
      final reaction = workspace.reaction.value;
      final library = workspace.sprites;
      if (library == null) return;
      if (_animation?.pose != reaction.pose) {
        _animation = LollyAnimationController(
          library.animations,
          reaction.pose,
        );
      }
      final reducedMotion =
          workspace.settings.reducedMotion ||
          ui
              .PlatformDispatcher
              .instance
              .accessibilityFeatures
              .disableAnimations;
      final index = _animation!.frameAt(
        workspace.elapsed() - reaction.startedAt,
        reducedMotion: reducedMotion,
      );
      final palette = workspace.settings.palette;
      final line = workspace.settings.silent ? null : reaction.line;
      final countdown = formatCountdown(workspace.remaining.value);
      final signature = (width, reaction.pose, index, line, palette, countdown);
      if (_rendered == signature) return;
      _rendered = signature;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..save()
        ..scale(scale);
      final paint = Paint()..color = plum;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(7, 3, 226, 50),
          const Radius.circular(12),
        ),
        paint,
      );
      final arabic = line != null;
      final label = line ?? 'Lolly · ${paintedPose(reaction.pose)}';
      final text = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        maxLines: 2,
        ellipsis: '…',
        textAlign: TextAlign.center,
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
      )..layout(maxWidth: 204);
      text.paint(
        canvas,
        Offset((240 - text.width) / 2, (56 - text.height) / 2),
      );
      text.dispose();
      canvas.drawRect(
        const Rect.fromLTWH(216, 187, 12, 12),
        Paint()..color = turquoise,
      );
      canvas.restoreToCount(1);
      paintLolly(
        canvas,
        Rect.fromLTWH(0, 55 * scale, width.toDouble(), 145 * scale),
        library.frame(reaction.pose, index, palette),
        reaction.pose,
      );
      final timerText = TextPainter(
        text: TextSpan(
          text: countdown,
          style: TextStyle(
            color: Colors.white,
            fontSize: 15 * scale,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final timerOffset = Offset(
        (width - timerText.width) / 2,
        height - timerText.height - 5 * scale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (timerOffset & timerText.size).inflate(3 * scale),
          Radius.circular(4 * scale),
        ),
        Paint()..color = plum,
      );
      timerText.paint(canvas, timerOffset);
      timerText.dispose();
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, height);
      picture.dispose();
      try {
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (bytes != null && visible && !_disposed) {
          await _channel.invokeMethod<void>('frame', {
            'width': width,
            'height': height,
            'rgba': bytes.buffer.asUint8List(),
          });
        }
      } finally {
        image.dispose();
      }
    } on PlatformException catch (failure, stack) {
      workspace.logError(failure, stack);
      _setVisible(false);
    } finally {
      _rendering = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    if (_connected) {
      workspace.removeListener(_syncPreferences);
      _channel.setMethodCallHandler(null);
    }
    super.dispose();
  }
}
