import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_pm/data/mock_data.dart';
import 'package:proyecto_pm/viewmodels/training_view_model.dart';

void main() {
  test('tracks set registration, rest, and session controls', () {
    final viewModel = TrainingViewModel();
    addTearDown(viewModel.dispose);

    viewModel.adjustWeight(5);
    viewModel.adjustReps(-20);
    final completedSet = viewModel.logActiveSet();

    expect(completedSet.weight, 55);
    expect(completedSet.reps, 1);
    expect(viewModel.completedSetCount, 1);
    expect(viewModel.showRestWidget, isTrue);
    expect(viewModel.restSeconds, 90);

    viewModel.toggleRestPaused();
    viewModel.addRestTime();
    expect(viewModel.isRestPaused, isTrue);
    expect(viewModel.restSeconds, 120);

    viewModel.toggleSessionRunning();
    expect(viewModel.isSessionRunning, isFalse);
  });

  test('starts a new routine with clean session state', () {
    final viewModel = TrainingViewModel();
    addTearDown(viewModel.dispose);
    final strengthRoutine = buildWorkoutRoutine('Fuerza');

    viewModel.logActiveSet();
    viewModel.startRoutine('Fuerza', strengthRoutine);

    expect(viewModel.selectedGoal, 'Fuerza');
    expect(viewModel.routine, same(strengthRoutine));
    expect(viewModel.completedSetCount, 0);
    expect(viewModel.showRestWidget, isFalse);
    expect(viewModel.sessionSeconds, 0);
  });
}
