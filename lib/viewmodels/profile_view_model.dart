import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../data/repositories/local_notification_service.dart';
import '../data/repositories/profile_image_repository.dart';
import '../data/repositories/workout_repository.dart';
import '../models/saved_workout.dart';

class ProfileViewModel extends ChangeNotifier {
  ProfileViewModel({
    required this.ownerId,
    required this.workoutRepository,
    required this.profileImageRepository,
    required this.notificationService,
  }) {
    workoutRepository.cloudDataVersion.addListener(_reloadCloudData);
  }

  final String ownerId;
  final WorkoutRepository workoutRepository;
  final ProfileImageRepository profileImageRepository;
  final LocalNotificationService notificationService;

  int _defaultRestTime = 90;
  bool _soundAlerts = true;
  bool _vibrationAlerts = true;
  String _weightUnit = 'kg';
  String _displayName = '';
  String _trainingLevel = 'Intermedio';
  String _goal = 'Hipertrofia';
  String? _profileImagePath;
  String? _profileImageUrl;
  String? _profileImageStoragePath;
  Future<List<SavedWorkoutPlan>> _savedPlans = Future.value(const []);
  bool _sendingTestNotification = false;
  bool _savingProfileImage = false;
  bool _disposed = false;
  String? _message;

  int get defaultRestTime => _defaultRestTime;
  bool get soundAlerts => _soundAlerts;
  bool get vibrationAlerts => _vibrationAlerts;
  String get weightUnit => _weightUnit;
  String get displayName => _displayName;
  String get trainingLevel => _trainingLevel;
  String get goal => _goal;
  String? get profileImagePath => _profileImagePath;
  String? get profileImageUrl => _profileImageUrl;
  bool get sendingTestNotification => _sendingTestNotification;
  bool get savingProfileImage => _savingProfileImage;
  Future<List<SavedWorkoutPlan>> get savedPlans => _savedPlans;

  String? takeMessage() {
    final message = _message;
    _message = null;
    return message;
  }

  Future<void> initialize() async {
    _reloadSavedPlans();
    await loadPreferences();
  }

  Future<void> loadPreferences() async {
    try {
      final values = await Future.wait([
        workoutRepository.getPreference(ownerId, 'rest_seconds'),
        workoutRepository.getPreference(ownerId, 'sound_alerts'),
        workoutRepository.getPreference(ownerId, 'vibration_alerts'),
        workoutRepository.getPreference(ownerId, 'weight_unit'),
        workoutRepository.getPreference(ownerId, 'profile_name'),
        workoutRepository.getPreference(ownerId, 'training_level'),
        workoutRepository.getPreference(ownerId, 'fitness_goal'),
        workoutRepository.getPreference(ownerId, 'profile_image_path'),
        workoutRepository.getPreference(ownerId, 'profile_image_url'),
        workoutRepository.getPreference(ownerId, 'profile_avatar_storage_path'),
      ]);
      if (_disposed) return;
      _defaultRestTime = int.tryParse(values[0] ?? '') ?? _defaultRestTime;
      if (values[1] != null) _soundAlerts = values[1] == 'true';
      if (values[2] != null) _vibrationAlerts = values[2] == 'true';
      _weightUnit = values[3] ?? _weightUnit;
      _displayName = values[4] ?? _displayName;
      _trainingLevel = values[5] ?? _trainingLevel;
      _goal = values[6] ?? _goal;
      _profileImagePath = values[7];
      _profileImageUrl = values[8];
      _profileImageStoragePath = values[9];
      notifyListeners();
      if (_profileImagePath == null) await _loadCloudProfileImage();
    } on DatabaseException {
      _publishMessage('No se pudieron cargar las preferencias guardadas.');
    }
  }

  void _reloadCloudData() {
    refreshCloudData();
  }

  Future<void> refreshCloudData() async {
    _reloadSavedPlans();
    await loadPreferences();
  }

  void _reloadSavedPlans() {
    _savedPlans = workoutRepository.getPlans(ownerId);
    if (!_disposed) notifyListeners();
  }

  Future<void> _loadCloudProfileImage() async {
    try {
      final url = await profileImageRepository.getProfileImageUrl(
        ownerId,
        storagePath: _profileImageStoragePath,
      );
      if (url == null || _disposed) return;
      _profileImageUrl = url;
      notifyListeners();
      if (_profileImageStoragePath == null) {
        final storagePath = profileImageRepository.storagePathForOwner(ownerId);
        await workoutRepository.setPreference(
          ownerId,
          'profile_avatar_storage_path',
          storagePath,
        );
        if (_disposed) return;
        _profileImageStoragePath = storagePath;
      }
      await workoutRepository.setPreference(ownerId, 'profile_image_url', url);
    } on FormatException catch (error) {
      _publishMessage(error.message);
    } on FirebaseException catch (error) {
      _publishMessage(
        'No se pudo cargar la foto de la nube: ${error.message ?? error.code}',
      );
    } on DatabaseException {
      _publishMessage('No se pudo guardar la referencia de la foto.');
    }
  }

  Future<void> setRestTime(int value) async {
    _defaultRestTime = value;
    notifyListeners();
    await savePreference('rest_seconds', '$value');
  }

  Future<void> setSoundAlerts(bool value) async {
    _soundAlerts = value;
    notifyListeners();
    await savePreference('sound_alerts', '$value');
  }

  Future<void> setVibrationAlerts(bool value) async {
    _vibrationAlerts = value;
    notifyListeners();
    await savePreference('vibration_alerts', '$value');
  }

