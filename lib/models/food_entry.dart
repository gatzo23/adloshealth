class FoodEntry {
  final String id;
  final String date; // YYYY-MM-DD
  final String time; // HH:mm
  final String mealType; // 'breakfast', 'lunch', 'dinner', 'snack'
  final String title;
  final double calories; // kcal
  final double protein; // g
  final double carbs; // g
  final double fat; // g
  final String portion; // z.B. "100g", "1 Portion"
  final String notes;
  final bool isFavorite;
  final String created;
  final String updated;

  FoodEntry({
    required this.id,
    required this.date,
    required this.time,
    required this.mealType,
    required this.title,
    this.calories = 0.0,
    this.protein = 0.0,
    this.carbs = 0.0,
    this.fat = 0.0,
    this.portion = '',
    this.notes = '',
    this.isFavorite = false,
    required this.created,
    required this.updated,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'date': date,
      'time': time,
      'meal_type': mealType,
      'title': title,
      'calories': calories,
      'protein': protein,
      'carbs': carbs,
      'fat': fat,
      'portion': portion,
      'notes': notes,
      'is_favorite': isFavorite ? 1 : 0,
      'created': created,
      'updated': updated,
    };
  }

  factory FoodEntry.fromMap(Map<String, dynamic> map) {
    return FoodEntry(
      id: map['id']?.toString() ?? '',
      date: map['date']?.toString() ?? '',
      time: map['time']?.toString() ?? '',
      mealType: map['meal_type']?.toString() ?? 'breakfast',
      title: map['title']?.toString() ?? '',
      calories: (map['calories'] as num?)?.toDouble() ?? 0.0,
      protein: (map['protein'] as num?)?.toDouble() ?? 0.0,
      carbs: (map['carbs'] as num?)?.toDouble() ?? 0.0,
      fat: (map['fat'] as num?)?.toDouble() ?? 0.0,
      portion: map['portion']?.toString() ?? '',
      notes: map['notes']?.toString() ?? '',
      isFavorite: (map['is_favorite'] is bool
          ? (map['is_favorite'] as bool)
          : ((map['is_favorite'] as num?)?.toInt() == 1)),
      created: map['created']?.toString() ?? '',
      updated: map['updated']?.toString() ?? '',
    );
  }

  FoodEntry copyWith({
    String? id,
    String? date,
    String? time,
    String? mealType,
    String? title,
    double? calories,
    double? protein,
    double? carbs,
    double? fat,
    String? portion,
    String? notes,
    bool? isFavorite,
    String? created,
    String? updated,
  }) {
    return FoodEntry(
      id: id ?? this.id,
      date: date ?? this.date,
      time: time ?? this.time,
      mealType: mealType ?? this.mealType,
      title: title ?? this.title,
      calories: calories ?? this.calories,
      protein: protein ?? this.protein,
      carbs: carbs ?? this.carbs,
      fat: fat ?? this.fat,
      portion: portion ?? this.portion,
      notes: notes ?? this.notes,
      isFavorite: isFavorite ?? this.isFavorite,
      created: created ?? this.created,
      updated: updated ?? this.updated,
    );
  }

  bool get isAiEstimated =>
      notes.contains('KI-Schätzung') ||
      notes.contains('✨ KI') ||
      notes.contains('KI-generiert') ||
      notes.contains('[KI]');
}

