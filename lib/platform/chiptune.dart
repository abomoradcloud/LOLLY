import 'dart:math' as math;
import 'dart:typed_data';

import '../domain/models.dart';

final class ChiptuneCues {
  final Map<String, Uint8List> _cache = {};
  final Stopwatch _clock = Stopwatch()..start();
  Duration? _lastSound;

  Uint8List? forEvent(
    CompanionEvent event,
    Preferences settings, {
    Duration? duration,
  }) {
    if (settings.muted || settings.master == 0) return null;
    final useMusic = settings.music && event == CompanionEvent.dance;
    final notes = switch (event) {
      CompanionEvent.taskDone || CompanionEvent.dance =>
        useMusic ? [392, 523, 659, 587, 523, 784, 659, 523] : [523, 659, 784],
      CompanionEvent.achievement => [523, 659, 784, 1047, 784],
      CompanionEvent.focusStart => [330, 494, 659],
      CompanionEvent.focusEnd => [784, 659, 523, 392],
      CompanionEvent.breakStart || CompanionEvent.breakEnd => [392, 493, 523],
      CompanionEvent.procrastinate => [330, 220],
      _ => <int>[],
    };
    final gain =
        ((settings.master *
                    (useMusic ? settings.musicVolume : settings.effects)) *
                20)
            .round();
    if (notes.isEmpty || gain <= 0) return null;
    final now = _clock.elapsed;
    final last = _lastSound;
    if (last != null &&
        now - last < const Duration(seconds: 2) &&
        event != CompanionEvent.focusEnd &&
        event != CompanionEvent.dance) {
      return null;
    }
    _lastSound = now;
    final noteMs = useMusic && duration != null
        ? (duration.inMilliseconds ~/ notes.length).clamp(32, 365)
        : 100;
    final key = '${notes.join(',')}:$gain:$noteMs';
    if (_cache.length >= 18 && !_cache.containsKey(key)) {
      _cache.remove(_cache.keys.first);
    }
    return _cache.putIfAbsent(
      key,
      () => makeChiptune(notes, gain / 20, noteMs: noteMs),
    );
  }
}

Uint8List makeChiptune(List<int> notes, double volume, {required int noteMs}) {
  const rate = 16000;
  final frames = rate * noteMs ~/ 1000;
  final length = notes.length * frames * 2;
  final wav = ByteData(44 + length);
  void tag(int offset, String value) {
    for (final (i, unit) in value.codeUnits.indexed) {
      wav.setUint8(offset + i, unit);
    }
  }

  void int32(int offset, int value) =>
      wav.setUint32(offset, value, Endian.little);
  void int16(int offset, int value) =>
      wav.setUint16(offset, value, Endian.little);
  tag(0, 'RIFF');
  int32(4, 36 + length);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  int32(16, 16);
  int16(20, 1);
  int16(22, 1);
  int32(24, rate);
  int32(28, rate * 2);
  int16(32, 2);
  int16(34, 16);
  tag(36, 'data');
  int32(40, length);
  for (final (index, note) in notes.indexed) {
    for (var i = 0; i < frames; i++) {
      final envelope = math.min(1, i / 90) * math.pow(1 - i / frames, 1.8);
      final phase = (i * note / rate) % 1;
      final overtone = (i * note * 0.5 / rate) % 1;
      final wave =
          (phase < 0.31 ? 0.72 : -0.72) + (overtone < 0.5 ? 0.18 : -0.18);
      wav.setInt16(
        44 + (frames * index + i) * 2,
        (wave * envelope * volume * 12000).round(),
        Endian.little,
      );
    }
  }
  return wav.buffer.asUint8List();
}
