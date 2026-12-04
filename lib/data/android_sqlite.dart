import 'package:flutter/services.dart';

import 'sql_driver.dart';

final class AndroidSqlite implements SqlDriver {
  static const _channel = MethodChannel('lolly/database');

  @override
  Future<List<List<Row>>> run(
    List<Sql> commands, {
    bool transaction = false,
  }) async {
    final rows = await _channel.invokeListMethod<List<Object?>>('run', {
      'commands': [
        for (final command in commands)
          {'statement': command.statement, 'arguments': command.arguments},
      ],
      'transaction': transaction,
    });
    return rows!
        .map(
          (result) => result
              .map((row) => Map<String, Object?>.from(row as Map))
              .toList(),
        )
        .toList();
  }

  @override
  Future<void> close() => _channel.invokeMethod<void>('close');
}
