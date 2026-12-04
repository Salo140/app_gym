import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../data/mock_data.dart';
import '../data/repositories/workout_repository.dart';
import '../domain/ports/workout_completion_notifier.dart';
import '../models/models.dart';
import '../models/saved_workout.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/common.dart';
import '../widgets/plan_components.dart';
import '../viewmodels/training_view_model.dart';
import 'plan_form_screen.dart';

/// Equivale a `EntrenarView.tsx`.
class EntrenarView extends StatefulWidget {
  const EntrenarView({
    super.key,
    required this.onTabSelected,
    this.ownerId,
    this.workoutRepository,
    this.completionNotifier,
  });

  final ValueChanged<TabType> onTabSelected;
  final String? ownerId;
  final WorkoutRepository? workoutRepository;
  final WorkoutCompletionNotifier? completionNotifier;

  @override
  State<EntrenarView> createState() => _EntrenarViewState();
}

class _EntrenarViewState extends State<EntrenarView> {
  late final TrainingViewModel _viewModel;

  String get _selectedGoal => _viewModel.selectedGoal;
  List<Exercise> get _routine => _viewModel.routine;
  int get _selectedExerciseIndex => _viewModel.selectedExerciseIndex;
  Exercise get _exercise => _viewModel.exercise;
  int get _sessionSeconds => _viewModel.sessionSeconds;
  bool get _isSessionRunning => _viewModel.isSessionRunning;
  int get _activeSetId => _viewModel.activeSetId;
  double get _activeWeight => _viewModel.activeWeight;
  int get _activeReps => _viewModel.activeReps;
  bool get _showRestWidget => _viewModel.showRestWidget;
  int get _restSeconds => _viewModel.restSeconds;
  int get _totalRestSeconds => _viewModel.totalRestSeconds;
  bool get _isRestPaused => _viewModel.isRestPaused;
  bool get _workoutFinished => _viewModel.workoutFinished;
  String? get _completionMessage => _viewModel.completionMessage;
  String? get _saveErrorMessage => _viewModel.saveErrorMessage;
  Future<List<SavedWorkoutPlan>>? get _savedPlans => _viewModel.savedPlans;
  int get _completedSetCount => _viewModel.completedSetCount;
  double get _completedVolumeKg => _viewModel.completedVolumeKg;
  int get _completedExerciseCount => _viewModel.completedExerciseCount;

