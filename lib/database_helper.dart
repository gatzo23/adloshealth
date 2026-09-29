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
  static final Map<String, Map<String, dynamic>> _webSyncDeletions = {};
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

      final delJson = prefs.getString('adlos_health_sync_deletions_web');
      if (delJson != null && delJson.isNotEmpty) {
        final List list = jsonDecode(delJson);
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            final key = '${item['table_name']}_${item['id']}';
            _webSyncDeletions[key] = item;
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

      final delList = _webSyncDeletions.values.toList();
      await prefs.setString('adlos_health_sync_deletions_web', jsonEncode(delList));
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

      // 3. Ensure sync_deletions table exists for synchronization of deletions
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_deletions (
          id TEXT NOT NULL,
          table_name TEXT NOT NULL,
          deleted_at TEXT NOT NULL,
          PRIMARY KEY (id, table_name)
        )
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_sync_deletions_at ON sync_deletions (deleted_at);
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

    // 5. Sync Deletions Table
    await db.execute('''
      CREATE TABLE sync_deletions (
        id TEXT NOT NULL,
        table_name TEXT NOT NULL,
        deleted_at TEXT NOT NULL,
        PRIMARY KEY (id, table_name)
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_sync_deletions_at ON sync_deletions (deleted_at);
    ''');
  }

  // ==================== FOOD ENTRIES CRUD ====================

  Future<void> insertOrUpdateFoodEntry(FoodEntry entry) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webFoodEntries[entry.id] = entry;
      _webSyncDeletions.remove('food_entries_${entry.id}');
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.insert(
      'food_entries',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.delete('sync_deletions', where: 'id = ? AND table_name = ?', whereArgs: [entry.id, 'food_entries']);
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
    final now = DateTime.now().toIso8601String();
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webFoodEntries.remove(id);
      _webSyncDeletions['food_entries_$id'] = {'id': id, 'table_name': 'food_entries', 'deleted_at': now};
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.delete('food_entries', where: 'id = ?', whereArgs: [id]);
    await db.insert(
      'sync_deletions',
      {'id': id, 'table_name': 'food_entries', 'deleted_at': now},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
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
      _webSyncDeletions.remove('medications_${med.id}');
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.insert(
      'medications',
      med.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.delete('sync_deletions', where: 'id = ? AND table_name = ?', whereArgs: [med.id, 'medications']);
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
    final now = DateTime.now().toIso8601String();
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedications.remove(id);
      _webSyncDeletions['medications_$id'] = {'id': id, 'table_name': 'medications', 'deleted_at': now};
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.delete('medications', where: 'id = ?', whereArgs: [id]);
    await db.insert(
      'sync_deletions',
      {'id': id, 'table_name': 'medications', 'deleted_at': now},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ==================== MEDICATION LOGS CRUD ====================

  Future<void> insertOrUpdateMedicationLog(MedicationLog log) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedicationLogs[log.id] = log;
      _webSyncDeletions.remove('medication_logs_${log.id}');
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.insert(
      'medication_logs',
      log.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.delete('sync_deletions', where: 'id = ? AND table_name = ?', whereArgs: [log.id, 'medication_logs']);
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
      final now = DateTime.now().toIso8601String();
      if (kIsWeb) {
        await _ensureWebLoaded();
        _webMedicationLogs.remove(logId);
        _webSyncDeletions['medication_logs_$logId'] = {'id': logId, 'table_name': 'medication_logs', 'deleted_at': now};
        await _saveWebState();
        return;
      }
      final db = await instance.database;
      await db.delete('medication_logs', where: 'id = ?', whereArgs: [logId]);
      await db.insert(
        'sync_deletions',
        {'id': logId, 'table_name': 'medication_logs', 'deleted_at': now},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<void> deleteMedicationLog(String id) async {
    final now = DateTime.now().toIso8601String();
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedicationLogs.remove(id);
      _webSyncDeletions['medication_logs_$id'] = {'id': id, 'table_name': 'medication_logs', 'deleted_at': now};
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.delete('medication_logs', where: 'id = ?', whereArgs: [id]);
    await db.insert(
      'sync_deletions',
      {'id': id, 'table_name': 'medication_logs', 'deleted_at': now},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ==================== MEDICATION REMINDERS CRUD ====================

  Future<void> insertOrUpdateReminder(MedicationReminder reminder) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedicationReminders[reminder.id] = reminder;
      _webSyncDeletions.remove('medication_reminders_${reminder.id}');
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.insert(
      'medication_reminders',
      reminder.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.delete('sync_deletions', where: 'id = ? AND table_name = ?', whereArgs: [reminder.id, 'medication_reminders']);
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
    final now = DateTime.now().toIso8601String();
    if (kIsWeb) {
      await _ensureWebLoaded();
      _webMedicationReminders.remove(id);
      _webSyncDeletions['medication_reminders_$id'] = {'id': id, 'table_name': 'medication_reminders', 'deleted_at': now};
      await _saveWebState();
      return;
    }
    final db = await instance.database;
    await db.delete('medication_reminders', where: 'id = ?', whereArgs: [id]);
    await db.insert(
      'sync_deletions',
      {'id': id, 'table_name': 'medication_reminders', 'deleted_at': now},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ==================== FULL DATABASE EXPORT & IMPORT (LOCAL SYNC) ====================

  Future<Map<String, dynamic>> exportFullDatabaseJson({String? since}) async {
    final prefs = await SharedPreferences.getInstance();
    final profileJson = prefs.getString('adlos_nutrition_profile');
    final activePlanJson = prefs.getString('adlos_active_meal_plan');

    if (kIsWeb) {
      await _ensureWebLoaded();
      final delList = _webSyncDeletions.values.where((d) {
        if (since == null) return true;
        final delAt = d['deleted_at']?.toString() ?? '';
        return delAt.compareTo(since) > 0;
      }).toList();

      return {
        'version': 1,
        'source': 'adloshealth',
        'is_full_sync': since == null,
        'exported_at': DateTime.now().toIso8601String(),
        'food_entries': _webFoodEntries.values.map((e) => e.toMap()).toList(),
        'medications': _webMedications.values.map((m) => m.toMap()).toList(),
        'medication_logs': _webMedicationLogs.values.map((l) => l.toMap()).toList(),
        'medication_reminders': _webMedicationReminders.values.map((r) => r.toMap()).toList(),
        'deleted_records': delList,
        'nutrition_profile': profileJson,
        'active_meal_plan': activePlanJson,
      };
    }

    final db = await instance.database;
    final foodMaps = await db.query(
      'food_entries',
      where: since != null ? 'updated > ?' : null,
      whereArgs: since != null ? [since] : null,
    );
    final medMaps = await db.query(
      'medications',
      where: since != null ? 'updated > ?' : null,
      whereArgs: since != null ? [since] : null,
    );
    final logMaps = await db.query(
      'medication_logs',
      where: since != null ? 'created > ?' : null,
      whereArgs: since != null ? [since] : null,
    );
    final remMaps = await db.query(
      'medication_reminders',
      where: since != null ? 'created > ?' : null,
      whereArgs: since != null ? [since] : null,
    );
    final delMaps = await db.query(
      'sync_deletions',
      where: since != null ? 'deleted_at > ?' : null,
      whereArgs: since != null ? [since] : null,
    );

    return {
      'version': 1,
      'source': 'adloshealth',
      'is_full_sync': since == null,
      'exported_at': DateTime.now().toIso8601String(),
      'food_entries': foodMaps,
      'medications': medMaps,
      'medication_logs': logMaps,
      'medication_reminders': remMaps,
      'deleted_records': delMaps,
      'nutrition_profile': profileJson,
      'active_meal_plan': activePlanJson,
    };
  }

  Future<int> importFullDatabaseJson(Map<String, dynamic> data) async {
    int count = 0;
    final prefs = await SharedPreferences.getInstance();

    if (data['nutrition_profile'] != null) {
      await prefs.setString('adlos_nutrition_profile', data['nutrition_profile'].toString());
    }
    if (data['active_meal_plan'] != null) {
      await prefs.setString('adlos_active_meal_plan', data['active_meal_plan'].toString());
    }

    if (kIsWeb) {
      await _ensureWebLoaded();
      final deleted = data['deleted_records'] as List? ?? [];
      for (final item in deleted) {
        if (item is Map<String, dynamic>) {
          final id = item['id']?.toString();
          final table = item['table_name']?.toString();
          if (id != null) {
            if (table == 'food_entries' && _webFoodEntries.remove(id) != null) count++;
            if (table == 'medications' && _webMedications.remove(id) != null) count++;
            if (table == 'medication_logs' && _webMedicationLogs.remove(id) != null) count++;
            if (table == 'medication_reminders' && _webMedicationReminders.remove(id) != null) count++;
          }
        }
      }

      final foods = data['food_entries'] as List? ?? [];
      if (data['is_full_sync'] == true) {
        final incomingFoodIds = foods.whereType<Map<String, dynamic>>().map((e) => e['id']?.toString()).toSet();
        final toRemove = _webFoodEntries.keys.where((k) => !incomingFoodIds.contains(k)).toList();
        for (final k in toRemove) {
          _webFoodEntries.remove(k);
          count++;
        }
      }
      for (final item in foods) {
        if (item is Map<String, dynamic>) {
          final entry = FoodEntry.fromMap(item);
          _webFoodEntries[entry.id] = entry;
          count++;
        }
      }

      final meds = data['medications'] as List? ?? [];
      if (data['is_full_sync'] == true) {
        final incomingMedIds = meds.whereType<Map<String, dynamic>>().map((e) => e['id']?.toString()).toSet();
        final toRemove = _webMedications.keys.where((k) => !incomingMedIds.contains(k)).toList();
        for (final k in toRemove) {
          _webMedications.remove(k);
          count++;
        }
      }
      for (final item in meds) {
        if (item is Map<String, dynamic>) {
          final med = Medication.fromMap(item);
          _webMedications[med.id] = med;
          count++;
        }
      }

      final logs = data['medication_logs'] as List? ?? [];
      if (data['is_full_sync'] == true) {
        final incomingLogIds = logs.whereType<Map<String, dynamic>>().map((e) => e['id']?.toString()).toSet();
        final toRemove = _webMedicationLogs.keys.where((k) => !incomingLogIds.contains(k)).toList();
        for (final k in toRemove) {
          _webMedicationLogs.remove(k);
          count++;
        }
      }
      for (final item in logs) {
        if (item is Map<String, dynamic>) {
          final log = MedicationLog.fromMap(item);
          _webMedicationLogs[log.id] = log;
          count++;
        }
      }

      final rems = data['medication_reminders'] as List? ?? [];
      if (data['is_full_sync'] == true) {
        final incomingRemIds = rems.whereType<Map<String, dynamic>>().map((e) => e['id']?.toString()).toSet();
        final toRemove = _webMedicationReminders.keys.where((k) => !incomingRemIds.contains(k)).toList();
        for (final k in toRemove) {
          _webMedicationReminders.remove(k);
          count++;
        }
      }
      for (final item in rems) {
        if (item is Map<String, dynamic>) {
          final rem = MedicationReminder.fromMap(item);
          _webMedicationReminders[rem.id] = rem;
          count++;
        }
      }

      await _saveWebState();
      await prefs.setString('adlos_last_synced_at', DateTime.now().toIso8601String());
      return count;
    }

    final db = await instance.database;
    await db.transaction((txn) async {
      // 1. Process deleted records (tombstones)
      final deleted = data['deleted_records'] as List? ?? [];
      for (final item in deleted) {
        if (item is Map<String, dynamic>) {
          final id = item['id']?.toString();
          final table = item['table_name']?.toString();
          if (id != null && table != null) {
            if (const ['food_entries', 'medications', 'medication_logs', 'medication_reminders'].contains(table)) {
              final delCount = await txn.delete(table, where: 'id = ?', whereArgs: [id]);
              if (delCount > 0) count += delCount;
            }
          }
        }
      }

      final foods = data['food_entries'] as List? ?? [];
      final meds = data['medications'] as List? ?? [];
      final logs = data['medication_logs'] as List? ?? [];
      final rems = data['medication_reminders'] as List? ?? [];

      // 2. Full Sync Reconciliation (delete records on Desktop that are no longer on Smartphone)
      if (data['is_full_sync'] == true) {
        // Food Entries
        final incomingFoodIds = foods.whereType<Map<String, dynamic>>().map((e) => e['id']?.toString()).whereType<String>().toSet();
        final existingFoods = await txn.query('food_entries', columns: ['id']);
        for (final row in existingFoods) {
          final id = row['id']?.toString();
          if (id != null && !incomingFoodIds.contains(id)) {
            final del = await txn.delete('food_entries', where: 'id = ?', whereArgs: [id]);
            if (del > 0) count += del;
          }
        }

        // Medications
        final incomingMedIds = meds.whereType<Map<String, dynamic>>().map((e) => e['id']?.toString()).whereType<String>().toSet();
        final existingMeds = await txn.query('medications', columns: ['id']);
        for (final row in existingMeds) {
          final id = row['id']?.toString();
          if (id != null && !incomingMedIds.contains(id)) {
            final del = await txn.delete('medications', where: 'id = ?', whereArgs: [id]);
            if (del > 0) count += del;
          }
        }

        // Medication Logs
        final incomingLogIds = logs.whereType<Map<String, dynamic>>().map((e) => e['id']?.toString()).whereType<String>().toSet();
        final existingLogs = await txn.query('medication_logs', columns: ['id']);
        for (final row in existingLogs) {
          final id = row['id']?.toString();
          if (id != null && !incomingLogIds.contains(id)) {
            final del = await txn.delete('medication_logs', where: 'id = ?', whereArgs: [id]);
            if (del > 0) count += del;
          }
        }

        // Medication Reminders
        final incomingRemIds = rems.whereType<Map<String, dynamic>>().map((e) => e['id']?.toString()).whereType<String>().toSet();
        final existingRems = await txn.query('medication_reminders', columns: ['id']);
        for (final row in existingRems) {
          final id = row['id']?.toString();
          if (id != null && !incomingRemIds.contains(id)) {
            final del = await txn.delete('medication_reminders', where: 'id = ?', whereArgs: [id]);
            if (del > 0) count += del;
          }
        }
      }

      // 3. Upsert active records
      for (final item in foods) {
        if (item is Map<String, dynamic>) {
          await txn.insert(
            'food_entries',
            item,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          count++;
        }
      }
      for (final item in meds) {
        if (item is Map<String, dynamic>) {
          await txn.insert(
            'medications',
            item,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          count++;
        }
      }
      for (final item in logs) {
        if (item is Map<String, dynamic>) {
          await txn.insert(
            'medication_logs',
            item,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          count++;
        }
      }
      for (final item in rems) {
        if (item is Map<String, dynamic>) {
          await txn.insert(
            'medication_reminders',
            item,
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          count++;
        }
      }
    });

    await prefs.setString('adlos_last_synced_at', DateTime.now().toIso8601String());
    return count;
  }

  Future<String?> getLastSyncedAt() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('adlos_last_synced_at');
  }

  Future<String> getLatestModificationTimestamp() async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      String latest = '';
      for (final f in _webFoodEntries.values) {
        if (f.updated.compareTo(latest) > 0) latest = f.updated;
      }
      for (final m in _webMedications.values) {
        if (m.updated.compareTo(latest) > 0) latest = m.updated;
      }
      for (final d in _webSyncDeletions.values) {
        final delAt = d['deleted_at']?.toString() ?? '';
        if (delAt.compareTo(latest) > 0) latest = delAt;
      }
      return latest.isNotEmpty ? latest : DateTime.now().toIso8601String();
    }
    final db = await instance.database;
    final f = await db.rawQuery('SELECT MAX(updated) as max_u FROM food_entries');
    final m = await db.rawQuery('SELECT MAX(updated) as max_u FROM medications');
    final l = await db.rawQuery('SELECT MAX(created) as max_u FROM medication_logs');
    final d = await db.rawQuery('SELECT MAX(deleted_at) as max_u FROM sync_deletions');

    String maxU = '';
    final fu = f.firstOrNull?['max_u']?.toString() ?? '';
    final mu = m.firstOrNull?['max_u']?.toString() ?? '';
    final lu = l.firstOrNull?['max_u']?.toString() ?? '';
    final du = d.firstOrNull?['max_u']?.toString() ?? '';

    if (fu.compareTo(maxU) > 0) maxU = fu;
    if (mu.compareTo(maxU) > 0) maxU = mu;
    if (lu.compareTo(maxU) > 0) maxU = lu;
    if (du.compareTo(maxU) > 0) maxU = du;

    return maxU.isNotEmpty ? maxU : DateTime.now().toIso8601String();
  }
}
