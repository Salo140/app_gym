import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../data/mock_data.dart';
import '../data/repositories/workout_repository.dart';
import '../domain/ports/workout_completion_notifier.dart';
import '../models/models.dart';
import '../models/saved_workout.dart';

class TrainingPlanResolution {
  const TrainingPlanResolution({this.goal, this.routine, this.errorMessage});

  final String? goal;
  final List<Exercise>? routine;
  final String? errorMessage;

  bool get isValid => goal != null && routine != null;
}

class TrainingViewModel extends ChangeNotifier {
  TrainingViewModel({
    this.ownerId,
    this.workoutRepository,
    this.completionNotifier,
  }) : _routine = buildWorkoutRoutine('Hipertrofia') {
    reloadPlans();
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_disposed && _isSessionRunning && !_workoutFinished) {
        _sessionSeconds += 1;
        notifyListeners();
      }
    });
    _restTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_disposed && !_isRestPaused && _showRestWidget && _restSeconds > 0) {
        _restSeconds -= 1;
        notifyListeners();
      }
    });
  }

  final String? ownerId;
  final WorkoutRepository? workoutRepository;
  final WorkoutCompletionNotifier? completionNotifier;

  late final Timer _sessionTimer;
  late final Timer _restTimer;

  String _selectedGoal = 'Hipertrofia';
  List<Exercise> _routine;
  int _selectedExerciseIndex = 0;
  int _sessionSeconds = 0;
  bool _isSessionRunning = true;
  int _activeSetId = 1;
  double _activeWeight = 50;
  int _activeReps = 12;
  bool _showRestWidget = false;
  int _restSeconds = 90;
  int _totalRestSeconds = 90;
  bool _isRestPaused = false;
  bool _workoutFinished = false;
  bool _disposed = false;
  String? _completionMessage;
  String? _saveErrorMessage;
  Future<List<SavedWorkoutPlan>>? _savedPlans;

  String get selectedGoal => _selectedGoal;
  List<Exercise> get routine => _routine;
  int get selectedExerciseIndex => _selectedExerciseIndex;
  Exercise get exercise => _routine[_selectedExerciseIndex];
  int get sessionSeconds => _sessionSeconds;
  bool get isSessionRunning => _isSessionRunning;
  int get activeSetId => _activeSetId;
  double get activeWeight => _activeWeight;
  int get activeReps => _activeReps;
  bool get showRestWidget => _showRestWidget;
  int get restSeconds => _restSeconds;
  int get totalRestSeconds => _totalRestSeconds;
  bool get isRestPaused => _isRestPaused;
  bool get workoutFinished => _workoutFinished;
  String? get completionMessage => _completionMessage;
  String? get saveErrorMessage => _saveErrorMessage;
  Future<List<SavedWorkoutPlan>>? get savedPlans => _savedPlans;

  int get completedSetCount => _routine.fold(
    0,
    (count, exercise) =>
        count + exercise.sets.where((set) => set.completed).length,
  );

  double get completedVolumeKg => _routine.fold<double>(
    0,
    (volume, exercise) =>
        volume +
        exercise.sets
            .where((set) => set.completed)
            .fold(0, (total, set) => total + set.weight * set.reps),
  );

  int get completedExerciseCount => _routine
      .where(
        (exercise) =>
            exercise.sets.isNotEmpty &&
            exercise.sets.every((set) => set.completed),
      )
      .length;

  void reloadPlans() {
    final repository = workoutRepository;
    final currentOwnerId = ownerId;
    if (repository == null || currentOwnerId == null) return;
    _savedPlans = repository.getPlans(currentOwnerId);
    notifyListeners();
  }

  void adjustWeight(double delta) {
    _activeWeight = (_activeWeight + delta).clamp(0, 999).toDouble();
    _activeWeight = double.parse(_activeWeight.toStringAsFixed(1));
    notifyListeners();
  }

  void adjustReps(int delta) {
    final next = _activeReps + delta;
    _activeReps = next < 1 ? 1 : (next > 999 ? 999 : next);
    notifyListeners();
  }

  ExerciseSet logActiveSet() {
    final current = exercise.sets.firstWhere((set) => set.id == _activeSetId);
    current.weight = _activeWeight;
    current.reps = _activeReps;
    current.completed = true;

    final nextIndex = exercise.sets.indexWhere(
      (set) => set.id == _activeSetId + 1,
    );
    if (nextIndex != -1) {
      final next = exercise.sets[nextIndex];
      _activeSetId = next.id;
      _activeWeight = next.weight;
      _activeReps = next.reps;
    }

    _startRest();
    notifyListeners();
    return current;
  }

  void toggleSetCompleted(ExerciseSet set) {
    set.completed = !set.completed;
    if (set.completed) _startRest();
    notifyListeners();
  }

  TrainingPlanResolution resolveSavedPlan(SavedWorkoutPlan savedPlan) {
    final goal = savedPlan.plan.goal == 'Masa muscular'
        ? 'Hipertrofia'
        : savedPlan.plan.goal;
    if (!workoutGoals.contains(goal)) {
      return const TrainingPlanResolution(
        errorMessage: 'Este plan tiene un objetivo no reconocido.',
      );
    }

    final availableExercises = buildWorkoutRoutine(goal);
    final exerciseIds = savedPlan.plan.exerciseIds;
    final routine = exerciseIds.isEmpty
        ? availableExercises
        : availableExercises
              .where((exercise) => exerciseIds.contains(exercise.id))
              .toList(growable: false);
    if (routine.isEmpty ||
        (exerciseIds.isNotEmpty && routine.length != exerciseIds.length)) {
      return const TrainingPlanResolution(
        errorMessage:
            'No se pudieron cargar todos los ejercicios del plan. '
            'Edita el plan y vuelve a intentarlo.',
      );
    }
    return TrainingPlanResolution(goal: goal, routine: routine);
  }

  void startRoutine(String goal, List<Exercise> routine) {
    if (routine.isEmpty) return;
    _selectedGoal = goal;
    _routine = routine;
    _selectedExerciseIndex = 0;
    _activeSetId = 1;
    _activeWeight = routine.first.sets.first.weight;
    _activeReps = routine.first.sets.first.reps;
    _sessionSeconds = 0;
    _isSessionRunning = true;
    _showRestWidget = false;
    _restSeconds = 90;
    _totalRestSeconds = 90;
    _isRestPaused = false;
    _completionMessage = null;
    _saveErrorMessage = null;
    _workoutFinished = false;
    notifyListeners();
  }

  void selectRoutineExercise(int index) {
    if (index == _selectedExerciseIndex) return;
    final selectedExercise = _routine[index];
    final activeSet = selectedExercise.sets.firstWhere(
      (set) => !set.completed,
      orElse: () => selectedExercise.sets.first,
    );
    _selectedExerciseIndex = index;
    _activeSetId = activeSet.id;
    _activeWeight = activeSet.weight;
    _activeReps = activeSet.reps;
    notifyListeners();
  }

  int addSet() {
    final last = exercise.sets.last;
    final newId = exercise.sets.length + 1;
    exercise.sets.add(
      ExerciseSet(
        id: newId,
        type: _selectedGoal == 'Fuerza' ? 'Fuerza' : 'Efectiva',
        prevWeight: last.weight,
        prevReps: last.reps,
        weight: last.weight,
        reps: last.reps,
      ),
    );
    notifyListeners();
    return newId;
  }

  void selectAlternative(ExerciseAlternative alternative) {
    exercise
      ..name = alternative.name
      ..equipment = alternative.description.split('·').first.trim()
      ..image = alternative.image
      ..tip = 'Variante inteligente: ${alternative.description}';
    notifyListeners();
  }

  void selectSet(ExerciseSet set) {
    _activeSetId = set.id;
    _activeWeight = set.weight;
    _activeReps = set.reps;
    notifyListeners();
  }

  void toggleSessionRunning() {
    _isSessionRunning = !_isSessionRunning;
    notifyListeners();
  }

  void addRestTime() {
    _restSeconds += 30;
    if (_totalRestSeconds < _restSeconds) {
      _totalRestSeconds = _restSeconds;
    }
    notifyListeners();
  }

  void toggleRestPaused() {
    _isRestPaused = !_isRestPaused;
    notifyListeners();
  }

  void dismissRest() {
    _showRestWidget = false;
    notifyListeners();
  }

  Future<bool> saveAndFinishWorkout() async {
    _saveErrorMessage = null;
    final repository = workoutRepository;
    final currentOwnerId = ownerId;
    if (repository != null && currentOwnerId != null) {
      final session = SavedWorkoutSession(
        id: '${currentOwnerId}_${DateTime.now().microsecondsSinceEpoch}',
        ownerId: currentOwnerId,
        title: '$_selectedGoal · ${_routine.length} ejercicios',
        durationSeconds: _sessionSeconds,
        totalSets: completedSetCount,
        volumeKg: completedVolumeKg,
        completedAt: DateTime.now().toUtc(),
        sets: [
          for (final item in _routine)
            for (final set in item.sets.where((set) => set.completed))
              SavedWorkoutSet(
                exerciseName: item.name,
                setNumber: set.id,
                weightKg: set.weight,
                reps: set.reps,
              ),
        ],
      );
      try {
        final result = await repository.saveSession(session);
        if (_disposed) return false;
        _completionMessage = switch (result.syncStatus) {
          CloudSyncStatus.synced => 'Sesión sincronizada con tu cuenta.',
          CloudSyncStatus.notConfigured =>
            'Sesión guardada en el dispositivo; Firebase no está configurado.',
          CloudSyncStatus.localOnly =>
            'Sesión guardada solo en este dispositivo.',
          CloudSyncStatus.pending =>
            'Sesión guardada en el dispositivo; sincronización pendiente'
                '${result.syncError == null ? '.' : ': ${result.syncError}'}',
        };
        final notifier = completionNotifier;
        if (notifier != null) {
          try {
            await notifier.notifyWorkoutCompleted(session);
          } on StateError catch (error) {
            _completionMessage =
                '$_completionMessage No se mostró la notificación: '
                '${error.message}';
          } on UnsupportedError {
            _completionMessage =
                '$_completionMessage Las notificaciones no están disponibles '
                'en esta plataforma.';
          } on PlatformException catch (error) {
            _completionMessage =
                '$_completionMessage No se pudo mostrar la notificación: '
                '${error.message ?? error.code}.';
          } on MissingPluginException {
            _completionMessage =
                '$_completionMessage No se pudo iniciar el servicio de '
                'notificaciones.';
          }
        }
      } on DatabaseException {
        if (_disposed) return false;
        _saveErrorMessage = 'No se pudo guardar la sesión en este dispositivo.';
        notifyListeners();
        return false;
      }
    } else {
      _completionMessage =
          'Sesión de demostración; inicia sesión para guardar tus datos.';
    }
    if (_disposed) return false;
    _workoutFinished = true;
    notifyListeners();
    return true;
  }

  void dismissCompletion() {
    _workoutFinished = false;
    notifyListeners();
  }

  void _startRest() {
    _restSeconds = 90;
    _totalRestSeconds = 90;
    _isRestPaused = false;
    _showRestWidget = true;
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionTimer.cancel();
    _restTimer.cancel();
    super.dispose();
  }
}
