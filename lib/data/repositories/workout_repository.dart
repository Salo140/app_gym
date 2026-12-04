import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../../models/saved_workout.dart';
import '../../models/saved_hydration_entry.dart';
import '../../models/workout_plan.dart';
import '../profile_preference_keys.dart';
import '../local/workout_local_data_source.dart';

abstract interface class WorkoutCloudDataSource {
  Future<void> savePlan(SavedWorkoutPlan plan);
  Future<void> saveSession(SavedWorkoutSession session);
  Future<List<SavedWorkoutPlan>> fetchPlans(String ownerId);
  Future<List<SavedWorkoutSession>> fetchSessions(String ownerId);
  Future<void> saveProfileSettings(String ownerId, Map<String, String> values);
  Future<Map<String, String>?> fetchProfileSettings(String ownerId);
  Future<void> saveHydrationEntry(SavedHydrationEntry entry);
  Future<List<SavedHydrationEntry>> fetchHydrationEntries(
    String ownerId, {
    required DateTime since,
  });
}

enum CloudSyncStatus { synced, notConfigured, localOnly, pending }

class SaveWorkoutResult {
  const SaveWorkoutResult({required this.syncStatus, this.syncError});

  final CloudSyncStatus syncStatus;
  final String? syncError;
}

class WorkoutRepository {
  WorkoutRepository({required this.localDataSource, this.cloudDataSource}) {
    if (cloudDataSource == null) {
      syncNotice.value = _localOnlyNotice;
    }
  }

  final WorkoutLocalDataSource localDataSource;
  final WorkoutCloudDataSource? cloudDataSource;
  final ValueNotifier<String?> syncNotice = ValueNotifier(null);
  final ValueNotifier<int> cloudDataVersion = ValueNotifier(0);

  static const _syncFailureNotice =
      'No se pudo sincronizar con Firebase. Se muestran los datos guardados '
      'en este dispositivo; revisa la conexión o configuración y reintenta.';
  static const _pendingChangesNotice =
      'Hay cambios guardados en este dispositivo pendientes de sincronización. '
      'Revisa la conexión o configuración y reintenta.';
  static const _localOnlyNotice =
      'Modo local: los datos se guardan en este dispositivo y no se '
      'sincronizan con Firebase.';

  Future<SaveWorkoutResult> savePlan({
    required String ownerId,
    required WorkoutPlan plan,
  }) async {
    final savedPlan = SavedWorkoutPlan(
      id: '${ownerId}_${DateTime.now().microsecondsSinceEpoch}',
      ownerId: ownerId,
      plan: plan,
      createdAt: DateTime.now().toUtc(),
    );
    await localDataSource.savePlan(savedPlan, synced: false);
    return _syncPlan(savedPlan);
  }

  Future<List<SavedWorkoutPlan>> getPlans(String ownerId) =>
      localDataSource.getPlans(ownerId);

  Future<SaveWorkoutResult> saveSession(SavedWorkoutSession session) async {
    await localDataSource.saveSession(session, synced: false);
    final cloud = cloudDataSource;
    if (cloud == null) {
      return const SaveWorkoutResult(syncStatus: CloudSyncStatus.notConfigured);
    }
    try {
      await cloud.saveSession(session);
      await localDataSource.markSessionSynced(session.id, session.ownerId);
      await _updateSyncNotice(session.ownerId);
      return const SaveWorkoutResult(syncStatus: CloudSyncStatus.synced);
    } on FirebaseException catch (error) {
      syncNotice.value = _pendingChangesNotice;
      return SaveWorkoutResult(
        syncStatus: CloudSyncStatus.pending,
        syncError: error.message ?? error.code,
      );
    }
  }

  Future<List<SavedWorkoutSession>> getSessions(String ownerId) =>
      localDataSource.getSessions(ownerId);

  Future<SaveWorkoutResult> saveHydrationEntry(
    SavedHydrationEntry entry,
  ) async {
    final cloud = cloudDataSource;
    await localDataSource.saveHydrationEntry(entry, synced: cloud == null);
    if (cloud == null) {
      return const SaveWorkoutResult(syncStatus: CloudSyncStatus.notConfigured);
    }
    try {
      await cloud.saveHydrationEntry(entry);
      await localDataSource.markHydrationEntrySynced(entry.id, entry.ownerId);
      await _updateSyncNotice(entry.ownerId);
      return const SaveWorkoutResult(syncStatus: CloudSyncStatus.synced);
    } on FirebaseException catch (error) {
      syncNotice.value = _pendingChangesNotice;
      return SaveWorkoutResult(
        syncStatus: CloudSyncStatus.pending,
        syncError: error.message ?? error.code,
      );
    }
  }

  Future<double> getHydrationLitres(String ownerId, DateTime day) async {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final entries = await localDataSource.getHydrationEntries(ownerId);
    return entries
        .where((entry) {
          final recordedAt = entry.recordedAt.toLocal();
          return !recordedAt.isBefore(dayStart) && recordedAt.isBefore(dayEnd);
        })
        .fold<double>(0, (total, entry) => total + entry.amountLitres);
  }

