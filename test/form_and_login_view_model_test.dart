import 'package:flutter_test/flutter_test.dart';
import 'package:proyecto_pm/data/repositories/auth_repository.dart';
import 'package:proyecto_pm/viewmodels/login_view_model.dart';
import 'package:proyecto_pm/viewmodels/plan_form_view_model.dart';

void main() {
  test(
    'plan form selects exercises and validates at least one selection',
    () async {
      final viewModel = PlanFormViewModel(
        ownerId: null,
        workoutRepository: null,
      );
      addTearDown(viewModel.dispose);

      viewModel.selectGoal('Fuerza');
      viewModel.selectDays(3);
      expect(viewModel.selectedExerciseIds, isNotEmpty);

      for (final exerciseId in viewModel.selectedExerciseIds.toList()) {
        viewModel.toggleExercise(exerciseId, false);
      }
      final invalidSubmission = await viewModel.savePlan('Fuerza');
      expect(invalidSubmission, isNull);
      expect(
        viewModel.exerciseSelectionError,
        'Selecciona al menos un ejercicio.',
      );

      viewModel.selectGoal('Fuerza');
      final submission = await viewModel.savePlan('  Mi plan  ');
      expect(submission?.plan.name, 'Mi plan');
      expect(submission?.plan.days, 3);
      expect(submission?.saveResult, isNull);
    },
  );

  test(
    'login ViewModel preserves demo auth success and validation errors',
    () async {
      final viewModel = LoginViewModel(DemoAuthRepository());
      addTearDown(viewModel.dispose);

      expect(
        await viewModel.submit('incorrecto@gymmate.app', 'password'),
        isFalse,
      );
      expect(
        viewModel.errorMessage,
        'El correo o la contraseña de demo no son correctos.',
      );

      viewModel.toggleRegistrationMode();
      expect(await viewModel.submit('user@example.com', 'password'), isFalse);
      expect(
        viewModel.errorMessage,
        'El registro requiere configurar Firebase. Usa la cuenta de demostración.',
      );

      viewModel.toggleRegistrationMode();
      expect(
        await viewModel.submit(
          DemoAuthRepository.demoEmail,
          DemoAuthRepository.demoPassword,
        ),
        isTrue,
      );
      expect(viewModel.errorMessage, isNull);
    },
  );
}
