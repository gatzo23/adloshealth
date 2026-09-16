import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../database_helper.dart';
import '../models/adlos_contact.dart';
import '../models/medication_reminder.dart';
import '../services/adlos_bot_service.dart';

class AdlosPairingDialog extends StatefulWidget {
  const AdlosPairingDialog({super.key});

  @override
  State<AdlosPairingDialog> createState() => _AdlosPairingDialogState();
}

class _AdlosPairingDialogState extends State<AdlosPairingDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _testMedController =
      TextEditingController(text: 'Ibuprofen');
  bool _isSendingTest = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _testMedController.dispose();
    super.dispose();
  }

  void _sendImmediateTest() async {
    setState(() => _isSendingTest = true);
    final success = await AdlosBotService.instance
        .testSendImmediate(_testMedController.text.trim());
    if (mounted) {
      setState(() => _isSendingTest = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: success ? const Color(0xFF10B981) : Colors.redAccent,
          content: Text(
            success
                ? 'Test-Erinnerung für "${_testMedController.text}" an Adlos gesendet!'
                : 'Konnte nicht gesendet werden. Ist ein Adlos-Nutzer gekoppelt?',
          ),
        ),
      );
    }
  }

  void _scheduleShortTest() async {
    await AdlosBotService.instance
        .testScheduleShort(_testMedController.text.trim(), seconds: 10);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF6366F1),
          content: Text(
            '10-Sekunden-Timer für "${_testMedController.text}" gestartet! In 10s wird die Nachricht gesendet.',
          ),
        ),
      );
      _tabController.animateTo(2); // Zu Erinnerungen wechseln
    }
  }

  @override
  Widget build(BuildContext context) {
    final botService = AdlosBotService.instance;
    final qrPayload = botService.generatePairingQrPayload();

    return Dialog(
      backgroundColor: const Color(0xFF1A1B26),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF00D2FF)],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.qr_code_scanner, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Adlos-Schnittstelle & Bot',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Kontakt "Medikamente" mit Adlos koppeln',
                          style: TextStyle(fontSize: 12, color: Colors.white54),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Tab Bar
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF14151E),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: const Color(0xFF6366F1),
                  borderRadius: BorderRadius.circular(10),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white54,
                tabs: [
                  const Tab(
                    icon: Icon(Icons.qr_code, size: 18),
                    text: 'QR-Code',
                  ),
                  ValueListenableBuilder<List<AdlosContact>>(
                    valueListenable: botService.contactsNotifier,
                    builder: (context, contacts, _) {
                      return Tab(
                        icon: const Icon(Icons.people_outline, size: 18),
                        text: 'Kontakte (${contacts.length})',
                      );
                    },
                  ),
                  ValueListenableBuilder<List<MedicationReminder>>(
                    valueListenable: botService.remindersNotifier,
                    builder: (context, reminders, _) {
                      final activeCount =
                          reminders.where((r) => r.isSent == 0).length;
                      return Tab(
                        icon: const Icon(Icons.notifications_active_outlined, size: 18),
                        text: 'Timer ($activeCount)',
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: QR Code & Anleitung
                  _buildQrTab(qrPayload),

                  // Tab 2: Verbundene Kontakte & Test
                  _buildContactsTab(),

                  // Tab 3: Aktive Erinnerungen & Countdown
                  _buildRemindersTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQrTab(String qrPayload) {
    final isConnected = AdlosBotService.instance.isConnectedNotifier;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // Connection status chip
          ValueListenableBuilder<bool>(
            valueListenable: isConnected,
            builder: (context, connected, _) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: connected
                      ? const Color(0xFF10B981).withValues(alpha: 0.15)
                      : Colors.orangeAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: connected ? const Color(0xFF10B981) : Colors.orangeAccent,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      connected ? Icons.cloud_done : Icons.cloud_queue,
                      size: 14,
                      color: connected ? const Color(0xFF10B981) : Colors.orangeAccent,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      connected
                          ? 'PocketBase SSE aktiv (${AdlosBotService.defaultServerUrl})'
                          : 'Verbinde mit PocketBase...',
                      style: TextStyle(
                        fontSize: 11,
                        color: connected ? const Color(0xFF10B981) : Colors.orangeAccent,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 16),

          // QR Code Container
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.2),
                  blurRadius: 16,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: QrImageView(
              data: qrPayload,
              version: QrVersions.auto,
              size: 210,
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Color(0xFF0F172A),
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Color(0xFF0F172A),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // How to pair instructions
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF14151E),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF2A2D40)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, color: Color(0xFF00D2FF), size: 18),
                    SizedBox(width: 8),
                    Text(
                      'So verbindest du die Adlos-App:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Text(
                  '1. Öffne die Adlos-App auf deinem Smartphone.\n'
                  '2. Gehe auf "Kontakt hinzufügen" und tippe auf das Scanner-Icon.\n'
                  '3. Scanne diesen QR-Code. Adlos erstellt den Kontakt "Medikamente".\n'
                  '4. Adlos sendet den Handshake mit AES-E2EE Schlüssel an diese App.',
                  style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Copy JSON Payload Button
          OutlinedButton.icon(
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Payload in Zwischenablage kopieren'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white70,
              side: const BorderSide(color: Color(0xFF2A2D40)),
            ),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: qrPayload));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('QR-Code Payload kopiert!')),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildContactsTab() {
    final botService = AdlosBotService.instance;

    return ValueListenableBuilder<List<AdlosContact>>(
      valueListenable: botService.contactsNotifier,
      builder: (context, contacts, _) {
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Test section
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF14151E),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF2A2D40)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Push-Benachrichtigung an Adlos testen',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _testMedController,
                    decoration: InputDecoration(
                      labelText: 'Medikamentenname',
                      isDense: true,
                      filled: true,
                      fillColor: const Color(0xFF1A1B26),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: _isSendingTest
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.send, size: 16),
                          label: const Text('Jetzt senden'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6366F1),
                            foregroundColor: Colors.white,
                          ),
                          onPressed: (contacts.isEmpty || _isSendingTest)
                              ? null
                              : _sendImmediateTest,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.timer_outlined, size: 16),
                          label: const Text('In 10 Sek.'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF00D2FF),
                            side: const BorderSide(color: Color(0xFF00D2FF)),
                          ),
                          onPressed: contacts.isEmpty ? null : _scheduleShortTest,
                        ),
                      ),
                    ],
                  ),
                  if (contacts.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                    child: Text(
                        'Hinweis: Zum Testen muss mindestens ein Adlos-Nutzer den QR-Code gescannt haben.',
                        style: TextStyle(fontSize: 11, color: Colors.orangeAccent),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            const Text(
              'Gekoppelte Adlos-Nutzer:',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),

            if (contacts.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF14151E),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF2A2D40)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.person_add_outlined, size: 36, color: Colors.white30),
                    SizedBox(height: 12),
                    Text(
                      'Noch kein Adlos-Nutzer gekoppelt',
                      style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Scanne den QR-Code im ersten Tab mit der Adlos-App.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white38, fontSize: 12),
                    ),
                  ],
                ),
              )
            else
              ...contacts.map((contact) {
                return Card(
                  color: const Color(0xFF14151E),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF6366F1),
                      child: Text(
                        contact.name.isNotEmpty ? contact.name[0].toUpperCase() : 'A',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                    title: Text(contact.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      'ID: ${contact.id}\nE2EE: AES-256 aktiv',
                      style: const TextStyle(fontSize: 11, color: Colors.white54),
                    ),
                    isThreeLine: true,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                      tooltip: 'Kontakt trennen',
                      onPressed: () async {
                        await botService.removeContact(contact.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('${contact.name} entfernt.')),
                          );
                        }
                      },
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Widget _buildRemindersTab() {
    final botService = AdlosBotService.instance;

    return ValueListenableBuilder<List<MedicationReminder>>(
      valueListenable: botService.remindersNotifier,
      builder: (context, reminders, _) {
        if (reminders.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.alarm_off, size: 40, color: Colors.white30),
                SizedBox(height: 12),
                Text(
                  'Keine aktiven Erinnerungs-Timer',
                  style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 4),
                Text(
                  'Markiere eine Medikamenten-Einnahme mit Mindestabstand\n(z.B. Ibuprofen 5h), um einen Timer zu starten.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: reminders.length,
          itemBuilder: (context, index) {
            final rem = reminders[index];
            final remaining = rem.remainingDuration;
            final isDue = rem.isDue;
            final isSent = rem.isSent == 1;

            String statusText;
            if (isSent) {
              statusText = '✅ Erinnerung an Adlos gesendet';
            } else if (isDue) {
              statusText = '⚡ Jetzt fällig! Push wird versendet...';
            } else {
              final h = remaining.inHours;
              final m = remaining.inMinutes % 60;
              final s = remaining.inSeconds % 60;
              statusText = '⏳ Wieder erlaubt in ${h}h ${m}m ${s}s';
            }

            DateTime? schedDate;
            try {
              schedDate = DateTime.parse(rem.scheduledFor);
            } catch (_) {}

            final timeStr = schedDate != null
                ? "${schedDate.hour.toString().padLeft(2, '0')}:${schedDate.minute.toString().padLeft(2, '0')} Uhr"
                : rem.scheduledFor;

            return Card(
              color: const Color(0xFF14151E),
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isSent
                      ? const Color(0xFF10B981).withValues(alpha: 0.2)
                      : isDue
                          ? Colors.orangeAccent.withValues(alpha: 0.2)
                          : const Color(0xFF6366F1).withValues(alpha: 0.2),
                  child: Icon(
                    isSent
                        ? Icons.check
                        : isDue
                            ? Icons.notifications_active
                            : Icons.hourglass_top,
                    color: isSent
                        ? const Color(0xFF10B981)
                        : isDue
                            ? Colors.orangeAccent
                            : const Color(0xFF6366F1),
                  ),
                ),
                title: Text(
                  rem.medicationName,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (rem.dosage.isNotEmpty)
                      Text('Dosierung: ${rem.dosage}', style: const TextStyle(fontSize: 12)),
                    Text(
                      'Geplant für: $timeStr\n$statusText',
                      style: TextStyle(
                        fontSize: 11,
                        color: isSent
                            ? const Color(0xFF10B981)
                            : isDue
                                ? Colors.orangeAccent
                                : const Color(0xFF00D2FF),
                      ),
                    ),
                  ],
                ),
                trailing: !isSent
                    ? IconButton(
                        icon: const Icon(Icons.send_outlined, size: 18, color: Color(0xFF00D2FF)),
                        tooltip: 'Jetzt vorzeitig senden',
                        onPressed: () async {
                          await botService.sendAdlosMessage(
                            text: "💊 Erinnerung: Du darfst jetzt wieder ${rem.medicationName} einnehmen!",
                          );
                          await DatabaseHelper.instance.markReminderSent(rem.id);
                          await botService.refreshReminders();
                        },
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }
}
