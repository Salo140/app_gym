import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:proyecto_pm/data/local/app_database.dart';
import 'package:proyecto_pm/data/local/workout_local_data_source.dart';
import 'package:proyecto_pm/data/repositories/auth_repository.dart';
import 'package:proyecto_pm/data/repositories/local_notification_service.dart';
import 'package:proyecto_pm/data/repositories/nutrition_repository.dart';
import 'package:proyecto_pm/data/repositories/profile_image_repository.dart';
import 'package:proyecto_pm/data/repositories/workout_repository.dart';
import 'package:proyecto_pm/models/saved_workout.dart';
import 'package:proyecto_pm/models/saved_hydration_entry.dart';
import 'package:proyecto_pm/models/workout_plan.dart';
import 'package:proyecto_pm/domain/ports/workout_completion_notifier.dart';
import 'package:proyecto_pm/main.dart';
import 'package:proyecto_pm/screens/entrenar_screen.dart';
import 'package:proyecto_pm/screens/category_detail_screen.dart';
import 'package:proyecto_pm/screens/login_screen.dart';
import 'package:proyecto_pm/screens/plan_form_screen.dart';
import 'package:proyecto_pm/screens/plan_summary_screen.dart';
import 'package:proyecto_pm/screens/progreso_screen.dart';

