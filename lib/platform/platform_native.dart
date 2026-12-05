import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../data/android_sqlite.dart';
import '../data/desktop_sqlite.dart';
import '../data/sql_repository.dart';
import '../domain/focus.dart';
import '../domain/models.dart';
import '../domain/repository.dart';
import 'chiptune.dart';
import 'platform_contract.dart';

Future<WorkspaceRepository> openRepository() async {
  final driver = Platform.isAndroid
      ? AndroidSqlite()
      : DesktopSqlite(
          path.join(
            (await getApplicationSupportDirectory()).path,
            'lolly.sqlite',
          ),
        );
  final repository = SqlRepository(driver);
  try {
    await repository.initialize();
    return repository;
  } catch (_) {
    await repository.close();
    rethrow;
  }
}

Future<ExportResult> writeExport(String contents) async {
  final directory = await getApplicationDocumentsDirectory();
  await directory.create(recursive: true);
  final file = File(path.join(directory.path, exportFilename));
  final pending = File('${file.path}.tmp');
  await pending.writeAsString(contents, flush: true);
  await pending.rename(file.path);
  return ExportResult(message: 'Export saved to ${file.path}', path: file.path);
}

PlatformServices createPlatformServices() => NativeServices();

final class NativeServices extends PlatformServices {
  final _cues = ChiptuneCues();
  bool _notificationPermission = false;
  bool _overlayPermission = false;

  @override
  bool get hasAndroidCompanion => Platform.isAndroid;
  @override
  bool get hasFloatingCompanion => Platform.isWindows;

  @override
  bool get hasAudio => Platform.isWindows || Platform.isAndroid;

  @override
  bool get hasNotifications => Platform.isAndroid || Platform.isWindows;
  @override
  bool get needsNotificationPermission =>
      Platform.isAndroid && !_notificationPermission;
  @override
  bool get needsOverlayPermission => Platform.isAndroid && !_overlayPermission;

  @override
  Future<void> refreshPermissions() async {
    if (Platform.isAndroid) {
      _notificationPermission =
          await androidFocusChannel.invokeMethod<bool>('notificationAllowed') ??
          false;
      _overlayPermission =
          await androidFocusChannel.invokeMethod<bool>('overlayAllowed') ??
          false;
    }
  }

  @override
  Future<bool> requestNotificationPermission() async {
    if (!Platform.isAndroid) return true;
    _notificationPermission =
        await androidFocusChannel.invokeMethod<bool>('requestNotification') ??
        false;
    return _notificationPermission;
  }

  @override
  Future<void> requestOverlayPermission() =>
      androidFocusChannel.invokeMethod<void>('requestOverlay');

  @override
  Future<void> updateFocusCompanion(
    TimerState timer,
    Preferences settings, {
    bool completed = false,
  }) async {
    if (!Platform.isAndroid) return;
    await androidFocusChannel.invokeMethod<void>('update', {
      'id': timer.id,
      'target': timer.targetAt?.millisecondsSinceEpoch,
      'remaining': timer.remainingMs,
      'overlay': settings.androidOverlay,
      'notifications': settings.notifications,
      'breakPeriod': timer.period != Period.focus,
      'completed': completed,
    });
  }

  @override
  Future<void> sound(
    CompanionEvent event,
    Preferences settings, {
    Duration? duration,
  }) async {
    if (!hasAudio) return;
    final bytes = _cues.forEvent(event, settings, duration: duration);
    if (bytes != null) {
      await nativePlatformChannel.invokeMethod<void>('play', bytes);
    }
  }

  @override
  Future<void> stopSound() async {
    if (hasAudio) await nativePlatformChannel.invokeMethod<void>('stop');
  }

  @override
  Future<void> schedule(Period period, DateTime target) async {}

  @override
  Future<void> cancelNotification() async {
    if (Platform.isWindows) {
      await nativePlatformChannel.invokeMethod<void>('cancelNotification');
    }
  }

  @override
  Future<void> notify(Period period) async {
    if (Platform.isWindows) {
      await nativePlatformChannel.invokeMethod<void>(
        'notify',
        periodNotification(period),
      );
    }
  }
}