  @override
  void initState() {
    super.initState();
    _viewModel = TrainingViewModel(
      ownerId: widget.ownerId,
      workoutRepository: widget.workoutRepository,
      completionNotifier: widget.completionNotifier,
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  String _formatSeconds(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _formatWeight(double value) =>
      value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);

  // ------------------------------------------------------------- acciones
  void _adjustWeight(double delta) => _viewModel.adjustWeight(delta);

  void _adjustReps(int delta) => _viewModel.adjustReps(delta);

  void _logActiveSet() {
    final current = _viewModel.logActiveSet();

    showGymToast(
      context,
      '¡Serie ${current.id} registrada! Carga: ${_formatWeight(current.weight)} kg × ${current.reps} reps.',
    );
  }

  void _toggleSetCompleted(ExerciseSet set) =>
      _viewModel.toggleSetCompleted(set);

  Future<void> _selectWorkoutGoal(String goal) async {
    if (goal == _selectedGoal) return;
    if (!await _confirmRoutineChange() || !mounted) return;
    _viewModel.startRoutine(goal, buildWorkoutRoutine(goal));
  }

  Future<void> _selectSavedPlan(SavedWorkoutPlan savedPlan) async {
    final resolution = _viewModel.resolveSavedPlan(savedPlan);
    if (!resolution.isValid) {
      showGymToast(context, resolution.errorMessage!);
      return;
    }

    if (!await _confirmRoutineChange() || !mounted) return;

    _viewModel.startRoutine(resolution.goal!, resolution.routine!);
    showGymToast(context, 'Rutina "${savedPlan.plan.name}" cargada.');
  }

  Future<bool> _confirmRoutineChange() async {
    if (_completedSetCount == 0) return true;
    final discardProgress = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cambiar rutina'),
        content: const Text(
          'Cambiar la rutina borrará las series registradas en esta sesión. '
          '¿Quieres continuar?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cambiar rutina'),
          ),
        ],
      ),
    );
    return discardProgress == true && mounted;
  }

  void _selectRoutineExercise(int index) =>
      _viewModel.selectRoutineExercise(index);

  void _addSet() {
    final newId = _viewModel.addSet();
    showGymToast(
      context,
      'Serie adicional #$newId agregada a la lista.',
      duration: const Duration(milliseconds: 2500),
    );
  }

  void _selectAlternative(ExerciseAlternative alt) {
    _viewModel.selectAlternative(alt);
    Navigator.of(context).pop();
    showGymToast(
      context,
      '¡Ejercicio sustituido por: ${alt.name}! Cargas recalculadas.',
      duration: const Duration(milliseconds: 3500),
    );
  }

  // --------------------------------------------------------------- build
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _viewModel,
    builder: (context, _) => _buildScreen(context),
  );

  Widget _buildScreen(BuildContext context) {
    if (_workoutFinished) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: _celebrationScreen(),
      );
    }

    final restProgress = _totalRestSeconds == 0
        ? 0.0
        : (_restSeconds / _totalRestSeconds)
              .toDouble()
              .clamp(0.0, 1.0)
              .toDouble();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Column(
            children: [
              SizedBox(height: topInset(context)),
              _liveHud(),
              Expanded(
                child: ContentShell(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      12,
                      20,
                      bottomInset(context) + (_showRestWidget ? 80 : 0),
                    ),
                    children: [
                      _plansSection(),
                      const SizedBox(height: 16),
                      _routineExercisesSection(),
                      const SizedBox(height: 16),
                      _exerciseHero(),
                      const SizedBox(height: 16),
                      _setsSection(),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_showRestWidget)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.of(context).padding.bottom + 16,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 448),
                  child: _restWidget(restProgress),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _plansSection() {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Objetivo del entrenamiento',
                      style: AppText.headlineSm(size: 16),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Selecciona un objetivo para cargar sus ejercicios.',
                      style: AppText.bodySm(size: 11),
                    ),
                  ],
                ),
              ),
              const Icon(Symbols.auto_awesome, color: AppColors.primary),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: workoutGoals
                .map(
                  (goal) => ChoiceChip(
                    label: Text(goal),
                    selected: _selectedGoal == goal,
                    onSelected: (selected) {
                      if (selected) _selectWorkoutGoal(goal);
                    },
                  ),
                )
                .toList(growable: false),
          ),
          const SizedBox(height: 10),
          if (_savedPlans != null) _savedPlansList(),
          FeatureCard(
            title: 'Crear mi plan',
            subtitle: 'Personaliza objetivo y frecuencia',
            icon: Symbols.add_task,
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PlanFormScreen(
                    ownerId: widget.ownerId,
                    workoutRepository: widget.workoutRepository,
                  ),
                ),
              );
              if (mounted) _viewModel.reloadPlans();
            },
          ),
        ],
      ),
    );
  }

  Widget _savedPlansList() {
    return FutureBuilder<List<SavedWorkoutPlan>>(
      future: _savedPlans,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Expanded(child: Text('Cargando tus planes guardados...')),
              ],
            ),
          );
        }
        if (snapshot.hasError) {
          return _savedPlansError();
        }
        final plans = snapshot.data;
        if (plans == null) return _savedPlansError();
        if (plans.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Aún no tienes planes. Crea uno desde la sección Entrenar.',
              style: AppText.bodySm(size: 12),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mis planes guardados',
                style: AppText.labelSm(
                  color: AppColors.primaryLight,
                  size: 11,
                  letterSpacing: 0,
                ),
              ),
              ...plans.map(
                (savedPlan) => Material(
                  color: Colors.transparent,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Symbols.assignment,
                      color: AppColors.primaryLight,
                    ),
                    title: Text(
                      savedPlan.plan.name,
                      style: AppText.bodyMd(
                        color: AppColors.onSurface,
                        weight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      '${savedPlan.plan.goal} · ${savedPlan.plan.days} días/semana',
                      style: AppText.bodySm(size: 11),
                    ),
                    trailing: const Icon(
                      Symbols.play_arrow,
                      color: AppColors.primaryLight,
                    ),
                    onTap: () => _selectSavedPlan(savedPlan),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _savedPlansError() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No se pudieron cargar tus planes guardados. Intenta de nuevo.',
            style: AppText.bodySm(color: AppColors.error, size: 12),
          ),
          TextButton(
            onPressed: _viewModel.reloadPlans,
            child: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }

  Widget _routineExercisesSection() {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Rutina de $_selectedGoal',
                  style: AppText.headlineSm(size: 16),
                ),
              ),
              Pill(
                label: '$_completedExerciseCount/${_routine.length} completas',
                background: AppColors.fade(AppColors.primary, 0.15),
                foreground: AppColors.primaryLight,
                fontSize: 10,
                bold: true,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Selecciona un ejercicio para registrar sus series.',
            style: AppText.bodySm(size: 11),
          ),
          const SizedBox(height: 10),
          ..._routine.asMap().entries.map((entry) {
            final index = entry.key;
            final exercise = entry.value;
            final selected = index == _selectedExerciseIndex;
            final completedSets = exercise.sets
                .where((set) => set.completed)
                .length;
            final isComplete =
                exercise.sets.isNotEmpty &&
                completedSets == exercise.sets.length;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: () => _selectRoutineExercise(index),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.surfaceHigh : AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected
                          ? AppColors.primary
                          : AppColors.cardBorderSoft,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.fade(
                            isComplete
                                ? AppColors.secondary
                                : AppColors.primary,
                            0.16,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: isComplete
                            ? const Icon(
                                Symbols.check,
                                size: 18,
                                color: AppColors.secondaryLight,
                              )
                            : Text(
                                '${index + 1}',
                                style: AppText.labelMd(
                                  color: AppColors.primaryLight,
                                  size: 12,
                                  weight: FontWeight.w700,
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              exercise.name,
                              style: AppText.bodyMd(
                                color: AppColors.onSurface,
                                weight: FontWeight.w700,
                                size: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${exercise.targetMuscle} · '
                              '$completedSets/${exercise.sets.length} series',
                              style: AppText.bodySm(size: 11),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        selected ? Symbols.play_arrow : Symbols.chevron_right,
                        size: 20,
                        color: selected
                            ? AppColors.primaryLight
                            : AppColors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ----------------------------------------------------------- HUD en vivo
  Widget _liveHud() {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceLow,
        border: Border(bottom: BorderSide(color: AppColors.cardBorderSoft)),
      ),
      child: ContentShell(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const PulseDot(size: 8),
                            const SizedBox(width: 6),
                            Text(
                              'EN DIRECTO',
                              style: AppText.labelSm(
                                color: AppColors.primaryLight,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '$_selectedGoal · ${_exercise.targetMuscle}',
                          style: AppText.headlineSm(size: 18),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: _viewModel.toggleSessionRunning,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.surfaceHighest),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isSessionRunning
                                ? Symbols.timer
                                : Symbols.play_arrow,
                            size: 16,
                            color: AppColors.secondaryLight,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatSeconds(_sessionSeconds),
                            style: AppText.metric(
                              color: AppColors.secondaryLight,
                              size: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _openFinishDialog,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Finalizar',
                        style: AppText.labelMd(
                          color: AppColors.onError,
                          size: 12,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ProgressBar(
                      value: _completedExerciseCount / _routine.length,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Ejercicio ${_selectedExerciseIndex + 1} de ${_routine.length}',
                    style: AppText.labelSm(size: 11),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------- ejercicio activo
  Widget _exerciseHero() {
    return SurfaceCard(
      color: AppColors.surfaceHigh,
      borderColor: AppColors.surfaceHighest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Pill(
                          label: _exercise.targetMuscle.toUpperCase(),
                          background: AppColors.fade(AppColors.primary, 0.15),
                          foreground: AppColors.primaryLight,
                          bold: true,
                        ),
                        Pill(label: _exercise.equipment),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(_exercise.name, style: AppText.headlineMd(size: 20)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: RemoteImage(url: _exercise.image, width: 64, height: 64),
              ),
            ],
          ),
          if (_exercise.alternatives.isNotEmpty) ...[
            const SizedBox(height: 12),
            InkWell(
              onTap: _openAlternativesSheet,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.fade(AppColors.secondary, 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.fade(AppColors.secondary, 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: AppColors.secondary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Symbols.sync,
                        size: 18,
                        color: AppColors.onSecondaryContainer,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '¿Equipo ocupado?',
                            style: AppText.labelMd(
                              color: AppColors.secondaryLight,
                              size: 12,
                              weight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Sustituir ejercicio sin perder volumen',
                            style: AppText.bodySm(size: 11),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'Ver opciones',
                      style: AppText.labelMd(
                        color: AppColors.secondaryLight,
                        size: 12,
                        weight: FontWeight.w600,
                      ),
                    ),
                    const Icon(
                      Symbols.chevron_right,
                      size: 18,
                      color: AppColors.secondaryLight,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),

          // Tip
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.fade(AppColors.surfaceLowest, 0.7),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.cardBorderSoft),
            ),
            child: Row(
              children: [
                const Icon(
                  Symbols.lightbulb,
                  size: 18,
                  color: AppColors.primaryLight,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _exercise.tip,
                    style: AppText.bodySm(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------- tabla de series
  Widget _setsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Series & Cargas', style: AppText.headlineSm()),
            const Spacer(),
            Text(
              'Objetivo: ${_exercise.objectiveRPE}',
              style: AppText.labelSm(size: 12, letterSpacing: 0),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(flex: 2, child: Text('SERIE', style: _headerStyle)),
              Expanded(
                flex: 3,
                child: Text(
                  'ANTERIOR',
                  textAlign: TextAlign.center,
                  style: _headerStyle,
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  'PESO × REPS',
                  textAlign: TextAlign.center,
                  style: _headerStyle,
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  'ESTADO',
                  textAlign: TextAlign.right,
                  style: _headerStyle,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ..._exercise.sets.map((set) {
          final isActive = set.id == _activeSetId && !set.completed;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: isActive ? _activeSetCard(set) : _setRow(set),
          );
        }),
        const SizedBox(height: 4),
        InkWell(
          onTap: _addSet,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.cardBorderSoft),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Symbols.add,
                  size: 18,
                  color: AppColors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  'Añadir Serie Adicional',
                  style: AppText.labelMd(
                    color: AppColors.onSurfaceVariant,
                    size: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  TextStyle get _headerStyle =>
      AppText.labelSm(size: 11, weight: FontWeight.w700);

  Widget _setRow(ExerciseSet set) {
    return InkWell(
      onTap: set.completed ? null : () => _viewModel.selectSet(set),
      borderRadius: BorderRadius.circular(12),
      child: Opacity(
        opacity: set.completed ? 1 : 0.7,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.cardBorderSoft),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${set.id}',
                      style: AppText.labelMd(size: 14, weight: FontWeight.w700),
                    ),
                    Text(set.type, style: AppText.labelSm(size: 10)),
                  ],
                ),
              ),
              Expanded(
                flex: 3,
                child: Text(
                  '${_formatWeight(set.prevWeight)} kg × ${set.prevReps}',
                  textAlign: TextAlign.center,
                  style: AppText.metric(
                    color: AppColors.onSurfaceVariant,
                    size: 12,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
              Expanded(
                flex: 4,
                child: Text(
                  '${_formatWeight(set.weight)} kg × ${set.reps}',
                  textAlign: TextAlign.center,
                  style: AppText.metric(size: 14, weight: FontWeight.w600),
                ),
              ),
              Expanded(
                flex: 3,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: InkWell(
                    onTap: () => _toggleSetCompleted(set),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: set.completed
                            ? AppColors.primary
                            : AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        set.completed ? Symbols.check : Symbols.hourglass_empty,
                        size: 20,
                        weight: 700,
                        color: set.completed
                            ? AppColors.onPrimary
                            : AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _activeSetCard(ExerciseSet set) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.fade(AppColors.primary, 0.6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: AppColors.primary),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Pill(
                          label: 'SERIE ${set.id}',
                          background: AppColors.fade(AppColors.primary, 0.2),
                          foreground: AppColors.primaryLight,
                          fontSize: 12,
                          bold: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'En curso',
                          style: AppText.labelSm(
                            color: AppColors.secondaryLight,
                            size: 12,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          'Ant: ${_formatWeight(set.prevWeight)} kg × ${set.prevReps}',
                          style: AppText.metric(
                            color: AppColors.onSurfaceVariant,
                            size: 11,
                            weight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _stepper(
                            title: 'CARGA (KG)',
                            value: _formatWeight(_activeWeight),
                            unit: 'kg',
                            onMinus: () => _adjustWeight(-2.5),
                            onPlus: () => _adjustWeight(2.5),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _stepper(
                            title: 'REPETICIONES',
                            value: '$_activeReps',
                            unit: 'reps',
                            onMinus: () => _adjustReps(-1),
                            onPlus: () => _adjustReps(1),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: 'Registrar Serie ${set.id}',
                      icon: Symbols.check_circle,
                      height: 48,
                      radius: 12,
                      onPressed: _logActiveSet,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepper({
    required String title,
    required String value,
    required String unit,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surfaceLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.surfaceHighest),
      ),
      child: Column(
        children: [
          Text(title, style: AppText.labelSm(size: 10)),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _stepperButton('-', onMinus),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      value,
                      style: AppText.metric(size: 20, weight: FontWeight.w700),
                    ),
                    Text(unit, style: AppText.labelSm(size: 10)),
                  ],
                ),
              ),
              _stepperButton('+', onPlus),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepperButton(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColors.surfaceHigh,
          shape: BoxShape.circle,
        ),
        child: Text(
          label,
          style: AppText.headlineSm(size: 18, color: AppColors.onSurface),
        ),
      ),
    );
  }

  // ------------------------------------------------------ widget descanso
  Widget _restWidget(double progress) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceHighest),
        boxShadow: const [
          BoxShadow(
            color: Color(0xB3000000),
            blurRadius: 32,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.fade(AppColors.secondary, 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Symbols.hourglass_bottom,
                  size: 18,
                  color: AppColors.secondaryLight,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Descanso entre series',
                      style: AppText.labelSm(size: 10),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          _formatSeconds(_restSeconds),
                          style: AppText.metric(
                            color: AppColors.secondaryLight,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'restantes',
                            overflow: TextOverflow.ellipsis,
                            style: AppText.labelSm(
                              color: AppColors.fade(
                                AppColors.secondaryLight,
                                0.8,
                              ),
                              size: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _restAction(
                child: Text(
                  '+30s',
                  style: AppText.labelMd(
                    color: AppColors.secondaryLight,
                    size: 12,
                    weight: FontWeight.w700,
                  ),
                ),
                onTap: _viewModel.addRestTime,
              ),
              const SizedBox(width: 6),
              _restAction(
                child: Icon(
                  _isRestPaused ? Symbols.play_arrow : Symbols.pause,
                  size: 18,
                  color: AppColors.onSurface,
                ),
                onTap: _viewModel.toggleRestPaused,
              ),
              const SizedBox(width: 6),
              _restAction(
                child: Text(
                  'Omitir',
                  style: AppText.labelMd(
                    color: AppColors.onSurfaceVariant,
                    size: 12,
                  ),
                ),
                onTap: _viewModel.dismissRest,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ProgressBar(
            value: progress,
            color: AppColors.secondary,
            background: AppColors.surface,
          ),
        ],
      ),
    );
  }

  Widget _restAction({required Widget child, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      ),
    );
  }

  // ---------------------------------------------------------- alternativas
  void _openAlternativesSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      barrierColor: const Color(0xCC000000),
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.85,
          maxWidth: kMaxContentWidth,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surfaceHigh,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: AppColors.surfaceHighest)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Pill(
                                label: 'EQUIPO OCUPADO',
                                background: AppColors.fade(
                                  AppColors.secondary,
                                  0.2,
                                ),
                                foreground: AppColors.secondaryLight,
                                fontSize: 10,
                                bold: true,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Alternativas Inteligentes',
                                style: AppText.labelSm(size: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Alternativas para ${_exercise.name}',
                            style: AppText.headlineMd(size: 18),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.of(ctx).pop(),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          color: AppColors.surfaceHighest,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Symbols.close,
                          size: 18,
                          color: AppColors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Selecciona una alternativa para trabajar '
                  '${_exercise.targetMuscle.toLowerCase()}:',
                  style: AppText.bodyMd(size: 12, height: 1.6),
                ),
                const SizedBox(height: 12),
                ..._exercise.alternatives.map(_alternativeTile),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () => Navigator.of(ctx).pop(),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Mantener Barra y Esperar',
                      style: AppText.labelMd(
                        color: AppColors.onSurfaceVariant,
                        size: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _alternativeTile(ExerciseAlternative alt) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => _selectAlternative(alt),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: RemoteImage(url: alt.image, width: 56, height: 56),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            alt.name,
                            style: AppText.headlineSm(size: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Pill(
                          label: '${alt.matchPercentage}% Match',
                          background: AppColors.fade(AppColors.primary, 0.15),
                          foreground: AppColors.primaryLight,
                          fontSize: 10,
                          bold: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(alt.description, style: AppText.bodySm(size: 11)),
                    const SizedBox(height: 4),
                    Text(
                      alt.suggestedLoad,
                      style: AppText.metric(
                        color: AppColors.secondaryLight,
                        size: 12,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Cambiar',
                  style: AppText.labelMd(
                    color: AppColors.onPrimary,
                    size: 12,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- finalizar
  void _openFinishDialog() {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xCC000000),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 384),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.surfaceHighest),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.fade(AppColors.primary, 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Symbols.emoji_events,
                  size: 32,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '¿Finalizar Entrenamiento?',
                style: AppText.headlineMd(size: 20),
              ),
              const SizedBox(height: 6),
              RichText(
                textAlign: TextAlign.center,
                text: TextSpan(
                  style: AppText.bodySm(),
                  children: [
                    const TextSpan(text: 'Has completado '),
                    TextSpan(
                      text: _formatSeconds(_sessionSeconds),
                      style: AppText.bodySm(
                        color: AppColors.primary,
                        weight: FontWeight.w700,
                      ),
                    ),
                    TextSpan(
                      text:
                          ' de sesión con $_completedSetCount series registradas.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _dialogButton(
                      label: 'Continuar',
                      background: AppColors.surfaceHigh,
                      foreground: AppColors.onSurfaceVariant,
                      onTap: () => Navigator.of(ctx).pop(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _dialogButton(
                      label: 'Guardar y Cerrar',
                      background: AppColors.primary,
                      foreground: AppColors.onPrimary,
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _saveAndFinishWorkout();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveAndFinishWorkout() async {
    final saved = await _viewModel.saveAndFinishWorkout();
    if (!saved && mounted) {
      showGymToast(
        context,
        _saveErrorMessage ?? 'No se pudo guardar la sesión.',
      );
    }
  }

  Widget _dialogButton({
    required String label,
    required Color background,
    required Color foreground,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: AppText.labelMd(
            color: foreground,
            size: 12,
            weight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------- celebración
  Widget _celebrationScreen() {
    return Container(
      color: AppColors.background,
      padding: EdgeInsets.fromLTRB(
        24,
        topInset(context),
        24,
        bottomInset(context),
      ),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.fade(AppColors.primary, 0.2),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.fade(AppColors.primary, 0.4),
                      blurRadius: 32,
                    ),
                  ],
                ),
                child: const Icon(
                  Symbols.verified,
                  size: 44,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 16),
              Pill(
                label: '¡ENTRENAMIENTO REGISTRADO!',
                background: AppColors.fade(AppColors.primary, 0.15),
                foreground: AppColors.primaryLight,
                fontSize: 12,
                bold: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '¡Entrenamiento registrado!',
                textAlign: TextAlign.center,
                style: AppText.headlineLg(),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  'Registraste $_completedSetCount series y '
                  '${_completedVolumeKg.round()} kg de volumen.',
                  textAlign: TextAlign.center,
                  style: AppText.bodyMd(height: 1.6),
                ),
              ),
              if (_completionMessage case final message?) ...[
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: AppText.bodySm(color: AppColors.secondaryLight),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Row(
                  children: [
                    Expanded(
                      child: _summaryTile(
                        'TIEMPO',
                        _formatSeconds(_sessionSeconds),
                        color: AppColors.onSurface,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _summaryTile(
                        'SERIES',
                        '$_completedSetCount',
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _summaryTile(
                        'CARGA',
                        '${_completedVolumeKg.round()} kg',
                        color: AppColors.secondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Column(
                  children: [
                    PrimaryButton(
                      label: 'Ver Mi Progreso',
                      onPressed: () {
                        _viewModel.dismissCompletion();
                        widget.onTabSelected(TabType.progreso);
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton(
                        onPressed: () {
                          _viewModel.dismissCompletion();
                          widget.onTabSelected(TabType.inicio);
                        },
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.surface,
                          side: const BorderSide(
                            color: AppColors.surfaceHighest,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        child: Text(
                          'Volver al Inicio',
                          style: AppText.labelMd(
                            color: AppColors.onSurfaceVariant,
                            size: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryTile(String label, String value, {required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.surfaceHighest),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: AppText.labelSm(size: 10, weight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(value, style: AppText.metric(color: color, size: 18)),
        ],
      ),
    );
  }
}
