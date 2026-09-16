import 'dart:convert';

/// Ernährungsziel
enum NutritionGoal {
  maintainWeight, // Gewicht halten
  loseWeight,     // Abnehmen
}

/// Benutzerprofil für Ernährung & Makroberechnung
class NutritionProfile {
  final double weightKg;
  final NutritionGoal goal;
  final bool muscleBuilding;
  final int? customDailyCalories;
  final int morningWheyProteinGrams;
  final int eveningWheyProteinGrams;

  const NutritionProfile({
    this.weightKg = 80.0,
    this.goal = NutritionGoal.maintainWeight,
    this.muscleBuilding = true,
    this.customDailyCalories,
    this.morningWheyProteinGrams = 25,
    this.eveningWheyProteinGrams = 25,
  });

  /// Berechnete empfohlene tägliche Kalorien
  int get calculatedCalories {
    if (weightKg <= 0) return 2000;
    // Grundumsatz + Leistungsumsatz Schätzung (ca. 31 kcal / kg)
    double base = weightKg * 31.0;
    if (goal == NutritionGoal.loseWeight) {
      base -= 450; // Moderates Defizit für Fettabbau
    } else {
      if (muscleBuilding) {
        base += 150; // Leichter Überschuss für Muskelaufbau
      }
    }
    return base.round().clamp(1200, 5000);
  }

  /// Effektives Kalorienziel (vom Nutzer überschrieben oder berechnet)
  int get targetCalories => customDailyCalories ?? calculatedCalories;

  /// Berechnete tägliche Proteinzufuhr in Gramm
  int get targetProteinGrams {
    if (weightKg <= 0) return 140;
    double factor = muscleBuilding ? 2.0 : 1.3;
    if (goal == NutritionGoal.loseWeight && muscleBuilding) {
      factor = 2.2; // Höherer Muskelschutz im Defizit
    }
    return (weightKg * factor).round().clamp(50, 350);
  }

  /// Gesamtes Protein aus den Whey-Shakes (Standard: 2x 25g = 50g)
  int get totalWheyProteinGrams => morningWheyProteinGrams + eveningWheyProteinGrams;

  NutritionProfile copyWith({
    double? weightKg,
    NutritionGoal? goal,
    bool? muscleBuilding,
    int? customDailyCalories,
    bool clearCustomCalories = false,
    int? morningWheyProteinGrams,
    int? eveningWheyProteinGrams,
  }) {
    return NutritionProfile(
      weightKg: weightKg ?? this.weightKg,
      goal: goal ?? this.goal,
      muscleBuilding: muscleBuilding ?? this.muscleBuilding,
      customDailyCalories: clearCustomCalories ? null : (customDailyCalories ?? this.customDailyCalories),
      morningWheyProteinGrams: morningWheyProteinGrams ?? this.morningWheyProteinGrams,
      eveningWheyProteinGrams: eveningWheyProteinGrams ?? this.eveningWheyProteinGrams,
    );
  }

  Map<String, dynamic> toJson() => {
    'weight_kg': weightKg,
    'goal': goal == NutritionGoal.loseWeight ? 'lose' : 'maintain',
    'muscle_building': muscleBuilding,
    'custom_daily_calories': customDailyCalories,
    'morning_whey_protein_grams': morningWheyProteinGrams,
    'evening_whey_protein_grams': eveningWheyProteinGrams,
  };

  factory NutritionProfile.fromJson(Map<String, dynamic> json) {
    return NutritionProfile(
      weightKg: (json['weight_kg'] as num?)?.toDouble() ?? 80.0,
      goal: (json['goal'] == 'lose') ? NutritionGoal.loseWeight : NutritionGoal.maintainWeight,
      muscleBuilding: (json['muscle_building'] as bool?) ?? true,
      customDailyCalories: (json['custom_daily_calories'] as num?)?.toInt(),
      morningWheyProteinGrams: (json['morning_whey_protein_grams'] as num?)?.toInt() ?? 25,
      eveningWheyProteinGrams: (json['evening_whey_protein_grams'] as num?)?.toInt() ?? 25,
    );
  }
}

/// Mahlzeit-Typ
enum MealType {
  breakfast, // Frühstück
  lunch,     // Mittagessen
  dinner,    // Abendessen
  snack,     // Shake / Snack
}

/// Einzelnes Gericht / Mahlzeit
class MealItem {
  final String id;
  final MealType type;
  final String title;
  final String description;
  final int calories;
  final int proteinGrams;
  final int carbsGrams;
  final int fatGrams;
  final int preparationTimeMinutes;
  final String difficulty;
  final List<String> ingredients;
  final List<String> preparationSteps;

  const MealItem({
    required this.id,
    required this.type,
    required this.title,
    this.description = '',
    required this.calories,
    required this.proteinGrams,
    this.carbsGrams = 0,
    this.fatGrams = 0,
    this.preparationTimeMinutes = 15,
    this.difficulty = 'Sehr einfach',
    this.ingredients = const [],
    this.preparationSteps = const [],
  });

