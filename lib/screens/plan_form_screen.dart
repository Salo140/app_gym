import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../data/mock_data.dart';
import '../data/repositories/workout_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/common.dart';
import '../viewmodels/plan_form_view_model.dart';
import 'plan_summary_screen.dart';

class PlanFormScreen extends StatefulWidget {
  const PlanFormScreen({super.key, this.ownerId, this.workoutRepository});

  final String? ownerId;
  final WorkoutRepository? workoutRepository;

  @override
  State<PlanFormScreen> createState() => _PlanFormScreenState();
}

class _PlanFormScreenState extends State<PlanFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  late final PlanFormViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = PlanFormViewModel(
      ownerId: widget.ownerId,
      workoutRepository: widget.workoutRepository,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _viewModel.isSaving) return;
    try {
      final submission = await _viewModel.savePlan(_nameController.text);
      if (submission == null || !mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PlanSummaryScreen(
            plan: submission.plan,
            saveResult: submission.saveResult,
          ),
        ),
      );
    } on DatabaseException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar el plan en este dispositivo.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _viewModel,
    builder: (context, _) => _buildForm(context),
  );

  Widget _buildForm(BuildContext context) {
    final exerciseSelectionError = _viewModel.exerciseSelectionError;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Crear plan', style: AppText.headlineSm(size: 18)),
      ),
      body: ContentShell(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              Text('Diseña tu siguiente etapa', style: AppText.headlineMd()),
              const SizedBox(height: 6),
              Text(
                'Completa los datos para recibir un resumen personalizado.',
                style: AppText.bodySm(),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Nombre del plan'),
                validator: (value) => value == null || value.trim().length < 3
                    ? 'Escribe al menos 3 caracteres'
                    : null,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _viewModel.goal,
                decoration: const InputDecoration(labelText: 'Objetivo'),
                items: workoutGoals
                    .map(
                      (goal) =>
                          DropdownMenuItem(value: goal, child: Text(goal)),
                    )
                    .toList(growable: false),
                onChanged: _viewModel.selectGoal,
                validator: (value) =>
                    value == null ? 'Selecciona un objetivo' : null,
              ),
              if (_viewModel.goal != null) ...[
                const SizedBox(height: 14),
                Text(
                  'Ejercicios incluidos',
                  style: AppText.labelMd(
                    color: AppColors.primaryLight,
                    size: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'La rutina se carga según el objetivo; puedes ajustar los ejercicios.',
                  style: AppText.bodySm(size: 11),
                ),
                for (final exercise in buildWorkoutRoutine(_viewModel.goal!))
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _viewModel.selectedExerciseIds.contains(exercise.id),
                    onChanged: (selected) =>
                        _viewModel.toggleExercise(exercise.id, selected),
                    title: Text(exercise.name),
                    subtitle: Text(
                      '${exercise.targetMuscle} · ${exercise.sets.length} series',
                      style: AppText.bodySm(size: 11),
                    ),
                  ),
                if (exerciseSelectionError != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    exerciseSelectionError,
                    style: AppText.bodySm(color: AppColors.error, size: 12),
                  ),
                ],
              ],
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: _viewModel.days,
                decoration: const InputDecoration(labelText: 'Dias por semana'),
                items: const [
                  DropdownMenuItem(value: 2, child: Text('2 dias')),
                  DropdownMenuItem(value: 3, child: Text('3 dias')),
                  DropdownMenuItem(value: 4, child: Text('4 dias')),
                  DropdownMenuItem(value: 5, child: Text('5 dias')),
                ],
                onChanged: _viewModel.selectDays,
                validator: (value) =>
                    value == null ? 'Selecciona una frecuencia' : null,
              ),
              const SizedBox(height: 22),
              PrimaryButton(
                label: 'Ver resumen',
                icon: Icons.arrow_forward,
                onPressed: () {
                  if (!_viewModel.isSaving) _submit();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
