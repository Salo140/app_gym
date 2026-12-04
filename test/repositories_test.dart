import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:proyecto_pm/data/local/app_database.dart';
import 'package:proyecto_pm/data/local/sqlite_workout_data_source.dart';
import 'package:proyecto_pm/data/repositories/nutrition_repository.dart';
import 'package:proyecto_pm/data/repositories/workout_repository.dart';
import 'package:proyecto_pm/models/saved_hydration_entry.dart';
import 'package:proyecto_pm/models/saved_workout.dart';
import 'package:proyecto_pm/models/workout_plan.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database rawDatabase;
  late AppDatabase appDatabase;
  late WorkoutRepository workoutRepository;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    rawDatabase = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (database, version) => AppDatabase.createSchema(database),
      ),
    );
    appDatabase = AppDatabase.forTesting(rawDatabase);
    workoutRepository = WorkoutRepository(
      localDataSource: SqliteWorkoutLocalDataSource(appDatabase),
    );
  });

  tearDown(() => rawDatabase.close());

  test(
    'plans and preferences are isolated by account and persist locally',
    () async {
      final result = await workoutRepository.savePlan(
        ownerId: 'user-a',
        plan: const WorkoutPlan(
          name: 'Fuerza',
          goal: 'Fuerza',
          days: 3,
          exerciseIds: ['strength-squat', 'strength-row'],
        ),
      );
      await workoutRepository.savePlan(
        ownerId: 'user-b',
        plan: const WorkoutPlan(
          name: 'Resistencia',
          goal: 'Resistencia',
          days: 4,
        ),
      );
      await workoutRepository.setPreference(
        'user-a',
        'plate_protein',
        'food-1',
      );

      expect(result.syncStatus, CloudSyncStatus.notConfigured);
      expect(await workoutRepository.getPlans('user-a'), hasLength(1));
      expect(
        (await workoutRepository.getPlans('user-a')).single.plan.name,
        'Fuerza',
      );
      expect(
        (await workoutRepository.getPlans('user-a')).single.plan.exerciseIds,
        ['strength-squat', 'strength-row'],
      );
      expect(await workoutRepository.getPlans('user-b'), hasLength(1));
      expect(
        await workoutRepository.getPreference('user-a', 'plate_protein'),
        'food-1',
      );
      expect(
        await workoutRepository.getPreference('user-b', 'plate_protein'),
        isNull,
      );
    },
  );

  test('keeps exercise ids in cloud and local plan formats', () async {
    final savedPlan = SavedWorkoutPlan(
      id: 'user-a_plan-1',
      ownerId: 'user-a',
      plan: const WorkoutPlan(
        name: 'Fuerza',
        goal: 'Fuerza',
        days: 3,
        exerciseIds: ['strength-squat', 'strength-row'],
      ),
      createdAt: DateTime.utc(2026, 11, 28),
    );

    final cloudData = savedPlan.toMap();
    final localData = savedPlan.toLocalMap(synced: false);
    final legacyCloudData = Map<String, Object?>.from(cloudData)
      ..remove('exercise_ids');

    expect(cloudData['exercise_ids'], ['strength-squat', 'strength-row']);
    expect(SavedWorkoutPlan.fromMap(cloudData).plan.exerciseIds, [
      'strength-squat',
      'strength-row',
    ]);
    expect(SavedWorkoutPlan.fromMap(localData).plan.exerciseIds, [
      'strength-squat',
      'strength-row',
    ]);
    expect(SavedWorkoutPlan.fromMap(legacyCloudData).plan.exerciseIds, isEmpty);
  });

  test('migrates existing local plans without losing them', () async {
    await rawDatabase.execute('DROP TABLE workout_plans');
    await rawDatabase.execute('DROP TABLE workout_sessions');
    await rawDatabase.execute('DROP TABLE hydration_entries');
    await rawDatabase.execute(
      'ALTER TABLE preferences RENAME TO current_preferences',
    );
    await rawDatabase.execute('''
      CREATE TABLE workout_plans (
        id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        name TEXT NOT NULL,
        goal TEXT NOT NULL,
        days INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await rawDatabase.execute('''
      CREATE TABLE workout_sessions (
        id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        title TEXT NOT NULL,
        duration_seconds INTEGER NOT NULL,
        total_sets INTEGER NOT NULL,
        volume_kg REAL NOT NULL,
        completed_at TEXT NOT NULL,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await rawDatabase.execute('''
      CREATE TABLE preferences (
        owner_id TEXT NOT NULL,
        preference_key TEXT NOT NULL,
        value TEXT NOT NULL,
        PRIMARY KEY (owner_id, preference_key)
      )
    ''');
    await rawDatabase.insert('workout_plans', {
      'id': 'user-a_old-plan',
      'owner_id': 'user-a',
      'name': 'Plan anterior',
      'goal': 'Hipertrofia',
      'days': 3,
      'created_at': DateTime.utc(2026, 11, 20).toIso8601String(),
    });
    await rawDatabase.insert('preferences', {
      'owner_id': 'user-a',
      'preference_key': 'profile_name',
      'value': 'Vanessa',
    });
    await rawDatabase.insert('preferences', {
      'owner_id': 'user-a',
      'preference_key': 'water_litres',
      'value': '2.5',
    });
    await rawDatabase.execute('DROP TABLE current_preferences');

    await AppDatabase.upgradeSchema(rawDatabase, 1);

    final plans = await rawDatabase.query('workout_plans');
    final migratedPlan = SavedWorkoutPlan.fromMap(plans.single);
    expect(migratedPlan.plan.name, 'Plan anterior');
    expect(migratedPlan.plan.exerciseIds, isEmpty);
    final preferences = await rawDatabase.query('preferences');
    expect(preferences.single['preference_key'], 'profile_name');
    expect(preferences.single['value'], 'Vanessa');
    expect(preferences.single['synced'], 0);
    expect(
      await rawDatabase.query(
        'preferences',
        where: "preference_key = 'water_litres'",
      ),
      isEmpty,
    );
    final hydrationRows = await rawDatabase.query('hydration_entries');
    expect(hydrationRows, hasLength(1));
    expect(SavedHydrationEntry.fromMap(hydrationRows.single).amountLitres, 2.5);
    expect(hydrationRows.single['synced'], 0);
  });

  test('stores completed workout and its set details', () async {
    final session = SavedWorkoutSession(
      id: 'user-a_session-1',
      ownerId: 'user-a',
      title: 'Press de banca',
      durationSeconds: 1200,
      totalSets: 1,
      volumeKg: 640,
      completedAt: DateTime.utc(2026, 11, 20),
      sets: const [
        SavedWorkoutSet(
          exerciseName: 'Press de banca',
          setNumber: 1,
          weightKg: 80,
          reps: 8,
        ),
      ],
    );

    final result = await workoutRepository.saveSession(session);
    final saved = (await workoutRepository.getSessions('user-a')).single;

    expect(result.syncStatus, CloudSyncStatus.notConfigured);
    expect(saved.title, 'Press de banca');
    expect(saved.sets.single.weightKg, 80);
    expect(saved.sets.single.reps, 8);
    expect(await workoutRepository.getSessions('user-b'), isEmpty);
  });

  test(
    'downloads sessions saved remotely into local progress history',
    () async {
      final cloud = _MemoryWorkoutCloudDataSource();
      cloud.sessions['user-a_remote-session'] = SavedWorkoutSession(
        id: 'user-a_remote-session',
        ownerId: 'user-a',
        title: 'Entrenamiento desde otro dispositivo',
        durationSeconds: 900,
        totalSets: 2,
        volumeKg: 500,
        completedAt: DateTime.utc(2026, 11, 20),
      );
      final repository = WorkoutRepository(
        localDataSource: SqliteWorkoutLocalDataSource(appDatabase),
        cloudDataSource: cloud,
      );

      expect(await repository.getSessions('user-a'), isEmpty);
      expect(await repository.refreshFromCloud('user-a'), isEmpty);
      expect(
        (await repository.getSessions('user-a')).single.title,
        'Entrenamiento desde otro dispositivo',
      );
    },
  );

  test('syncs profile settings and hydration entries idempotently', () async {
    final cloud = _MemoryWorkoutCloudDataSource()..failWrites = true;
    final repository = WorkoutRepository(
      localDataSource: SqliteWorkoutLocalDataSource(appDatabase),
      cloudDataSource: cloud,
    );
    final preferenceResult = await repository.setPreference(
      'user-a',
      'profile_name',
      'Vanessa',
    );
    final entry = SavedHydrationEntry(
      id: 'user-a_water-entry-1',
      ownerId: 'user-a',
      amountLitres: 0.25,
      recordedAt: DateTime.now(),
    );
    final hydrationResult = await repository.saveHydrationEntry(entry);

    expect(preferenceResult.syncStatus, CloudSyncStatus.pending);
    expect(hydrationResult.syncStatus, CloudSyncStatus.pending);
    expect(await repository.getHydrationLitres('user-a', DateTime.now()), 0.25);
    expect(
      repository.syncNotice.value,
      contains('pendientes de sincronización'),
    );

    cloud.failWrites = false;
    expect(await repository.syncPending('user-a'), isEmpty);
    expect(await repository.syncPending('user-a'), isEmpty);
    expect(cloud.profileSettings['user-a'], {'profile_name': 'Vanessa'});
    expect(cloud.hydrationEntries, hasLength(1));
    expect(repository.syncNotice.value, isNull);
  });

  test(
    'downloads remote profile and hydration without replacing pending edits',
    () async {
      final cloud = _MemoryWorkoutCloudDataSource();
      cloud.profileSettings['user-a'] = {
        'profile_name': 'Nombre remoto',
        'weight_unit': 'lb',
      };
      cloud.hydrationEntries['user-a_water-entry-2'] = SavedHydrationEntry(
        id: 'user-a_water-entry-2',
        ownerId: 'user-a',
        amountLitres: 0.5,
        recordedAt: DateTime.now(),
      );
      cloud.profileSettings['user-b'] = {'profile_name': 'Otro usuario'};
      final repository = WorkoutRepository(
        localDataSource: SqliteWorkoutLocalDataSource(appDatabase),
        cloudDataSource: cloud,
      );
      cloud.failWrites = true;
      await repository.setPreference('user-a', 'profile_name', 'Cambio local');
      cloud.failWrites = false;

      expect(await repository.refreshFromCloud('user-a'), isEmpty);
      expect(
        await repository.getPreference('user-a', 'profile_name'),
        'Cambio local',
      );
      expect(await repository.getPreference('user-a', 'weight_unit'), 'lb');
      expect(await repository.getPreference('user-b', 'profile_name'), isNull);
      expect(
        await repository.getHydrationLitres('user-a', DateTime.now()),
        0.5,
      );
      expect(await repository.getHydrationLitres('user-b', DateTime.now()), 0);
    },
  );

  test('keeps offline saves pending and syncs them on a later retry', () async {
    final cloud = _MemoryWorkoutCloudDataSource()..failWrites = true;
    final repository = WorkoutRepository(
      localDataSource: SqliteWorkoutLocalDataSource(appDatabase),
      cloudDataSource: cloud,
    );
    final result = await repository.savePlan(
      ownerId: 'user-a',
      plan: const WorkoutPlan(name: 'Plan offline', goal: 'Fuerza', days: 3),
    );
    expect(result.syncStatus, CloudSyncStatus.pending);
    expect(
      repository.syncNotice.value,
      contains('pendientes de sincronización'),
    );
    expect(await repository.getPlans('user-a'), hasLength(1));

    cloud.failWrites = false;
    expect(await repository.syncPending('user-a'), isEmpty);
    expect(repository.syncNotice.value, isNull);
    expect(cloud.plans, hasLength(1));

    final secondDatabase = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (database, version) => AppDatabase.createSchema(database),
      ),
    );
    addTearDown(secondDatabase.close);
    final secondRepository = WorkoutRepository(
      localDataSource: SqliteWorkoutLocalDataSource(
        AppDatabase.forTesting(secondDatabase),
      ),
      cloudDataSource: cloud,
    );
    expect(await secondRepository.refreshFromCloud('user-a'), isEmpty);
    expect(
      (await secondRepository.getPlans('user-a')).single.plan.name,
      'Plan offline',
    );
  });

  test(
    'uses Open Food Facts and falls back to the cached response offline',
    () async {
      final onlineClient = MockClient(
        (_) async => http.Response('''
        {"products":[{"product_name":"Avena","brands":"Marca","nutriments":{
          "proteins_100g":12,"carbohydrates_100g":60,"fat_100g":7,
          "energy-kcal_100g":370
        }}]}
        ''', 200),
      );
      final onlineRepository = NutritionRepository(
        database: appDatabase,
        client: onlineClient,
      );
      final onlineResult = await onlineRepository.searchFoods('avena');
      onlineRepository.close();

      final offlineRepository = NutritionRepository(
        database: appDatabase,
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      final offlineResult = await offlineRepository.searchFoods('AVENA');
      offlineRepository.close();

      expect(onlineResult.isCached, isFalse);
      expect(offlineResult.isCached, isTrue);
      expect(offlineResult.foods.single.name, 'Avena');
      expect(offlineResult.foods.single.calories, 370);
    },
  );

  test(
    'uses the cached food result when the API returns an error status',
    () async {
      var requestCount = 0;
      final repository = NutritionRepository(
        database: appDatabase,
        client: MockClient((_) async {
          requestCount += 1;
          if (requestCount > 1) return http.Response('unavailable', 503);
          return http.Response('''
        {"products":[{"product_name":"Lentejas","nutriments":{
          "proteins_100g":9,"carbohydrates_100g":20,"fat_100g":1,
          "energy-kcal_100g":116
        }}]}
        ''', 200);
        }),
      );

      await repository.searchFoods('lentejas');
      final result = await repository.searchFoods('lentejas');
      repository.close();

      expect(result.isCached, isTrue);
      expect(result.foods.single.name, 'Lentejas');
    },
  );
}

