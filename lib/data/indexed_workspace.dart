import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'snapshot_repository.dart';

final class IndexedWorkspace implements WorkspaceRecordStore {
  IndexedWorkspace._(this._database, this._release);

  static const _store = 'records';
  static final _key = 'workspace'.toJS;
  final web.IDBDatabase _database;
  final Future<void> Function() _release;
  Future<void>? _closing;

  static Future<IndexedWorkspace> open() async {
    final release = await _claimWorkspace();
    try {
      return IndexedWorkspace._(await _openDatabase(), release);
    } catch (_) {
      await release();
      rethrow;
    }
  }

  static Future<Future<void> Function()> _claimWorkspace() async {
    final navigator = web.window.navigator;
    if (!navigator.hasProperty('locks'.toJS).toDart) return () async {};
    final claimed = Completer<void>();
    final released = Completer<JSAny?>();
    final callback = ((web.Lock? lock) {
      if (lock == null) {
        claimed.completeError(
          const FormatException(
            'Lolly is open in another tab. Close that tab and try again.',
          ),
        );
        released.complete();
      } else {
        claimed.complete();
      }
      return released.future.toJS;
    }).toJS;
    final request = navigator.locks
        .request(
          'lolly-workspace',
          web.LockOptions(ifAvailable: true),
          callback,
        )
        .toDart;
    unawaited(
      request.then<void>(
        (_) {},
        onError: (Object error, StackTrace stack) {
          if (!claimed.isCompleted) claimed.completeError(error, stack);
        },
      ),
    );
    await claimed.future;
    return () async {
      released.complete();
      // The request settles after the browser releases the Web Lock.
      await request;
    };
  }

  static Future<web.IDBDatabase> _openDatabase() {
    final ready = Completer<web.IDBDatabase>();
    final request = web.window.indexedDB.open('lolly', 1);
    request.onupgradeneeded = ((web.Event event) {
      final database = request.result as web.IDBDatabase;
      if (!database.objectStoreNames.contains(_store)) {
        database.createObjectStore(_store);
      }
    }).toJS;
    request.onblocked = ((web.Event event) {
      if (!ready.isCompleted) {
        ready.completeError(
          StateError('Close other Lolly tabs and try again.'),
        );
      }
    }).toJS;
    request.onsuccess = ((web.Event event) {
      final database = request.result as web.IDBDatabase;
      if (ready.isCompleted) {
        database.close();
        return;
      }
      database.onversionchange = ((web.Event event) => database.close()).toJS;
      ready.complete(database);
    }).toJS;
    request.onerror = ((web.Event event) {
      if (!ready.isCompleted) {
        ready.completeError(
          StateError(request.error?.message ?? 'IndexedDB unavailable.'),
        );
      }
    }).toJS;
    return ready.future;
  }

  @override
  Future<String?> read() {
    final ready = Completer<String?>();
    final request = _database
        .transaction(_store.toJS)
        .objectStore(_store)
        .get(_key);
    request.onsuccess = ((web.Event event) {
      ready.complete((request.result as JSString?)?.toDart);
    }).toJS;
    request.onerror = ((web.Event event) {
      ready.completeError(
        StateError(request.error?.message ?? 'Could not read the workspace.'),
      );
    }).toJS;
    return ready.future;
  }

  @override
  Future<void> update(String Function(String? current) change) {
    final finished = Completer<void>();
    final transaction = _database.transaction(_store.toJS, 'readwrite');
    final store = transaction.objectStore(_store);
    final request = store.get(_key);
    Object? failure;
    StackTrace? failureStack;
    request.onsuccess = ((web.Event event) {
      try {
        store.put(change((request.result as JSString?)?.toDart).toJS, _key);
      } catch (error, stack) {
        failure = error;
        failureStack = stack;
        transaction.abort();
      }
    }).toJS;
    transaction.oncomplete = ((web.Event event) => finished.complete()).toJS;
    transaction.onabort = ((web.Event event) {
      finished.completeError(
        failure ??
            StateError(
              transaction.error?.message ?? 'Could not save the workspace.',
            ),
        failureStack,
      );
    }).toJS;
    return finished.future;
  }

  @override
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _database.close();
    await _release();
  }
}
