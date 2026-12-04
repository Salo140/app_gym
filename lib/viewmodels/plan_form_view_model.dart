import 'package:flutter/foundation.dart';

import '../data/mock_data.dart';
import '../data/repositories/workout_repository.dart';
import '../models/workout_plan.dart';

class PlanFormViewModel extends ChangeNotifier {
  PlanFormViewModel({required this.ownerId, required this.workoutRepository});

  final String? ownerId;
  final WorkoutRepository? workoutRepository;

  String? _goal;
  int? _days;
  Set<String> _selectedExerciseIds = {};
  String? _exerciseSelectionError;
  bool _isSaving = false;
  bool _disposed = false;

  String? get goal => _goal;
  int? get days => _days;
  Set<String> get selectedExerciseIds => Set.unmodifiable(_selectedExerciseIds);
  String? get exerciseSelectionError => _exerciseSelectionError;
  bool get isSaving => _isSaving;

  void selectGoal(String? goal) {
    if (goal == null) return;
    _goal = goal;
    _selectedExerciseIds = buildWorkoutRoutine(goal)
        .map((exercise) => exercise.id)
        .toSet();
    _exerciseSelectionError = null;
    notifyListeners();
  }

  void selectDays(int? days) {
    _days = days;
    notifyListeners();
  }

  void toggleExercise(String exerciseId, bool? selected) {
    if (selected == true) {
      _selectedExerciseIds.add(exerciseId);
    } else {
      _selectedExerciseIds.remove(exerciseId);
    }
    _exerciseSelectionError = null;
    notifyListeners();
  }

  Future<({WorkoutPlan plan, SaveWorkoutResult? saveResult})?> savePlan(
    String name,
  ) async {
    if (_selectedExerciseIds.isEmpty) {
      _exerciseSelectionError = 'Selecciona al menos un ejercicio.';
      notifyListeners();
      return null;
    }
    if (_isSaving || _goal == null || _days == null) return null;

    final routine = buildWorkoutRoutine(_goal!);
    final plan = WorkoutPlan(
      name: name.trim(),
      goal: _goal!,
      days: _days!,
      exerciseIds: routine
          .where((exercise) => _selectedExerciseIds.contains(exercise.id))
          .map((exercise) => exercise.id)
          .toList(growable: false),
    );
    _isSaving = true;
    notifyListeners();
    try {
      final repository = workoutRepository;
      final currentOwnerId = ownerId;
      SaveWorkoutResult? saveResult;
      if (repository != null && currentOwnerId != null) {
        saveResult = await repository.savePlan(
          ownerId: currentOwnerId,
          plan: plan,
        );
      }
      return (plan: plan, saveResult: saveResult);
    } finally {
      _isSaving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
