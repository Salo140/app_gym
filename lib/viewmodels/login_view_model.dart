import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../data/repositories/auth_repository.dart';

class LoginViewModel extends ChangeNotifier {
  LoginViewModel(this._authRepository);

  final AuthRepository? _authRepository;
  bool _isRegistering = false;
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  bool _disposed = false;

  bool get isRegistering => _isRegistering;
  bool get obscurePassword => _obscurePassword;
  bool get isSubmitting => _isSubmitting;
  String? get errorMessage => _errorMessage;
  bool get usesDemoAuthentication => _authRepository?.isDemo == true;

  void toggleRegistrationMode() {
    _isRegistering = !_isRegistering;
    _errorMessage = null;
    notifyListeners();
  }

  void togglePasswordVisibility() {
    _obscurePassword = !_obscurePassword;
    notifyListeners();
  }

  Future<bool> submit(String email, String password) async {
    final authRepository = _authRepository;
    if (authRepository == null || _isSubmitting) return false;

    _isSubmitting = true;
    _errorMessage = null;
    notifyListeners();
    try {
      if (_isRegistering) {
        await authRepository.createAccount(email, password);
      } else {
        await authRepository.signIn(email, password);
      }
      return true;
    } on FirebaseAuthException catch (error) {
      _errorMessage = _firebaseErrorMessage(error);
      return false;
    } on DemoAuthenticationException {
      _errorMessage = 'El correo o la contraseña de demo no son correctos.';
      return false;
    } on DemoRegistrationUnavailableException {
      _errorMessage = 'El registro requiere configurar Firebase. Usa la cuenta de demostración.';
      return false;
    } finally {
      _isSubmitting = false;
      if (!_disposed) notifyListeners();
    }
  }

  String _firebaseErrorMessage(FirebaseAuthException error) {
    return switch (error.code) {
      'invalid-credential' ||
      'user-not-found' ||
      'wrong-password' => 'El correo o la contraseña no son correctos.',
      'email-already-in-use' => 'Ya existe una cuenta con ese correo.',
      'invalid-email' => 'El correo no tiene un formato válido.',
      'weak-password' => 'Elige una contraseña más segura.',
      'network-request-failed' =>
        'No hay conexión. Vuelve a intentarlo cuando tengas internet.',
      'too-many-requests' =>
        'Se limitaron temporalmente los intentos. Espera un momento.',
      _ => 'No se pudo completar el acceso (${error.code}).',
    };
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
