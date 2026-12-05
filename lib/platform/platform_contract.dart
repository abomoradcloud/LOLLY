import 'package:flutter/services.dart';

import '../domain/focus.dart';
import '../domain/models.dart';

const nativePlatformChannel = MethodChannel('lolly/platform');
const androidFocusChannel = MethodChannel('lolly/android_focus');

abstract class PlatformServices {
  bool get hasPageCompanion => false;
  bool get hasAndroidCompanion => false;
  bool get needsOverlayPermission => false;
  Future<void> requestOverlayPermission() async {}
  Future<void> refreshPermissions() async {}
  Future<void> updateFocusCompanion(
    TimerState timer,
    Preferences settings, {
    bool completed = false,
  }) async {}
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
