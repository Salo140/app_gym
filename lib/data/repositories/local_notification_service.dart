import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../domain/ports/workout_completion_notifier.dart';
import '../../models/saved_workout.dart';

class LocalNotificationService implements WorkoutCompletionNotifier {
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  Future<void> showTestNotification() => _showNotification(
    id: 1,
    title: 'GymMate',
    body: 'Las notificaciones de prueba están activas.',
    channelId: 'gymmate_test',
    channelName: 'Notificaciones de GymMate',
    channelDescription: 'Avisos de prueba de la aplicación.',
  );

  @override
  Future<void> notifyWorkoutCompleted(SavedWorkoutSession session) =>
      _showNotification(
        id: session.id.hashCode & 0x7fffffff,
        title: '¡Entrenamiento guardado!',
        body: 'Tu sesión ya está registrada. Revisa tu progreso en GymMate.',
        channelId: 'gymmate_workout_completed',
        channelName: 'Entrenamientos completados',
        channelDescription: 'Avisos al guardar una sesión de entrenamiento.',
      );

  Future<void> _showNotification({
    required int id,
    required String title,
    required String body,
    required String channelId,
    required String channelName,
    required String channelDescription,
  }) async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      throw UnsupportedError(
        'Las notificaciones están disponibles en Android y iOS.',
      );
    }

    if (!_initialized) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _initialized = true;
    }

    final permissionGranted = switch (defaultTargetPlatform) {
      TargetPlatform.android =>
        await _plugin
                .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin
                >()
                ?.requestNotificationsPermission() ??
            true,
      TargetPlatform.iOS =>
        await _plugin
                .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin
                >()
                ?.requestPermissions(alert: true, badge: true, sound: true) ??
            false,
      _ => false,
    };
    if (!permissionGranted) {
      throw StateError('El permiso para mostrar notificaciones fue rechazado.');
    }

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
    );
  }
}
