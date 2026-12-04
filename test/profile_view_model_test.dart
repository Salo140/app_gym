import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_pm/data/local/workout_local_data_source.dart';
import 'package:proyecto_pm/data/repositories/local_notification_service.dart';
import 'package:proyecto_pm/data/repositories/profile_image_repository.dart';
import 'package:proyecto_pm/data/repositories/workout_repository.dart';
import 'package:proyecto_pm/models/saved_workout.dart';
import 'package:proyecto_pm/models/workout_plan.dart';
import 'package:proyecto_pm/viewmodels/profile_view_model.dart';

void main() {
  test('loads and saves profile preferences through the repository', () async {
    final repository = _ProfileRepository(
      preferences: {
        'rest_seconds': '75',
        'sound_alerts': 'false',
        'vibration_alerts': 'true',
        'weight_unit': 'lbs',
        'profile_name': 'Alex',
        'training_level': 'Avanzado',
        'fitness_goal': 'Fuerza',
      },
    );
    final viewModel = _viewModel(repository);
    addTearDown(viewModel.dispose);

    await viewModel.initialize();
    expect(viewModel.defaultRestTime, 75);
    expect(viewModel.soundAlerts, isFalse);
    expect(viewModel.vibrationAlerts, isTrue);
    expect(viewModel.weightUnit, 'lbs');
    expect(viewModel.displayName, 'Alex');
    expect(viewModel.trainingLevel, 'Avanzado');
    expect(viewModel.goal, 'Fuerza');

    await viewModel.setRestTime(105);
    await viewModel.setSoundAlerts(true);
    await viewModel.saveProfile(
      displayName: 'Sam',
      trainingLevel: 'Intermedio',
      goal: 'Hipertrofia',
    );
    await viewModel.savePreferences();

    expect(repository.preferences['rest_seconds'], '105');
    expect(repository.preferences['sound_alerts'], 'true');
    expect(repository.preferences['profile_name'], 'Sam');
    expect(repository.preferences['training_level'], 'Intermedio');
    expect(repository.preferences['fitness_goal'], 'Hipertrofia');
    expect(
      viewModel.takeMessage(),
      'Preferencias guardadas en este dispositivo.',
    );
  });

  test('reloads preferences and saved plans when cloud data changes', () async {
    final repository = _ProfileRepository(preferences: {'profile_name': 'A'});
    final viewModel = _viewModel(repository);
    addTearDown(viewModel.dispose);
    await viewModel.initialize();
    expect((await viewModel.savedPlans), isEmpty);

    repository.preferences['profile_name'] = 'B';
    repository.plans = [_plan('saved')];
    repository.cloudDataVersion.value++;
    await viewModel.refreshCloudData();

    expect(viewModel.displayName, 'B');
    expect((await viewModel.savedPlans).single.id, 'saved');
  });

  test('reports notification success without UI coupling', () async {
    final notificationService = _TestNotificationService();
    final viewModel = _viewModel(
      _ProfileRepository(),
      notificationService: notificationService,
    );
    addTearDown(viewModel.dispose);

    await viewModel.sendTestNotification();

    expect(notificationService.calls, 1);
    expect(viewModel.sendingTestNotification, isFalse);
    expect(viewModel.takeMessage(), 'Notificación de prueba enviada.');
  });

  test('preserves notification service error messages', () async {
    final viewModel = _viewModel(
      _ProfileRepository(),
      notificationService: _TestNotificationService(
        error: StateError('permission denied'),
      ),
    );
    addTearDown(viewModel.dispose);

    await viewModel.sendTestNotification();

    expect(viewModel.takeMessage(), 'permission denied');
    expect(viewModel.sendingTestNotification, isFalse);
  });
}

ProfileViewModel _viewModel(
  _ProfileRepository repository, {
  _TestNotificationService? notificationService,
}) => ProfileViewModel(
  ownerId: 'owner',
  workoutRepository: repository,
  profileImageRepository: const ProfileImageRepository(),
  notificationService: notificationService ?? _TestNotificationService(),
);

SavedWorkoutPlan _plan(String id) => SavedWorkoutPlan(
  id: id,
  ownerId: 'owner',
  plan: const WorkoutPlan(name: 'Fuerza', goal: 'Fuerza', days: 3),
  createdAt: DateTime.utc(2026, 12, 4),
);

class _ProfileRepository extends WorkoutRepository {
  _ProfileRepository({Map<String, String> preferences = const {}})
    : preferences = Map.of(preferences),
      super(localDataSource: _UnusedLocalDataSource());

  final Map<String, String> preferences;
  List<SavedWorkoutPlan> plans = const [];

  @override
  Future<String?> getPreference(String ownerId, String key) async =>
      preferences[key];

  @override
  Future<SaveWorkoutResult> setPreference(
    String ownerId,
    String key,
    String value,
  ) async {
    preferences[key] = value;
    return const SaveWorkoutResult(syncStatus: CloudSyncStatus.notConfigured);
  }

  @override
  Future<List<SavedWorkoutPlan>> getPlans(String ownerId) async =>
      List.of(plans);
}

class _TestNotificationService extends LocalNotificationService {
  _TestNotificationService({this.error});

  final Object? error;
  int calls = 0;

  @override
  Future<void> showTestNotification() async {
    calls++;
    if (error != null) throw error!;
  }
}

class _UnusedLocalDataSource extends Fake implements WorkoutLocalDataSource {}
