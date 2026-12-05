import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../data/indexed_workspace.dart';
import '../data/snapshot_repository.dart';
import '../domain/models.dart';
import '../domain/repository.dart';
import 'chiptune.dart';
import 'platform_contract.dart';

Future<WorkspaceRepository> openRepository() async =>
    SnapshotRepository(await IndexedWorkspace.open());

Future<ExportResult> writeExport(String contents) async {
  final blob = web.Blob(
    [contents.toJS].toJS,
    web.BlobPropertyBag(type: 'application/json'),
  );
  final url = web.URL.createObjectURL(blob);
  final filename = exportFilename;
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = filename;
  web.document.body?.appendChild(link);
  link.click();
  link.remove();
  Timer(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
  return ExportResult(message: 'Download started for $filename');
}

PlatformServices createPlatformServices() => WebServices();

final class WebServices extends PlatformServices {
  WebServices() {
    if (hasAudio) {
      web.window.addEventListener('pointerdown', _unlock, true.toJS);
      web.window.addEventListener('keydown', _unlock, true.toJS);
      web.window.addEventListener('touchend', _unlock, true.toJS);
      web.window.addEventListener('click', _unlock, true.toJS);
    }
  }

  final _cues = ChiptuneCues();
  web.AudioContext? _audio;
  web.AudioBufferSourceNode? _playing;
  int _playRequest = 0;
  bool _disposed = false;
  late final JSFunction _unlock = ((web.Event event) {
    if (_disposed) return;
    final audio = _audio ??= web.AudioContext();
    if (audio.state != 'running') {
      unawaited(
        audio.resume().toDart.then<void>((_) {}).catchError((Object _) {}),
      );
    }
  }).toJS;

  @override
  bool get hasPageCompanion => true;
  @override
  bool get hasFloatingCompanion => false;
  @override
  bool get hasAudio => globalContext.hasProperty('AudioContext'.toJS).toDart;
  @override
  bool get hasNotifications =>
      web.window.isSecureContext &&
      globalContext.hasProperty('Notification'.toJS).toDart;
  @override
  bool get needsNotificationPermission =>
      hasNotifications && web.Notification.permission != 'granted';

  @override
  Future<bool> requestNotificationPermission() async {
    if (!hasNotifications) return false;
    final permission = web.Notification.permission;
    if (permission != 'default') return permission == 'granted';
    return (await web.Notification.requestPermission().toDart).toDart ==
        'granted';
  }

  @override
  Future<void> sound(
    CompanionEvent event,
    Preferences settings, {
    Duration? duration,
  }) async {
    final audio = _audio;
    if (audio == null || audio.state != 'running' || _disposed) return;
    final cue = _cues.forEvent(event, settings, duration: duration);
    if (cue == null) return;
    final request = ++_playRequest;
    final buffer = await audio
        .decodeAudioData(Uint8List.fromList(cue).buffer.toJS)
        .toDart;
    if (request != _playRequest || _disposed) return;
    _stopCurrent();
    final node = audio.createBufferSource()..buffer = buffer;
    _playing = node;
    node.connect(audio.destination);
    node.onended = ((web.Event event) {
      node.disconnect();
      if (_playing == node) _playing = null;
    }).toJS;
    node.start();
  }

  void _stopCurrent() {
    final prior = _playing;
    _playing = null;
    if (prior != null) {
      prior.onended = null;
      prior.stop();
      prior.disconnect();
    }
  }

  @override
  Future<void> stopSound() async {
    _playRequest++;
    _stopCurrent();
  }

  @override
  Future<void> schedule(Period period, DateTime target) async {}

  @override
  Future<void> cancelNotification() async {}

  @override
  Future<void> notify(Period period) async {
    if (hasNotifications && web.Notification.permission == 'granted') {
      final registration = await web.window.navigator.serviceWorker
          .getRegistration()
          .toDart;
      if (registration != null) {
        await registration
            .showNotification(
              'Lolly',
              web.NotificationOptions(
                body: periodNotification(period),
                icon: 'icons/icon-192.png',
                tag: 'lolly-timer',
              ),
            )
            .toDart;
      } else {
        web.Notification(
          'Lolly',
          web.NotificationOptions(body: periodNotification(period)),
        );
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    web.window.removeEventListener('pointerdown', _unlock, true.toJS);
    web.window.removeEventListener('keydown', _unlock, true.toJS);
    web.window.removeEventListener('touchend', _unlock, true.toJS);
    web.window.removeEventListener('click', _unlock, true.toJS);
    unawaited(stopSound());
    final audio = _audio;
    if (audio != null) unawaited(audio.close().toDart.then<void>((_) {}));
  }
}
