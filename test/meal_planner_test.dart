import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:adlos_health/models/meal_plan.dart';
import 'package:adlos_health/services/meal_ai_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('MealPlanner Model & Nutrition Calculation Tests', () {
    test('NutritionProfile calculates target calories and protein accurately', () {
      // 80 kg, Abnehmen, Muskelaufbau ja
      const profile = NutritionProfile(
        weightKg: 80.0,
        goal: NutritionGoal.loseWeight,
        muscleBuilding: true,
      );

      // base = 80 * 31 = 2480. Defizit = -450 -> 2030 kcal
      expect(profile.calculatedCalories, 2030);
      expect(profile.targetCalories, 2030);
      // Im Defizit mit Muskelaufbau = 2.2g/kg * 80 = 176g Protein
      expect(profile.targetProteinGrams, 176);
      // 2x 25g Whey = 50g Whey Protein
      expect(profile.totalWheyProteinGrams, 50);
    });

    test('NutritionProfile with custom calories overrides default calculation', () {
      const profile = NutritionProfile(
        weightKg: 75.0,
        goal: NutritionGoal.maintainWeight,
        muscleBuilding: false,
        customDailyCalories: 2150,
      );

      expect(profile.targetCalories, 2150);
      // Normal = 1.3g/kg * 75 = 98g
      expect(profile.targetProteinGrams, 98);
      expect(profile.totalWheyProteinGrams, 50);
    });

    test('MealPlan and MealItem serialization test', () {
      const meal = MealItem(
        id: 'meal_1',
        type: MealType.breakfast,
        title: 'Haferflocken mit Beeren',
        calories: 420,
        proteinGrams: 18,
        carbsGrams: 65,
        fatGrams: 8,
        ingredients: ['80g Haferflocken', '150ml Mandelmilch', '50g Beeren'],
        preparationSteps: ['Haferflocken mit Milch aufkochen', 'Beeren dazugeben'],
        preparationTimeMinutes: 10,
      );

      final map = meal.toJson();
      final fromJson = MealItem.fromJson(map);
      expect(fromJson.title, 'Haferflocken mit Beeren');
      expect(fromJson.ingredients.length, 3);
      expect(fromJson.preparationSteps.length, 2);
      expect(fromJson.preparationTimeMinutes, 10);

      const day = DailyPlan(
        dayName: 'Montag',
        dayCode: 'mon',
        breakfast: meal,
        lunch: MealItem(
          id: 'meal_2',
          type: MealType.lunch,
          title: 'Hähnchen-Reis-Pfanne',
          calories: 550,
          proteinGrams: 45,
        ),
        dinner: MealItem(
          id: 'meal_3',
          type: MealType.dinner,
          title: 'Thunfischsalat',
          calories: 380,
          proteinGrams: 35,
        ),
        morningWheyGrams: 25,
        eveningWheyGrams: 25,
      );

      expect(day.totalProtein, 18 + 45 + 35 + 25 + 25);

      final plan = MealPlan(
        id: 'plan_1',
        title: 'Test Wochenplan',
        createdAt: DateTime(2026, 9, 13),
        days: const [day],
      );

      final encoded = plan.encode();
      final decoded = MealPlan.decode(encoded);
      expect(decoded, isNotNull);
      expect(decoded!.id, 'plan_1');
      expect(decoded.days.length, 1);
      expect(decoded.days.first.dayName, 'Montag');
      expect(decoded.days.first.breakfast.title, 'Haferflocken mit Beeren');
    });

    test('MealAiService fallback plan generation contains 7 days and correct whey entries', () async {
      const profile = NutritionProfile(
        weightKg: 85.0,
        goal: NutritionGoal.loseWeight,
        muscleBuilding: true,
      );

      final plan = await MealAiService.generateMealPlan(
        profile: profile,
        userPrompt: 'Test Prompt ohne echte KI-Verbindung',
      );

      expect(plan.days.length, 7);
      for (final day in plan.days) {
        expect(day.breakfast.title.isNotEmpty, true);
        expect(day.lunch.title.isNotEmpty, true);
        expect(day.dinner.title.isNotEmpty, true);
        expect(day.morningWheyGrams, 25);
        expect(day.eveningWheyGrams, 25);
        expect(day.breakfast.preparationSteps.isNotEmpty, true);
      }
    });
  });
}