  String get typeLabel {
    switch (type) {
      case MealType.breakfast:
        return 'Frühstück';
      case MealType.lunch:
        return 'Mittagessen';
      case MealType.dinner:
        return 'Abendessen';
      case MealType.snack:
        return 'Shake / Snack';
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'title': title,
    'description': description,
    'calories': calories,
    'protein_grams': proteinGrams,
    'carbs_grams': carbsGrams,
    'fat_grams': fatGrams,
    'preparation_time_minutes': preparationTimeMinutes,
    'difficulty': difficulty,
    'ingredients': ingredients,
    'preparation_steps': preparationSteps,
  };

  factory MealItem.fromJson(Map<String, dynamic> json) {
    MealType mType = MealType.lunch;
    final typeStr = (json['type'] ?? '').toString().toLowerCase();
    if (typeStr.contains('breakfast') || typeStr.contains('frühstück')) {
      mType = MealType.breakfast;
    } else if (typeStr.contains('lunch') || typeStr.contains('mittag')) {
      mType = MealType.lunch;
    } else if (typeStr.contains('dinner') || typeStr.contains('abend')) {
      mType = MealType.dinner;
    } else if (typeStr.contains('snack') || typeStr.contains('whey')) {
      mType = MealType.snack;
    }

    return MealItem(
      id: json['id']?.toString() ?? DateTime.now().microsecondsSinceEpoch.toString(),
      type: mType,
      title: json['title']?.toString() ?? 'Mahlzeit',
      description: json['description']?.toString() ?? '',
      calories: (json['calories'] as num?)?.toInt() ?? 0,
      proteinGrams: (json['protein_grams'] as num?)?.toInt() ?? 0,
      carbsGrams: (json['carbs_grams'] as num?)?.toInt() ?? 0,
      fatGrams: (json['fat_grams'] as num?)?.toInt() ?? 0,
      preparationTimeMinutes: (json['preparation_time_minutes'] as num?)?.toInt() ?? 15,
      difficulty: json['difficulty']?.toString() ?? 'Sehr einfach',
      ingredients: (json['ingredients'] as List?)?.map((e) => e.toString()).toList() ?? [],
      preparationSteps: (json['preparation_steps'] as List?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

/// Tagesplan mit 3 Hauptmahlzeiten + Whey
class DailyPlan {
  final String dayName;     // z.B. Montag, Dienstag
  final String dayCode;     // z.B. mon, tue
  final MealItem breakfast;
  final MealItem lunch;
  final MealItem dinner;
  final int morningWheyGrams;
  final int eveningWheyGrams;

  const DailyPlan({
    required this.dayName,
    required this.dayCode,
    required this.breakfast,
    required this.lunch,
    required this.dinner,
    this.morningWheyGrams = 25,
    this.eveningWheyGrams = 25,
  });

  /// Gesamtprotein inkl. Shakes
  int get totalProtein =>
      breakfast.proteinGrams +
      lunch.proteinGrams +
      dinner.proteinGrams +
      morningWheyGrams +
      eveningWheyGrams;

  /// Gesamtkalorien inkl. Shakes (ca. 105 kcal pro 25g Whey in Wasser)
  int get totalCalories {
    final wheyKcal = ((morningWheyGrams + eveningWheyGrams) * 4.2).round();
    return breakfast.calories + lunch.calories + dinner.calories + wheyKcal;
  }

  Map<String, dynamic> toJson() => {
    'day_name': dayName,
    'day_code': dayCode,
    'breakfast': breakfast.toJson(),
    'lunch': lunch.toJson(),
    'dinner': dinner.toJson(),
    'morning_whey_grams': morningWheyGrams,
    'evening_whey_grams': eveningWheyGrams,
  };

  factory DailyPlan.fromJson(Map<String, dynamic> json) {
    return DailyPlan(
      dayName: json['day_name']?.toString() ?? 'Tag',
      dayCode: json['day_code']?.toString() ?? 'day',
      breakfast: MealItem.fromJson(json['breakfast'] as Map<String, dynamic>? ?? {}),
      lunch: MealItem.fromJson(json['lunch'] as Map<String, dynamic>? ?? {}),
      dinner: MealItem.fromJson(json['dinner'] as Map<String, dynamic>? ?? {}),
      morningWheyGrams: (json['morning_whey_grams'] as num?)?.toInt() ?? 25,
      eveningWheyGrams: (json['evening_whey_grams'] as num?)?.toInt() ?? 25,
    );
  }
}

/// Wochenplan
class MealPlan {
  final String id;
  final String title;
  final DateTime createdAt;
  final List<DailyPlan> days;
  final String? userPrompt;

  const MealPlan({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.days,
    this.userPrompt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'created_at': createdAt.toIso8601String(),
    'days': days.map((d) => d.toJson()).toList(),
    'user_prompt': userPrompt,
  };

  factory MealPlan.fromJson(Map<String, dynamic> json) {
    final rawDays = (json['days'] as List?) ?? [];
    return MealPlan(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: json['title']?.toString() ?? 'Wochenplan',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      days: rawDays.map((d) => DailyPlan.fromJson(d as Map<String, dynamic>)).toList(),
      userPrompt: json['user_prompt']?.toString(),
    );
  }

  String encode() => jsonEncode(toJson());
  static MealPlan? decode(String raw) {
    try {
      final map = jsonDecode(raw);
      if (map is Map<String, dynamic>) {
        return MealPlan.fromJson(map);
      }
    } catch (_) {}
    return null;
  }
}
