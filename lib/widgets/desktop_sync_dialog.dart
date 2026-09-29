import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../services/local_sync_service.dart';
import 'barcode_scanner_dialog.dart';

class DesktopSyncDialog extends StatefulWidget {
  const DesktopSyncDialog({super.key});

  @override
  State<DesktopSyncDialog> createState() => _DesktopSyncDialogState();
}

class _DesktopSyncDialogState extends State<DesktopSyncDialog> {
  final _syncService = LocalSyncService.instance;
  bool _isLoading = false;
  String? _qrData;

  @override
  void initState() {
    super.initState();
    if (LocalSyncService.isDesktop && !_syncService.isPaired) {
      _initPairing();
    }
  }

  void _initPairing() async {
    setState(() => _isLoading = true);
    final payload = await _syncService.startDesktopPairing();
    if (mounted) {
      setState(() {
        _qrData = payload;
        _isLoading = false;
      });
    }
  }

  void _regeneratePairingToken() async {
    setState(() => _isLoading = true);
    final payload = await _syncService.startDesktopPairing();
    if (mounted) {
      setState(() {
        _qrData = payload;
        _isLoading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF10B981),
          duration: Duration(seconds: 2),
          content: Text('🔄 Neuer Kopplungs-Token & QR-Code generiert!'),
        ),
      );
    }
  }

  void _scanDesktopQrOnMobile() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (context) => const BarcodeScannerDialog()),
    );
    if (code != null && code.isNotEmpty && mounted) {
      setState(() => _isLoading = true);
      final success = await _syncService.pairWithDesktopFromQr(code);
      if (mounted) {
        setState(() => _isLoading = false);
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF10B981),
              content: Text('✅ Erfolgreich mit Desktop gekoppelt!'),
            ),
          );
          Navigator.pop(context);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.redAccent,
              duration: const Duration(seconds: 5),
              content: Text(
                _syncService.lastPairingError ??
                    'Kopplung fehlgeschlagen. Befinden sich beide Geräte im selben WLAN?',
              ),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF1A1B26),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxWidth: 480),
        padding: const EdgeInsets.all(24),
        child: LocalSyncService.isDesktop
            ? _buildDesktopView()
            : _buildMobileView(),
      ),
    );
  }

  Widget _buildDesktopView() {
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: _syncService.statusNotifier,
      builder: (context, status, _) {
        if (_syncService.isPaired) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.check_circle_outline, color: Color(0xFF10B981), size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'WLAN-Synchronisation',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white54),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF14151E),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF2A2D40)),
                ),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        backgroundColor: Color(0xFF6366F1),
                        child: Icon(Icons.phone_android, color: Colors.white),
                      ),
                      title: Text(
                        _syncService.pairedName ?? 'Smartphone',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: ValueListenableBuilder<String>(
                        valueListenable: _syncService.statusMessageNotifier,
                        builder: (context, msg, _) => Text(
                          msg,
                          style: const TextStyle(fontSize: 12, color: Color(0xFF00D2FF)),
                        ),
                      ),
                    ),
                    const Divider(color: Color(0xFF2A2D40)),
                    const SizedBox(height: 8),
                    const Row(
                      children: [
                        Icon(Icons.sync, size: 16, color: Color(0xFF10B981)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Automatischer Abgleich alle 10 Sekunden aktiv.',
                            style: TextStyle(fontSize: 12, color: Colors.white70),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Jetzt prüfen'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF00D2FF),
                        side: const BorderSide(color: Color(0xFF00D2FF)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () => _syncService.pollPhoneForUpdates(force: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.link_off, size: 16, color: Colors.redAccent),
                    label: const Text('Trennen', style: TextStyle(color: Colors.redAccent)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.redAccent),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () async {
                      await _syncService.unpair();
                      _initPairing();
                    },
                  ),
                ],
              ),
            ],
          );
        }

        // Nicht gekoppelt: QR-Code anzeigen
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6366F1), Color(0xFF00D2FF)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.qr_code_2, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Mit Smartphone koppeln',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      Text(
                        'Einmaliges Einlesen für automatischen Sync',
                        style: TextStyle(fontSize: 12, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Color(0xFF00D2FF)),
                  tooltip: 'Neuen Token / QR-Code generieren',
                  onPressed: _isLoading ? null : _regeneratePairingToken,
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white54),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_isLoading || _qrData == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFF00D2FF)),
                ),
              )
            else ...[
              Center(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                        blurRadius: 20,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: QrImageView(
                    data: _qrData!,
                    version: QrVersions.auto,
                    size: 220,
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
              ),
              const SizedBox(height: 12),
              Center(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.refresh, size: 16, color: Color(0xFF00D2FF)),
                  label: const Text('Neuen Token / QR-Code generieren'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF00D2FF),
                    side: const BorderSide(color: Color(0xFF00D2FF)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _isLoading ? null : _regeneratePairingToken,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF14151E),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF2A2D40)),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '📱 Anleitung zum Koppeln:',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '1. Öffne Adlos Health auf deinem Smartphone.\n'
                      '2. Tippe oben auf das Desktop-Sync Symbol (🖥️).\n'
                      '3. Scanne diesen QR-Code ein.\n'
                      '-> Die Geräte verbinden sich dauerhaft und synchronisieren ab sofort automatisch alle 10 Sekunden.',
                      style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildMobileView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF00D2FF)],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.laptop_chromebook, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Desktop-Synchronisation',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white54),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_syncService.isPaired) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF14151E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
            ),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF10B981),
                    child: Icon(Icons.check, color: Colors.white),
                  ),
                  title: Text(
                    'Gekoppelt mit ${_syncService.pairedName ?? "Desktop"}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text(
                    'Der Hintergrund-Sync beantwortet Anfragen deines Desktop-PCs automatisch.',
                    style: TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.link_off, color: Colors.redAccent),
            label: const Text('Kopplung aufheben', style: TextStyle(color: Colors.redAccent)),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.redAccent),
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () async {
              await _syncService.unpair();
              if (mounted) setState(() {});
            },
          ),
        ] else ...[
          const Text(
            'Klicke auf deinem Mac / PC oben auf die Schaltfläche "Mit Smartphone koppeln (QR-Code)", um den Kopplungs-Code anzuzeigen, und scanne ihn mit deiner Kamera ein.',
            style: TextStyle(fontSize: 13, color: Colors.white70, height: 1.4),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            icon: _isLoading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.qr_code_scanner),
            label: const Text('QR-Code vom Desktop scannen', style: TextStyle(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF6366F1),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _isLoading ? null : _scanDesktopQrOnMobile,
          ),
        ],
      ],
    );
  }
}
