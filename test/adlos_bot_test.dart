import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:adlos_health/encryption_helper.dart';
import 'package:adlos_health/models/adlos_contact.dart';
import 'package:adlos_health/models/medication.dart';
import 'package:adlos_health/models/medication_reminder.dart';
import 'package:adlos_health/services/adlos_bot_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Adlos Bot Architecture & Pairing Tests', () {
    test('Room ID calculation is deterministic, symmetric and 15 hex chars', () {
      final idA = 'xnybl9f6uqqfciq';
      final idB = 'medikamente_bot';

      final roomId1 = EncryptionHelper.deriveRoomId(idA, idB);
      final roomId2 = EncryptionHelper.deriveRoomId(idB, idA);

      expect(roomId1, equals(roomId2));
      expect(roomId1.length, equals(15));
      expect(RegExp(r'^[a-z0-9]{15}$').hasMatch(roomId1), isTrue);
    });

    test('Pairing QR Code payload conforms to Adlos Bot specification', () {
      final payloadStr = AdlosBotService.instance.generatePairingQrPayload();
      final data = jsonDecode(payloadStr);

      expect(data['action'], equals('adlos_contact'));
      expect(data['id'], equals('medikamente_bot'));
      expect(data['name'], equals('Medikamente'));
      expect(data['home_server'], equals(AdlosBotService.defaultServerUrl));
    });

    test('AES-256-CBC Encryption and Decryption works with random room key', () {
      final key = EncryptionHelper.generateRandomKey();
      const message = '💊 Erinnerung: Du darfst jetzt wieder Ibuprofen (400mg) einnehmen!';

      final encrypted = EncryptionHelper.encryptText(message, key);
      expect(encrypted.contains(':'), isTrue); // format iv:ciphertext

      final decrypted = EncryptionHelper.decryptText(encrypted, key);
      expect(decrypted, equals(message));
    });

    test('AdlosContact model serialization', () {
      final contact = AdlosContact(
        id: 'user_123',
        name: 'Kai',
        roomKey: 'secret_key_base64url==',
        serverUrl: 'https://your-pocketbase.example.com',
        pairedAt: '2026-09-03T19:00:00Z',
      );

      final map = contact.toMap();
      expect(map['id'], equals('user_123'));
      expect(map['name'], equals('Kai'));

      final fromMap = AdlosContact.fromMap(map);
      expect(fromMap.id, equals(contact.id));
      expect(fromMap.name, equals(contact.name));
      expect(fromMap.roomKey, equals(contact.roomKey));
      expect(fromMap.serverUrl, equals(contact.serverUrl));
    });

    test('Medication with intervalHours serialization', () {
      final med = Medication(
        id: 'med_ibu_1',
        name: 'Ibuprofen',
        dosage: '400mg',
        timeCategory: 'as_needed',
        intervalHours: 5.0,
        notes: 'Nach dem Essen mit viel Wasser',
        created: '2026-09-03T12:00:00Z',
        updated: '2026-09-03T12:00:00Z',
      );

      final map = med.toMap();
      expect(map['name'], equals('Ibuprofen'));
      expect(map['interval_hours'], equals(5.0));

      final fromMap = Medication.fromMap(map);
      expect(fromMap.name, equals('Ibuprofen'));
      expect(fromMap.intervalHours, equals(5.0));

      final updated = med.copyWith(intervalHours: 6.0);
      expect(updated.intervalHours, equals(6.0));
      expect(updated.name, equals('Ibuprofen'));
    });

    test('MedicationReminder calculation and isDue status', () {
      final now = DateTime.now();

      // Past reminder (isDue should be true)
      final pastReminder = MedicationReminder(
        id: 'rem_past',
        medicationId: 'med_ibu_1',
        medicationName: 'Ibuprofen',
        dosage: '400mg',
        intervalHours: 5.0,
        takenAt: now.subtract(const Duration(hours: 6)).toIso8601String(),
        scheduledFor: now.subtract(const Duration(hours: 1)).toIso8601String(),
        isSent: 0,
        created: now.subtract(const Duration(hours: 6)).toIso8601String(),
      );

      expect(pastReminder.isDue, isTrue);
      expect(pastReminder.remainingDuration, equals(Duration.zero));

      // Future reminder (isDue should be false)
      final futureReminder = MedicationReminder(
        id: 'rem_future',
        medicationId: 'med_ibu_1',
        medicationName: 'Ibuprofen',
        dosage: '400mg',
        intervalHours: 5.0,
        takenAt: now.toIso8601String(),
        scheduledFor: now.add(const Duration(hours: 5)).toIso8601String(),
        isSent: 0,
        created: now.toIso8601String(),
      );

      expect(futureReminder.isDue, isFalse);
      expect(futureReminder.remainingDuration.inHours, greaterThanOrEqualTo(4));
    });
  });
}