void main() {
  testWidgets('notifica cuando la sesión queda guardada', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dataSource = _WorkoutCompletionDataSource();
    final notifier = _RecordingWorkoutCompletionNotifier();

    await tester.pumpWidget(
      MaterialApp(
        home: EntrenarView(
          onTabSelected: _noop,
          ownerId: 'user-1',
          workoutRepository: WorkoutRepository(localDataSource: dataSource),
          completionNotifier: notifier,
        ),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Finalizar'));
    await tester.tap(find.text('Finalizar'));
    await tester.pump();
    await tester.tap(find.text('Guardar y Cerrar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(dataSource.savedSessions, hasLength(1));
    expect(notifier.completedSessions, hasLength(1));
    expect(notifier.completedSessions.single.ownerId, 'user-1');
    expect(find.text('¡Entrenamiento registrado!'), findsOneWidget);
  });

  testWidgets('mantiene la sesión guardada si falla la notificación', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final dataSource = _WorkoutCompletionDataSource();
    final notifier = _RecordingWorkoutCompletionNotifier()
      ..failWithPermissionError = true;

    await tester.pumpWidget(
      MaterialApp(
        home: EntrenarView(
          onTabSelected: _noop,
          ownerId: 'user-1',
          workoutRepository: WorkoutRepository(localDataSource: dataSource),
          completionNotifier: notifier,
        ),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Finalizar'));
    await tester.tap(find.text('Finalizar'));
    await tester.pump();
    await tester.tap(find.text('Guardar y Cerrar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(dataSource.savedSessions, hasLength(1));
    expect(find.text('¡Entrenamiento registrado!'), findsOneWidget);
    expect(
      find.textContaining('No se mostró la notificación:'),
      findsOneWidget,
    );
  });

  testWidgets('el resumen de Progreso usa la cuenta y medidas reales', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final arguments = call.arguments;
          if (arguments is Map && arguments['text'] is String) {
            copiedText = arguments['text'] as String;
          }
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final repository = WorkoutRepository(
      localDataSource: _ProgressDataSource([
        SavedWorkoutSession(
          id: 'user-1-session-1',
          ownerId: 'user-1',
          title: 'Sesión de prueba',
          durationSeconds: 900,
          totalSets: 3,
          volumeKg: 120,
          completedAt: DateTime.utc(2026, 12, 4),
        ),
      ]),
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(0.8)),
        child: MaterialApp(
          home: Scaffold(
            body: ProgresoView(
              ownerId: 'user-1',
              email: 'maria@example.com',
              workoutRepository: repository,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.text('Compartir Resumen de Medallas'));
    await tester.pump();
    await tester.tap(find.text('Compartir Resumen de Medallas'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('maria'), findsWidgets);
    expect(find.text('maria@example.com'), findsOneWidget);
    expect(find.text('120 kg'), findsWidgets);
    expect(find.text('1/3'), findsWidgets);
    expect(find.textContaining('Carlos'), findsNothing);
    expect(find.text('Copiar Resumen'), findsOneWidget);

    await tester.tap(find.text('Copiar Resumen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Resumen copiado al portapapeles.'), findsOneWidget);
    expect(copiedText, contains('Cuenta: maria@example.com'));
    expect(copiedText, contains('Volumen total: 120 kg'));
    await tester.pump(const Duration(milliseconds: 2600));
  });

  testWidgets('valida el acceso antes de continuar', (tester) async {
    var didLogin = false;
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onLogin: (_) => didLogin = true)),
    );

    await tester.tap(find.text('Iniciar sesión'));
    await tester.pump();

    expect(find.text('Ingresa un correo válido'), findsOneWidget);
    expect(find.text('Usa al menos 6 caracteres'), findsOneWidget);
    expect(didLogin, isFalse);

    await tester.enterText(find.byType(TextFormField).at(0), 'gym@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'gymmate1');
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pump();

    expect(didLogin, isTrue);
  });

  testWidgets('muestra ejercicios diferentes al seleccionar un objetivo', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: EntrenarView(onTabSelected: _noop)),
      ),
    );
    await tester.pump();

    expect(find.text('Objetivo del entrenamiento'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNWidgets(3));
    expect(find.text('Curl de bíceps con mancuernas'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Fuerza'));
    await tester.pump();

    expect(find.text('Sentadilla trasera con barra'), findsOneWidget);
    expect(find.text('Peso muerto rumano'), findsOneWidget);
  });

  testWidgets('muestra carga y estado vacío de los planes', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final plansCompleter = Completer<List<SavedWorkoutPlan>>();
    final repository = WorkoutRepository(
      localDataSource: _PlansDataSource((_) => plansCompleter.future),
    );

    await tester.pumpWidget(_entrenarApp(repository));
    await tester.pump();

    expect(find.text('Cargando tus planes guardados...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    plansCompleter.complete(const []);
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Aún no tienes planes. Crea uno desde la sección Entrenar.'),
      findsOneWidget,
    );
  });

  testWidgets('muestra errores de planes y permite reintentar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var attempts = 0;
    final repository = WorkoutRepository(
      localDataSource: _PlansDataSource((_) {
        attempts += 1;
        if (attempts == 1) {
          return Future<List<SavedWorkoutPlan>>.error(
            StateError('error interno'),
          );
        }
        return Future.value([
          SavedWorkoutPlan(
            id: 'plan-1',
            ownerId: 'user-1',
            plan: const WorkoutPlan(
              name: 'Plan recuperado',
              goal: 'Fuerza',
              days: 3,
            ),
            createdAt: DateTime.utc(2026, 11, 28),
          ),
        ]);
      }),
    );

    await tester.pumpWidget(_entrenarApp(repository));
    await tester.pump();
    await tester.pump();

    expect(
      find.text(
        'No se pudieron cargar tus planes guardados. Intenta de nuevo.',
      ),
      findsOneWidget,
    );
    expect(find.text('error interno'), findsNothing);

    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Plan recuperado'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets('carga solo los ejercicios seleccionados de un plan guardado', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = WorkoutRepository(
      localDataSource: _PlansDataSource(
        (_) async => [
          SavedWorkoutPlan(
            id: 'plan-strength',
            ownerId: 'user-1',
            plan: const WorkoutPlan(
              name: 'Fuerza personalizada',
              goal: 'Fuerza',
              days: 3,
              exerciseIds: ['strength-row'],
            ),
            createdAt: DateTime.utc(2026, 11, 28),
          ),
        ],
      ),
    );

    await tester.pumpWidget(_entrenarApp(repository));
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(find.text('Fuerza personalizada'));
    await tester.tap(find.text('Fuerza personalizada'));
    await tester.pump();

    expect(find.text('Rutina de Fuerza'), findsOneWidget);
    expect(find.text('Remo con barra'), findsWidgets);
    expect(find.text('Press de banca con barra'), findsNothing);
    expect(find.text('Sentadilla trasera con barra'), findsNothing);
    expect(find.text('Ejercicio 1 de 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('carga la rutina completa de un plan antiguo', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = WorkoutRepository(
      localDataSource: _PlansDataSource(
        (_) async => [
          SavedWorkoutPlan(
            id: 'legacy-plan',
            ownerId: 'user-1',
            plan: const WorkoutPlan(
              name: 'Plan anterior',
              goal: 'Masa muscular',
              days: 3,
            ),
            createdAt: DateTime.utc(2026, 11, 20),
          ),
        ],
      ),
    );

    await tester.pumpWidget(_entrenarApp(repository));
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(find.text('Plan anterior'));
    await tester.tap(find.text('Plan anterior'));
    await tester.pump();

    expect(find.text('Rutina de Hipertrofia'), findsOneWidget);
    expect(find.text('Ejercicio 1 de 6'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('mantiene el aviso de datos locales hasta reintentar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cloud = _RetryingCloudDataSource()..failFetch = true;
    final workoutRepository = WorkoutRepository(
      localDataSource: _EmptyWorkoutDataSource(),
      cloudDataSource: cloud,
    );
    final authRepository = DemoAuthRepository();
    await authRepository.signIn(
      DemoAuthRepository.demoEmail,
      DemoAuthRepository.demoPassword,
    );
    final nutritionRepository = NutritionRepository(
      database: AppDatabase.forTesting(_UnusedDatabase()),
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(0.8)),
        child: MaterialApp(
          home: AppShell(
            authRepository: authRepository,
            workoutRepository: workoutRepository,
            nutritionRepository: nutritionRepository,
            profileImageRepository: const ProfileImageRepository(),
            notificationService: LocalNotificationService(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.textContaining(
        'Se muestran los datos guardados en este dispositivo',
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    expect(
      find.textContaining(
        'Se muestran los datos guardados en este dispositivo',
      ),
      findsOneWidget,
    );
    cloud.failFetch = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Reintentar'), findsNothing);
    expect(cloud.planFetches, 2);
  });

  testWidgets('muestra el detalle de una categoria', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CategoryDetailScreen(
          category: RoutineCategory(
            name: 'Fuerza',
            description: 'Aumenta tu fuerza base',
            icon: Icons.fitness_center,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Rutina recomendada'), findsOneWidget);
    expect(find.text('Sesion equilibrada'), findsOneWidget);
  });

  testWidgets('abre la creacion de planes desde Entrenar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: EntrenarView(onTabSelected: _noop)),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Crear mi plan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Diseña tu siguiente etapa'), findsOneWidget);
  });

  testWidgets('bloquea el formulario de planes si es invalido', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PlanFormScreen()));
    await tester.pump();
    await tester.tap(find.text('Ver resumen'));
    await tester.pump();

    expect(find.text('Escribe al menos 3 caracteres'), findsOneWidget);
    expect(find.text('Selecciona un objetivo'), findsOneWidget);
    expect(find.text('Selecciona una frecuencia'), findsOneWidget);
    expect(find.text('Resumen del plan'), findsNothing);
  });

  testWidgets('el resumen conserva solo los ejercicios marcados', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: PlanFormScreen()));

    await tester.enterText(find.byType(TextFormField), 'Plan personalizado');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fuerza').last);
    await tester.pumpAndSettle();

    final exerciseTiles = tester.widgetList<CheckboxListTile>(
      find.byType(CheckboxListTile),
    );
    expect(exerciseTiles, hasLength(5));
    expect(exerciseTiles.every((tile) => tile.value == true), isTrue);

    await tester.tap(
      find.widgetWithText(CheckboxListTile, 'Press de banca con barra'),
    );
    await tester.pump();
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 dias').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ver resumen'));
    await tester.tap(find.text('Ver resumen'));
    await tester.pumpAndSettle();

    expect(find.text('Ejercicios del plan'), findsOneWidget);
    expect(find.text('4 ejercicios'), findsOneWidget);
    expect(find.text('Press de banca con barra'), findsNothing);
    expect(
      find.text('Sentadilla trasera con barra · 4 series'),
      findsOneWidget,
    );
  });

  testWidgets('el resumen recibe los datos del plan', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: PlanSummaryScreen(
          plan: WorkoutPlan(
            name: 'Plan fuerza',
            goal: 'Fuerza',
            days: 3,
            exerciseIds: ['strength-row'],
          ),
        ),
      ),
    );

    expect(find.text('Plan fuerza'), findsOneWidget);
    expect(find.text('3 dias/semana'), findsOneWidget);
    expect(find.text('Remo con barra · 4 series'), findsOneWidget);
    expect(find.text('Press de banca con barra · 4 series'), findsNothing);
  });
}

