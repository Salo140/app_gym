import '../../models/saved_workout.dart';
import '../../models/saved_hydration_entry.dart';

abstract interface class WorkoutLocalDataSource {
  Future<void> savePlan(SavedWorkoutPlan plan, {required bool synced});
  Future<List<SavedWorkoutPlan>> getPlans(String ownerId);
  Future<List<SavedWorkoutPlan>> getPendingPlans(String ownerId);
  Future<bool> hasPendingPlan(String id, String ownerId);
  Future<void> markPlanSynced(String id, String ownerId);
  Future<void> saveSession(SavedWorkoutSession session, {required bool synced});
  Future<List<SavedWorkoutSession>> getSessions(String ownerId);
  Future<List<SavedWorkoutSession>> getPendingSessions(String ownerId);
  Future<bool> hasPendingSession(String id, String ownerId);
  Future<void> markSessionSynced(String id, String ownerId);
  Future<String?> getPreference(String ownerId, String key);
  Future<Map<String, String>> getPendingPreferences(String ownerId);
  Future<bool> hasPendingPreference(String ownerId, String key);
  Future<void> setPreference(
    String ownerId,
    String key,
    String value, {
    required bool synced,
  });
  Future<void> markPreferencesSynced(String ownerId, Iterable<String> keys);
  Future<void> saveHydrationEntry(
    SavedHydrationEntry entry, {
    required bool synced,
  });
  Future<List<SavedHydrationEntry>> getHydrationEntries(String ownerId);
  Future<List<SavedHydrationEntry>> getPendingHydrationEntries(String ownerId);
  Future<bool> hasPendingHydrationEntry(String id, String ownerId);
  Future<void> markHydrationEntrySynced(String id, String ownerId);
}
