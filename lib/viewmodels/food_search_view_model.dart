import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../data/repositories/nutrition_repository.dart';

class FoodSearchViewModel extends ChangeNotifier {
  FoodSearchViewModel(this._repository);

  final NutritionRepository _repository;

  FoodSearchResult? _result;
  String? _errorMessage;
  bool _isLoading = false;
  bool _disposed = false;

  FoodSearchResult? get result => _result;
  String? get errorMessage => _errorMessage;
  bool get isLoading => _isLoading;

  Future<void> search(String query) async {
    if (_isLoading) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      _result = await _repository.searchFoods(query);
    } on NutritionApiException catch (error) {
      _result = null;
      _errorMessage = error.message;
    } on DatabaseException {
      _result = null;
      _errorMessage = 'No se pudo leer o guardar la caché local.';
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
