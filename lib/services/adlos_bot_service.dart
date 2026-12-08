import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database_helper.dart';
import '../encryption_helper.dart';
import '../models/adlos_contact.dart';
import '../models/medication.dart';
import '../models/medication_reminder.dart';

class AdlosBotService {
  static final AdlosBotService instance = AdlosBotService._init();

  AdlosBotService._init();

  static const String defaultBotId = 'medikamente_bot';
  static const String defaultBotName = 'Medikamente';
  static const String defaultServerUrl =
      String.fromEnvironment('ADLOS_RELAY_URL', defaultValue: '');

  String botId = defaultBotId;
  String botName = defaultBotName;
  String serverUrl = defaultServerUrl;

  final List<AdlosContact> _contacts = [];
  List<AdlosContact> get contacts => List.unmodifiable(_contacts);

  PocketBase? _pbClient;
  UnsubscribeFunc? _unsubscribeMessages;
  Timer? _catchUpTimer;
  Timer? _reminderCheckTimer;
  final Set<String> _processedRecordIds = {};

  final ValueNotifier<List<AdlosContact>> contactsNotifier =
      ValueNotifier<List<AdlosContact>>([]);
  final ValueNotifier<List<MedicationReminder>> remindersNotifier =
      ValueNotifier<List<MedicationReminder>>([]);
  final ValueNotifier<bool> isConnectedNotifier = ValueNotifier<bool>(false);

  /// Initialisierung des Dienstes beim Start der App
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();

    botId = prefs.getString('adlos_bot_id') ?? defaultBotId;
    botName = prefs.getString('adlos_bot_name') ?? defaultBotName;
    serverUrl = prefs.getString('adlos_bot_server_url') ?? defaultServerUrl;

    await _loadStoredContacts(prefs);
    await refreshReminders();

    _initPocketBase();

