import 'package:flutter/services.dart';

import '../domain/models.dart';

const nativePlatformChannel = MethodChannel('lolly/platform');

abstract class PlatformServices {
  bool get hasFloatingCompanion;
  bool get hasAudio;
  bool get hasNotifications;
  bool get needsNotificationPermission => false;
  Future<bool> requestNotificationPermission() async => true;
  Future<void> sound(
    CompanionEvent event,
    Preferences settings, {
    Duration? duration,
  });
  Future<void> stopSound();
  Future<void> schedule(Period period, DateTime target);
  Future<void> cancelNotification();
  Future<void> notify(Period period);
  void dispose() {}
}

String periodNotification(Period period) => period == Period.focus
    ? 'Focus complete. Take a breather!'
    : 'Break complete. Ready when you are.';

final class ExportResult {
  const ExportResult({required this.message, this.path});
  final String message;
  final String? path;
}

String get exportFilename =>
    'lolly-${DateTime.now().toUtc().toIso8601String().replaceAll(':', '-')}.json';