Widget _entrenarApp(WorkoutRepository repository) {
  return MaterialApp(
    home: Scaffold(
      body: EntrenarView(
        onTabSelected: _noop,
        ownerId: 'user-1',
        workoutRepository: repository,
      ),
    ),
  );
}

class _PlansDataSource extends Fake implements WorkoutLocalDataSource {
  _PlansDataSource(this._loadPlans);

  final Future<List<SavedWorkoutPlan>> Function(String ownerId) _loadPlans;

  @override
  Future<List<SavedWorkoutPlan>> getPlans(String ownerId) =>
      _loadPlans(ownerId);
}

class _ProgressDataSource extends Fake implements WorkoutLocalDataSource {
  _ProgressDataSource(this._sessions);

  final List<SavedWorkoutSession> _sessions;

  @override
  Future<List<SavedWorkoutSession>> getSessions(String ownerId) async =>
      _sessions.where((session) => session.ownerId == ownerId).toList();
}

class _WorkoutCompletionDataSource extends Fake
    implements WorkoutLocalDataSource {
  final List<SavedWorkoutSession> savedSessions = [];

  @override
  Future<List<SavedWorkoutPlan>> getPlans(String ownerId) async => const [];

  @override
  Future<void> saveSession(
    SavedWorkoutSession session, {
    required bool synced,
  }) async {
    savedSessions.add(session);
  }
}

