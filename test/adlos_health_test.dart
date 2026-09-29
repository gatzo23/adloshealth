import 'package:flutter_test/flutter_test.dart';
import 'package:adlos_health/models/food_entry.dart';
import 'package:adlos_health/models/medication.dart';
import 'package:adlos_health/models/medication_log.dart';
import 'package:adlos_health/services/food_database_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Adlos Health Models & Food Search Test', () {
    test('FoodEntry serialization and copyWith', () {
      final entry = FoodEntry(
        id: '123',
        date: '2026-08-25',
        time: '12:30',
        mealType: 'lunch',
        title: 'Hähnchen mit Reis',
        calories: 550,
        protein: 45,
        carbs: 60,
        fat: 10,
        portion: '1 Portion',
        notes: 'Lecker',
        created: '2026-08-25T12:30:00Z',
        updated: '2026-08-25T12:30:00Z',
      );

      final map = entry.toMap();
      expect(map['title'], 'Hähnchen mit Reis');
      expect(map['calories'], 550.0);
      expect(map['is_favorite'], 0);

      final fromMap = FoodEntry.fromMap(map);
      expect(fromMap.title, 'Hähnchen mit Reis');
      expect(fromMap.protein, 45.0);
      expect(fromMap.isFavorite, false);

      final updated = entry.copyWith(calories: 600, isFavorite: true);
      expect(updated.calories, 600.0);
      expect(updated.title, 'Hähnchen mit Reis');
      expect(updated.isFavorite, true);

      final favMap = updated.toMap();
      expect(favMap['is_favorite'], 1);
      final fromFavMap = FoodEntry.fromMap(favMap);
      expect(fromFavMap.isFavorite, true);
    });

    test('FoodEntry handles boolean and numeric is_favorite values correctly', () {
      final fromBool = FoodEntry.fromMap({'id': '1', 'title': 'Apfel', 'is_favorite': true});
      expect(fromBool.isFavorite, true);

      final fromInt = FoodEntry.fromMap({'id': '2', 'title': 'Banane', 'is_favorite': 1});
      expect(fromInt.isFavorite, true);

      final fromZero = FoodEntry.fromMap({'id': '3', 'title': 'Brot', 'is_favorite': 0});
      expect(fromZero.isFavorite, false);

      final fromNull = FoodEntry.fromMap({'id': '4', 'title': 'Wasser'});
      expect(fromNull.isFavorite, false);
    });

    test('Medication serialization and copyWith', () {
      final med = Medication(
        id: 'med_1',
        name: 'L-Thyroxin',
        dosage: '50 µg',
        timeCategory: 'morning',
        scheduledTime: '08:00',
        notes: 'Nüchtern',
        isActive: 1,
        created: '2026-08-25T08:00:00Z',
        updated: '2026-08-25T08:00:00Z',
      );

      final map = med.toMap();
      expect(map['name'], 'L-Thyroxin');
      expect(map['dosage'], '50 µg');

      final fromMap = Medication.fromMap(map);
      expect(fromMap.name, 'L-Thyroxin');
      expect(fromMap.timeCategory, 'morning');

      final updated = med.copyWith(dosage: '75 µg');
      expect(updated.dosage, '75 µg');
      expect(updated.name, 'L-Thyroxin');
    });

    test('MedicationLog serialization', () {
      final log = MedicationLog(
        id: 'med_1_2026-08-25',
        medicationId: 'med_1',
        medicationName: 'L-Thyroxin',
        dosage: '50 µg',
        date: '2026-08-25',
        takenTime: '08:15',
        isTaken: 1,
        created: '2026-08-25T08:15:00Z',
      );

      final map = log.toMap();
      expect(map['medication_name'], 'L-Thyroxin');
      expect(map['taken_time'], '08:15');

      final fromMap = MedicationLog.fromMap(map);
      expect(fromMap.isTaken, 1);
      expect(fromMap.date, '2026-08-25');
    });

    test('Food search for Spaghetti Bolognese returns results with macros', () async {
      final results = await FoodDatabaseService.searchProducts('Spaghetti Bolognese');
      expect(results.isNotEmpty, true);
      final match = results.firstWhere((r) => r.name.toLowerCase().contains('bolognese'));
      expect(match.caloriesPer100g, greaterThan(50));
      expect(match.proteinPer100g, greaterThan(0));
    });

    test('FoodEntry.isAiEstimated returns true when notes indicate AI estimation', () {
      final normal = FoodEntry(
        id: '1',
        date: '2026-09-28',
        time: '08:00',
        mealType: 'breakfast',
        title: 'Brot mit Butter',
        notes: 'Selbst geschmiert',
        created: '',
        updated: '',
      );
      expect(normal.isAiEstimated, false);

      final aiText = FoodEntry(
        id: '2',
        date: '2026-09-28',
        time: '08:00',
        mealType: 'breakfast',
        title: 'Drei Leberwurstbrote',
        notes: '✨ KI-Schätzung: 3 Brote mit Leberwurst',
        created: '',
        updated: '',
      );
      expect(aiText.isAiEstimated, true);

      final aiPhoto = FoodEntry(
        id: '3',
        date: '2026-09-28',
        time: '12:00',
        mealType: 'lunch',
        title: 'Pasta',
        notes: '✨ KI-Schätzung (Foto): Teller Pasta',
        created: '',
        updated: '',
      );
      expect(aiPhoto.isAiEstimated, true);
    });
  });
}