class _MemoryWorkoutCloudDataSource implements WorkoutCloudDataSource {
  final Map<String, SavedWorkoutPlan> plans = {};
  final Map<String, SavedWorkoutSession> sessions = {};
  final Map<String, Map<String, String>> profileSettings = {};
  final Map<String, SavedHydrationEntry> hydrationEntries = {};
  bool failWrites = false;

  void _ensureOnline() {
    if (failWrites) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'offline',
      );
    }
  }

  @override
  Future<void> savePlan(SavedWorkoutPlan plan) async {
    _ensureOnline();
    plans[plan.id] = plan;
  }

  @override
  Future<void> saveSession(SavedWorkoutSession session) async {
    _ensureOnline();
    sessions[session.id] = session;
  }

  @override
  Future<List<SavedWorkoutPlan>> fetchPlans(String ownerId) async =>
      plans.values.where((plan) => plan.ownerId == ownerId).toList();

  @override
  Future<List<SavedWorkoutSession>> fetchSessions(String ownerId) async =>
      sessions.values.where((session) => session.ownerId == ownerId).toList();

  @override
  Future<void> saveProfileSettings(
    String ownerId,
    Map<String, String> values,
  ) async {
    _ensureOnline();
    profileSettings.putIfAbsent(ownerId, () => {}).addAll(values);
  }

  @override
  Future<Map<String, String>?> fetchProfileSettings(String ownerId) async {
    final settings = profileSettings[ownerId];
    return settings == null ? null : Map<String, String>.of(settings);
  }

  @override
  Future<void> saveHydrationEntry(SavedHydrationEntry entry) async {
    _ensureOnline();
    hydrationEntries[entry.id] = entry;
  }

  @override
  Future<List<SavedHydrationEntry>> fetchHydrationEntries(
    String ownerId, {
    required DateTime since,
  }) async => hydrationEntries.values
      .where(
        (entry) =>
            entry.ownerId == ownerId && !entry.recordedAt.isBefore(since),
      )
      .toList();
}
