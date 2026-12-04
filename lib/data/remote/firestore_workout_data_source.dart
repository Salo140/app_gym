import 'package:cloud_firestore/cloud_firestore.dart';

import '../../data/profile_preference_keys.dart';
import '../../models/saved_hydration_entry.dart';
import '../../models/saved_workout.dart';
import '../repositories/workout_repository.dart';

class FirestoreWorkoutDataSource implements WorkoutCloudDataSource {
  FirestoreWorkoutDataSource(this.firestore);

  final FirebaseFirestore firestore;

  @override
  Future<void> savePlan(SavedWorkoutPlan plan) => firestore
      .collection('users')
      .doc(plan.ownerId)
      .collection('plans')
      .doc(plan.id)
      .set(plan.toMap());

  @override
  Future<void> saveSession(SavedWorkoutSession session) => firestore
      .collection('users')
      .doc(session.ownerId)
      .collection('sessions')
      .doc(session.id)
      .set(session.toMap());

  @override
  Future<List<SavedWorkoutPlan>> fetchPlans(String ownerId) async {
    final snapshot = await firestore
        .collection('users')
        .doc(ownerId)
        .collection('plans')
        .get();
    return snapshot.docs
        .map((document) => SavedWorkoutPlan.fromMap(document.data()))
        .where((plan) => plan.ownerId == ownerId)
        .toList(growable: false);
  }

  @override
  Future<List<SavedWorkoutSession>> fetchSessions(String ownerId) async {
    final snapshot = await firestore
        .collection('users')
        .doc(ownerId)
        .collection('sessions')
        .get();
    return snapshot.docs
        .map((document) => SavedWorkoutSession.fromMap(document.data()))
        .where((session) => session.ownerId == ownerId)
        .toList(growable: false);
  }

  @override
  Future<void> saveProfileSettings(String ownerId, Map<String, String> values) {
    if (values.keys.any((key) => !cloudProfilePreferenceKeys.contains(key))) {
      throw ArgumentError.value(
        values.keys,
        'values',
        'Campo de perfil no válido',
      );
    }
    return firestore
        .collection('users')
        .doc(ownerId)
        .collection('profile')
        .doc('settings')
        .set({
          'owner_id': ownerId,
          ...values,
          'updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  @override
  Future<Map<String, String>?> fetchProfileSettings(String ownerId) async {
    final snapshot = await firestore
        .collection('users')
        .doc(ownerId)
        .collection('profile')
        .doc('settings')
        .get();
    if (!snapshot.exists) return null;

    final data = snapshot.data()!;
    if (data['owner_id'] != ownerId) {
      throw const FormatException(
        'El perfil guardado en la nube no pertenece a esta cuenta.',
      );
    }
    final settings = <String, String>{};
    for (final entry in data.entries) {
      if (entry.key == 'owner_id' || entry.key == 'updated_at') continue;
      if (!cloudProfilePreferenceKeys.contains(entry.key) ||
          entry.value is! String) {
        throw const FormatException(
          'El perfil guardado en la nube tiene un formato inválido.',
        );
      }
      settings[entry.key] = entry.value! as String;
    }
    return settings;
  }

  @override
  Future<void> saveHydrationEntry(SavedHydrationEntry entry) => firestore
      .collection('users')
      .doc(entry.ownerId)
      .collection('hydration_entries')
      .doc(entry.id)
      .set(entry.toMap());

  @override
  Future<List<SavedHydrationEntry>> fetchHydrationEntries(
    String ownerId, {
    required DateTime since,
  }) async {
    final snapshot = await firestore
        .collection('users')
        .doc(ownerId)
        .collection('hydration_entries')
        .where(
          'recorded_at',
          isGreaterThanOrEqualTo: since.toUtc().toIso8601String(),
        )
        .orderBy('recorded_at')
        .get();
    return snapshot.docs
        .map((document) => SavedHydrationEntry.fromMap(document.data()))
        .where((entry) => entry.ownerId == ownerId)
        .toList(growable: false);
  }
}
