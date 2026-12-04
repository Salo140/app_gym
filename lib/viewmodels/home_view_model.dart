import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../data/repositories/local_notification_service.dart';
import '../data/repositories/workout_repository.dart';
import '../models/saved_workout.dart';

class HomeViewModel extends ChangeNotifier {
  HomeViewModel({
    required this.ownerId,
    required this.workoutRepository,
    required this.notificationService,
  }) {
    workoutRepository.cloudDataVersion.addListener(_loadDashboard);
    _loadDashboard();
  }

  final String ownerId;
  final WorkoutRepository workoutRepository;
  final LocalNotificationService notificationService;

  List<SavedWorkoutSession> _sessions = const [];
  String _displayName = '';
  String _trainingLevel = 'Intermedio';
  String _goal = 'Sin objetivo definido';
  String? _loadError;
  bool _sendingTestNotification = false;
  bool _hasLikedMyth = false;
  bool _disposed = false;

  List<SavedWorkoutSession> get sessions => _sessions;
  String get displayName => _displayName;
  String get trainingLevel => _trainingLevel;
  String get goal => _goal;
  String? get loadError => _loadError;
  bool get sendingTestNotification => _sendingTestNotification;
  bool get hasLikedMyth => _hasLikedMyth;

  void toggleMythLike() {
    _hasLikedMyth = !_hasLikedMyth;
    notifyListeners();
  }

  Future<void> _loadDashboard() async {
    try {
      final sessions = await workoutRepository.getSessions(ownerId);
      final profileValues = await Future.wait([
        workoutRepository.getPreference(ownerId, 'profile_name'),
        workoutRepository.getPreference(ownerId, 'training_level'),
        workoutRepository.getPreference(ownerId, 'fitness_goal'),
      ]);
      if (_disposed) return;
      _sessions = sessions;
      _displayName = profileValues[0] ?? '';
      _trainingLevel = profileValues[1] ?? _trainingLevel;
      _goal = profileValues[2] ?? _goal;
      _loadError = null;
      notifyListeners();
    } on DatabaseException {
      if (_disposed) return;
      _loadError = 'No se pudieron cargar tus datos locales.';
      notifyListeners();
    }
  }

  Future<String> sendTestNotification() async {
    _sendingTestNotification = true;
    notifyListeners();
    try {
      await notificationService.showTestNotification();
      return 'Notificación de prueba enviada.';
    } on StateError catch (error) {
      return error.message;
    } on UnsupportedError catch (error) {
      return error.message ?? error.toString();
    } on PlatformException catch (error) {
      return 'No se pudo enviar la notificación: '
          '${error.message ?? error.code}';
    } finally {
      _sendingTestNotification = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    workoutRepository.cloudDataVersion.removeListener(_loadDashboard);
    super.dispose();
  }
}
