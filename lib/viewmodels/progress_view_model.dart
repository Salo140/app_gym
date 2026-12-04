import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../data/repositories/workout_repository.dart';
import '../domain/use_cases/calculate_progress_summary.dart';
import '../models/saved_workout.dart';

enum ProgressPeriod { semanal, mensual, historico }

class ProgressRefreshResult {
  const ProgressRefreshResult({this.syncError, this.historyLoadFailed = false});

  final String? syncError;
  final bool historyLoadFailed;
}

class ProgressViewModel extends ChangeNotifier {
  ProgressViewModel({required this.repository, required this.ownerId}) {
    if (repository != null && ownerId != null) {
      _setSessionsFuture(repository!.getSessions(ownerId!));
    }
  }

  final WorkoutRepository? repository;
  final String? ownerId;

  ProgressPeriod period = ProgressPeriod.semanal;
  String feedback = 'Finaliza una sesión para consultar tu evolución.';
  final Map<String, bool> openSessions = {};
  Future<List<SavedWorkoutSession>>? _sessionsFuture;
  List<SavedWorkoutSession> sessions = const [];
  ProgressSummary summary = const ProgressSummary(
    sessionCount: 0,
    totalVolumeKg: 0,
    unlockedBadgeCount: 0,
  );
  bool isRefreshing = false;
  bool _disposed = false;

  Future<List<SavedWorkoutSession>>? get sessionsFuture => _sessionsFuture;

  void selectPeriod(ProgressPeriod value) {
    period = value;
    feedback = 'Selecciona una barra para ver el volumen registrado.';
    notifyListeners();
  }

  void selectFeedback(String value) {
    feedback = value;
    notifyListeners();
  }

  void toggleSession(String id) {
    openSessions[id] = openSessions[id] != true;
    notifyListeners();
  }

  Future<void> toggleAllSessions() async {
    final loadedSessions = await _sessionsFuture ?? const [];
    if (_disposed) return;
    final anyClosed = loadedSessions.any(
      (item) => openSessions[item.id] != true,
    );
    for (final item in loadedSessions) {
      openSessions[item.id] = anyClosed;
    }
    notifyListeners();
  }

  Future<ProgressRefreshResult?> refreshSessions() async {
    final currentRepository = repository;
    final currentOwnerId = ownerId;
    if (currentRepository == null || currentOwnerId == null || isRefreshing) {
      return null;
    }

    isRefreshing = true;
    notifyListeners();
    try {
      final syncErrors = <String>[
        ...await currentRepository.syncPending(currentOwnerId),
        ...await currentRepository.refreshFromCloud(currentOwnerId),
      ];
      final loadedSessions = await currentRepository.getSessions(
        currentOwnerId,
      );
      if (_disposed) return null;
      _sessionsFuture = Future.value(loadedSessions);
      sessions = loadedSessions;
      summary = const CalculateProgressSummaryUseCase()(loadedSessions);
      notifyListeners();
      return ProgressRefreshResult(
        syncError: syncErrors.isEmpty ? null : syncErrors.first,
      );
    } on DatabaseException {
      return const ProgressRefreshResult(historyLoadFailed: true);
    } finally {
      isRefreshing = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _setSessionsFuture(Future<List<SavedWorkoutSession>> future) {
    _sessionsFuture = future.then((loadedSessions) {
      if (!_disposed) {
        sessions = loadedSessions;
        summary = const CalculateProgressSummaryUseCase()(loadedSessions);
        notifyListeners();
      }
      return loadedSessions;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
