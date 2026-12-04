import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../data/mock_data.dart';
import '../data/repositories/workout_repository.dart';
import '../models/models.dart';

class NutritionPlateViewModel extends ChangeNotifier {
  NutritionPlateViewModel({this.ownerId, this.workoutRepository})
    : _protein = kFoodOptions.firstWhere((food) => food.id == 'p1'),
      _carb = kFoodOptions.firstWhere((food) => food.id == 'c1'),
      _veggie = kFoodOptions.firstWhere((food) => food.id == 'v1'),
      _fat = kFoodOptions.firstWhere((food) => food.id == 'f1');

  final String? ownerId;
  final WorkoutRepository? workoutRepository;

  FoodItem _protein;
  FoodItem _carb;
  FoodItem _veggie;
  FoodItem _fat;
  String? _storageError;
  bool _disposed = false;

  FoodItem get protein => _protein;
  FoodItem get carb => _carb;
  FoodItem get veggie => _veggie;
  FoodItem get fat => _fat;
  String? get storageError => _storageError;
  int get totalProtein =>
      _protein.protein + _carb.protein + _veggie.protein + _fat.protein;
  int get totalCarbs =>
      _protein.carbs + _carb.carbs + _veggie.carbs + _fat.carbs;
  int get totalFat => _protein.fat + _carb.fat + _veggie.fat + _fat.fat;
  int get totalCalories =>
      _protein.calories + _carb.calories + _veggie.calories + _fat.calories;

  Future<void> loadPlate() async {
    final repository = workoutRepository;
    final currentOwnerId = ownerId;
    if (repository == null || currentOwnerId == null) return;
    try {
      final values = await Future.wait([
        repository.getPreference(currentOwnerId, 'plate_protein'),
        repository.getPreference(currentOwnerId, 'plate_carb'),
        repository.getPreference(currentOwnerId, 'plate_veggie'),
        repository.getPreference(currentOwnerId, 'plate_fat'),
      ]);
      if (_disposed) return;
      _protein = _foodById(values[0], _protein);
      _carb = _foodById(values[1], _carb);
      _veggie = _foodById(values[2], _veggie);
      _fat = _foodById(values[3], _fat);
      _storageError = null;
      notifyListeners();
    } on DatabaseException {
      if (_disposed) return;
      _storageError = 'No se pudo cargar el plato guardado.';
      notifyListeners();
    }
  }

  Future<void> selectFood(FoodCategory category, FoodItem food) async {
    switch (category) {
      case FoodCategory.protein:
        _protein = food;
      case FoodCategory.carb:
        _carb = food;
      case FoodCategory.veggie:
        _veggie = food;
      case FoodCategory.fat:
        _fat = food;
    }
    _storageError = null;
    notifyListeners();

    final currentOwnerId = ownerId;
    final repository = workoutRepository;
    if (currentOwnerId == null || repository == null) return;
    final key = switch (category) {
      FoodCategory.protein => 'plate_protein',
      FoodCategory.carb => 'plate_carb',
      FoodCategory.veggie => 'plate_veggie',
      FoodCategory.fat => 'plate_fat',
    };
    try {
      await repository.setPreference(currentOwnerId, key, food.id);
      if (_disposed) return;
      _storageError = null;
      notifyListeners();
    } on DatabaseException {
      if (_disposed) return;
      _storageError = 'No se pudo guardar el alimento elegido.';
      notifyListeners();
    }
  }

  FoodItem _foodById(String? id, FoodItem fallback) {
    if (id == null) return fallback;
    return kFoodOptions.firstWhere(
      (food) => food.id == id,
      orElse: () => fallback,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
