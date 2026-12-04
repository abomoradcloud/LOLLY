typedef Row = Map<String, Object?>;

final class Sql {
  const Sql(this.statement, [this.arguments = const []]);
  final String statement;
  final List<Object?> arguments;
}

abstract interface class SqlDriver {
  Future<List<List<Row>>> run(List<Sql> commands, {bool transaction = false});
  Future<void> close();
}