  Future<List<String>> refreshFromCloud(String ownerId) async {
    final cloud = cloudDataSource;
    if (cloud == null) return const [];
    try {
      final plans = await cloud.fetchPlans(ownerId);
      for (final plan in plans) {
        if (plan.ownerId != ownerId ||
            await localDataSource.hasPendingPlan(plan.id, ownerId)) {
          continue;
        }
        await localDataSource.savePlan(plan, synced: true);
      }
      final sessions = await cloud.fetchSessions(ownerId);
      for (final session in sessions) {
        if (session.ownerId != ownerId ||
            await localDataSource.hasPendingSession(session.id, ownerId)) {
          continue;
        }
        await localDataSource.saveSession(session, synced: true);
      }
      final settings = await cloud.fetchProfileSettings(ownerId);
      if (settings != null) {
        for (final entry in settings.entries) {
          if (!cloudProfilePreferenceKeys.contains(entry.key)) {
            throw const FormatException(
              'La configuración del perfil contiene un campo no permitido.',
            );
          }
          if (await localDataSource.hasPendingPreference(ownerId, entry.key)) {
            continue;
          }
          await localDataSource.setPreference(
            ownerId,
            entry.key,
            entry.value,
            synced: true,
          );
        }
      }
      final hydrationEntries = await cloud.fetchHydrationEntries(
        ownerId,
        since: DateTime.now().subtract(const Duration(days: 30)),
      );
      for (final entry in hydrationEntries) {
        if (entry.ownerId != ownerId ||
            await localDataSource.hasPendingHydrationEntry(entry.id, ownerId)) {
          continue;
        }
        await localDataSource.saveHydrationEntry(entry, synced: true);
      }
      await _updateSyncNotice(ownerId);
      cloudDataVersion.value += 1;
      return const [];
    } on FirebaseException catch (error) {
      syncNotice.value = _syncFailureNotice;
      return [error.message ?? error.code];
    } on FormatException {
      syncNotice.value = _syncFailureNotice;
      return const [
        'Los datos guardados en la nube tienen un formato inválido.',
      ];
    }
  }

  Future<List<String>> syncPending(String ownerId) async {
    final cloud = cloudDataSource;
    if (cloud == null) return const [];
    final errors = <String>[];
    for (final plan in await localDataSource.getPendingPlans(ownerId)) {
      try {
        await cloud.savePlan(plan);
        await localDataSource.markPlanSynced(plan.id, ownerId);
      } on FirebaseException catch (error) {
        errors.add(error.message ?? error.code);
      }
    }
    for (final session in await localDataSource.getPendingSessions(ownerId)) {
      try {
        await cloud.saveSession(session);
        await localDataSource.markSessionSynced(session.id, ownerId);
      } on FirebaseException catch (error) {
        errors.add(error.message ?? error.code);
      }
    }
    final pendingSettings = await localDataSource.getPendingPreferences(
      ownerId,
    );
    if (pendingSettings.isNotEmpty) {
      try {
        await cloud.saveProfileSettings(ownerId, pendingSettings);
        await localDataSource.markPreferencesSynced(
          ownerId,
          pendingSettings.keys,
        );
      } on FirebaseException catch (error) {
        errors.add(error.message ?? error.code);
      }
    }
    for (final entry in await localDataSource.getPendingHydrationEntries(
      ownerId,
    )) {
      try {
        await cloud.saveHydrationEntry(entry);
        await localDataSource.markHydrationEntrySynced(entry.id, ownerId);
      } on FirebaseException catch (error) {
        errors.add(error.message ?? error.code);
      }
    }
    if (errors.isNotEmpty) {
      syncNotice.value = _pendingChangesNotice;
    } else {
      await _updateSyncNotice(ownerId);
    }
    return errors;
  }

  Future<String?> getPreference(String ownerId, String key) =>
      localDataSource.getPreference(ownerId, key);

  Future<SaveWorkoutResult> setPreference(
    String ownerId,
    String key,
    String value,
  ) async {
    final cloud = cloudDataSource;
    final shouldSync =
        cloud != null && cloudProfilePreferenceKeys.contains(key);
    await localDataSource.setPreference(
      ownerId,
      key,
      value,
      synced: !shouldSync,
    );
    if (!shouldSync) {
      return SaveWorkoutResult(
        syncStatus: cloud == null
            ? CloudSyncStatus.notConfigured
            : CloudSyncStatus.localOnly,
      );
    }

    try {
      await cloud.saveProfileSettings(ownerId, {key: value});
      await localDataSource.markPreferencesSynced(ownerId, [key]);
      await _updateSyncNotice(ownerId);
      return const SaveWorkoutResult(syncStatus: CloudSyncStatus.synced);
    } on FirebaseException {
      syncNotice.value = _pendingChangesNotice;
      return const SaveWorkoutResult(syncStatus: CloudSyncStatus.pending);
    }
  }

  Future<SaveWorkoutResult> _syncPlan(SavedWorkoutPlan plan) async {
    final cloud = cloudDataSource;
    if (cloud == null) {
      return const SaveWorkoutResult(syncStatus: CloudSyncStatus.notConfigured);
    }
    try {
      await cloud.savePlan(plan);
      await localDataSource.markPlanSynced(plan.id, plan.ownerId);
      await _updateSyncNotice(plan.ownerId);
      return const SaveWorkoutResult(syncStatus: CloudSyncStatus.synced);
    } on FirebaseException catch (error) {
      syncNotice.value = _pendingChangesNotice;
      return SaveWorkoutResult(
        syncStatus: CloudSyncStatus.pending,
        syncError: error.message ?? error.code,
      );
    }
  }

  Future<void> _updateSyncNotice(String ownerId) async {
    final pendingPlans = await localDataSource.getPendingPlans(ownerId);
    final pendingSessions = await localDataSource.getPendingSessions(ownerId);
    final pendingPreferences = await localDataSource.getPendingPreferences(
      ownerId,
    );
    final pendingHydration = await localDataSource.getPendingHydrationEntries(
      ownerId,
    );
    syncNotice.value =
        pendingPlans.isEmpty &&
            pendingSessions.isEmpty &&
            pendingPreferences.isEmpty &&
            pendingHydration.isEmpty
        ? null
        : _pendingChangesNotice;
  }
}
