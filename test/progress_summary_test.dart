import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_pm/domain/use_cases/calculate_progress_summary.dart';
import 'package:proyecto_pm/models/saved_workout.dart';

void main() {
  const calculateProgressSummary = CalculateProgressSummaryUseCase();

  test('summarizes volume and badges from saved sessions', () {
    final sessions = [
      _session('session-1', 120),
      _session('session-2', 80),
      _session('session-3', 40),
      _session('session-4', 60),
      _session('session-5', 100),
    ];

    final summary = calculateProgressSummary(sessions);

    expect(summary.sessionCount, 5);
    expect(summary.totalVolumeKg, 400);
    expect(summary.unlockedBadgeCount, 2);
  });

  test('returns an empty summary when there are no sessions', () {
    final summary = calculateProgressSummary(const []);

    expect(summary.sessionCount, 0);
    expect(summary.totalVolumeKg, 0);
    expect(summary.unlockedBadgeCount, 0);
  });
}

SavedWorkoutSession _session(String id, double volumeKg) => SavedWorkoutSession(
  id: id,
  ownerId: 'user-1',
  title: 'Entrenamiento',
  durationSeconds: 0,
  totalSets: 0,
  volumeKg: volumeKg,
  completedAt: DateTime.utc(2026, 12, 4),
);