    // Timer zur regelmäßigen Überprüfung fälliger Erinnerungen (alle 20 Sekunden)
    _reminderCheckTimer?.cancel();
    _reminderCheckTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      checkPendingReminders();
    });
  }

  void dispose() {
    _unsubscribeMessages?.call();
    _catchUpTimer?.cancel();
    _reminderCheckTimer?.cancel();
  }

  Future<void> _loadStoredContacts(SharedPreferences prefs) async {
    _contacts.clear();
    final raw = prefs.getString('registered_adlos_users');
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw);
        if (list is List) {
          for (var item in list) {
            if (item is Map<String, dynamic>) {
              _contacts.add(AdlosContact.fromMap(item));
            }
          }
        }
      } catch (e) {
        debugPrint("Fehler beim Laden gespeicherter Adlos-Nutzer: $e");
      }
    }
    contactsNotifier.value = List.unmodifiable(_contacts);
  }

  Future<void> _saveContacts() async {
    final prefs = await SharedPreferences.getInstance();
    final list = _contacts.map((c) => c.toMap()).toList();
    await prefs.setString('registered_adlos_users', jsonEncode(list));
    contactsNotifier.value = List.unmodifiable(_contacts);
  }

  /// Erzeugt den Pairing-QR-Code-Payload gemäß Adlos-Spezifikation
  String generatePairingQrPayload() {
    final payload = {
      'action': 'adlos_contact',
      'id': botId,
      'name': botName,
      'home_server': serverUrl,
    };
    return jsonEncode(payload);
  }

  /// PocketBase SSE-Listener & Polling starten
  void _initPocketBase() {
    try {
      _unsubscribeMessages?.call();
      _unsubscribeMessages = null;

      _pbClient = PocketBase(serverUrl);
      debugPrint("AdlosBotService: Verbinde zu PocketBase unter $serverUrl...");

      _pbClient!.collection('messages').subscribe('*', (e) async {
        if (e.record != null && (e.action == 'create' || e.action == 'update')) {
          await _processIncomingRecord(e.record!);
        }
      }).then((unsub) {
        _unsubscribeMessages = unsub;
        isConnectedNotifier.value = true;
        debugPrint("AdlosBotService: Erfolgreich für PocketBase messages SSE registriert.");
      }).catchError((err) {
        isConnectedNotifier.value = false;
        debugPrint("AdlosBotService: SSE-Fehler: $err");
      });

      // Periodischer Catch-Up-Timer (alle 30 Sekunden)
      _catchUpTimer?.cancel();
      _catchUpTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        catchUpSync();
      });

      // Sofortiger initialer Check
      catchUpSync();
    } catch (e) {
      debugPrint("AdlosBotService: Fehler bei PocketBase-Initialisierung: $e");
    }
  }

  /// Manuelle oder periodische Überprüfung auf neue Nachrichten
  Future<void> catchUpSync() async {
    if (_pbClient == null) return;
    try {
      final records = await _pbClient!.collection('messages').getList(
            page: 1,
            perPage: 50,
            sort: '-created',
          );
      isConnectedNotifier.value = true;
      for (final record in records.items) {
        await _processIncomingRecord(record);
      }
    } catch (e) {
      // Offline / Netzwerk temporär nicht erreichbar
    }
  }

  /// Eingehenden Record verarbeiten (Handshake oder Chatnachricht)
  Future<void> _processIncomingRecord(RecordModel record) async {
    final recordId = record.id;
    if (_processedRecordIds.contains(recordId)) return;

    final roomId = record.getStringValue('room');
    final sender = record.getStringValue('sender');
    final type = record.getStringValue('type');
    final rawText = record.getStringValue('text');

    // Eigene gesendete Nachrichten ignorieren
    if (sender == botName) return;

    // ================= 1. Handshake-Verarbeitung =================
    if (type == 'handshake') {
      try {
        final payload = jsonDecode(rawText);
        if (payload is Map && payload['type'] == 'handshake') {
          final senderId = payload['sender_id']?.toString().trim() ?? '';
          final senderName = payload['sender_name']?.toString().trim() ?? '';
          final roomKey = payload['room_key']?.toString().trim() ?? '';
          final contactServer = payload['server_url']?.toString().trim() ?? serverUrl;

          if (senderId.isNotEmpty && senderId != botId && roomKey.isNotEmpty) {
            final expectedRoomId = EncryptionHelper.deriveRoomId(botId, senderId);
            if (roomId == expectedRoomId) {
              _processedRecordIds.add(recordId);

              // Kontakt speichern
              await addOrUpdateContact(
                id: senderId,
                name: senderName.isNotEmpty ? senderName : 'Adlos Nutzer',
                roomKey: roomKey,
                serverUrl: contactServer,
              );

              // Raum-Schlüssel für E2EE speichern
              await EncryptionHelper.saveRoomKey(expectedRoomId, roomKey);

              debugPrint("AdlosBotService: Handshake erfolgreich für $senderName ($senderId). Lösche Record...");

              // Record auf PocketBase löschen (Zero-Knowledge / Ephemeral-Relay)
              try {
                await _pbClient?.collection('messages').delete(recordId);
              } catch (_) {}

              // Begrüßungsnachricht zurücksenden
              await sendAdlosMessage(
                text: "Hallo $senderName! Ich bin dein Medikamente-Begleiter. Ich erinnere dich automatisch, sobald du ein Medikament wieder einnehmen darfst.",
                targetUserId: senderId,
              );
              return;
            }
          }
        }
      } catch (err) {
        debugPrint("AdlosBotService: Fehler beim Parsen des Handshakes: $err");
      }
      return;
    }

    // ================= 2. Eingehende Nutzer-Nachricht (2-Wege-Chat) =================
    if (type == 'text') {
      // Prüfen, ob der Raum zu einem bekannten Kontakt gehört
      AdlosContact? matchedContact;
      for (final c in _contacts) {
        final expected = EncryptionHelper.deriveRoomId(botId, c.id);
        if (expected == roomId) {
          matchedContact = c;
          break;
        }
      }

      if (matchedContact != null) {
        _processedRecordIds.add(recordId);

        // Text entschlüsseln
        final decryptedText = EncryptionHelper.decryptText(
          rawText,
          matchedContact.roomKey,
          roomId: roomId,
        );

        debugPrint("AdlosBotService: Nachricht von ${matchedContact.name}: $decryptedText");

        // Record auf PocketBase löschen
        try {
          await _pbClient?.collection('messages').delete(recordId);
        } catch (_) {}

        // Automatische Antwort generieren
        final response = await _generateBotReply(decryptedText, matchedContact);
        await sendAdlosMessage(text: response, targetUserId: matchedContact.id);
      }
    }
  }

  /// Erzeugt eine kontextbezogene Antwort auf Nutzerfragen in Adlos
  Future<String> _generateBotReply(String userMessage, AdlosContact contact) async {
    final lower = userMessage.toLowerCase().trim();

    final pending = await DatabaseHelper.instance.getPendingReminders();
    final meds = await DatabaseHelper.instance.getActiveMedications();

    if (pending.isNotEmpty) {
      final buffer = StringBuffer("⏰ Aktuell aktive Einnahme-Pausen:\n");
      for (final rem in pending) {
        try {
          final due = DateTime.parse(rem.scheduledFor);
          final diff = due.difference(DateTime.now());
          final timeStr = "${due.hour.toString().padLeft(2, '0')}:${due.minute.toString().padLeft(2, '0')}";
          if (diff.isNegative) {
            buffer.writeln("• ${rem.medicationName}: Darf jetzt wieder eingenommen werden!");
          } else {
            final hours = diff.inHours;
            final mins = diff.inMinutes % 60;
            buffer.writeln("• ${rem.medicationName}: Wieder erlaubt ab $timeStr Uhr (in ${hours}h ${mins}m)");
          }
        } catch (_) {
          buffer.writeln("• ${rem.medicationName}");
        }
      }
      return buffer.toString().trim();
    }

    if (lower.contains('status') || lower.contains('wann') || lower.contains('darf') || lower.contains('plan')) {
      if (meds.isEmpty) {
        return "Aktuell sind keine Medikamente in deinem Plan hinterlegt.";
      }
      return "Du hast ${meds.length} aktive Medikamente im Plan. Alle Medikamente mit Mindestabstand dürfen derzeit eingenommen werden!";
    }

    return "Hallo ${contact.name}! Ich bin dein Medikamente-Bot. Sobald du in der Superapp eine Einnahme markierst, gebe ich dir Bescheid, sobald die nächste Einnahme erlaubt ist.";
  }

  /// Speichert einen neuen oder aktualisierten Kontakt
  Future<void> addOrUpdateContact({
    required String id,
    required String name,
    required String roomKey,
    required String serverUrl,
  }) async {
    final existingIndex = _contacts.indexWhere((c) => c.id == id);
    final now = DateTime.now().toIso8601String();
    if (existingIndex >= 0) {
      _contacts[existingIndex] = AdlosContact(
        id: id,
        name: name,
        roomKey: roomKey,
        serverUrl: serverUrl,
        pairedAt: now,
      );
    } else {
      _contacts.add(AdlosContact(
        id: id,
        name: name,
        roomKey: roomKey,
        serverUrl: serverUrl,
        pairedAt: now,
      ));
    }
    await _saveContacts();
  }

  /// Entfernt einen Kontakt
  Future<void> removeContact(String id) async {
    _contacts.removeWhere((c) => c.id == id);
    await _saveContacts();
  }

  /// Sendet eine Nachricht an einen bestimmten oder alle gekoppelten Adlos-Nutzer
  Future<bool> sendAdlosMessage({
    required String text,
    String? targetUserId,
  }) async {
    _pbClient ??= PocketBase(serverUrl);

    final recipients = targetUserId != null
        ? _contacts.where((c) => c.id == targetUserId).toList()
        : _contacts;

    if (recipients.isEmpty) {
      debugPrint("AdlosBotService: Keine gekoppelten Kontakte zum Senden vorhanden.");
      return false;
    }

    bool allSuccess = true;

    for (final contact in recipients) {
      try {
        final roomId = EncryptionHelper.deriveRoomId(botId, contact.id);

        // Text per AES-256-CBC verschlüsseln
        final messageText = contact.roomKey.isNotEmpty
            ? EncryptionHelper.encryptText(text, contact.roomKey)
            : text;

        final targetPb = (contact.serverUrl != serverUrl && contact.serverUrl.isNotEmpty)
            ? PocketBase(contact.serverUrl)
            : _pbClient!;

        await targetPb.collection('messages').create(body: {
          'room': roomId,
          'sender': botName,
          'type': 'text',
          'text': messageText,
        });

        debugPrint("AdlosBotService: Nachricht erfolgreich an ${contact.name} gesendet (Room: $roomId).");
      } catch (e) {
        debugPrint("AdlosBotService: Fehler beim Senden an ${contact.name}: $e");
        allSuccess = false;
      }
    }

    return allSuccess;
  }

  // ==================== REMINDER SCHEDULING ====================

  /// Plant eine Einnahme-Erinnerung für ein Medikament nach Ablauf des Mindestabstands
  Future<void> scheduleMedicationReminder(Medication med) async {
    if (med.intervalHours <= 0) return;

    final now = DateTime.now();
    final minutesToAdd = (med.intervalHours * 60).round();
    final scheduledTime = now.add(Duration(minutes: minutesToAdd));

    final reminder = MedicationReminder(
      id: 'rem_${med.id}_${now.millisecondsSinceEpoch}',
      medicationId: med.id,
      medicationName: med.name,
      dosage: med.dosage,
      intervalHours: med.intervalHours,
      takenAt: now.toIso8601String(),
      scheduledFor: scheduledTime.toIso8601String(),
      isSent: 0,
      created: now.toIso8601String(),
    );

    await DatabaseHelper.instance.insertOrUpdateReminder(reminder);
    await refreshReminders();

    debugPrint("AdlosBotService: Erinnerung für ${med.name} in ${med.intervalHours} Stunden (${scheduledTime.toIso8601String()}) geplant.");

    // One-Shot Timer für die genaue Auslösung setzen, falls innerhalb der nächsten Stunde
    if (minutesToAdd <= 120) {
      Timer(Duration(minutes: minutesToAdd), () {
        checkPendingReminders();
      });
    }
  }

  /// Prüft fällige Erinnerungen und verschickt die Push-Nachrichten an Adlos
  Future<void> checkPendingReminders() async {
    try {
      final pending = await DatabaseHelper.instance.getPendingReminders();
      for (final reminder in pending) {
        if (reminder.isDue) {
          final text = reminder.dosage.isNotEmpty
              ? "💊 Erinnerung: Du darfst jetzt wieder ${reminder.medicationName} (${reminder.dosage}) einnehmen!"
              : "💊 Erinnerung: Du darfst jetzt wieder ${reminder.medicationName} einnehmen!";

          debugPrint("AdlosBotService: Sende fällige Erinnerung für ${reminder.medicationName}...");
          await sendAdlosMessage(text: text);
          await DatabaseHelper.instance.markReminderSent(reminder.id);
        }
      }
      await refreshReminders();
    } catch (e) {
      debugPrint("AdlosBotService: Fehler bei Überprüfung fälliger Erinnerungen: $e");
    }
  }

  /// Lädt alle aktuellen Erinnerungen neu
  Future<void> refreshReminders() async {
    final list = await DatabaseHelper.instance.getAllReminders(limit: 20);
    remindersNotifier.value = list;
  }

  /// Sofort-Test-Nachricht an Adlos senden
  Future<bool> testSendImmediate(String medicationName) async {
    final text = "🧪 Test-Erinnerung: Du darfst jetzt wieder $medicationName einnehmen!";
    return await sendAdlosMessage(text: text);
  }

  /// Kurz-Test: Erinnerung in wenigen Sekunden planen
  Future<void> testScheduleShort(String medicationName, {int seconds = 10}) async {
    final now = DateTime.now();
    final scheduled = now.add(Duration(seconds: seconds));

    final reminder = MedicationReminder(
      id: 'test_rem_${now.millisecondsSinceEpoch}',
      medicationId: 'test_med',
      medicationName: medicationName,
      dosage: 'Testdosis',
      intervalHours: seconds / 3600.0,
      takenAt: now.toIso8601String(),
      scheduledFor: scheduled.toIso8601String(),
      isSent: 0,
      created: now.toIso8601String(),
    );

    await DatabaseHelper.instance.insertOrUpdateReminder(reminder);
    await refreshReminders();

    Timer(Duration(seconds: seconds), () {
      checkPendingReminders();
    });
  }
}