  Future<void> setWeightUnit(String value) async {
    _weightUnit = value;
    notifyListeners();
    await savePreference('weight_unit', value);
  }

  Future<void> savePreference(String key, String value) async {
    try {
      await workoutRepository.setPreference(ownerId, key, value);
    } on DatabaseException {
      _publishMessage('No se pudo guardar la preferencia en este dispositivo.');
    }
  }

  Future<void> savePreferences() async {
    try {
      final results = await Future.wait([
        workoutRepository.setPreference(
          ownerId,
          'rest_seconds',
          '$_defaultRestTime',
        ),
        workoutRepository.setPreference(
          ownerId,
          'sound_alerts',
          '$_soundAlerts',
        ),
        workoutRepository.setPreference(
          ownerId,
          'vibration_alerts',
          '$_vibrationAlerts',
        ),
        workoutRepository.setPreference(ownerId, 'weight_unit', _weightUnit),
        workoutRepository.setPreference(ownerId, 'profile_name', _displayName),
        workoutRepository.setPreference(
          ownerId,
          'training_level',
          _trainingLevel,
        ),
        workoutRepository.setPreference(ownerId, 'fitness_goal', _goal),
      ]);
      if (_disposed) return;
      final hasPendingSync = results.any(
        (result) => result.syncStatus == CloudSyncStatus.pending,
      );
      final message = workoutRepository.cloudDataSource == null
          ? 'Preferencias guardadas en este dispositivo.'
          : hasPendingSync
          ? 'Preferencias guardadas localmente; sincronización pendiente.'
          : 'Preferencias guardadas y sincronizadas con Firebase.';
      _publishMessage(message);
    } on DatabaseException {
      _publishMessage('No se pudieron guardar las preferencias.');
    }
  }

  Future<void> saveProfile({
    required String displayName,
    required String trainingLevel,
    required String goal,
  }) async {
    try {
      await Future.wait([
        workoutRepository.setPreference(ownerId, 'profile_name', displayName),
        workoutRepository.setPreference(
          ownerId,
          'training_level',
          trainingLevel,
        ),
        workoutRepository.setPreference(ownerId, 'fitness_goal', goal),
      ]);
      if (_disposed) return;
      _displayName = displayName;
      _trainingLevel = trainingLevel;
      _goal = goal;
      notifyListeners();
    } on DatabaseException {
      _publishMessage('No se pudo guardar el perfil localmente.');
    }
  }

  Future<void> selectProfileImage() async {
    if (_savingProfileImage) return;
    _savingProfileImage = true;
    notifyListeners();
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (image == null) return;

      final supportDirectory = await getApplicationSupportDirectory();
      final imageDirectory = Directory(
        path.join(supportDirectory.path, 'profile-images'),
      );
      await imageDirectory.create(recursive: true);
      final ownerKey = base64Url
          .encode(utf8.encode(ownerId))
          .replaceAll('=', '');
      final localPath = path.join(imageDirectory.path, '$ownerKey.jpg');
      await image.saveTo(localPath);
      if (_disposed) return;
      _profileImagePath = localPath;
      _profileImageUrl = null;
      notifyListeners();

      await workoutRepository.setPreference(
        ownerId,
        'profile_image_path',
        localPath,
      );
      await workoutRepository.setPreference(ownerId, 'profile_image_url', '');
      if (_disposed) return;
      if (!profileImageRepository.cloudConfigured) {
        _publishMessage(
          'Foto guardada en el dispositivo. Configura Storage para subirla a la nube.',
        );
        return;
      }

      final url = await profileImageRepository.uploadProfileImage(
        ownerId: ownerId,
        localPath: localPath,
      );
      if (url == null || _disposed) return;
      final storagePath = profileImageRepository.storagePathForOwner(ownerId);
      final pathSave = await workoutRepository.setPreference(
        ownerId,
        'profile_avatar_storage_path',
        storagePath,
      );
      await workoutRepository.setPreference(ownerId, 'profile_image_url', url);
      if (_disposed) return;
      _profileImageUrl = url;
      _profileImageStoragePath = storagePath;
      final message = pathSave.syncStatus == CloudSyncStatus.pending
          ? 'Foto subida; la referencia quedó pendiente de sincronización.'
          : 'Foto guardada y sincronizada con Firebase.';
      _publishMessage(message);
    } on PlatformException catch (error) {
      _publishMessage(
        'No se pudo seleccionar la imagen: ${error.message ?? error.code}',
      );
    } on FileSystemException catch (error) {
      _publishMessage('No se pudo guardar la imagen: ${error.message}');
    } on DatabaseException {
      _publishMessage('No se pudo guardar la foto en el perfil local.');
    } on FirebaseException catch (error) {
      _publishMessage(
        'La foto quedó guardada localmente, pero no se pudo subir: '
        '${error.message ?? error.code}',
      );
    } finally {
      _savingProfileImage = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> sendTestNotification() async {
    _sendingTestNotification = true;
    notifyListeners();
    try {
      await notificationService.showTestNotification();
      _publishMessage('Notificación de prueba enviada.');
    } on StateError catch (error) {
      _publishMessage(error.message);
    } on UnsupportedError catch (error) {
      _publishMessage(error.message ?? error.toString());
    } on PlatformException catch (error) {
      _publishMessage(
        'No se pudo enviar la notificación: ${error.message ?? error.code}',
      );
    } finally {
      _sendingTestNotification = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _publishMessage(String message) {
    if (_disposed) return;
    _message = message;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    workoutRepository.cloudDataVersion.removeListener(_reloadCloudData);
    super.dispose();
  }
}
