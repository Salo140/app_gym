import '../../models/saved_workout.dart';

class ProgressSummary {
  const ProgressSummary({
    required this.sessionCount,
    required this.totalVolumeKg,
    required this.unlockedBadgeCount,
  });

  final int sessionCount;
  final double totalVolumeKg;
  final int unlockedBadgeCount;
}

class CalculateProgressSummaryUseCase {
  const CalculateProgressSummaryUseCase();

  static const _badgeSessionThresholds = [1, 5, 10];

  ProgressSummary call(List<SavedWorkoutSession> sessions) {
    final totalVolumeKg = sessions.fold<double>(
      0,
      (total, session) => total + session.volumeKg,
    );
    final unlockedBadgeCount = _badgeSessionThresholds
        .where((threshold) => sessions.length >= threshold)
        .length;

    return ProgressSummary(
      sessionCount: sessions.length,
      totalVolumeKg: totalVolumeKg,
      unlockedBadgeCount: unlockedBadgeCount,
    );
  }
}
