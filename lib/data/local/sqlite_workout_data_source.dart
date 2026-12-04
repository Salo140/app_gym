import 'package:sqflite/sqflite.dart';

import '../../models/saved_hydration_entry.dart';
import '../../models/saved_workout.dart';
import 'app_database.dart';
import 'workout_local_data_source.dart';

class SqliteWorkoutLocalDataSource implements WorkoutLocalDataSource {
  SqliteWorkoutLocalDataSource(this.database);

  final AppDatabase database;

  @override
  Future<void> savePlan(SavedWorkoutPlan plan, {required bool synced}) async {
    await database.database.insert('workout_plans', {
      ...plan.toLocalMap(synced: synced),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<SavedWorkoutPlan>> getPlans(String ownerId) async {
    final rows = await database.database.query(
      'workout_plans',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'created_at DESC',
    );
    return rows.map(SavedWorkoutPlan.fromMap).toList(growable: false);
  }

  @override
  Future<List<SavedWorkoutPlan>> getPendingPlans(String ownerId) async {
    final rows = await database.database.query(
      'workout_plans',
      where: 'owner_id = ? AND synced = 0',
      whereArgs: [ownerId],
      orderBy: 'created_at',
    );
    return rows.map(SavedWorkoutPlan.fromMap).toList(growable: false);
  }

  @override
  Future<bool> hasPendingPlan(String id, String ownerId) async =>
      _hasPending('workout_plans', id, ownerId);

  @override
  Future<void> markPlanSynced(String id, String ownerId) async {
    await database.database.update(
      'workout_plans',
      {'synced': 1},
      where: 'id = ? AND owner_id = ?',
      whereArgs: [id, ownerId],
    );
  }

  @override
  Future<void> saveSession(
    SavedWorkoutSession session, {
    required bool synced,
  }) async {
    await database.database.insert('workout_sessions', {
      ...session.toMap(),
      'synced': synced ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<SavedWorkoutSession>> getSessions(String ownerId) async {
    final rows = await database.database.query(
      'workout_sessions',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'completed_at DESC',
    );
    return rows.map(SavedWorkoutSession.fromMap).toList(growable: false);
  }

  @override
  Future<List<SavedWorkoutSession>> getPendingSessions(String ownerId) async {
    final rows = await database.database.query(
      'workout_sessions',
      where: 'owner_id = ? AND synced = 0',
      whereArgs: [ownerId],
      orderBy: 'completed_at',
    );
    return rows.map(SavedWorkoutSession.fromMap).toList(growable: false);
  }

  @override
  Future<bool> hasPendingSession(String id, String ownerId) async =>
      _hasPending('workout_sessions', id, ownerId);

  @override
  Future<void> markSessionSynced(String id, String ownerId) async {
    await database.database.update(
      'workout_sessions',
      {'synced': 1},
      where: 'id = ? AND owner_id = ?',
      whereArgs: [id, ownerId],
    );
  }

  @override
  Future<String?> getPreference(String ownerId, String key) async {
    final rows = await database.database.query(
      'preferences',
      columns: ['value'],
      where: 'owner_id = ? AND preference_key = ?',
      whereArgs: [ownerId, key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['value']! as String;
  }

  @override
  Future<Map<String, String>> getPendingPreferences(String ownerId) async {
    final rows = await database.database.query(
      'preferences',
      columns: ['preference_key', 'value'],
      where: 'owner_id = ? AND synced = 0',
      whereArgs: [ownerId],
    );
    return {
      for (final row in rows)
        row['preference_key']! as String: row['value']! as String,
    };
  }

  @override
  Future<bool> hasPendingPreference(String ownerId, String key) async {
    final rows = await database.database.query(
      'preferences',
      columns: ['preference_key'],
      where: 'owner_id = ? AND preference_key = ? AND synced = 0',
      whereArgs: [ownerId, key],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> setPreference(
    String ownerId,
    String key,
    String value, {
    required bool synced,
  }) async {
    await database.database.insert('preferences', {
      'owner_id': ownerId,
      'preference_key': key,
      'value': value,
      'synced': synced ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> markPreferencesSynced(
    String ownerId,
    Iterable<String> keys,
  ) async {
    final preferenceKeys = keys.toList(growable: false);
    if (preferenceKeys.isEmpty) return;
    final placeholders = List.filled(preferenceKeys.length, '?').join(', ');
    await database.database.update(
      'preferences',
      {'synced': 1},
      where:
          'owner_id = ? AND preference_key IN ($placeholders) AND synced = 0',
      whereArgs: [ownerId, ...preferenceKeys],
    );
  }

  @override
  Future<void> saveHydrationEntry(
    SavedHydrationEntry entry, {
    required bool synced,
  }) async {
    await database.database.insert(
      'hydration_entries',
      entry.toLocalMap(synced: synced),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<SavedHydrationEntry>> getHydrationEntries(String ownerId) async {
    final rows = await database.database.query(
      'hydration_entries',
      where: 'owner_id = ?',
      whereArgs: [ownerId],
      orderBy: 'recorded_at',
    );
    return rows.map(SavedHydrationEntry.fromMap).toList(growable: false);
  }

  @override
  Future<List<SavedHydrationEntry>> getPendingHydrationEntries(
    String ownerId,
  ) async {
    final rows = await database.database.query(
      'hydration_entries',
      where: 'owner_id = ? AND synced = 0',
      whereArgs: [ownerId],
      orderBy: 'recorded_at',
    );
    return rows.map(SavedHydrationEntry.fromMap).toList(growable: false);
  }

  @override
  Future<bool> hasPendingHydrationEntry(String id, String ownerId) async =>
      _hasPending('hydration_entries', id, ownerId);

  @override
  Future<void> markHydrationEntrySynced(String id, String ownerId) async {
    await database.database.update(
      'hydration_entries',
      {'synced': 1},
      where: 'id = ? AND owner_id = ?',
      whereArgs: [id, ownerId],
    );
  }

  Future<bool> _hasPending(String table, String id, String ownerId) async {
    final rows = await database.database.query(
      table,
      columns: ['id'],
      where: 'id = ? AND owner_id = ? AND synced = 0',
      whereArgs: [id, ownerId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }
}
