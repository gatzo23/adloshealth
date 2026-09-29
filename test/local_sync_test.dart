import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:adlos_health/database_helper.dart';
import 'package:adlos_health/models/food_entry.dart';
import 'package:adlos_health/models/medication.dart';
import 'package:adlos_health/models/medication_log.dart';
import 'package:adlos_health/services/local_sync_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('LocalSyncService QR & Protocol Tests', () {
    test('startDesktopPairing generates valid JSON QR payload with required fields', () async {
      final syncService = LocalSyncService.instance;
      await syncService.init();

      final payload = await syncService.startDesktopPairing();
      expect(payload, isNotNull);

      final data = jsonDecode(payload!) as Map<String, dynamic>;
      expect(data['action'], equals('adlos_health_pair'));
      expect(data['desktop_id'], isNotNull);
      expect(data['desktop_name'], isNotNull);
      expect(data['port'], isPositive);
      expect(data['secret'], isNotNull);
      expect(data['ip'], isNotNull);
    });

    test('pairWithDesktopFromQr fails gracefully on invalid QR payload', () async {
      final syncService = LocalSyncService.instance;
      await syncService.init();

      final resultInvalidJson = await syncService.pairWithDesktopFromQr('not_json');
      expect(resultInvalidJson, isFalse);

      final resultWrongAction = await syncService.pairWithDesktopFromQr(jsonEncode({
        'action': 'other_action',
        'desktop_id': 'd1',
      }));
      expect(resultWrongAction, isFalse);
    });

    test('unpair clears paired device and resets status', () async {
      final syncService = LocalSyncService.instance;
      await syncService.init();

      await syncService.unpair();
      expect(syncService.isPaired, isFalse);
      expect(syncService.pairedName, isNull);
      expect(syncService.pairedIp, isNull);
      expect(syncService.statusNotifier.value, equals(SyncStatus.notPaired));
    });
  });

  group('DatabaseHelper Export and Import Tests', () {
    test('exportFullDatabaseJson exports food entries, medications, and logs correctly', () async {
      final db = DatabaseHelper.instance;

      final testFood = FoodEntry(
        id: 'sync_test_food_1',
        date: '2026-09-22',
        time: '14:00',
        mealType: 'lunch',
        title: 'Sync Test Mahlzeit',
        portion: '250g',
        calories: 320,
        protein: 30,
        carbs: 25,
        fat: 10,
        notes: 'Test notiz',
        isFavorite: true,
        created: '2026-09-22T14:00:00Z',
        updated: '2026-09-22T14:00:00Z',
      );
      await db.insertOrUpdateFoodEntry(testFood);

      final testMed = Medication(
        id: 'sync_test_med_1',
        name: 'Sync Aspirin',
        dosage: '100mg',
        timeCategory: 'morning',
        intervalHours: 24,
        notes: 'Nach dem Essen',
        isActive: 1,
        created: '2026-09-22T08:00:00Z',
        updated: '2026-09-22T08:00:00Z',
      );
      await db.insertOrUpdateMedication(testMed);

      final testLog = MedicationLog(
        id: 'sync_test_log_1',
        medicationId: 'sync_test_med_1',
        medicationName: 'Sync Aspirin',
        date: '2026-09-22',
        isTaken: 1,
        takenTime: '08:15',
        notes: '',
        created: '2026-09-22T08:15:00Z',
      );
      await db.insertOrUpdateMedicationLog(testLog);

      final exported = await db.exportFullDatabaseJson();
      expect(exported['source'], equals('adloshealth'));
      expect(exported['exported_at'], isNotNull);

      final foods = (exported['food_entries'] as List).cast<Map<String, dynamic>>();
      final meds = (exported['medications'] as List).cast<Map<String, dynamic>>();
      final logs = (exported['medication_logs'] as List).cast<Map<String, dynamic>>();

      expect(foods.any((f) => f['id'] == 'sync_test_food_1'), isTrue);
      expect(meds.any((m) => m['id'] == 'sync_test_med_1'), isTrue);
      expect(logs.any((l) => l['id'] == 'sync_test_log_1'), isTrue);

      // Verify favorite persisted in export
      final exportedFood = foods.firstWhere((f) => f['id'] == 'sync_test_food_1');
      expect(exportedFood['is_favorite'], equals(1));
    });

    test('importFullDatabaseJson successfully upserts data into database', () async {
      final db = DatabaseHelper.instance;

      final importData = {
        'source': 'adloshealth',
        'exported_at': DateTime.now().toIso8601String(),
        'food_entries': [
          {
            'id': 'imported_food_1',
            'date': '2026-09-22',
            'time': '19:00',
            'meal_type': 'dinner',
            'title': 'Importierter Lachs',
            'portion': '200g',
            'calories': 400.0,
            'protein': 35.0,
            'carbs': 0.0,
            'fat': 28.0,
            'notes': 'Mit Zitrone',
            'is_favorite': 1,
            'created': '2026-09-22T19:00:00Z',
            'updated': '2026-09-22T19:00:00Z',
          }
        ],
        'medications': [
          {
            'id': 'imported_med_1',
            'name': 'Importiertes Magnesium',
            'dosage': '400mg',
            'time_category': 'evening',
            'interval_hours': 0.0,
            'notes': '',
            'is_active': 1,
            'created': '2026-09-22T20:00:00Z',
            'updated': '2026-09-22T20:00:00Z',
          }
        ],
        'medication_logs': [
          {
            'id': 'imported_log_1',
            'medication_id': 'imported_med_1',
            'medication_name': 'Importiertes Magnesium',
            'date': '2026-09-22',
            'is_taken': 1,
            'taken_time': '20:05',
            'notes': '',
            'created': '2026-09-22T20:05:00Z',
          }
        ],
      };

      await db.importFullDatabaseJson(importData);

      final entries = await db.getFoodEntriesForDate('2026-09-22');
      expect(entries.any((e) => e.id == 'imported_food_1' && e.title == 'Importierter Lachs'), isTrue);
      final food = entries.firstWhere((e) => e.id == 'imported_food_1');
      expect(food.isFavorite, isTrue);

      final meds = await db.getActiveMedications();
      expect(meds.any((m) => m.id == 'imported_med_1' && m.name == 'Importiertes Magnesium'), isTrue);

      final logs = await db.getMedicationLogsForDate('2026-09-22');
      expect(logs.any((l) => l.id == 'imported_log_1' && l.medicationId == 'imported_med_1'), isTrue);
    });

    test('deletions are tracked and synchronized correctly in importFullDatabaseJson', () async {
      final db = DatabaseHelper.instance;

      // 1. Create a food entry to be deleted
      final foodToDelete = FoodEntry(
        id: 'food_to_delete_99',
        date: '2026-09-22',
        time: '12:00',
        mealType: 'lunch',
        title: 'Zu löschende Suppe',
        calories: 150,
        protein: 5,
        carbs: 20,
        fat: 5,
        created: '2026-09-22T12:00:00Z',
        updated: '2026-09-22T12:00:00Z',
      );
      await db.insertOrUpdateFoodEntry(foodToDelete);

      // Verify it exists
      var entries = await db.getFoodEntriesForDate('2026-09-22');
      expect(entries.any((e) => e.id == 'food_to_delete_99'), isTrue);

      // 2. Delete it on source device
      await db.deleteFoodEntry('food_to_delete_99');

      // Verify it's deleted locally
      entries = await db.getFoodEntriesForDate('2026-09-22');
      expect(entries.any((e) => e.id == 'food_to_delete_99'), isFalse);

      // 3. Verify export includes it in deleted_records
      final export = await db.exportFullDatabaseJson();
      final deletedRecords = (export['deleted_records'] as List).cast<Map<String, dynamic>>();
      expect(deletedRecords.any((d) => d['id'] == 'food_to_delete_99' && d['table_name'] == 'food_entries'), isTrue);

      // 4. Now simulate Desktop having this food and receiving sync with deletion
      final sqliteDb = await db.database;
      await sqliteDb.insert('food_entries', foodToDelete.toMap());
      entries = await db.getFoodEntriesForDate('2026-09-22');
      expect(entries.any((e) => e.id == 'food_to_delete_99'), isTrue);

      // Import the sync payload that contains deleted_records
      await db.importFullDatabaseJson(export);

      // Verify Desktop has now removed the deleted item!
      entries = await db.getFoodEntriesForDate('2026-09-22');
      expect(entries.any((e) => e.id == 'food_to_delete_99'), isFalse);
    });

    test('is_full_sync reconciles and deletes entries absent from source payload', () async {
      final db = DatabaseHelper.instance;

      // Insert an orphaned entry on Desktop
      final orphaned = FoodEntry(
        id: 'orphaned_food_on_desktop',
        date: '2026-09-22',
        time: '13:00',
        mealType: 'snack',
        title: 'Altes Mahlzeit auf Desktop',
        calories: 100,
        protein: 2,
        carbs: 10,
        fat: 1,
        created: '2026-09-22T13:00:00Z',
        updated: '2026-09-22T13:00:00Z',
      );
      final sqliteDb = await db.database;
      await sqliteDb.insert('food_entries', orphaned.toMap());

      var entries = await db.getFoodEntriesForDate('2026-09-22');
      expect(entries.any((e) => e.id == 'orphaned_food_on_desktop'), isTrue);

      // Import full sync payload that does NOT include orphaned_food_on_desktop
      final fullSyncPayload = {
        'source': 'adloshealth',
        'is_full_sync': true,
        'exported_at': DateTime.now().toIso8601String(),
        'food_entries': <Map<String, dynamic>>[],
        'medications': <Map<String, dynamic>>[],
        'medication_logs': <Map<String, dynamic>>[],
        'medication_reminders': <Map<String, dynamic>>[],
        'deleted_records': <Map<String, dynamic>>[],
      };

      await db.importFullDatabaseJson(fullSyncPayload);

      entries = await db.getFoodEntriesForDate('2026-09-22');
      expect(entries.any((e) => e.id == 'orphaned_food_on_desktop'), isFalse);
    });
  });
}