class _RecordingWorkoutCompletionNotifier implements WorkoutCompletionNotifier {
  final List<SavedWorkoutSession> completedSessions = [];
  bool failWithPermissionError = false;

  @override
  Future<void> notifyWorkoutCompleted(SavedWorkoutSession session) async {
    if (failWithPermissionError) {
      throw StateError('El permiso para mostrar notificaciones fue rechazado.');
    }
    completedSessions.add(session);
  }
}

class _EmptyWorkoutDataSource extends Fake implements WorkoutLocalDataSource {
  @override
  Future<List<SavedWorkoutPlan>> getPendingPlans(String ownerId) async => [];

  @override
  Future<List<SavedWorkoutSession>> getPendingSessions(String ownerId) async =>
      [];

  @override
  Future<List<SavedWorkoutSession>> getSessions(String ownerId) async => [];

  @override
  Future<Map<String, String>> getPendingPreferences(String ownerId) async => {};

  @override
  Future<List<SavedHydrationEntry>> getPendingHydrationEntries(
    String ownerId,
  ) async => [];

  @override
  Future<List<SavedHydrationEntry>> getHydrationEntries(String ownerId) async =>
      [];

  @override
  Future<String?> getPreference(String ownerId, String key) async => null;
}

class _RetryingCloudDataSource implements WorkoutCloudDataSource {
  bool failFetch = false;
  int planFetches = 0;

  @override
  Future<List<SavedWorkoutPlan>> fetchPlans(String ownerId) async {
    planFetches += 1;
    if (failFetch) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
        message: 'offline',
      );
    }
    return [];
  }

  @override
  Future<List<SavedWorkoutSession>> fetchSessions(String ownerId) async => [];

  @override
  Future<Map<String, String>?> fetchProfileSettings(String ownerId) async =>
      null;

  @override
  Future<List<SavedHydrationEntry>> fetchHydrationEntries(
    String ownerId, {
    required DateTime since,
  }) async => [];

  @override
  Future<void> saveProfileSettings(
    String ownerId,
    Map<String, String> values,
  ) async {}

  @override
  Future<void> saveHydrationEntry(SavedHydrationEntry entry) async {}

  @override
  Future<void> savePlan(SavedWorkoutPlan plan) async {}

  @override
  Future<void> saveSession(SavedWorkoutSession session) async {}
}

class _UnusedDatabase extends Fake implements Database {}

void _noop(_) {}
