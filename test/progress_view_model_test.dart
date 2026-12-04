import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_pm/data/local/workout_local_data_source.dart';
import 'package:proyecto_pm/data/repositories/workout_repository.dart';
import 'package:proyecto_pm/models/saved_workout.dart';
import 'package:proyecto_pm/viewmodels/progress_view_model.dart';

void main() {
  test('owns period selection, feedback, and expanded session state', () async {
    final repository = _ProgressRepository(sessions: [_session('one', 120)]);
    final viewModel = ProgressViewModel(
      repository: repository,
      ownerId: 'owner',
    );
    addTearDown(viewModel.dispose);

    await viewModel.sessionsFuture;
    expect(viewModel.sessions, hasLength(1));
    expect(viewModel.summary.totalVolumeKg, 120);

    viewModel.selectPeriod(ProgressPeriod.mensual);
    expect(viewModel.period, ProgressPeriod.mensual);
    expect(
      viewModel.feedback,
      'Selecciona una barra para ver el volumen registrado.',
    );
    viewModel.selectFeedback('Día seleccionado');
    expect(viewModel.feedback, 'Día seleccionado');

    viewModel.toggleSession('one');
    expect(viewModel.openSessions['one'], isTrue);
    await viewModel.toggleAllSessions();
    expect(viewModel.openSessions['one'], isFalse);
    await viewModel.toggleAllSessions();
    expect(viewModel.openSessions['one'], isTrue);
  });

  test('refreshes sessions and summary while reporting sync errors', () async {
    final repository = _ProgressRepository(
      sessions: [_session('one', 120)],
      syncErrors: const ['offline', 'another error'],
    );
    final viewModel = ProgressViewModel(
      repository: repository,
      ownerId: 'owner',
    );
    addTearDown(viewModel.dispose);
    await viewModel.sessionsFuture;

    repository.sessions = [_session('two', 80), _session('three', 40)];
    final result = await viewModel.refreshSessions();

    expect(result?.syncError, 'offline');
    expect(result?.historyLoadFailed, isFalse);
    expect(viewModel.sessions.map((session) => session.id), ['two', 'three']);
    expect(viewModel.summary.sessionCount, 2);
    expect(viewModel.summary.totalVolumeKg, 120);
    expect(repository.syncPendingCalls, 1);
    expect(repository.refreshCalls, 1);
    expect(viewModel.isRefreshing, isFalse);
  });
}

SavedWorkoutSession _session(String id, double volumeKg) => SavedWorkoutSession(
  id: id,
  ownerId: 'owner',
  title: 'Entrenamiento',
  durationSeconds: 0,
  totalSets: 0,
  volumeKg: volumeKg,
  completedAt: DateTime.utc(2026, 12, 4),
);

class _ProgressRepository extends WorkoutRepository {
  _ProgressRepository({required this.sessions, this.syncErrors = const []})
    : super(localDataSource: _UnusedLocalDataSource());

  List<SavedWorkoutSession> sessions;
  final List<String> syncErrors;
  int syncPendingCalls = 0;
  int refreshCalls = 0;

  @override
  Future<List<SavedWorkoutSession>> getSessions(String ownerId) async =>
      List.of(sessions);

  @override
  Future<List<String>> syncPending(String ownerId) async {
    syncPendingCalls++;
    return syncErrors;
  }

  @override
  Future<List<String>> refreshFromCloud(String ownerId) async {
    refreshCalls++;
    return const [];
  }
}

class _UnusedLocalDataSource extends Fake implements WorkoutLocalDataSource {}
