import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import '../profile_preference_keys.dart';

class AppDatabase {
  AppDatabase._(this.database);

  factory AppDatabase.forTesting(Database database) => AppDatabase._(database);

  final Database database;

  static Future<AppDatabase> open() async {
    final databasePath = await getDatabasesPath();
    final database = await openDatabase(
      path.join(databasePath, 'gymmate.db'),
      version: 4,
      onCreate: (db, version) => createSchema(db),
      onUpgrade: (db, oldVersion, newVersion) => upgradeSchema(db, oldVersion),
    );
    return AppDatabase._(database);
  }

  static Future<void> upgradeSchema(DatabaseExecutor db, int oldVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE workout_sessions ADD COLUMN details_json TEXT NOT NULL DEFAULT '[]'",
      );
    }
    if (oldVersion < 3) {
      await db.execute(
        "ALTER TABLE workout_plans ADD COLUMN exercise_ids_json TEXT NOT NULL DEFAULT '[]'",
      );
    }
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE preferences ADD COLUMN synced INTEGER NOT NULL DEFAULT 1',
      );
      await _createHydrationEntriesTable(db);
      await db.execute(
        'CREATE INDEX hydration_entries_owner_recorded '
        'ON hydration_entries(owner_id, recorded_at)',
      );

      final preferenceKeys = cloudProfilePreferenceKeys.toList(growable: false);
      final placeholders = List.filled(preferenceKeys.length, '?').join(', ');
      await db.update(
        'preferences',
        {'synced': 0},
        where: 'preference_key IN ($placeholders)',
        whereArgs: preferenceKeys,
      );

      final now = DateTime.now();
      final dayKey =
          '${now.year.toString().padLeft(4, '0')}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      await db.execute(
        '''
        INSERT OR IGNORE INTO hydration_entries
          (id, owner_id, amount_litres, recorded_at, synced)
        SELECT owner_id || '_legacy_' || ?, owner_id, CAST(value AS REAL), ?, 0
        FROM preferences
        WHERE preference_key = 'water_litres'
          AND CAST(value AS REAL) > 0
          AND CAST(value AS REAL) <= 4
        ''',
        [dayKey, now.toUtc().toIso8601String()],
      );
      await db.delete(
        'preferences',
        where: 'preference_key = ?',
        whereArgs: ['water_litres'],
      );
    }
  }

  static Future<void> createSchema(DatabaseExecutor db) async {
    await db.execute('''
          CREATE TABLE workout_plans (
            id TEXT PRIMARY KEY,
            owner_id TEXT NOT NULL,
            name TEXT NOT NULL,
            goal TEXT NOT NULL,
            days INTEGER NOT NULL,
            exercise_ids_json TEXT NOT NULL DEFAULT '[]',
            created_at TEXT NOT NULL,
            synced INTEGER NOT NULL DEFAULT 0
          )
        ''');
    await db.execute('''
          CREATE TABLE workout_sessions (
            id TEXT PRIMARY KEY,
            owner_id TEXT NOT NULL,
            title TEXT NOT NULL,
            duration_seconds INTEGER NOT NULL,
            total_sets INTEGER NOT NULL,
            volume_kg REAL NOT NULL,
            completed_at TEXT NOT NULL,
            details_json TEXT NOT NULL DEFAULT '[]',
            synced INTEGER NOT NULL DEFAULT 0
          )
        ''');
    await db.execute('''
          CREATE TABLE api_cache (
            cache_key TEXT PRIMARY KEY,
            payload TEXT NOT NULL,
            saved_at TEXT NOT NULL
          )
        ''');
    await db.execute('''
          CREATE TABLE preferences (
            owner_id TEXT NOT NULL,
            preference_key TEXT NOT NULL,
            value TEXT NOT NULL,
            synced INTEGER NOT NULL DEFAULT 1,
            PRIMARY KEY (owner_id, preference_key)
          )
        ''');
    await _createHydrationEntriesTable(db);
    await db.execute(
      'CREATE INDEX workout_plans_owner ON workout_plans(owner_id)',
    );
    await db.execute(
      'CREATE INDEX workout_sessions_owner ON workout_sessions(owner_id)',
    );
    await db.execute(
      'CREATE INDEX hydration_entries_owner_recorded '
      'ON hydration_entries(owner_id, recorded_at)',
    );
  }

  static Future<void> _createHydrationEntriesTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE hydration_entries (
        id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        amount_litres REAL NOT NULL,
        recorded_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }
}
