import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'sql_driver.dart';

typedef _Db = Pointer<Void>;
typedef _Stmt = Pointer<Void>;
typedef _Destructor = Pointer<NativeFunction<Void Function(Pointer<Void>)>>;

final class DesktopSqlite implements SqlDriver {
  DesktopSqlite(String path) : _lib = _openLibrary() {
    final slot = calloc<_Db>();
    try {
      final code = using(
        (arena) => _open(path.toNativeUtf8(allocator: arena), slot),
      );
      _db = slot.value;
      if (code != 0) {
        if (_db != nullptr) _close(_db);
        throw StateError('Could not open SQLite (code $code)');
      }
    } finally {
      calloc.free(slot);
    }
  }

  static DynamicLibrary _openLibrary() {
    if (Platform.isWindows) return DynamicLibrary.open('winsqlite3.dll');
    if (Platform.isLinux) return DynamicLibrary.open('libsqlite3.so.0');
    throw UnsupportedError('SQLite library unavailable on this platform.');
  }

  final DynamicLibrary _lib;
  late final _Db _db;
  bool _closed = false;

  late final _open = _lib
      .lookupFunction<
        Int32 Function(Pointer<Utf8>, Pointer<_Db>),
        int Function(Pointer<Utf8>, Pointer<_Db>)
      >('sqlite3_open');
  late final _close = _lib
      .lookupFunction<Int32 Function(_Db), int Function(_Db)>('sqlite3_close');
  late final _error = _lib
      .lookupFunction<Pointer<Utf8> Function(_Db), Pointer<Utf8> Function(_Db)>(
        'sqlite3_errmsg',
      );
  late final _prepare = _lib
      .lookupFunction<
        Int32 Function(
          _Db,
          Pointer<Utf8>,
          Int32,
          Pointer<_Stmt>,
          Pointer<Pointer<Utf8>>,
        ),
        int Function(
          _Db,
          Pointer<Utf8>,
          int,
          Pointer<_Stmt>,
          Pointer<Pointer<Utf8>>,
        )
      >('sqlite3_prepare_v2');
  late final _step = _lib
      .lookupFunction<Int32 Function(_Stmt), int Function(_Stmt)>(
        'sqlite3_step',
      );
  late final _finalize = _lib
      .lookupFunction<Int32 Function(_Stmt), int Function(_Stmt)>(
        'sqlite3_finalize',
      );
  late final _bindNull = _lib
      .lookupFunction<Int32 Function(_Stmt, Int32), int Function(_Stmt, int)>(
        'sqlite3_bind_null',
      );
  late final _bindInt = _lib
      .lookupFunction<
        Int32 Function(_Stmt, Int32, Int64),
        int Function(_Stmt, int, int)
      >('sqlite3_bind_int64');
  late final _bindText = _lib
      .lookupFunction<
        Int32 Function(_Stmt, Int32, Pointer<Utf8>, Int32, _Destructor),
        int Function(_Stmt, int, Pointer<Utf8>, int, _Destructor)
      >('sqlite3_bind_text');
  late final _columns = _lib
      .lookupFunction<Int32 Function(_Stmt), int Function(_Stmt)>(
        'sqlite3_column_count',
      );
  late final _name = _lib
      .lookupFunction<
        Pointer<Utf8> Function(_Stmt, Int32),
        Pointer<Utf8> Function(_Stmt, int)
      >('sqlite3_column_name');
  late final _type = _lib
      .lookupFunction<Int32 Function(_Stmt, Int32), int Function(_Stmt, int)>(
        'sqlite3_column_type',
      );
  late final _int = _lib
      .lookupFunction<Int64 Function(_Stmt, Int32), int Function(_Stmt, int)>(
        'sqlite3_column_int64',
      );
  late final _real = _lib
      .lookupFunction<
        Double Function(_Stmt, Int32),
        double Function(_Stmt, int)
      >('sqlite3_column_double');
  late final _text = _lib
      .lookupFunction<
        Pointer<Utf8> Function(_Stmt, Int32),
        Pointer<Utf8> Function(_Stmt, int)
      >('sqlite3_column_text');
  late final _bytes = _lib
      .lookupFunction<Int32 Function(_Stmt, Int32), int Function(_Stmt, int)>(
        'sqlite3_column_bytes',
      );

  void _check(int code, [int expected = 0]) {
    if (code != expected) {
      throw StateError('SQLite $code: ${_error(_db).toDartString()}');
    }
  }

  List<Row> _execute(Sql sql) => using((arena) {
    final slot = arena<_Stmt>();
    _check(
      _prepare(
        _db,
        sql.statement.toNativeUtf8(allocator: arena),
        -1,
        slot,
        nullptr,
      ),
    );
    final stmt = slot.value;
    try {
      for (final (index, value) in sql.arguments.indexed) {
        final offset = index + 1;
        _check(switch (value) {
          null => _bindNull(stmt, offset),
          int() => _bindInt(stmt, offset, value),
          String() => _bindString(stmt, offset, value, arena),
          _ => throw ArgumentError.value(value, 'argument'),
        });
      }
      final rows = <Row>[];
      final count = _columns(stmt);
      var code = _step(stmt);
      while (code == 100) {
        rows.add({
          for (var i = 0; i < count; i++)
            _name(stmt, i).toDartString(): switch (_type(stmt, i)) {
              1 => _int(stmt, i),
              2 => _real(stmt, i),
              3 => _text(stmt, i).toDartString(length: _bytes(stmt, i)),
              _ => null,
            },
        });
        code = _step(stmt);
      }
      _check(code, 101);
      return rows;
    } finally {
      _finalize(stmt);
    }
  });

  int _bindString(_Stmt statement, int index, String value, Arena arena) {
    final text = value.toNativeUtf8(allocator: arena);
    return _bindText(statement, index, text, text.length, nullptr);
  }

  @override
  Future<List<List<Row>>> run(
    List<Sql> commands, {
    bool transaction = false,
  }) async {
    if (_closed) throw StateError('SQLite is closed.');
    if (transaction) _execute(const Sql('BEGIN IMMEDIATE'));
    try {
      final results = commands.map(_execute).toList();
      if (transaction) _execute(const Sql('COMMIT'));
      return results;
    } catch (_) {
      if (transaction) _execute(const Sql('ROLLBACK'));
      rethrow;
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _check(_close(_db));
    _closed = true;
  }
}
