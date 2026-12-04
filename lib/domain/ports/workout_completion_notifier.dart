import '../../models/saved_workout.dart';

abstract interface class WorkoutCompletionNotifier {
  Future<void> notifyWorkoutCompleted(SavedWorkoutSession session);
}
