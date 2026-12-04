import 'sql_driver.dart';

const schemaVersion = 2;
const schemaV1 = [
  Sql(
    "CREATE TABLE tasks (id TEXT PRIMARY KEY, title TEXT NOT NULL CHECK(length(title) BETWEEN 1 AND 120), description TEXT NOT NULL, category TEXT NOT NULL, priority INTEGER NOT NULL CHECK(priority BETWEEN 0 AND 2), estimate INTEGER NOT NULL CHECK(estimate BETWEEN 1 AND 720), actual INTEGER NOT NULL DEFAULT 0 CHECK(actual >= 0), created INTEGER NOT NULL, updated INTEGER NOT NULL, due INTEGER, completed INTEGER, reward INTEGER NOT NULL DEFAULT 20 CHECK(reward >= 0))",
  ),
  Sql("CREATE INDEX tasks_due ON tasks(completed, due)"),
  Sql(
    "CREATE TABLE pomodoro_sessions (id TEXT PRIMARY KEY, period INTEGER NOT NULL CHECK(period BETWEEN 0 AND 2), started INTEGER NOT NULL, ended INTEGER NOT NULL, elapsed INTEGER NOT NULL CHECK(elapsed >= 0), skipped INTEGER NOT NULL CHECK(skipped IN (0, 1)), task_id TEXT REFERENCES tasks(id) ON DELETE SET NULL)",
  ),
  Sql("CREATE INDEX sessions_ended ON pomodoro_sessions(ended DESC)"),
  Sql("CREATE INDEX sessions_task ON pomodoro_sessions(task_id)"),
  Sql(
    "CREATE TABLE user_settings (id INTEGER PRIMARY KEY CHECK(id = 1), value TEXT NOT NULL)",
  ),
  Sql(
    "CREATE TABLE active_timer (id INTEGER PRIMARY KEY CHECK(id = 1), value TEXT NOT NULL)",
  ),
];
const schemaV2 = [
  Sql(
    "CREATE TABLE user_rewards (source TEXT PRIMARY KEY, xp INTEGER NOT NULL CHECK(xp >= 0), coins INTEGER NOT NULL, earned INTEGER NOT NULL)",
  ),
  Sql(
    "CREATE TABLE achievements (id TEXT PRIMARY KEY, earned INTEGER NOT NULL)",
  ),
  Sql(
    "CREATE TABLE character_unlocks (id TEXT PRIMARY KEY, earned INTEGER NOT NULL)",
  ),
  Sql(
    "CREATE TABLE daily_statistics (day TEXT PRIMARY KEY, tasks INTEGER NOT NULL DEFAULT 0, focus INTEGER NOT NULL DEFAULT 0, breaks INTEGER NOT NULL DEFAULT 0)",
  ),
  Sql("INSERT INTO character_unlocks VALUES ('turquoise', 0)"),
];
