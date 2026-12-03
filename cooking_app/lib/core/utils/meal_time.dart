enum MealType { breakfast, lunch, dinner }

extension MealTypeX on MealType {
  String get code => name;

  String get label => switch (this) {
    MealType.breakfast => 'bữa sáng',
    MealType.lunch => 'bữa trưa',
    MealType.dinner => 'bữa tối',
  };
}

/// 5–10h sáng, 10–14h trưa, còn lại tối.
MealType mealForHour(int hour) {
  if (hour >= 5 && hour < 10) return MealType.breakfast;
  if (hour >= 10 && hour < 14) return MealType.lunch;
  return MealType.dinner;
}
