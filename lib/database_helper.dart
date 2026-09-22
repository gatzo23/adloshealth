import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../models/food_entry.dart';
import '../models/medication.dart';
import '../models/medication_log.dart';
import '../models/medication_reminder.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  // Web fallback in-memory cache
  static final Map<String, FoodEntry> _webFoodEntries = {};
  static final Map<String, Medication> _webMedications = {};
  static final Map<String, MedicationLog> _webMedicationLogs = {};
  static final Map<String, MedicationReminder> _webMedicationReminders = {};
  static bool _webLoaded = false;

  DatabaseHelper._init();

  Future<void> _ensureWebLoaded() async {
    if (_webLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      
      final foodJson = prefs.getString('adlos_health_food_entries_web') ?? prefs.getString('superapp_food_entries_web');
      if (foodJson != null && foodJson.isNotEmpty) {
        final List list = jsonDecode(foodJson);
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final entry = FoodEntry.fromMap(item);
            _webFoodEntries[entry.id] = entry;
          }
        }
      }

      final medJson = prefs.getString('adlos_health_medications_web') ?? prefs.getString('superapp_medications_web');
      if (medJson != null && medJson.isNotEmpty) {
        final List list = jsonDecode(medJson);
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final med = Medication.fromMap(item);
            _webMedications[med.id] = med;
          }
        }
      }

      final logJson = prefs.getString('adlos_health_med_logs_web') ?? prefs.getString('superapp_med_logs_web');
      if (logJson != null && logJson.isNotEmpty) {
        final List list = jsonDecode(logJson);
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final log = MedicationLog.fromMap(item);
            _webMedicationLogs[log.id] = log;
          }
        }
      }

      final remJson = prefs.getString('adlos_health_reminders_web') ?? prefs.getString('superapp_reminders_web');
      if (remJson != null && remJson.isNotEmpty) {
        final List list = jsonDecode(remJson);
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final rem = MedicationReminder.fromMap(item);
            _webMedicationReminders[rem.id] = rem;
          }
        }
      }
    } catch (e) {
      debugPrint("Error loading web storage: $e");
    }
    _webLoaded = true;
  }

  Future<void> _saveWebState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final foodList = _webFoodEntries.values.map((e) => e.toMap()).toList();
      await prefs.setString('adlos_health_food_entries_web', jsonEncode(foodList));

      final medList = _webMedications.values.map((e) => e.toMap()).toList();
      await prefs.setString('adlos_health_medications_web', jsonEncode(medList));

      final logList = _webMedicationLogs.values.map((e) => e.toMap()).toList();
      await prefs.setString('adlos_health_med_logs_web', jsonEncode(logList));

      final remList = _webMedicationReminders.values.map((e) => e.toMap()).toList();
      await prefs.setString('adlos_health_reminders_web', jsonEncode(remList));
    } catch (e) {
      debugPrint("Error saving web storage: $e");
    }
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('adlos_health_local.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, filePath);
    final oldPath = p.join(dbPath, 'superapp_local.db');
    if (!kIsWeb && !File(path).existsSync() && File(oldPath).existsSync()) {
      try {
        File(oldPath).copySync(path);
      } catch (e) {
        debugPrint("Could not copy legacy db: $e");
      }
    }

    final db = await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
    );
    await _ensureSchemaUpgrades(db);
    return db;
  }

  Future<void> _ensureSchemaUpgrades(Database db) async {
    try {
      // 0. Check is_favorite column in food_entries
      final foodColumns = await db.rawQuery('PRAGMA table_info(food_entries)');
      final hasFavorite = foodColumns.any((col) => col['name'] == 'is_favorite');
      if (!hasFavorite) {
        await db.execute('ALTER TABLE food_entries ADD COLUMN is_favorite INTEGER NOT NULL DEFAULT 0;');
        await db.execute('CREATE INDEX IF NOT EXISTS idx_food_favorite ON food_entries (is_favorite);');
      }

      // 1. Check interval_hours column in medications
      final medColumns = await db.rawQuery('PRAGMA table_info(medications)');
      final hasInterval = medColumns.any((col) => col['name'] == 'interval_hours');
      if (!hasInterval) {
        await db.execute('ALTER TABLE medications ADD COLUMN interval_hours REAL DEFAULT 0;');
      }

      // 2. Ensure medication_reminders table exists
      await db.execute('''
        CREATE TABLE IF NOT EXISTS medication_reminders (
          id TEXT PRIMARY KEY,
          medication_id TEXT NOT NULL,
          medication_name TEXT NOT NULL,
          dosage TEXT,
          interval_hours REAL NOT NULL DEFAULT 0,
          taken_at TEXT NOT NULL,
          scheduled_for TEXT NOT NULL,
          is_sent INTEGER NOT NULL DEFAULT 0,
          created TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_med_rem_scheduled ON medication_reminders (is_sent, scheduled_for);
      ''');
    } catch (e) {
      debugPrint("DB upgrade warning: $e");
    }
  }

  Future<void> _createDB(Database db, int version) async {
    // 1. Food Entries Table
    await db.execute('''
      CREATE TABLE food_entries (
        id TEXT PRIMARY KEY,
        date TEXT NOT NULL,
        time TEXT NOT NULL,
        meal_type TEXT NOT NULL,
        title TEXT NOT NULL,
        calories REAL NOT NULL DEFAULT 0,
        protein REAL NOT NULL DEFAULT 0,
        carbs REAL NOT NULL DEFAULT 0,
        fat REAL NOT NULL DEFAULT 0,
        portion TEXT,
        notes TEXT,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        created TEXT NOT NULL,
        updated TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_food_date ON food_entries (date, time);
    ''');
    await db.execute('''
      CREATE INDEX idx_food_favorite ON food_entries (is_favorite);
    ''');

    // 2. Medications Table
    await db.execute('''
      CREATE TABLE medications (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        dosage TEXT,
        time_category TEXT NOT NULL,
        scheduled_time TEXT,
        notes TEXT,
        interval_hours REAL NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        created TEXT NOT NULL,
        updated TEXT NOT NULL
      )
    ''');

    // 3. Medication Logs Table
    await db.execute('''
      CREATE TABLE medication_logs (
        id TEXT PRIMARY KEY,
        medication_id TEXT NOT NULL,
        medication_name TEXT NOT NULL,
        dosage TEXT,
        date TEXT NOT NULL,
        taken_time TEXT NOT NULL,
        is_taken INTEGER NOT NULL DEFAULT 1,
        notes TEXT,
        created TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_med_log_date ON medication_logs (date, medication_id);
    ''');

    // 4. Medication Reminders Table
    await db.execute('''
      CREATE TABLE medication_reminders (
        id TEXT PRIMARY KEY,
        medication_id TEXT NOT NULL,
        medication_name TEXT NOT NULL,
        dosage TEXT,
        interval_hours REAL NOT NULL DEFAULT 0,
        taken_at TEXT NOT NULL,
        scheduled_for TEXT NOT NULL,
        is_sent INTEGER NOT NULL DEFAULT 0,
        created TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_med_rem_scheduled ON medication_reminders (is_sent, scheduled_for);
    ''');
  }

  // ==================== FOOD ENTRIES CRUD ====================

  Future<void> insertOrUpdateFoodEntry(FoodEntry entry) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webFoodEntries[entry.id] = entry;
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.insert(
      'food_entries',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<FoodEntry>> getFoodEntriesForDate(String date) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final list = _webFoodEntries.values.where((e) => e.date == date).toList();
      list.sort((a, b) => a.time.compareTo(b.time));
      return list;
    }
    final db = await instance.database;
    final maps = await db.query(
      'food_entries',
      where: 'date = ?',
      whereArgs: [date],
      orderBy: 'time ASC, created ASC',
    );
    return maps.map((e) => FoodEntry.fromMap(e)).toList();
  }

  Future<List<FoodEntry>> getAllFoodEntries({int limit = 500}) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final list = _webFoodEntries.values.toList();
      list.sort((a, b) => b.date.compareTo(a.date));
      return list.take(limit).toList();
    }
    final db = await instance.database;
    final maps = await db.query(
      'food_entries',
      orderBy: 'date DESC, time DESC',
      limit: limit,
    );
    return maps.map((e) => FoodEntry.fromMap(e)).toList();
  }

  Future<void> deleteFoodEntry(String id) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webFoodEntries.remove(id);
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.delete('food_entries', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> toggleFoodEntryFavorite(String id, bool isFavorite) async {
    final now = DateTime.now().toIso8601String();
    if (kIsWeb) {
      await _ensureWebLoaded();
      if (_webFoodEntries.containsKey(id)) {
        final current = _webFoodEntries[id]!;
        _webFoodEntries[id] = current.copyWith(
          isFavorite: isFavorite,
          updated: now,
        );
        await _saveWebState();
      }
      return;
    }
    final db = await instance.database;
    await db.update(
      'food_entries',
      {
        'is_favorite': isFavorite ? 1 : 0,
        'updated': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<FoodEntry>> getFavoriteFoodEntries() async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final favs = _webFoodEntries.values.where((e) => e.isFavorite).toList();
      favs.sort((a, b) => b.updated.compareTo(a.updated));
      final Map<String, FoodEntry> unique = {};
      for (final item in favs) {
        final key = item.title.trim().toLowerCase();
        if (!unique.containsKey(key)) {
          unique[key] = item;
        }
      }
      return unique.values.toList();
    }
    final db = await instance.database;
    final maps = await db.query(
      'food_entries',
      where: 'is_favorite = 1',
      orderBy: 'updated DESC, created DESC',
    );
    final Map<String, FoodEntry> unique = {};
    for (final m in maps) {
      final item = FoodEntry.fromMap(m);
      final key = item.title.trim().toLowerCase();
      if (!unique.containsKey(key)) {
        unique[key] = item;
      }
    }
    return unique.values.toList();
  }

  // ==================== MEDICATIONS CRUD ====================

  Future<void> insertOrUpdateMedication(Medication med) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedications[med.id] = med;
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.insert(
      'medications',
      med.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Medication>> getActiveMedications() async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final list = _webMedications.values.where((m) => m.isActive == 1).toList();
      list.sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
      return list;
    }
    final db = await instance.database;
    final maps = await db.query(
      'medications',
      where: 'is_active = 1',
      orderBy: 'scheduled_time ASC, name ASC',
    );
    return maps.map((e) => Medication.fromMap(e)).toList();
  }

  Future<List<Medication>> getAllMedications() async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final list = _webMedications.values.toList();
      list.sort((a, b) => a.name.compareTo(b.name));
      return list;
    }
    final db = await instance.database;
    final maps = await db.query(
      'medications',
      orderBy: 'is_active DESC, name ASC',
    );
    return maps.map((e) => Medication.fromMap(e)).toList();
  }

  Future<void> deleteMedication(String id) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedications.remove(id);
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.delete('medications', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== MEDICATION LOGS CRUD ====================

  Future<void> insertOrUpdateMedicationLog(MedicationLog log) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedicationLogs[log.id] = log;
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.insert(
      'medication_logs',
      log.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<MedicationLog>> getMedicationLogsForDate(String date) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      return _webMedicationLogs.values.where((l) => l.date == date).toList();
    }
    final db = await instance.database;
    final maps = await db.query(
      'medication_logs',
      where: 'date = ?',
      whereArgs: [date],
    );
    return maps.map((e) => MedicationLog.fromMap(e)).toList();
  }

  Future<void> toggleMedicationTaken(Medication med, String date, bool isTaken) async {
    final logId = '${med.id}_$date';
    if (isTaken) {
      final now = DateTime.now();
      final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final log = MedicationLog(
        id: logId,
        medicationId: med.id,
        medicationName: med.name,
        dosage: med.dosage,
        date: date,
        takenTime: timeStr,
        isTaken: 1,
        created: now.toIso8601String(),
      );
      await insertOrUpdateMedicationLog(log);
    } else {
      if (kIsWeb) {
        await _ensureWebLoaded();
        _webMedicationLogs.remove(logId);
        await _saveWebState();
        return;
      }
      final db = await instance.database;
      await db.delete('medication_logs', where: 'id = ?', whereArgs: [logId]);
    }
  }

  Future<void> deleteMedicationLog(String id) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedicationLogs.remove(id);
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.delete('medication_logs', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== MEDICATION REMINDERS CRUD ====================

  Future<void> insertOrUpdateReminder(MedicationReminder reminder) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedicationReminders[reminder.id] = reminder;
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.insert(
      'medication_reminders',
      reminder.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<MedicationReminder>> getPendingReminders() async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final list = _webMedicationReminders.values.where((r) => r.isSent == 0).toList();
      list.sort((a, b) => a.scheduledFor.compareTo(b.scheduledFor));
      return list;
    }
    final db = await instance.database;
    final maps = await db.query(
      'medication_reminders',
      where: 'is_sent = 0',
      orderBy: 'scheduled_for ASC',
    );
    return maps.map((e) => MedicationReminder.fromMap(e)).toList();
  }

  Future<void> markReminderSent(String id) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final existing = _webMedicationReminders[id];
      if (existing != null) {
        _webMedicationReminders[id] = existing.copyWith(isSent: 1);
        await _saveWebState();
      }
      return;
    }
    final db = await instance.database;
    await db.update(
      'medication_reminders',
      {'is_sent': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<MedicationReminder?> getLatestActiveReminderForMed(String medicationId) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final list = _webMedicationReminders.values
          .where((r) => r.medicationId == medicationId && r.isSent == 0)
          .toList();
      if (list.isEmpty) return null;
      list.sort((a, b) => b.scheduledFor.compareTo(a.scheduledFor));
      return list.first;
    }
    final db = await instance.database;
    final maps = await db.query(
      'medication_reminders',
      where: 'medication_id = ? AND is_sent = 0',
      whereArgs: [medicationId],
      orderBy: 'scheduled_for DESC',
      limit: 1,
    );
    if (maps.isEmpty) return null;
    return MedicationReminder.fromMap(maps.first);
  }

  Future<List<MedicationReminder>> getAllReminders({int limit = 50}) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final list = _webMedicationReminders.values.toList();
      list.sort((a, b) => b.scheduledFor.compareTo(a.scheduledFor));
      return list.take(limit).toList();
    }
    final db = await instance.database;
    final maps = await db.query(
      'medication_reminders',
      orderBy: 'scheduled_for DESC',
      limit: limit,
    );
    return maps.map((e) => MedicationReminder.fromMap(e)).toList();
  }

  Future<void> deleteReminder(String id) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedicationReminders.remove(id);
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.delete('medication_reminders', where: 'id = ?', whereArgs: [id]);
  }
}
