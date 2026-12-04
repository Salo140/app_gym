import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../data/repositories/auth_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../widgets/common.dart';
import '../viewmodels/login_view_model.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.onLogin,
    this.authRepository,
    this.onAuthenticated,
  });

  final ValueChanged<BuildContext> onLogin;
  final AuthRepository? authRepository;
  final ValueChanged<BuildContext>? onAuthenticated;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  late final LoginViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = LoginViewModel(widget.authRepository);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _viewModel.isSubmitting) return;
    final authRepository = widget.authRepository;
    if (authRepository == null) {
      widget.onLogin(context);
      return;
    }

    final authenticated = await _viewModel.submit(
      _emailController.text,
      _passwordController.text,
    );
    if (authenticated && mounted) widget.onAuthenticated?.call(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _viewModel,
    builder: (context, _) => _buildScreen(context),
  );

  Widget _buildScreen(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: ContentShell(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  Container(
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.fade(AppColors.primary, 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.fade(AppColors.primary, 0.32),
                      ),
                    ),
                    child: const Icon(
                      Symbols.fitness_center,
                      color: AppColors.primary,
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('GymMate', style: AppText.headlineLg()),
                  const SizedBox(height: 6),
                  Text(
                    _viewModel.isRegistering
                        ? 'Crea tu cuenta y empieza a avanzar.'
                        : 'Tu entrenamiento, a tu ritmo.',
                    style: AppText.bodyMd(),
                  ),
                  if (_viewModel.usesDemoAuthentication) ...[
                    const SizedBox(height: 14),
                    SurfaceCard(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Modo local de demostración. '
                        'Correo: ${DemoAuthRepository.demoEmail} · '
                        'Contraseña: ${DemoAuthRepository.demoPassword}. '
                        'El acceso a Firebase se activa al configurar el proyecto.',
                        style: AppText.bodySm(size: 11),
                      ),
                    ),
                  ],
                  const SizedBox(height: 30),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      prefixIcon: Icon(Symbols.mail),
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (!email.contains('@') || !email.contains('.')) {
                        return 'Ingresa un correo válido';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _viewModel.obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: const Icon(Symbols.lock),
                      suffixIcon: IconButton(
                        tooltip: _viewModel.obscurePassword
                            ? 'Mostrar contraseña'
                            : 'Ocultar contraseña',
                        onPressed: _viewModel.togglePasswordVisibility,
                        icon: Icon(
                          _viewModel.obscurePassword
                              ? Symbols.visibility
                              : Symbols.visibility_off,
                        ),
                      ),
                    ),
                    validator: (value) => (value?.length ?? 0) < 6
                        ? 'Usa al menos 6 caracteres'
                        : null,
                  ),
                  const SizedBox(height: 24),
                  if (_viewModel.errorMessage case final message?) ...[
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: AppText.bodySm(color: AppColors.error),
                    ),
                    const SizedBox(height: 12),
                  ],
                  PrimaryButton(
                    label: _viewModel.isRegistering
                        ? 'Crear cuenta'
                        : 'Iniciar sesión',
                    onPressed: () {
                      if (!_viewModel.isSubmitting) _submit();
                    },
                  ),
                  const SizedBox(height: 18),
                  TextButton(
                    onPressed: _viewModel.toggleRegistrationMode,
                    child: Text(
                      _viewModel.isRegistering
                          ? 'Ya tengo una cuenta · Iniciar sesión'
                          : '¿Primera vez en GymMate? · Crear cuenta',
                      textAlign: TextAlign.center,
                      style: AppText.bodySm(color: AppColors.primaryLight),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Contenido de entrenamiento y alimentación con enfoque '
                    'educativo. No sustituye la orientación profesional.',
                    textAlign: TextAlign.center,
                    style: AppText.bodySm(size: 11),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
